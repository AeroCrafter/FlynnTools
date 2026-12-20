"""Exercise the built CLI against the bridge test bundle's synthetic phone."""
import json
import subprocess
import sys

def run(*args):
    return subprocess.run([sys.argv[1], *args], capture_output=True, text=True, timeout=15)

for cmd, fields in [
    ("battery", {"percent": 0, "charging": False}),
    ("info", {"system": "17.5", "capacityBytes": 10000}),
]:
    reply = run(cmd, "--json")
    assert reply.returncode == 0, reply.stderr
    assert json.loads(reply.stdout) == {"version": 1, **fields}
    assert "PRIVATE" not in reply.stdout
    assert "not supplied" in run(cmd).stdout

for cmd in ("help", "models", "report", "watch"):
    reply = run(cmd, "--json")
    assert reply.returncode == 64 and not reply.stdout, cmd
print("  ok    CLI JSON, missing readings, privacy and usage errors")
