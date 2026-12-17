# Changelog

## 0.4

- SHSH Blobs, in Tools: saves genuine signing blobs from Apple for the versions it still signs, without downloading a whole firmware; finds blobs already on the Mac; and reveals the phone's signing identifiers only when asked
- An honest downgrade check: it says plainly, per model, whether a downgrade is possible. For A12 and later the answer is no, and FlynnTools explains why rather than offering a button that cannot work

## 0.3.1

- Updates download at full speed. In 0.3 they took over a minute
- The daily update check keeps working when FlynnTools stays open for days
- Restart Reports opens the 3D view on the part that was named
- The command palette finds iPhone models

## 0.3

- Every iPhone from the 6 to the 18 Pro Max, with specifications, comparison and its own 3D teardown
- In-app updates, checked against a checksum and a FlynnTools signature
- One button installs the device helper
- Jailbreak guide for any model and iOS version, and a check for signs of one
- Restart Reports, Photo Rescue and a live system log
- Phone Checkup now handles used phones, including whether one is locked to somebody else
- Battery wear forecast, drain, heat, time to 80% and a charger comparison
- Which iOS versions Apple still allows
- Optional alerts and a weekly check that only speaks up about something new
- App growth since your last visit, and app and battery spreadsheets
- A ready description for selling a phone, without personal identifiers
- A choice of iPhone when more than one is connected
- Eleven new `flynn` commands
- Fixed: the back colour showed through some camera lenses, and phones made with two board types failed the hardware check

## 0.2

- Recovery mode: a warning window, a confirmed way to exit, and advice to reinstall iOS after 3 failed attempts

## 0.1

First version.

- Mac app with New Phone Checkup, 14-part iPhone 15 teardown, repair comparison, reports and 14 themes
- iPhone app that tests its own hardware
- 54 automatic checks: 30 from the Mac and 24 on the iPhone
- `flynn` terminal command
