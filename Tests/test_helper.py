"""Tests the device helper without a phone. pymobiledevice3 is replaced by a stand-in, so nothing here can reach one."""
import asyncio, contextlib, datetime, importlib.util, io, json, pathlib, sys, tempfile, types, unittest

PHONE = "00008120-001122334455667E"
VALUES = {"ProductType": "iPhone15,4", "ProductVersion": "27.2", "SerialNumber": "F2LXK0ABCD", "DeviceName": "Sam's iPhone",
          "PhoneNumber": "+61 400 000 000", "InternationalMobileEquipmentIdentity": "350000000000000", "WiFiAddress": "aa:bb:cc:dd:ee:ff",
          "UniqueChipID": 0x123456789abcde, "HardwareModel": "D37AP", "Image4Supported": True, "ApNonce": bytes.fromhex("0123456789")}
POWER = []


class Lockdown:
    async def get_value(self, domain=None, key=None): return VALUES.get(key) if key is not None else dict(VALUES)
    async def enter_recovery(self): POWER.append("enter_recovery")
    async def close(self): pass
    async def start_lockdown_service(self, name): raise InvalidServiceError(name)


class Diagnostics:
    battery = {"CycleCount": 12, "Serial": "BATTSERIAL01", "BatteryData": {"DesignCapacity": 3329, "Serial": "BATTSERIAL01"}}
    def __init__(self, _): pass
    async def __aenter__(self): return self
    async def __aexit__(self, *_): pass
    async def get_battery(self): return self.battery
    async def restart(self): POWER.append("restart")
    async def shutdown(self): POWER.append("shutdown")
    async def sleep(self): POWER.append("sleep")


class Service:
    def __init__(self, _=None): pass
    async def __aenter__(self): return self
    async def __aexit__(self, *_): pass


class Files(Service):
    """A stand-in for the phone's photo and report folders."""
    tree, short = {}, False
    async def listdir(self, path):
        top = path.rstrip("/") + "/"
        return sorted({k[len(top):].split("/")[0] for k in self.tree if k.startswith(top)})
    async def stat(self, path):
        if path not in self.tree:
            return {"st_ifmt": "S_IFDIR", "st_size": 0, "st_mtime": datetime.datetime.fromtimestamp(1_700_000_000)}
        return {"st_ifmt": "S_IFREG", "st_size": len(self.tree[path]), "st_mtime": datetime.datetime.fromtimestamp(1_700_000_000)}
    async def fopen(self, path): self.data = io.BytesIO(self.tree[path][:10] if self.short else self.tree[path]); return 1
    async def fread(self, _, size): return self.data.read(size)
    async def fclose(self, _): pass
    async def get_file_contents(self, path): return self.tree[path]


class Crashes(Service):
    afc = Files()
    async def ls(self, *_, **__): return list(Files.tree)


class Apps(Service):
    found = {}
    async def get_apps(self, **_): return self.found


class Trace(Service):
    async def syslog(self):
        yield types.SimpleNamespace(timestamp=datetime.datetime(2026, 12, 1), filename="/System/SpringBoard", level=types.SimpleNamespace(name="ERROR"), message="from 10.0.0.1")
        await asyncio.sleep(60)


async def devices(): return [types.SimpleNamespace(serial=PHONE, connection_type="USB")]
async def connect(**_): return Lockdown()


def stand_in(name, **parts):
    m = types.ModuleType(name); m.__dict__.update(parts); sys.modules[name] = m
    return m


usbmux = stand_in("pymobiledevice3.usbmux", list_devices=devices)
class InvalidServiceError(Exception): pass
stand_in("pymobiledevice3.exceptions", InvalidServiceError=InvalidServiceError, AppNotInstalledError=type("AppNotInstalledError", (Exception,), {}))
stand_in("pymobiledevice3", usbmux=usbmux)
stand_in("pymobiledevice3.lockdown", create_using_usbmux=connect)
stand_in("pymobiledevice3.services")
stand_in("pymobiledevice3.services.crash_reports", CrashReportsManager=None)
stand_in("pymobiledevice3.services.diagnostics", DiagnosticsService=Diagnostics)
stand_in("pymobiledevice3.services.installation_proxy", InstallationProxyService=None)
stand_in("pymobiledevice3.services.afc", AfcService=Files)
stand_in("pymobiledevice3.services.os_trace", OsTraceService=Trace)
spec = importlib.util.spec_from_file_location("ft_device", pathlib.Path(__file__).parents[1] / "Mac/Resources/ft_device.py")
ft = importlib.util.module_from_spec(spec); spec.loader.exec_module(ft)


class Usb:
    """A fake phone in a boot mode: iPhone 15 unless told otherwise."""
    def __init__(self, product, serial="CPID:8120 BDID:08 ECID:001122334455667E SRNM:[F2LXK0ABCD]", vendor=0x05AC):
        self.idVendor, self.idProduct, self.serial_number = vendor, product, serial
    def close(self): pass


class IRecv:
    def __init__(self, ecid=None, **_): self.ecid = ecid
    def __enter__(self): return self
    def __exit__(self, *_): pass
    def set_autoboot(self, on): POWER.append(("autoboot", on))
    def reboot(self): POWER.append(("reboot", self.ecid))


class Info:
    @classmethod
    def parse(cls, text):
        i = cls(); f = dict(x.split(":") for x in text.split()); i.chip_id, i.board_id, i.ecid = (int(f[k], 16) for k in ("CPID", "BDID", "ECID"))
        return i


class Mode:
    def __init__(self, value): self.is_recovery = value != 0x1227
    @staticmethod
    def get_mode_from_value(v): return Mode(v) if v in (0x1280, 0x1281, 0x1282, 0x1283, 0x1222, 0x1227) else None


BUS = []
Known = types.SimpleNamespace
stand_in("pymobiledevice3.usb", list_devices=lambda: list(BUS))
stand_in("pymobiledevice3.irecv", APPLE_VENDOR_ID=0x05AC, DeviceInfo=Info, Mode=Mode, IRecv=IRecv)
stand_in("pymobiledevice3.irecv_devices", IRECV_DEVICES=(Known(board_id=8, chip_id=0x8120, product_type="iPhone15,4", display_name="iPhone 15"), Known(board_id=2, chip_id=0x8103, product_type="iPad13,4", display_name="iPad")))


def ask(cmd, **args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        asyncio.run(ft.handle(json.dumps({"id": 1, "cmd": cmd, "args": args})))
    return json.loads(out.getvalue()), out.getvalue()


class Helper(unittest.TestCase):
    def setUp(self): POWER.clear(); BUS.clear(); ft.S = ft.Session()

    def test_info_has_no_identifiers(self):
        reply, text = ask("info")
        self.assertEqual(reply["data"]["ProductType"], "iPhone15,4")
        for k in ("SerialNumber", "DeviceName", "PhoneNumber", "InternationalMobileEquipmentIdentity", "WiFiAddress"):
            self.assertNotIn(VALUES[k], text)
        self.assertNotIn(PHONE, text)

    def test_battery_serial_is_dropped(self):
        reply, text = ask("battery")
        self.assertEqual(reply["data"]["CycleCount"], 12)
        self.assertNotIn("BATTSERIAL01", text)

    def test_missing_values_stay_missing(self):
        self.assertNotIn("Temperature", ask("battery")[0]["data"])

    def test_power_needs_confirmation_and_the_exact_phone(self):
        me = ft.fingerprint(PHONE)
        for action in ft.DISRUPTIVE:
            for args in ({}, {"device": me}, {"device": me, "confirmed": "yes"}, {"confirmed": "USER-CONFIRMED-" + action},
                         {"device": "0" * 16, "confirmed": "USER-CONFIRMED-" + action}):
                self.assertFalse(ask("power", action=action, **args)[0]["ok"], (action, args))
        self.assertFalse(ask("power", action="erase", device=me, confirmed="USER-CONFIRMED-erase")[0]["ok"])
        self.assertEqual(POWER, [])

    def test_confirmed_power_runs_once(self):
        self.assertTrue(ask("power", action="restart", device=ft.fingerprint(PHONE), confirmed="USER-CONFIRMED-restart")[0]["ok"])
        self.assertEqual(POWER, ["restart"])

    def test_errors_are_cleaned(self):
        text = ft.sanitize(f"{PHONE} at 192.168.1.20 aa:bb:cc:dd:ee:ff in /Users/sam/x")
        for secret in (PHONE, "192.168.1.20", "aa:bb:cc:dd:ee:ff", "sam"):
            self.assertNotIn(secret, text)

    def test_recovery_mode_is_found_without_identifiers(self):
        BUS.extend([Usb(0x12A8), Usb(0x1281, vendor=0x1234), Usb(0x1281, "CPID:8103 BDID:02 ECID:1"), Usb(0x1281, "garbage"), Usb(0x1281)])
        reply, text = ask("recovery")
        self.assertEqual([(p["model"], p["mode"]) for p in reply["data"]["phones"]], [("iPhone 15", "recovery")])
        # the same phone has the same ID once it runs iOS again
        self.assertEqual(reply["data"]["phones"][0]["id"], reply["data"]["running"][0])
        self.assertNotIn("001122334455667E", text); self.assertNotIn("F2LXK0ABCD", text)

    def test_exit_needs_confirmation_the_exact_phone_and_recovery_mode(self):
        me = ft.fingerprint(PHONE); ok = "USER-CONFIRMED-exit_recovery"
        for mode, args in ((0x1281, {}), (0x1281, {"device": me}), (0x1281, {"confirmed": ok}), (0x1281, {"device": "0" * 16, "confirmed": ok}), (0x1227, {"device": me, "confirmed": ok})):
            BUS[:] = [Usb(mode)]
            self.assertFalse(ask("exit_recovery", **args)[0]["ok"], args)
        self.assertEqual(POWER, [])
        BUS[:] = [Usb(0x1281)]
        self.assertTrue(ask("exit_recovery", device=me, confirmed=ok)[0]["ok"])
        self.assertEqual(POWER, [("autoboot", True), ("reboot", 0x001122334455667E)])

    def test_bad_input_gets_an_error_reply(self):
        self.assertFalse(ask("nope")[0]["ok"])

    def test_signing_identifiers(self):
        reply, _ = ask("signing")
        self.assertEqual(reply["data"]["ecid"], "0x123456789abcde")
        self.assertEqual(reply["data"]["board"], "D37AP")
        self.assertEqual(reply["data"]["apNonce"], "0123456789")
        self.assertTrue(reply["data"]["img4"])

    def test_panic_report_keeps_only_the_cause(self):
        body = json.dumps({"panicString": f"panic(cpu 0): userspace watchdog timeout: no successful checkins from thermalmonitord\nMissing sensor(s): PRS0 Mic1 \nUDID {PHONE} F2LXK0ABCD"})
        Files.tree = {"/panic-full-2026-12-01-101112.000.ips": ('{"os_version":"iPhone OS 27.2 (24C100)"}\n' + body).encode(), "/Siri-2026-12-01-101113.ips": b"x"}
        ft.CrashReportsManager = Crashes
        reply, text = ask("panics")
        self.assertEqual(reply["data"]["panics"], [{"time": "2026-12-01-101112", "kind": "missing-sensor", "missing": ["PRS0", "Mic1"], "process": "thermalmonitord", "os": "27.2"}])
        for secret in (PHONE, "F2LXK0ABCD"):
            self.assertNotIn(secret, text)

    def test_panic_kinds(self):
        self.assertEqual(ft.read_panic('{}\n{"panicString":"no successful checkins from SpringBoard (1)"}')["kind"], "watchdog")
        self.assertEqual(ft.read_panic('{}\n{"panicString":"SMC PANIC - ASSERTION FAILED: x"}')["kind"], "assertion")
        self.assertEqual(ft.read_panic("not json")["kind"], "other")

    def test_jailbreak_signs_name_no_other_app(self):
        Apps.found = {"com.example.bank": {}, "org.coolstar.SileoStore": {}}
        ft.InstallationProxyService = Apps
        reply, text = ask("jailbreak_signs")
        self.assertEqual(reply["data"], {"apps": ["Sileo"], "afc2": False})
        self.assertNotIn("bank", text)

    def test_photos_are_listed_and_copied(self):
        Files.tree = {"/DCIM/100APPLE/IMG_1.HEIC": b"a" * 3_000_000, "/DCIM/.MISC/x": b"z", "/DCIM/100APPLE/.hidden": b"z"}
        self.assertEqual(ask("media_list")[0]["data"]["files"], [{"path": "/DCIM/100APPLE/IMG_1.HEIC", "size": 3_000_000, "time": 1_700_000_000}])
        with tempfile.TemporaryDirectory() as folder:
            to = folder + "/100APPLE/IMG_1.HEIC"
            self.assertEqual(ask("media_copy", path="/DCIM/100APPLE/IMG_1.HEIC", to=to)[0]["data"], {"bytes": 3_000_000})
            self.assertEqual(pathlib.Path(to).read_bytes(), b"a" * 3_000_000)
            self.assertEqual(int(pathlib.Path(to).stat().st_mtime), 1_700_000_000)
            self.assertEqual(ask("media_copy", path="/DCIM/100APPLE/IMG_1.HEIC", to=to)[0]["kind"], "refused")     # never replaces a file
            Files.short = True
            self.assertFalse(ask("media_copy", path="/DCIM/100APPLE/IMG_1.HEIC", to=folder + "/b")[0]["ok"])
            Files.short = False
            self.assertEqual([p.name for p in pathlib.Path(folder).iterdir()], ["100APPLE"])     # nothing half finished is left
            for bad in ("/var/mobile/x", "/DCIM/../x"):
                self.assertEqual(ask("media_copy", path=bad, to=folder + "/c")[0]["kind"], "refused")

    def test_files_browse_and_copy_without_changing_the_phone(self):
        Files.tree = {"/DCIM/100APPLE/IMG_1.HEIC": b"a" * 2_000_000, "/Books/b.epub": b"e" * 10}
        top = ask("files_list", path="/")[0]["data"]
        self.assertEqual([(e["name"], e["folder"]) for e in top["entries"]], [("Books", True), ("DCIM", True)])
        inner = ask("files_list", path="/DCIM/100APPLE")[0]["data"]["entries"]
        self.assertEqual([(e["name"], e["size"], e["folder"]) for e in inner], [("IMG_1.HEIC", 2_000_000, False)])
        self.assertEqual(ask("files_list", path="/DCIM/../private")[0]["kind"], "refused")
        with tempfile.TemporaryDirectory() as folder:
            to = folder + "/IMG_1.HEIC"
            self.assertEqual(ask("files_copy", path="/DCIM/100APPLE/IMG_1.HEIC", to=to)[0]["data"], {"copied": to, "bytes": 2_000_000})
            self.assertEqual(pathlib.Path(to).read_bytes(), b"a" * 2_000_000)
            self.assertEqual(int(pathlib.Path(to).stat().st_mtime), 1_700_000_000)
            self.assertEqual(ask("files_copy", path="/DCIM/100APPLE/IMG_1.HEIC", to=to)[0]["kind"], "refused")     # never replaces a file
            self.assertEqual(ask("files_copy", path="/DCIM", to=folder + "/d")[0]["kind"], "refused")              # folders are not copied
            self.assertEqual(ask("files_copy", path="/Books/b.epub", to="relative/b.epub")[0]["kind"], "refused")
            Files.short = True
            self.assertFalse(ask("files_copy", path="/DCIM/100APPLE/IMG_1.HEIC", to=folder + "/short.HEIC")[0]["ok"])
            Files.short = False
            self.assertEqual(sorted(p.name for p in pathlib.Path(folder).iterdir()), ["IMG_1.HEIC"])     # nothing half finished is left
        self.assertEqual(sorted(Files.tree), ["/Books/b.epub", "/DCIM/100APPLE/IMG_1.HEIC"])

    def test_backup_needs_the_exact_phone_and_a_real_folder(self):
        self.assertEqual(ask("backup_start", to="/tmp/x")[0]["kind"], "refused")
        self.assertEqual(ask("backup_start", device="x", to="relative")[0]["kind"], "refused")
        self.assertEqual(ask("backup_start", device="x", to="/tmp/../etc")[0]["kind"], "refused")
        p = ask("backup_progress")[0]["data"]
        self.assertFalse(p["running"])

    def test_details_carry_no_identifiers(self):
        reply, raw = ask("details")
        self.assertTrue(reply["ok"], raw)
        for secret in ("F2LXK0ABCD", "350000000000000", "+61 400 000 000", "aa:bb:cc:dd:ee:ff", "Sam's iPhone", str(0x123456789abcde), "0123456789"):
            self.assertNotIn(secret, raw)

    def test_storage_chip_drops_identifiers(self):
        nvme = {"AppleNANDStatus": "Ready", "Model Number": "APPLE SSD AP0128Z", "Firmware Revision": "591.40.3", "Serial Number": "SECRET-SERIAL",
                "Controller Characteristics": {"vendor-name": "Toshiba         ", "cell-type": 3, "capacity": 128000000000, "controller-unique-id": "0ba0222201ccb62b", "num-dip": 4, "manufacturer-id": b"x" * 8}}
        chip = ft.storage_chip(nvme)
        self.assertEqual(chip, {"status": "Ready", "model": "APPLE SSD AP0128Z", "firmware": "591.40.3", "vendor": "Toshiba", "cellType": "TLC", "capacity": 128000000000, "dies": 4})
        self.assertNotIn("SECRET", json.dumps(chip)); self.assertNotIn("0ba02222", json.dumps(chip))
        self.assertIsNone(ft.storage_chip(None)); self.assertIsNone(ft.storage_chip({}))

    def test_only_whole_icons_are_kept(self):
        import struct, zlib
        def chunk(kind, body): return struct.pack(">I", len(body)) + kind + body + b"\0\0\0\0"
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", b"\0" * 13) + chunk(b"IDAT", zlib.compress(b"\0" * 400)) + chunk(b"IEND", b"")
        self.assertTrue(ft._whole_png(png))
        self.assertFalse(ft._whole_png(png[:40]))                       # cut short
        self.assertFalse(ft._whole_png(png[:-12]))                      # no IEND
        broken = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", b"\0" * 13) + chunk(b"IDAT", zlib.compress(b"\0" * 400)[:6]) + chunk(b"IEND", b"")
        self.assertFalse(ft._whole_png(broken))                         # image data does not unpack
        self.assertFalse(ft._whole_png(b"GIF89a"))

    def test_home_screen_keeps_only_names_and_bundles(self):
        page = [{"bundleIdentifier": "com.example.a", "displayName": "A", "iconModDate": 1, "bundleVersion": "9"},
                {"displayName": "Work", "listType": "folder", "iconLists": [[{"bundleIdentifier": "com.example.b", "displayName": "B"}]]},
                {"elements": [{"containerBundleIdentifier": "com.example.c", "uniqueIdentifier": "x"}], "gridSize": "small", "iconType": "custom"},
                {"displayIdentifier": "clip-1", "displayName": "News"}, "junk"]
        self.assertEqual([ft._home_item(x) for x in page], [{"app": "com.example.a", "name": "A"}, {"folder": "Work", "apps": [{"app": "com.example.b", "name": "B"}]},
                                                             {"widget": ["com.example.c"], "size": "small"}, {"clip": "News"}, None])

    def test_log_starts_drains_and_stops(self):
        async def go():
            out = []
            for args in ({}, {}, {"stop": True}):
                out.append(await ft.cmd_log(args))
            return out
        first, second, last = asyncio.run(go())
        self.assertEqual([(l["process"], l["level"], l["text"]) for l in first["lines"]], [("SpringBoard", "ERROR", "from [address]")])
        self.assertEqual((second["lines"], last["lines"], ft.LOG["task"]), ([], [], None))


if __name__ == "__main__":
    unittest.main()
