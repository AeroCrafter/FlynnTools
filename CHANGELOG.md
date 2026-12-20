# Changelog

## Not released yet

- The SHSH Blobs page says that blobs hold the AP ticket only, without the Cryptex1 ticket that iOS 16 and later also need.

## 0.5.2

- Fixed, in 0.4 to 0.5.1: Save blob and Save all signed did nothing when clicked. The window that asks for a folder never opened.

## 0.5.1

- Fixed, in 0.4 and 0.5: saving an SHSH blob always failed with "A firmware link and a folder are needed."
- SHSH Blobs can save every version Apple still signs in one go, and says how each one went.

## 0.5

A redesign. Everything is reached from a bar of hubs along the top: Device, Apps, Files, Backup, Firmware, Diagnostics, Repair, Logs, Models, Guides and Toolbox.

- **Device page.** With no iPhone connected, FlynnTools opens on guides and how-tos. Connect one and it shows "Reading" while it reads, then everything on one page: model, iOS, activation and Activation Lock, part number and sales region, regulatory model, set-up date, battery, carrier and network country, modem and boot firmware, passcode, Developer Mode, management, backups, language, screen and storage. Every line says where it comes from. Serial number and IMEI appear only after Reveal.
- **Nothing to install.** The device helper now ships inside the app, on Apple silicon and Intel Macs. The Intel copy has only been run through Rosetta.
- **Home Screen.** The iPhone's pages, dock, folders and widgets as its owner arranged them, with the real app icons. The app list shows icons too. Read-only.
- **Files.** Browse the iPhone's media area and copy any file to the Mac, byte for byte. Nothing on the phone changes.
- **Backup.** A full local backup, the same kind Finder makes, with progress, and a list of backups already on the Mac.
- **iOS & Firmware.** Every iOS release for every iPhone, with dates, build numbers, the modem firmware each one ships and release notes. Which versions Apple allows now, and downloads straight from Apple, checked against Apple's checksum before they are kept.
- **Models.** Each model in every colour from four angles, with Apple's specifications, model codes, boards, chip IDs, A-numbers and hardware details. **Compare** puts up to four side by side.
- **Guides.** 19 step-by-step guides, from the first connection to recovery mode, DFU mode, a wet or non-charging phone, and preparing a phone for sale.
- **Toolbox.** Convert HEIC photos to JPEG, with the location removed from the copies by default, and make a ringtone from a song you own. Both run on the Mac only.
- **Recovery & DFU** and **Crash Reports** pages.
- **16 new checks**: chip, A-number, screen size and storage size against the model; modem firmware against the installed iOS; whether the installed build is a real Apple release; set-up finished; whether the phone will start iOS by itself; the storage chip's status and whether its size agrees with iOS (catches storage upgrades); USB-C port shorts and errors; Activation Lock, passcode (only while the phone is locked), Developer Mode and backup encryption.
- The device page names the storage chip: maker, TLC or QLC, firmware and status.
- Fixed: the device page always said jailbreak signs were “Not reported”.
- Offline iPhone and iOS history from AppleDB, checked in the tests against FlynnTools' own model list.
- Fixed, in every version so far: long replies from the device helper, such as a list of many apps or crash reports, could arrive with their pieces in the wrong order. Reading them is also much faster.
- The device helper starts about four times faster.
- If macOS blocks the built-in helper, the app offers to install it instead of blaming the iPhone.
- Fixed: storage counted iOS's system volumes as apps and data.
- In-app updates are no longer limited to 300 MB. **0.4 and earlier have that limit, so install 0.5 by hand once.**
- New [PRIVACY.md](PRIVACY.md), and full credits for everything bundled in [docs/THIRD-PARTY.md](docs/THIRD-PARTY.md).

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
