"""FlynnTools device helper.

Talks to a paired iPhone through pymobiledevice3 (GPL-3.0, run as a separate
process) and speaks newline-delimited JSON on stdin/stdout.

Request : {"id": 1, "cmd": "battery", "args": {...}}
Response: {"id": 1, "ok": true, "data": {...}, "ms": 41}
          {"id": 1, "ok": false, "error": "...", "kind": "no_device"}

Privacy: personal identifiers are removed HERE, before anything reaches the app.
Only a one-way fingerprint is returned, so history can tell two phones apart.
"""
import asyncio
import hashlib
import json
import re
import sys
import time

from pymobiledevice3 import usbmux
from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.crash_reports import CrashReportsManager
from pymobiledevice3.services.diagnostics import DiagnosticsService
from pymobiledevice3.services.installation_proxy import InstallationProxyService

TIMEOUT = 25
COMPANION = "au.flynntools.companion"     # the iPhone app whose result file is read
IDLE_RECONNECT = 1

# Allow-list: a lockdown key that is not named here never leaves this process.
INFO_KEYS = [
    "ProductType", "ProductVersion", "BuildVersion", "DeviceClass", "DeviceColor",
    "HardwareModel", "HardwarePlatform", "CPUArchitecture", "ModelNumber", "RegionInfo",
    "TimeZone", "TimeZoneOffsetFromUTC", "TimeIntervalSince1970", "ActivationState",
    "BasebandVersion", "BasebandStatus", "FirmwareVersion", "PasswordProtected",
    "SIMStatus", "SIMTrayStatus", "SIM1IsEmbedded", "SIM2IsEmbedded",
    "TelephonyCapability", "Uses24HourClock", "HasSiDP", "ProductionSOC", "BrickState",
]
BATTERY_KEYS = [
    "CurrentCapacity", "CycleCount", "Voltage", "Amperage", "InstantAmperage", "Temperature",
    "IsCharging", "FullyCharged", "ExternalConnected", "ExternalChargeCapable",
    "AppleRawBatteryVoltage", "TimeRemaining", "AvgTimeToEmpty", "AtCriticalLevel",
    "BatteryInstalled", "UpdateTime",
]
BATTERY_DATA_KEYS = [
    "DesignCapacity", "NominalChargeCapacity", "AppleRawMaxCapacity", "FullChargeCapacity",
    "AppleRawCurrentCapacity", "RemainingCapacity", "BatteryPower",
]
ADAPTER_KEYS = ["Description", "Watts", "AdapterVoltage", "Current", "IsWireless"]
POWER_KEYS = ["SystemPowerIn", "SystemVoltageIn", "SystemCurrentIn", "SystemLoad", "BatteryPower"]
CHARGER_KEYS = ["IsCharging", "NotChargingReason", "SlowChargingReason", "TimeChargingThermallyLimited"]
DISK_KEYS = ["TotalDiskCapacity", "TotalDataCapacity", "TotalDataAvailable", "AmountDataAvailable",
             "TotalSystemCapacity", "TotalSystemAvailable"]
REPORT_NAME = re.compile(r"^(.+?)-(\d{4}-\d{2}-\d{2}-\d{6})[\d.]*\.ips")
DISRUPTIVE = {"restart", "shutdown", "sleep", "enter_recovery"}


def sanitize(text):
    """Error text can quote a UDID, serial, address or home path. Strip anything that looks like one."""
    text = re.sub(r"/Users/[^/\s'\"]+", "~", text)
    text = re.sub(r"\b[0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5}\b", "[address]", text)
    text = re.sub(r"\b(?:\d{1,3}\.){3}\d{1,3}\b", "[address]", text)
    text = re.sub(r"\b[0-9A-Fa-f]{8}-[0-9A-Fa-f-]{16,}\b", "[id]", text)
    text = re.sub(r"\b(?=[A-Za-z0-9]*\d)[A-Za-z0-9]{10,}\b", "[id]", text)
    return text[:300]


class Refused(Exception):
    kind = "refused"


class NoDevice(Exception):
    kind = "no_device"


def pick(source, keys):
    """Copy only present, JSON-safe values. A missing key stays missing: never a default."""
    out = {}
    for key in keys:
        value = (source or {}).get(key)
        if isinstance(value, (str, int, float, bool)):
            out[key] = value
    return out


def fingerprint(udid):
    return hashlib.sha256(("flynntools/" + udid).encode()).hexdigest()[:16]


class Session:
    def __init__(self):
        self.lockdown = None
        self.udid = None
        self.transport = None

    async def devices(self):
        found = {}
        for d in await usbmux.list_devices():
            kind = "USB" if d.connection_type == "USB" else "Wi-Fi"
            if found.get(d.serial) != "USB":
                found[d.serial] = kind
        return found

    async def connect(self, want=None):
        found = await self.devices()
        if not found:
            await self.drop()
            raise NoDevice("No paired iPhone is reachable over USB or Wi-Fi.")
        if want:
            match = [u for u in found if fingerprint(u) == want]
            if not match:
                raise NoDevice("The selected iPhone is not reachable.")
            udid = match[0]
        else:
            udid = self.udid if self.udid in found else sorted(found, key=lambda u: found[u] != "USB")[0]
        if self.lockdown is None or udid != self.udid or found[udid] != self.transport:
            await self.drop()
            # autopair=False: pairing needs the user's own Trust tap, so never start it silently.
            self.lockdown = await create_using_usbmux(
                serial=udid, autopair=False,
                connection_type="USB" if found[udid] == "USB" else "Network")
            self.udid, self.transport = udid, found[udid]
        return self.lockdown

    async def drop(self):
        old, self.lockdown = self.lockdown, None
        if old is not None:
            try:
                await old.close()
            except Exception:
                pass


S = Session()


async def cmd_list(_):
    return {"devices": [{"id": fingerprint(u), "transport": t} for u, t in (await S.devices()).items()]}


async def cmd_info(args):
    ld = await S.connect(args.get("device"))
    values = await ld.get_value()
    out = pick(values, INFO_KEYS)
    out["fingerprint"] = fingerprint(S.udid)
    out["transport"] = S.transport
    return out


async def cmd_identity(args):
    """Shown only when the user presses Reveal. The app never stores or exports it."""
    ld = await S.connect(args.get("device"))
    return pick(await ld.get_value(), ["DeviceName", "SerialNumber"])


async def cmd_battery(args):
    ld = await S.connect(args.get("device"))
    async with DiagnosticsService(ld) as diag:
        raw = await diag.get_battery()
    if not raw:
        raise RuntimeError("The iPhone returned no battery data.")
    out = pick(raw, BATTERY_KEYS)
    out.update(pick(raw.get("BatteryData"), BATTERY_DATA_KEYS))
    out["adapter"] = pick(raw.get("AdapterDetails"), ADAPTER_KEYS)
    out["power"] = pick(raw.get("PowerTelemetryData"), POWER_KEYS)
    out["charger"] = pick(raw.get("ChargerData"), CHARGER_KEYS)
    return out


async def cmd_storage(args):
    ld = await S.connect(args.get("device"))
    return pick(await ld.get_value(domain="com.apple.disk_usage"), DISK_KEYS)


async def cmd_apps(args):
    ld = await S.connect(args.get("device"))
    async with InstallationProxyService(ld) as proxy:
        apps = await proxy.get_apps(application_type="User", calculate_sizes=True)
    rows = []
    for bundle, a in apps.items():
        rows.append({
            "bundle": bundle,
            "name": str(a.get("CFBundleDisplayName") or a.get("CFBundleName") or bundle),
            "version": str(a.get("CFBundleShortVersionString") or ""),
            "minOS": str(a.get("MinimumOSVersion") or ""),
            "appBytes": a.get("StaticDiskUsage"),
            "dataBytes": a.get("DynamicDiskUsage"),
        })
    return {"apps": rows}


async def cmd_crashes(args):
    """Process name and time only. Contents stay on the phone. Folder names are dropped
    because some contain the identifier of a paired device such as a watch."""
    ld = await S.connect(args.get("device"))
    async with CrashReportsManager(ld) as manager:
        names = await manager.ls("/", depth=1)
    reports = []
    for n in names:
        m = REPORT_NAME.match(n.lstrip("/"))
        if m:
            reports.append({"process": m.group(1), "time": m.group(2)})
    return {"reports": reports}


async def cmd_management(args):
    from pymobiledevice3.services.mobile_config import MobileConfigService
    ld = await S.connect(args.get("device"))
    async with MobileConfigService(ld) as service:
        cloud = await service.get_cloud_configuration()
        profiles = await service.get_profile_list()
    # A missing list stays null. It must never read as "0 profiles".
    ids = (profiles or {}).get("OrderedIdentifiers")
    return {"supervised": (cloud or {}).get("IsSupervised"),
            "profileCount": len(ids) if isinstance(ids, list) else None}


async def cmd_companion(args):
    """Results the FlynnTools iPhone app saved about itself. Only its own result file is read."""
    from pymobiledevice3.exceptions import AppNotInstalledError
    from pymobiledevice3.services.house_arrest import HouseArrestService
    ld = await S.connect(args.get("device"))
    try:
        service = await HouseArrestService.create(ld, COMPANION)
    except AppNotInstalledError:
        return {"installed": False}
    async with service:
        if not await service.exists("/Documents/flynntools-result.json"):
            return {"installed": True}
        raw = json.loads((await service.get_file_contents("/Documents/flynntools-result.json"))[:200_000])
    lines = [{k: str(l.get(k, ""))[:200] for k in ("id", "title", "state", "detail")} for l in (raw.get("lines") or [])[:60]]
    return {"installed": True, "finished": str(raw.get("finished", ""))[:40], "left": raw.get("left"), "lines": lines}


async def cmd_ping(args):
    ld = await S.connect(args.get("device"))
    start = time.perf_counter()
    await ld.get_value(key="ProductVersion")
    return {"roundTripMs": (time.perf_counter() - start) * 1000, "transport": S.transport}


async def cmd_power(args):
    action = args.get("action")
    if action not in DISRUPTIVE:
        raise Refused("Unknown power action.")
    # The app sends this only after its own confirmation dialog.
    if args.get("confirmed") != "USER-CONFIRMED-" + action:
        raise Refused("This action needs explicit confirmation.")
    # Never fall back to whichever phone happens to be connected.
    if not args.get("device"):
        raise Refused("Choose the exact iPhone before using a power action.")
    ld = await S.connect(args["device"])
    if action == "enter_recovery":
        await ld.enter_recovery()
    else:
        async with DiagnosticsService(ld) as diag:
            await getattr(diag, action)()
    return {"accepted": action}


def boot_mode(device):
    """A phone in recovery or DFU mode, or None for any other USB device."""
    from pymobiledevice3.irecv import APPLE_VENDOR_ID, DeviceInfo, Mode
    from pymobiledevice3.irecv_devices import IRECV_DEVICES
    mode = Mode.get_mode_from_value(device.idProduct) if device.idVendor == APPLE_VENDOR_ID else None
    if mode is None:
        return None
    info = DeviceInfo.parse(device.serial_number or "")
    known = next((d for d in IRECV_DEVICES if (d.board_id, d.chip_id) == (info.board_id, info.chip_id)), None)
    if known and not known.product_type.startswith("iPhone"):
        return None
    # Since the A12 chip, a phone's normal ID is made of these two numbers, so it can be recognised after it restarts.
    return {"id": fingerprint(f"{info.chip_id:08X}-{info.ecid:016X}"), "matches": info.chip_id >= 0x8020,
            "mode": "recovery" if mode.is_recovery else "dfu", "model": known.display_name.split(" (")[0] if known else None}, info.ecid


def scan_recovery():
    from pymobiledevice3.usb import list_devices
    found, devices = [], list_devices()
    try:
        for d in devices:
            try:
                hit = boot_mode(d)
            except Exception:
                continue            # still settling after a restart, or in use by Finder
            if hit:
                found.append(hit)
    finally:
        for d in devices:
            d.close()
    return found


def leave_recovery(want):
    from pymobiledevice3.irecv import IRecv
    ecid = next((e for p, e in scan_recovery() if p["id"] == want and p["mode"] == "recovery"), None)
    if ecid is None:
        raise NoDevice("That iPhone is no longer in recovery mode.")
    with IRecv(ecid=ecid, timeout=5, is_recovery=True) as phone:
        phone.set_autoboot(True)
        phone.reboot()


async def cmd_recovery(args):
    """Read-only. Also lists phones running iOS over USB, so the app can see one start normally."""
    return {"phones": [p for p, _ in await asyncio.to_thread(scan_recovery)],
            "running": [fingerprint(u) for u, t in (await S.devices()).items() if t == "USB"]}


async def cmd_exit_recovery(args):
    if args.get("confirmed") != "USER-CONFIRMED-exit_recovery":
        raise Refused("This action needs explicit confirmation.")
    if not args.get("device"):
        raise Refused("Choose the exact iPhone before using a power action.")
    await asyncio.to_thread(leave_recovery, args["device"])
    return {"accepted": "exit_recovery"}


COMMANDS = {name[4:]: fn for name, fn in list(globals().items()) if name.startswith("cmd_")}


async def handle(line):
    started = time.perf_counter()
    rid = None
    try:
        req = json.loads(line)
        rid = req.get("id")
        fn = COMMANDS.get(req.get("cmd"))
        if fn is None:
            raise Refused("Unknown command.")
        args = req.get("args") or {}
        retry = req.get("cmd") not in ("power", "exit_recovery")   # never repeat a disruptive action
        for attempt in range(2):
            try:
                data = await asyncio.wait_for(fn(args), args.get("timeout", TIMEOUT))
                break
            except (Refused, NoDevice):
                raise
            except Exception:
                await S.drop()
                if attempt == IDLE_RECONNECT or not retry:
                    raise
        reply = {"id": rid, "ok": True, "data": data}
        if S.udid and req.get("cmd") not in ("list", "recovery", "exit_recovery"):
            reply["device"] = fingerprint(S.udid)
    except Exception as e:
        kind = getattr(e, "kind", None) or type(e).__name__
        reply = {"id": rid, "ok": False, "error": sanitize(str(e)) or kind, "kind": kind}
    reply["ms"] = round((time.perf_counter() - started) * 1000, 1)
    sys.stdout.write(json.dumps(reply) + "\n")
    sys.stdout.flush()


async def main():
    loop = asyncio.get_running_loop()
    while True:
        line = await loop.run_in_executor(None, sys.stdin.readline)
        if not line:
            break               # the app closed the pipe
        if line.strip():
            await handle(line)
    await S.drop()


if __name__ == "__main__":
    asyncio.run(main())
