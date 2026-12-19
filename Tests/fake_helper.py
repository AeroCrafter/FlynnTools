"""Stands in for ft_device.py in BridgeTests: answers with long text whose checksum is known."""
import base64
import hashlib
import json
import random
import sys

for line in sys.stdin:
    r = json.loads(line)
    if r["cmd"] == "hang":      # a helper that macOS is holding back
        continue
    if r["cmd"] == "die":       # a helper that macOS refuses
        sys.exit(1)
    body = base64.b64encode(random.Random(r["id"]).randbytes(int(r["args"]["bytes"]))).decode()
    sys.stdout.write(json.dumps({"id": r["id"], "ok": True, "ms": 1, "data": {"body": body, "sha256": hashlib.sha256(body.encode()).hexdigest()}}) + "\n")
    sys.stdout.flush()
