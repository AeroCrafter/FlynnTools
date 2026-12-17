"""Writes Mac/Core/Specs.swift from Apple's published technical specifications.

Run: python3 Tools/specs.py <folder for downloaded pages> > Mac/Core/Specs.swift
Pages already in the folder are not fetched again. Only facts (sizes, names, numbers) are kept.
"""
import html, json, pathlib, re, sys, time, urllib.request

INDEX = "https://support.apple.com/en-us/108044"       # Apple's "Identify your iPhone model", which links every spec page
YEARS = {"6": 2014, "6s": 2015, "7": 2016, "8": 2017, "X": 2017, "XS": 2018, "XR": 2018, "11": 2019, "12": 2020, "13": 2021, "14": 2022, "15": 2023, "16": 2024, "17": 2025, "18": 2026}
SPECIAL = {"iPhone SE (1st generation)": 2016, "iPhone SE (2nd generation)": 2020, "iPhone SE (3rd generation)": 2022, "iPhone 16e": 2025, "iPhone 17e": 2026, "iPhone Air": 2025, "iPhone Duo": 2026}
OLDEST = "iPhone 6 Plus"                                 # the list stops here
HOME = ("iPhone 6", "iPhone 7", "iPhone 8", "iPhone SE")
JACK = ("iPhone 6", "iPhone SE (1st")


def get(folder, name, url):
    f = folder / (name.replace(" ", "_") + ".html")
    if not f.exists():
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 generic-client"}), timeout=30) as r:
            f.write_bytes(r.read()); f.with_suffix(".html.url").write_text(r.url)
        time.sleep(0.5)
    u = f.with_suffix(".html.url")
    return f.read_text(encoding="utf8"), u.read_text() if u.exists() else url


def text(page):
    page = page[page.find("<h1"):]
    page = re.sub(r"<script.*?</script>|<style.*?</style>", "", page, flags=re.S)
    page = html.unescape(re.sub("<[^>]+>", "", re.sub(r"<(br|/p|/li|/h\d|/div|/td|/tr)[^>]*>", "\n", page)))
    page = re.sub("[‐-—]", "-", page.replace("\xa0", " ")).replace("​", "")
    return [x for x in (re.sub(r"\s+", " ", l).strip() for l in page.split("\n")) if x]


def part(lines, *starts):
    for i, l in enumerate(lines):
        if re.sub(r"\d+$", "", l) in starts:
            return lines[i + 1:i + 40]
    return []


def cameras(lines):
    """Short camera descriptions. Apple changed its wording three times since 2014."""
    out, top = [], " ".join(lines[:2])
    mp = re.search(r"(\d+) ?(?:MP|-megapixel)", top)
    base = mp[1] if mp else None
    for l in lines[:8]:
        m = re.match(r"(\d+)MP (?:(\d)x )?(?:Fusion )?(Main|Ultra Wide|Telephoto|Fusion)(.*?): (\d+) mm(?: \((\d)x\))?(?:.*?(ƒ/[\d.]+))?", l)
        if m:
            if "quad-pixel" in l: out.append("2× crop from the Main sensor (not a separate camera)"); continue
            name = "Main" if m[3] == "Fusion" else m[3]; zoom = m[2] or m[6]
            f = "variable aperture ƒ/1.48 to ƒ/4.0" if "variable aperture" in l else m[7]
            out.append(f"{m[1]} MP {name}, {m[5]} mm" + (f" ({zoom}×)" if zoom else "") + (f", {f}" if f else "")); continue
        if l.startswith("Also enables") and " 2x " in l: out.append("2× crop from the Main sensor (not a separate camera)"); continue
        m = re.match(r"(Telephoto|Wide-angle|Wide|Ultra Wide|Main): (ƒ/[\d.]+)", l)
        if m: out.append(f"{base} MP {'Main' if m[1].startswith('Wide') else m[1]}, {m[2]}")
    if not out and base:
        f = next((re.search(r"ƒ/[\d.]+", l)[0] for l in lines[:40] if re.match(r"ƒ/[\d.]+ aperture", l)), None)
        out = [f"{base} MP Main" + (f", {f}" if f else "")]
    order = ["Main", "Ultra Wide", "Telephoto", "crop"]
    return sorted(out, key=lambda c: next((i for i, o in enumerate(order) if o in c.replace("Main sensor", "")), 9))


def one(name, page, url):
    L = text(page); T = "\n".join(L)
    key = re.match(r"iPhone (\w+)", name)[1]
    def mm(k): return [float(x) for x in re.findall(k + r":? ?[\d.]+ inch(?:es)? \(([\d.]+) ?mm\)", T)]
    colours = []
    for l in L[L.index("Finish") + 1:][:14]:
        if re.match(r"Capacity|Aluminum|Glass|Titanium|Stainless|Ceramic|Surgical|Textured|Polished", l): break
        colours += [re.sub(r"[\d,™]*$", "", c).strip() for c in l.split(", ") if c.strip()]
    cap = []
    for l in L[next(i for i, l in enumerate(L) if l.startswith("Capacity")) + 1:][:9]:
        if not re.match(r"\d+ ?(GB|TB)", l): break
        cap += [c.replace(" ", "").replace("GB", " GB").replace("TB", " TB") for c in re.findall(r"\d+ ?(?:GB|TB)", l)]
    res = re.findall(r"(\d{3,4})-by-(\d{3,4})-pixel resolution(?: \(.*?\))? at (\d+) ppi", T)
    inch = re.findall(r"([\d.]+)-inch \(diagonal\)", T)
    D = "\n".join(part(L, "Display", "Displays")); oled = "OLED" in D; hz = 120 if "ProMotion" in D else 60
    def screen(i, label=""): return f"{label}{inch[i]}-inch {'OLED' if oled else 'LCD'}, {max(res[i][:2], key=int)} × {min(res[i][:2], key=int)}, {res[i][2]} ppi" + (", up to 120 Hz" if hz == 120 else ", 60 Hz")
    display = screen(0) if len(res) == 1 else screen(0, "Inside: ") + ". " + screen(1, "Outside: ")
    front = part(L, "Front Camera", "FaceTime HD Camera", "TrueDepth Camera")
    fl = " ".join(front[:14]); fm = re.search(r"([\d.]+) ?(?:MP|-megapixel)", fl); ff = re.search(r"ƒ/[\d.]+", fl)
    B = "\n".join(part(L, "External Buttons and Connectors")[:16])
    home = name.startswith(HOME); action = "Action button" in B
    buttons = ([] if name == "iPhone Duo" else ["Action button"] if action else ["Ring/Silent switch"]) + ["Volume up", "Volume down", "Side button"]
    if "Camera Control" in B: buttons.append("Camera Control")
    if home: buttons.append("Home button")
    water = re.search(r"(IP\d\d)(?: \(maximum depth of ([\d.]+) meters? up to (\d+) minutes\))?", T)
    video = re.search(r"[Vv]ideo playback(?: \(wireless\))?:? Up to (\d+) hours", T)
    wireless = re.search(r"MagSafe wireless charging up to (\d\d)W", T)
    fast = re.search(r"Up to 50% charge in (?:around )?(\d+) minutes", T)
    S = " ".join(part(L, "SIM Card")[:4])
    sim = "eSIM only" if name in ("iPhone Air", "iPhone Duo") else "Nano-SIM and eSIM" if "nano-SIM and eSIM" in S else "Nano-SIM" if S.startswith("Nano") else "Nano-SIM and eSIM (eSIM only in some countries)"
    h, w, d = mm("Height"), mm("Width"), mm("Depth")
    page_id = re.search(r"(\d{6})", url)
    return dict(name=name.replace("generation", "gen"), year=SPECIAL.get(name) or YEARS[key], chip=re.search(r"^(A\d+X?(?: Bionic| Pro| Fusion)?)[ -](?:chip|Bionic)", T, re.M)[1],
                display=display, screen=[round(min(map(int, res[-1][:2])) / int(res[-1][2]) * 25.4, 1), round(max(map(int, res[-1][:2])) / int(res[-1][2]) * 25.4, 1)], inches=float(inch[0]), oled=oled, w=w[-1], h=h[-1], d=d[-1], grams=int(re.search(r"\((\d+) grams\)", T)[1]),
                rear=cameras(part(L, "Camera", "iSight Camera", "Cameras")), front=f"{fm[1]} MP" + (f", {ff[0]}" if ff else ""), buttons=buttons, colours=colours, storage=cap,
                water=(water[1] + (f", {water[2]} m for {water[3]} minutes" if water[2] else "")) if water else None, port="USB-C" if "USB-C connector" in B else "Lightning", sim=sim,
                wireless=f"MagSafe, up to {wireless[1]} W" if wireless else "Qi" if re.search(r"[Ww]ireless charging", T) and "Qi" in T else None,
                fast=int(fast[1]) if fast else None, video=int(video[1]) if video else None, lidar="LiDAR" in T, jack=name.startswith(JACK), touchID=home or name == "iPhone Duo",
                folds=name == "iPhone Duo", source=f"support.apple.com/{page_id[1]}" if page_id else url.split("//")[-1])


def main():
    folder = pathlib.Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)
    index, _ = get(folder, "index_of_models", INDEX)
    heads = [(m.start(), html.unescape(re.sub("<[^>]+>", "", m[1])).strip()) for m in re.finditer(r"<h[23][^>]*>(.*?)</h[23]>", index, re.S)]
    links = [(m.start(), m[1]) for m in re.finditer(r'<a[^>]*href="([^"]+)"[^>]*>(.*?)</a>', index, re.S) if "spec" in (m[1] + m[2]).lower()]
    phones = []
    for at, url in links:
        name = [n for p, n in heads if p < at][-1]
        phones.append(one(name, *get(folder, name, url)))
        if name == OLDEST: break
    phones.sort(key=lambda p: -p["year"])
    def q(v): return "nil" if v is None else str(v).lower() if isinstance(v, bool) else json.dumps(v, ensure_ascii=False)
    print("import Foundation\n\n/// Every iPhone since the iPhone 6. Made by Tools/specs.py from Apple's technical specification pages. Do not edit by hand.\nextension PhoneSpec {\n    static let all: [PhoneSpec] = [")
    for p in phones: print("        .init(" + ", ".join(f"{k}: {q(v)}" for k, v in p.items()) + "),")
    print("    ]\n}")


if __name__ == "__main__":
    main()
