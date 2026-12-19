"""Collects the licence of every package bundled with the built-in device helper.

Run: python3 Tools/licences.py build/python/arm64 > build/python/LICENSES.md
Reads each installed package's own metadata and licence files, plus Python's licence, and writes one Markdown file.
"""
import pathlib
import sys
from email.parser import Parser

root = pathlib.Path(sys.argv[1])
site = next(root.glob("lib/python3.*/site-packages"))
out = ["# Software bundled with the FlynnTools device helper", "",
       "FlynnTools ships a private copy of Python and the packages below, so it can talk to an iPhone without anything else installed.",
       "Each is used unchanged. The Python source of every package is included in the app itself, under Contents/Resources/python.", ""]
rows, texts = [], []
for dist in sorted(site.glob("*.dist-info"), key=lambda p: p.name.lower()):
    meta = Parser().parsestr((dist / "METADATA").read_text(errors="replace"))
    name, version = meta.get("Name", dist.name), meta.get("Version", "?")
    lic = meta.get("License-Expression") or ""
    if not lic:
        classifiers = [c.split("::")[-1].strip() for c in meta.get_all("Classifier") or [] if c.startswith("License ::")]
        lic = ", ".join(classifiers) or (meta.get("License") or "").split("\n")[0][:80] or "See licence text"
    home = meta.get("Home-page") or next((u.split(",", 1)[1].strip() for u in meta.get_all("Project-URL") or [] if "," in u), "")
    rows.append(f"| {name} | {version} | {lic} | {home} |")
    files = [f for f in dist.rglob("*") if f.is_file() and any(k in f.name.upper() for k in ("LICEN", "COPYING", "NOTICE", "AUTHORS"))]
    for f in files:
        texts.append(f"### {name} {version}: {f.name}\n\n```\n{f.read_text(errors='replace').strip()}\n```\n")
out += ["| Package | Version | Licence | Home |", "|---|---|---|---|"] + rows + [""]
py = root / "lib" / "python3.13" / "LICENSE.txt"
if py.exists():
    out += ["## Python", "", "```", py.read_text(errors="replace").strip(), "```", ""]
out += ["## Licence texts", ""] + texts
print("\n".join(out))
