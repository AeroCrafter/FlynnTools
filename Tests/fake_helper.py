"""Stands in for ft_device.py in BridgeTests: answers with long text whose checksum is known."""
import base64
import hashlib
import json
import random
import sys

for line in sys.stdin:
    r = json.loads(line)
    if r["cmd"] in ("info", "storage", "battery", "management"):
        data = {
            "info": {"ProductVersion": "17.5", "DeviceName": "PRIVATE", "SerialNumber": "PRIVATE", "IMEI": "PRIVATE"},
            "battery": {"CurrentCapacity": 0, "IsCharging": False, "Serial": "PRIVATE"},
            "storage": {"TotalDiskCapacity": 10000},
        }.get(r["cmd"], {})
        print(json.dumps({"id": r["id"], "ok": True, "device": "PRIVATE", "data": data}), flush=True)
        continue
    if r["cmd"] == "hang":      # a helper that macOS is holding back
        continue
    if r["cmd"] == "die":       # a helper that macOS refuses
        sys.exit(1)
    if r["cmd"] == "blob_save":  # the same demands as the real one
        a = r["args"]
        ok = a.get("url", "").startswith("https://") and a.get("to", "").startswith("/") and a["version"] != "2"
        sys.stdout.write(json.dumps({"id": r["id"], "ok": ok, "kind": "refused", "error": "refused", "data": {"liveNonce": True}}) + "\n")
        sys.stdout.flush()
        continue
    body = base64.b64encode(random.Random(r["id"]).randbytes(int(r["args"]["bytes"]))).decode()
    sys.stdout.write(json.dumps({"id": r["id"], "ok": True, "ms": 1, "data": {"body": body, "sha256": hashlib.sha256(body.encode()).hexdigest()}}) + "\n")
    sys.stdout.flush()
