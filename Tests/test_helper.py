"""Tests the device helper without a phone. pymobiledevice3 is replaced by a stand-in, so nothing here can reach one."""
import asyncio, contextlib, importlib.util, io, json, pathlib, sys, types, unittest

PHONE = "00008120-001122334455667E"
VALUES = {"ProductType": "iPhone15,4", "ProductVersion": "27.2", "SerialNumber": "F2LXK0ABCD", "DeviceName": "Sam's iPhone",
          "PhoneNumber": "+61 400 000 000", "InternationalMobileEquipmentIdentity": "350000000000000", "WiFiAddress": "aa:bb:cc:dd:ee:ff"}
POWER = []


class Lockdown:
    async def get_value(self, domain=None, key=None): return dict(VALUES)
    async def enter_recovery(self): POWER.append("enter_recovery")
    async def close(self): pass


class Diagnostics:
    battery = {"CycleCount": 12, "Serial": "BATTSERIAL01", "BatteryData": {"DesignCapacity": 3329, "Serial": "BATTSERIAL01"}}
    def __init__(self, _): pass
    async def __aenter__(self): return self
    async def __aexit__(self, *_): pass
    async def get_battery(self): return self.battery
    async def restart(self): POWER.append("restart")
    async def shutdown(self): POWER.append("shutdown")
    async def sleep(self): POWER.append("sleep")


async def devices(): return [types.SimpleNamespace(serial=PHONE, connection_type="USB")]
async def connect(**_): return Lockdown()


def stand_in(name, **parts):
    m = types.ModuleType(name); m.__dict__.update(parts); sys.modules[name] = m
    return m


usbmux = stand_in("pymobiledevice3.usbmux", list_devices=devices)
stand_in("pymobiledevice3", usbmux=usbmux)
stand_in("pymobiledevice3.lockdown", create_using_usbmux=connect)
stand_in("pymobiledevice3.services")
stand_in("pymobiledevice3.services.crash_reports", CrashReportsManager=None)
stand_in("pymobiledevice3.services.diagnostics", DiagnosticsService=Diagnostics)
stand_in("pymobiledevice3.services.installation_proxy", InstallationProxyService=None)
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


if __name__ == "__main__":
    unittest.main()
