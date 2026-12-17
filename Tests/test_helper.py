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


def ask(cmd, **args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        asyncio.run(ft.handle(json.dumps({"id": 1, "cmd": cmd, "args": args})))
    return json.loads(out.getvalue()), out.getvalue()


class Helper(unittest.TestCase):
    def setUp(self): POWER.clear(); ft.S = ft.Session()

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

    def test_bad_input_gets_an_error_reply(self):
        self.assertFalse(ask("nope")[0]["ok"])


if __name__ == "__main__":
    unittest.main()
