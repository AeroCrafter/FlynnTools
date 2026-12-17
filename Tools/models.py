"""Writes Mac/Core/Models.swift from the hardware list in pymobiledevice3 (GPL 3.0).

Run with the interpreter that has pymobiledevice3: python Tools/models.py > Mac/Core/Models.swift
"""
import re
from importlib.metadata import version

from pymobiledevice3.irecv_devices import IRECV_DEVICES

rows = []
for d in IRECV_DEVICES:
    m = re.fullmatch(r"iPhone(\d+),(\d+)", d.product_type)
    if not m or not 7 <= int(m[1]) < 99 or not re.match(r"iPhone (6|7|8|X|SE|1\d|Air|Duo)", d.display_name):
        continue
    key = (int(m[1]), int(m[2]))
    # Apple: 80% of capacity at 1,000 cycles for iPhone 15 and later, 500 for iPhone 14 and earlier.
    cycles = 1000 if key >= (15, 4) else 500
    name = re.sub(r" \((US|Global|China|GSM|CDMA)[^)]*\)", "", d.display_name)
    rows.append((key, f'        .init(productType: "{d.product_type}", name: "{name}", board: "{d.hardware_model.upper()}", platform: "t{d.chip_id:04x}", ratedCycles: {cycles}),'))
print(f"""import Foundation

/// Every iPhone since the iPhone 6. Made by Tools/models.py from the hardware list in pymobiledevice3 {version("pymobiledevice3")}. Do not edit by hand.
/// Cycle ratings: apple.com/batteries/service-and-recycling
struct PhoneModel {{
    let productType: String, name: String, board: String, platform: String
    let ratedCycles: Int
    static func find(_ p: String?) -> PhoneModel? {{ p.flatMap {{ p in all.first {{ $0.productType == p }} }} }}
    static let all: [PhoneModel] = [""")
print("\n".join(r for _, r in sorted(rows)))
print("    ]\n}")
