"""Builds Mac/Resources/Data/appledb-iphone.json from AppleDB (MIT licence, https://github.com/littlebyteorg/appledb).

Run: python3 Tools/appledb.py build/downloads/appledb > Mac/Resources/Data/appledb-iphone.json
Keeps iPhones only: each model's published facts, and every iOS release with the models it supports.
AppleDB is community-maintained. FlynnTools labels everything from it as AppleDB, never as Apple's own figure.
"""
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
devices = {}
for f in sorted((root / "deviceFiles" / "iPhone").glob("*.json")):
    d = json.loads(f.read_text())
    ident = d.get("identifier")
    idents = ident if isinstance(ident, list) else [ident]
    def one(v, n):
        """A field that is a list when one file covers several model codes: take this code's entry."""
        if isinstance(v, list):
            return v[n] if len(v) == len(idents) else (", ".join(map(str, v)) if v else None)
        return v
    def day(v, last):
        """Release dates are lists when a model came out on several dates (by region or colour)."""
        if isinstance(v, list):
            v = [x for x in v if isinstance(x, str)]
            return (max(v) if last else min(v)) if v else None
        return v if isinstance(v, str) else None
    for n, i in enumerate(idents):
        if not isinstance(i, str) or not i.startswith("iPhone"):
            continue
        info = []
        for block in d.get("info") or []:
            if isinstance(block, dict):
                info.append({k: v for k, v in block.items() if v not in (None, "", [])})
        devices[i] = {k: v for k, v in {
            "name": d.get("name"), "soc": one(d.get("soc"), n), "board": one(d.get("board"), n), "cpid": one(d.get("cpid"), n), "bdid": one(d.get("bdid"), n),
            "models": [d["model"]] if isinstance(d.get("model"), str) else d.get("model") or [], "announced": day(d.get("announced"), False), "released": day(d.get("released"), False),
            "discontinued": day(d.get("discontinued"), True),
            "colours": [{"name": c.get("name"), "hex": c["hex"] if isinstance(c.get("hex"), str) else None} for c in d.get("colors") or [] if isinstance(c, dict) and isinstance(c.get("name"), str)],
            "info": info,
        }.items() if v not in (None, [], "")}

releases = []
for f in sorted((root / "osFiles" / "iOS").glob("*/*.json")):
    r = json.loads(f.read_text())
    if r.get("internal") or r.get("osStr") != "iOS":
        continue
    phones = [d for d in r.get("deviceMap") or [] if isinstance(d, str) and d.startswith("iPhone")]
    if not phones:
        continue
    bb = {k: v for k, v in (r.get("basebandVersions") or {}).items() if k.startswith("iPhone") and isinstance(v, str)}
    releases.append({k: v for k, v in {
        "version": r.get("version"), "build": r.get("build"), "released": r.get("released") if isinstance(r.get("released"), str) else None,
        "beta": bool(r.get("beta")) or bool(r.get("rc")) or None, "rsr": bool(r.get("rsr")) or None,
        "devices": phones, "baseband": bb or None,
        "notes": r.get("releaseNotes") if isinstance(r.get("releaseNotes"), str) else None,
        "security": r.get("securityNotes") if isinstance(r.get("securityNotes"), str) else None,
    }.items() if v not in (None, [], "")})

commit = (root / ".git" / "HEAD").exists() and __import__("subprocess").run(["git", "-C", str(root), "log", "-1", "--format=%H %cs"], capture_output=True, text=True).stdout.strip()
print(json.dumps({"source": "AppleDB (MIT licence), https://github.com/littlebyteorg/appledb", "commit": commit or None,
                  "devices": devices, "releases": releases}, ensure_ascii=False, separators=(",", ":"), sort_keys=True))
