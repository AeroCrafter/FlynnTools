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
import struct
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
    "TelephonyCapability", "Uses24HourClock", "HasSiDP", "ProductionSOC", "BrickState", "HumanReadableProductVersionString", "BasebandActivationTicketVersion", "PartitionType",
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


# Counters kept by the USB-C port controller since the phone last started.
PORT_KEYS = ("PortControllerAttachCount", "PortControllerDetachCount", "PortControllerShortDetectCount", "PortControllerHardResetCount",
             "PortControllerI2cErrCount", "PortControllerHvEnRecoveryCount", "PortControllerInpFetEnFailCount")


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


DISK_EXTRA_KEYS = ["PhotoUsage", "CameraUsage", "CalendarUsage", "NotesUsage", "VoicemailUsage", "MediaCacheUsage",
                   "WebAppCacheUsage", "AmountRestoreAvailable", "AmountDataReserved"]


async def _value(ld, key=None, domain=None):
    """One lockdown value, or None when this iPhone does not have it."""
    try:
        return await ld.get_value(domain=domain, key=key)
    except Exception:
        return None


def _flag(raw):
    """NVRAM flags arrive as bytes such as b'YES' or b'true'."""
    if not isinstance(raw, (bytes, bytearray)):
        return None
    text = bytes(raw).rstrip(b"\x00").decode("ascii", "replace").strip().lower()
    return {"yes": True, "true": True, "1": True, "no": False, "false": False, "0": False}.get(text)


async def cmd_details(args):
    """Everything else the device page shows, each value checked against a real iPhone 15 on iOS 27.
    No identifier is read here: serial numbers, IMEI, ICCID, phone numbers and addresses stay on the phone."""
    ld = await S.connect(args.get("device"))
    out = {}
    for key in ("RegulatoryModelNumber", "DeviceEnclosureColor", "DeviceColor", "MobileSubscriberCountryCode", "MobileSubscriberNetworkCode"):
        v = await _value(ld, key)
        if isinstance(v, (str, int)) and not isinstance(v, bool):
            out[key] = v
    bundles = await _value(ld, "CarrierBundleInfoArray") or []
    names = []
    for b in bundles if isinstance(bundles, list) else []:
        ident = str(b.get("CFBundleIdentifier") or "")
        if ident.startswith("com.apple."):
            names.append({"bundle": ident[len("com.apple."):], "version": str(b.get("CFBundleVersion") or "")})
    out["carrierBundles"] = names
    nv = await _value(ld, "NonVolatileRAM") or {}
    if isinstance(nv, dict):
        out["activationLock"] = _flag(nv.get("fm-activation-locked"))
        out["findMyStatus"] = _flag(nv.get("fm-spstatus"))
        out["otaUpdateType"] = bytes(nv["ota-updateType"]).rstrip(b"\x00").decode("ascii", "replace") if isinstance(nv.get("ota-updateType"), (bytes, bytearray)) else None
        out["autoBoot"] = _flag(nv.get("auto-boot"))
    disk = await _value(ld, domain="com.apple.disk_usage.factory") or {}
    out["disk"] = pick(disk, DISK_EXTRA_KEYS)
    backup = await _value(ld, domain="com.apple.mobile.backup") or {}
    out["backup"] = pick(backup, ["CloudBackupEnabled", "WillEncrypt", "RequiresEncryption"])
    intl = await _value(ld, domain="com.apple.international") or {}
    out["language"], out["locale"] = intl.get("Language"), intl.get("Locale")
    buddy = await _value(ld, domain="com.apple.PurpleBuddy") or {}
    out["setupDone"] = buddy.get("SetupDone") if isinstance(buddy.get("SetupDone"), bool) else None
    last = buddy.get("SetupLastExit")
    out["setupLastExit"] = last.isoformat() if hasattr(last, "isoformat") else (str(last) if last else None)
    wl = await _value(ld, domain="com.apple.mobile.wireless_lockdown") or {}
    out["wifiSync"] = wl.get("EnableWifiConnections") if isinstance(wl.get("EnableWifiConnections"), bool) else None
    itunes = await _value(ld, domain="com.apple.mobile.iTunes") or {}
    out["screen"] = pick(itunes, ["ScreenWidth", "ScreenHeight", "ScreenScaleFactor"])
    restrict = await _value(ld, domain="com.apple.mobile.restriction") or {}
    out["restrictions"] = pick(restrict, ["ProhibitAppDelete", "ProhibitAppInstall"])
    sync = await _value(ld, domain="com.apple.mobile.data_sync") or {}
    out["syncSources"] = {k: v.get("Sources") for k, v in sync.items() if isinstance(v, dict) and isinstance(v.get("Sources"), list)}
    dev = await _value(ld, "DeveloperModeStatus", "com.apple.security.mac.amfi")
    out["developerMode"] = dev if isinstance(dev, bool) else None
    return {k: v for k, v in out.items() if v is not None}


async def cmd_identity(args):
    """Shown only when the user presses Reveal. The app never stores or exports it."""
    ld = await S.connect(args.get("device"))
    return pick(await ld.get_value(), ["DeviceName", "SerialNumber", "InternationalMobileEquipmentIdentity", "InternationalMobileEquipmentIdentity2"])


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
    ports = raw.get("PortControllerInfo")
    if isinstance(ports, list) and ports and isinstance(ports[0], dict):
        out["port"] = pick(ports[0], PORT_KEYS)
    return out


async def cmd_backup(args):
    """Whether backups are turned on. The phone does not say when the last one was made."""
    ld = await S.connect(args.get("device"))
    v = await ld.get_value(domain="com.apple.mobile.backup") or {}
    return {"cloud": v.get("CloudBackupEnabled"), "encrypted": v.get("WillEncrypt")}


CELL_TYPES = {1: "SLC", 2: "MLC", 3: "TLC", 4: "QLC"}


def storage_chip(nvme):
    """The storage chip as its controller describes it. Allow-listed: the controller's unique ID and serial number are never copied."""
    if not isinstance(nvme, dict):
        return None
    c = nvme.get("Controller Characteristics") if isinstance(nvme.get("Controller Characteristics"), dict) else {}
    text = lambda v: v.strip() if isinstance(v, str) and v.strip() else None
    out = {"status": text(nvme.get("AppleNANDStatus")), "model": text(nvme.get("Model Number")), "firmware": text(nvme.get("Firmware Revision")),
           "vendor": text(c.get("vendor-name")), "cellType": CELL_TYPES.get(c.get("cell-type")) if isinstance(c.get("cell-type"), int) else None,
           "capacity": c.get("capacity") if isinstance(c.get("capacity"), int) and not isinstance(c.get("capacity"), bool) else None,
           "encryption": text(c.get("Encryption Type")), "dies": c.get("num-dip") if isinstance(c.get("num-dip"), int) else None}
    return {k: v for k, v in out.items() if v is not None} or None


async def cmd_storage(args):
    ld = await S.connect(args.get("device"))
    out = pick(await ld.get_value(domain="com.apple.disk_usage"), DISK_KEYS)
    try:
        async with DiagnosticsService(ld) as diag:
            chip = storage_chip(await diag.ioregistry(ioclass="AppleEmbeddedNVMeController"))
        if chip:
            out["chip"] = chip
    except Exception:
        pass  # Older phones use another controller; the disk figures still stand.
    return out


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


def read_panic(text):
    """Keeps only the cause. The rest of a panic report can hold identifiers and lists every running app."""
    head, _, body = text.partition("\n")
    try:
        system = json.loads(head).get("os_version")
        words = str(json.loads(body).get("panicString") or "")
    except ValueError:
        system, words = None, text[:20_000]
    missing = re.search(r"[Mm]issing sensor\(s\)\s*:?\s*([A-Za-z0-9 ,]{1,80})", words)
    silent = re.search(r"no successful checkins from ([\w.\-]{1,60})", words)
    names = re.findall(r"\b[A-Za-z]{2,3}[0-9][A-Za-z0-9]?\b", missing.group(1))[:8] if missing else []
    kind = "missing-sensor" if names else "watchdog" if silent else "assertion" if re.search(r"assert(ion)? failed", words, re.I) else "other"
    system = re.search(r"\d+(\.\d+)+", str(system or ""))
    return {"kind": kind, "missing": names, "process": silent.group(1) if silent else None, "os": system.group(0) if system else None}


async def cmd_panics(args):
    """The cause of each full restart, newest first."""
    ld = await S.connect(args.get("device"))
    out = []
    async with CrashReportsManager(ld) as manager:
        names = [(m.group(2), n) for n in await manager.ls("/", depth=2) for m in [REPORT_NAME.match(n.rsplit("/", 1)[-1])] if m and m.group(1) == "panic-full"]
        for when, name in sorted(names, reverse=True)[:20]:
            try:
                out.append({"time": when, **read_panic((await manager.afc.get_file_contents(name)).decode("utf-8", "replace"))})
            except Exception:
                out.append({"time": when, "kind": "other", "missing": [], "process": None, "os": None})
    return {"panics": out, "total": len(names)}


JAILBREAK_APPS = {
    "com.saurik.Cydia": "Cydia", "org.coolstar.SileoStore": "Sileo", "org.coolstar.SileoNightly": "Sileo", "xyz.willy.Zebra": "Zebra", "me.apptapp.installer": "Installer",
    "com.opa334.Dopamine": "Dopamine", "com.opa334.TrollStore": "TrollStore", "science.xnu.undecimus": "unc0ver", "com.samiiau.loader": "palera1n loader",
    "org.coolstar.odyssey": "Odyssey", "org.coolstar.taurine": "Taurine", "org.coolstar.electra": "Electra", "com.tigisoftware.Filza": "Filza",
}


async def cmd_jailbreak_signs(args):
    """Only names from the list above are returned, never the other apps on the phone."""
    from pymobiledevice3.exceptions import InvalidServiceError
    ld = await S.connect(args.get("device"))
    async with InstallationProxyService(ld) as proxy:
        apps = await proxy.get_apps(application_type="Any")
    low = {k.lower(): v for k, v in JAILBREAK_APPS.items()}
    try:
        await (await ld.start_lockdown_service("com.apple.afc2")).close()
        open_files = True
    except InvalidServiceError:
        open_files = False          # every normal iPhone refuses this. Any other failure is an error, not a clean result.
    return {"apps": sorted({low[b.lower()] for b in apps if b.lower() in low}), "afc2": open_files}


async def media(ld):
    from pymobiledevice3.services.afc import AfcService
    return AfcService(ld)


async def cmd_media_list(args):
    """Photos and videos stored on the phone: path, size and when each was last changed."""
    ld = await S.connect(args.get("device"))
    files = []
    async with await media(ld) as afc:
        for folder in await afc.listdir("/DCIM"):
            if folder.startswith("."):
                continue
            path = "/DCIM/" + folder
            for name in await afc.listdir(path):
                info = await afc.stat(path + "/" + name) if not name.startswith(".") else {}
                if info.get("st_ifmt") == "S_IFREG":
                    files.append({"path": path + "/" + name, "size": info["st_size"], "time": info["st_mtime"].timestamp()})
    return {"files": files}


async def cmd_media_copy(args):
    """Copies one file to the Mac. It is read-only on the phone, and a file only gets its real name once complete."""
    import os
    source, target = str(args.get("path")), str(args.get("to"))
    if not source.startswith("/DCIM/") or ".." in source.split("/") or not os.path.isabs(target) or ".." in target.split("/"):
        raise Refused("Only photos and videos can be copied.")
    if os.path.exists(target):
        raise Refused("A file with that name is already there.")
    ld = await S.connect(args.get("device"))
    part = target + ".part"
    try:
        async with await media(ld) as afc:
            info = await afc.stat(source)
            handle = await afc.fopen(source)
            try:
                os.makedirs(os.path.dirname(target), exist_ok=True)
                done = 0
                with open(part, "wb") as out:
                    while done < info["st_size"]:
                        block = await afc.fread(handle, min(1 << 20, info["st_size"] - done))
                        if not block:
                            break
                        out.write(block)
                        done += len(block)
            finally:
                await afc.fclose(handle)
        if done != info["st_size"]:
            raise RuntimeError("The file arrived incomplete.")
        os.utime(part, (info["st_mtime"].timestamp(),) * 2)
        os.replace(part, target)
    finally:
        if os.path.exists(part):
            os.remove(part)
    return {"bytes": done}


def _safe_phone_path(path):
    """A path inside the phone's media area. Anything climbing out of it is refused."""
    path = "/" + str(path or "/").strip("/")
    if ".." in path.split("/"):
        raise Refused("That path is not allowed.")
    return path


async def cmd_files_list(args):
    """One folder of the phone's media area (photos, downloads, recordings, books). Read-only."""
    path = _safe_phone_path(args.get("path"))
    ld = await S.connect(args.get("device"))
    out = []
    async with await media(ld) as afc:
        names = await afc.listdir(path)
        for name in sorted(names)[:3000]:
            if name in (".", ".."):
                continue
            try:
                info = await afc.stat(path.rstrip("/") + "/" + name)
            except Exception:
                continue
            out.append({"name": name, "folder": info.get("st_ifmt") == "S_IFDIR", "size": info.get("st_size", 0),
                        "time": info["st_mtime"].timestamp() if hasattr(info.get("st_mtime"), "timestamp") else None})
    return {"path": path, "entries": out, "truncated": len(names) > 3000}


async def cmd_files_copy(args):
    """Copies one file from the phone's media area to the Mac. Nothing on the phone changes."""
    import os
    source, target = _safe_phone_path(args.get("path")), str(args.get("to"))
    if not os.path.isabs(target) or ".." in target.split("/"):
        raise Refused("Choose a folder on this Mac.")
    if os.path.exists(target):
        raise Refused("A file with that name is already there.")
    ld = await S.connect(args.get("device"))
    part = target + ".part"
    try:
        async with await media(ld) as afc:
            info = await afc.stat(source)
            if info.get("st_ifmt") != "S_IFREG":
                raise Refused("Only files can be copied.")
            handle = await afc.fopen(source)
            try:
                os.makedirs(os.path.dirname(target), exist_ok=True)
                done = 0
                with open(part, "wb") as out:
                    while done < info["st_size"]:
                        block = await afc.fread(handle, min(1 << 20, info["st_size"] - done))
                        if not block:
                            break
                        out.write(block)
                        done += len(block)
            finally:
                await afc.fclose(handle)
        if done != info["st_size"]:
            raise RuntimeError("The copy stopped early. Nothing was kept.")
        os.replace(part, target)
        mtime = info.get("st_mtime")
        if hasattr(mtime, "timestamp"):
            os.utime(target, (mtime.timestamp(), mtime.timestamp()))
        return {"copied": target, "bytes": done}
    finally:
        if os.path.exists(part):
            os.remove(part)


def _home_item(x):
    """One Home Screen item as app, folder, widget or web clip. Only names and bundle IDs are kept."""
    if not isinstance(x, dict):
        return None
    name = x.get("displayName") if isinstance(x.get("displayName"), str) else None
    if isinstance(x.get("iconLists"), list) and x.get("listType") is not None:
        apps = [i for page in x["iconLists"] if isinstance(page, list) for i in (_home_item(a) for a in page) if i and "app" in i]
        return {"folder": name or "Folder", "apps": apps}
    if isinstance(x.get("elements"), list):
        kinds = [e.get("containerBundleIdentifier") or e.get("bundleIdentifier") for e in x["elements"] if isinstance(e, dict)]
        return {"widget": [k for k in kinds if isinstance(k, str)], "size": x.get("gridSize") if isinstance(x.get("gridSize"), str) else None}
    if isinstance(x.get("bundleIdentifier"), str):
        return {"app": x["bundleIdentifier"], "name": name}
    if isinstance(x.get("displayIdentifier"), str):
        return {"clip": name or "Web clip"}
    return None


async def cmd_home_screen(args):
    """The Home Screen as the owner arranged it: dock, pages, folders and widgets. Read-only."""
    from pymobiledevice3.services.springboard import SpringBoardServicesService
    ld = await S.connect(args.get("device"))
    async with SpringBoardServicesService(ld) as sb:
        state = await sb.get_icon_state()
        metrics = await sb.get_homescreen_icon_metrics()
    lists = [l for l in (state or []) if isinstance(l, list)]
    tidy = lambda l: [i for i in (_home_item(x) for x in l) if i]
    return {"dock": tidy(lists[0]) if lists else [], "pages": [tidy(l) for l in lists[1:]],
            "columns": metrics.get("homeScreenIconColumns"), "rows": metrics.get("homeScreenIconRows")}


def _whole_png(data):
    """True only for a complete PNG: every chunk present, IEND at the end, and the image data unpacks.
    A damaged icon would draw as noise."""
    import struct, zlib
    if not isinstance(data, (bytes, bytearray)) or data[:8] != b"\x89PNG\r\n\x1a\n":
        return False
    i, image = 8, b""
    while i + 12 <= len(data):
        size, kind = struct.unpack(">I", data[i:i + 4])[0], data[i + 4:i + 8]
        if i + 12 + size > len(data):
            return False
        if kind == b"IDAT":
            image += data[i + 8:i + 8 + size]
        if kind == b"IEND":
            try:
                zlib.decompress(image)
                return True
            except zlib.error:
                return False
        i += 12 + size
    return False


async def cmd_app_icons(args):
    """App icons as PNG, for up to 60 apps at a time. Read-only."""
    import base64
    from pymobiledevice3.services.springboard import SpringBoardServicesService
    wanted = [b for b in (args.get("bundles") or []) if isinstance(b, str)][:60]
    ld = await S.connect(args.get("device"))
    out = {}
    async with SpringBoardServicesService(ld) as sb:
        for b in wanted:
            for _ in range(2):
                try:
                    png = await sb.get_icon_pngdata(b)
                except Exception:
                    break
                if _whole_png(png) and len(png) < 2_000_000:
                    out[b] = base64.b64encode(png).decode("ascii")
                    break
    return {"icons": out}


BACKUP = {"task": None, "percent": 0.0, "error": None, "done": False, "folder": None, "started": None}


async def cmd_backup_start(args):
    """A full local backup into a folder on this Mac, the same kind Finder makes. Reads the phone, changes nothing on it.
    If the phone has backup encryption turned on, the backup is encrypted with that password."""
    import os
    folder = str(args.get("to") or "")
    if not os.path.isabs(folder) or ".." in folder.split("/"):
        raise Refused("Choose a folder on this Mac.")
    if BACKUP["task"] is not None and not BACKUP["task"].done():
        raise Refused("A backup is already running.")
    if not args.get("device"):
        raise Refused("Choose the exact iPhone to back up.")
    from pymobiledevice3.services.mobilebackup2 import Mobilebackup2Service
    ld = await S.connect(args["device"])
    BACKUP.update(percent=0.0, error=None, done=False, folder=folder, started=time.time())

    async def run():
        try:
            async with Mobilebackup2Service(ld) as mb:
                await mb.backup(full=bool(args.get("full", True)), backup_directory=folder,
                                progress_callback=lambda p: BACKUP.update(percent=float(p)))
            BACKUP.update(done=True, percent=100.0)
        except asyncio.CancelledError:
            BACKUP.update(error="Cancelled. The unfinished backup can be deleted.")
        except Exception as problem:
            BACKUP.update(error=sanitize(str(problem)) or type(problem).__name__)
    BACKUP["task"] = asyncio.get_running_loop().create_task(run())
    return {"started": True}


async def cmd_backup_progress(args):
    t = BACKUP["task"]
    return {"running": t is not None and not t.done(), "percent": BACKUP["percent"], "error": BACKUP["error"],
            "done": BACKUP["done"], "seconds": time.time() - BACKUP["started"] if BACKUP["started"] else None}


async def cmd_backup_cancel(args):
    t = BACKUP["task"]
    if t is not None and not t.done():
        t.cancel()
    return {"cancelled": True}


LOG = {"task": None, "lines": None, "error": None}


async def cmd_log(args):
    """Live system log. The first call starts it, each later call returns what arrived since, and stop ends it."""
    import collections
    from pymobiledevice3.services.os_trace import OsTraceService
    if args.get("stop"):
        if LOG["task"]:
            LOG["task"].cancel()
        LOG.update(task=None, lines=None, error=None)
        return {"lines": []}
    if LOG["task"] is None:
        ld = await S.connect(args.get("device"))
        LOG.update(lines=collections.deque(maxlen=5000), error=None)

        async def follow():
            try:
                async with OsTraceService(ld) as service:
                    async for e in service.syslog():
                        if getattr(e.level, "name", "") == "DEBUG" and not args.get("debug"):
                            continue        # raw sensor values arrive many times a second
                        LOG["lines"].append({"time": e.timestamp.strftime("%H:%M:%S"), "process": e.filename.rsplit("/", 1)[-1][:60],
                                             "level": getattr(e.level, "name", "NOTICE"), "text": sanitize(e.message)})
            except Exception as problem:
                LOG["error"] = sanitize(str(problem)) or type(problem).__name__
        LOG["task"] = asyncio.create_task(follow())
        await asyncio.sleep(0.3)
    rows = list(LOG["lines"])
    LOG["lines"].clear()
    if LOG["error"] and not rows:
        problem = LOG["error"]
        LOG.update(task=None, lines=None, error=None)
        raise RuntimeError(problem)
    return {"lines": rows}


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


async def cmd_signing(args):
    """The identifiers needed to save or match SHSH blobs. ECID is a device identifier, so the app
    asks for this only when you press Reveal, and never stores or exports it on its own."""
    ld = await S.connect(args.get("device"))
    ecid = await ld.get_value(key="UniqueChipID")
    try:
        apnonce = await ld.get_value(key="ApNonce")
    except Exception:
        apnonce = None
    return {
        "ecid": ("0x%x" % ecid) if isinstance(ecid, int) else None,
        "board": await ld.get_value(key="HardwareModel"),
        "productType": await ld.get_value(key="ProductType"),
        "version": await ld.get_value(key="ProductVersion"),
        "apNonce": apnonce.hex() if isinstance(apnonce, (bytes, bytearray)) else None,
        "img4": bool(await ld.get_value(key="Image4Supported")),
    }


def _zip64_fields(extra, want_offset, want_size):
    """Read a central-directory entry's 64-bit size and local-header offset from its Zip64 extra field."""
    i = 0
    while i + 4 <= len(extra):
        tag, size = struct.unpack("<HH", extra[i:i + 4])
        body = extra[i + 4:i + 4 + size]
        i += 4 + size
        if tag == 0x0001:
            vals, j = [], 0
            for need in (want_size, want_size, want_offset):   # uncompressed, compressed, offset
                if need and j + 8 <= len(body):
                    vals.append(struct.unpack("<Q", body[j:j + 8])[0]); j += 8
                else:
                    vals.append(None)
            return vals[1], vals[2]
    return None, None


def fetch_build_manifest(url):
    """Download only BuildManifest.plist from a remote IPSW, by reading the zip index with range
    requests. An IPSW is several gigabytes; this fetches well under a megabyte."""
    import urllib.request

    def grab(start, length):
        req = urllib.request.Request(url, headers={"Range": "bytes=%d-%d" % (start, start + length - 1), "User-Agent": "FlynnTools"})
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.read()

    head = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "FlynnTools"})
    with urllib.request.urlopen(head, timeout=30) as r:
        size = int(r.headers["Content-Length"])
    base = max(0, size - 66000)
    tail = grab(base, min(66000, size))
    e = tail.rfind(b"PK\x05\x06")
    if e < 0:
        raise RuntimeError("The firmware file does not look like an IPSW.")
    cd_size, cd_off = struct.unpack("<II", tail[e + 12:e + 20])
    if cd_off == 0xFFFFFFFF or cd_size == 0xFFFFFFFF:        # Zip64: IPSWs are larger than 4 GB
        loc = tail.rfind(b"PK\x06\x07")
        z64 = struct.unpack("<Q", tail[loc + 8:loc + 16])[0]
        rec = tail[z64 - base:z64 - base + 56] if z64 >= base else grab(z64, 56)
        cd_size, cd_off = struct.unpack("<QQ", rec[40:56])
    cd = grab(cd_off, cd_size)
    i = 0
    while i + 46 <= len(cd) and cd[i:i + 4] == b"PK\x01\x02":
        comp, = struct.unpack("<H", cd[i + 10:i + 12])
        csize, = struct.unpack("<I", cd[i + 20:i + 24])
        nlen, elen, clen = struct.unpack("<HHH", cd[i + 28:i + 34])
        lho, = struct.unpack("<I", cd[i + 42:i + 46])
        name = cd[i + 46:i + 46 + nlen].decode("utf-8", "replace")
        extra = cd[i + 46 + nlen:i + 46 + nlen + elen]
        if name.rsplit("/", 1)[-1] == "BuildManifest.plist":
            if lho == 0xFFFFFFFF or csize == 0xFFFFFFFF:
                z64c, z64o = _zip64_fields(extra, lho == 0xFFFFFFFF, csize == 0xFFFFFFFF)
                csize, lho = z64c or csize, z64o if z64o is not None else lho
            local = grab(lho, 30)
            lnlen, lelen = struct.unpack("<HH", local[26:30])
            data = grab(lho + 30 + lnlen + lelen, csize)
            import zlib
            return zlib.decompress(data, -15) if comp == 8 else data
        i += 46 + nlen + elen + clen
    raise RuntimeError("BuildManifest.plist was not found in the firmware file.")


async def cmd_blob_save(args):
    """Ask Apple to sign the connected iPhone, for a version Apple still signs, and save the real
    SHSH blob. Uses the phone's current nonce. Never changes anything on the phone."""
    import os
    import plistlib
    url, to = str(args.get("url") or ""), str(args.get("to") or "")
    if not url.startswith("https://") or not os.path.isabs(to) or ".." in to.split("/"):
        raise Refused("A firmware link and a folder are needed.")
    ld = await S.connect(args.get("device"))
    pt = await ld.get_value(key="ProductType")
    board = str(await ld.get_value(key="HardwareModel"))
    ecid = await ld.get_value(key="UniqueChipID")
    apnonce = await ld.get_value(key="ApNonce")
    sepnonce = None
    try:
        sepnonce = await ld.get_value(key="SEPNonce")
    except Exception:
        pass
    manifest = await asyncio.to_thread(fetch_build_manifest, url)

    from pymobiledevice3.restore.device import Device
    from pymobiledevice3.restore.recovery import Behavior, Recovery
    from ipsw_parser.build_manifest import BuildManifest

    class _RemoteIPSW:
        def __init__(self, data): self.build_manifest = BuildManifest(self, data)

    device = Device(lockdown=ld)
    if isinstance(apnonce, (bytes, bytearray)):
        device._ap_nonce, device._ap_nonce_loaded = bytes(apnonce), True
    if isinstance(sepnonce, (bytes, bytearray)):
        device._sep_nonce, device._sep_nonce_loaded = bytes(sepnonce), True
    recovery = Recovery(_RemoteIPSW(manifest), device, behavior=Behavior.Erase)
    version = recovery.build_identity["Info"].get("ProductVersion") or str(args.get("version") or "")
    build = recovery.build_identity["Info"].get("BuildNumber") or str(args.get("build") or "")
    tss = await recovery.get_tss_response()
    if tss.ap_img4_ticket is None:
        raise RuntimeError("Apple did not return a signing ticket, so this version is no longer signed.")

    name = "%x_%s_%s_%s-%s.shsh2" % (ecid, pt, board, version, build)
    target = os.path.join(to, name)
    if os.path.exists(target):
        raise Refused("A blob for that version is already saved in that folder.")
    os.makedirs(to, exist_ok=True)
    part = target + ".part"
    try:
        with open(part, "wb") as out:
            out.write(plistlib.dumps(dict(tss)))
        os.replace(part, target)
    finally:
        if os.path.exists(part):
            os.remove(part)
    return {"saved": target, "version": version, "build": build, "ticketBytes": len(tss.ap_img4_ticket),
            "liveNonce": isinstance(apnonce, (bytes, bytearray))}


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
        retry = req.get("cmd") not in ("power", "exit_recovery", "backup_start", "files_copy")   # never repeat a change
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
