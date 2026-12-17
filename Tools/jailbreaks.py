"""Writes Mac/Core/JailbreakData.swift from AppleDB (https://appledb.dev, MIT licence).

Download https://api.appledb.dev/jailbreak/main.json as jb.json and https://api.appledb.dev/ios/main.json
as ios.json into one folder, then run: python3 -I Tools/jailbreaks.py <folder> > Mac/Core/JailbreakData.swift
"""
import datetime, json, pathlib, re, sys

folder = pathlib.Path(sys.argv[1])
tools, systems = (json.loads((folder / f).read_text()) for f in ("jb.json", "ios.json"))
# Did not answer on 17 December 2026. A lapsed address can be bought by anyone, so these are never linked.
DEAD = ("apt.xina.vip", "qwertyoruiop.com")
# iPhone 6 (iPhone7,x) onward
phone = lambda d: d.startswith("iPhone") and int(d[6:].split(",")[0]) >= 7
number = lambda v: [int(x) for x in v.split(".")]
key = lambda d: [int(x) for x in d[6:].split(",")]
text = lambda s: json.dumps(s, ensure_ascii=False)

version, release, runs = {}, {}, {}
for o in systems:
    v = o.get("version", "")
    if o.get("osStr") not in ("iOS", "iPhoneOS") or o.get("beta") or o.get("rc") or o.get("internal") or not re.fullmatch(r"\d+(\.\d+)+", v):
        continue
    devices = {d for d in o.get("deviceMap", []) if phone(d)}
    if not devices:
        continue
    version[o["build"]] = v
    date = str(o.get("released") or "")[:10]
    if re.fullmatch(r"\d{4}-\d\d-\d\d", date):
        release[v] = min(release.get(v, "9999"), date)
    runs.setdefault(v, set()).update(devices)

print("// Made by Tools/jailbreaks.py from AppleDB (https://appledb.dev), copyright its contributors, MIT licence. Do not edit by hand.\n")
print("extension IOSRelease {")
print(f'    static let collected = "{datetime.date.fromtimestamp((folder / "ios.json").stat().st_mtime)}"')
print("    static let all: [IOSRelease] = [")
for v in sorted(runs, key=number, reverse=True):
    print(f'        .init(version: "{v}", date: {text(release[v]) if v in release else "nil"}, phones: "{" ".join(d[6:] for d in sorted(runs[v], key=key))}"),')
print("    ]\n}\n\nextension Jailbreak {\n    static let all: [Jailbreak] = [")
for t in sorted(tools, key=lambda t: t["name"].lower()):
    i = t.get("info") or {}
    url = (i.get("website") or {}).get("url") or ""
    notes = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", re.sub(r"[*`]", "", i.get("notes") or "")).replace("\n", " ").strip()
    # Left out: proofs of concept AppleDB hides from its own guides, tools that no longer work, and tools with no site of their own.
    if t.get("hideFromGuide") or "Not Functional" in notes or "superceded" in notes or not url.startswith("https://") or "/secret/" in url or any(d in url for d in DEAD):
        continue
    rows = []
    for c in t.get("compatibility") or []:
        devices = sorted({d for d in c.get("devices", []) if phone(d)}, key=key)
        versions = sorted({version[b] for b in c.get("firmwares", []) if b in version}, key=number)
        if devices and versions:
            rows.append(f'.init(phones: "{" ".join(d[6:] for d in devices)}", systems: "{" ".join(versions)}")')
    if rows:
        kind = re.sub(r"^\(Safari\) ", "", i.get("type") or "").capitalize()
        print(f'        .init(name: {text(t["name"])}, version: {text(str(i["latestVer"]).split(chr(10))[0]) if i.get("latestVer") else "nil"}, kind: {text(kind)}, site: {text(url)}, notes: {text(notes)}, fits: [{", ".join(rows)}]),')
print("    ]\n}")
