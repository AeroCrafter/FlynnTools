# FlynnTools

A free, open control centre for your iPhone on the Mac. Connect a phone and everything about it is on one page. Then check it before you buy it, keep it or repair it, copy things off it, back it up, or look up any iPhone since the 6. A companion app on the iPhone tests its own cameras, microphones, sensors and screen.

![The FlynnTools window before an iPhone is connected, with step-by-step guides](docs/images/window.jpg)

- **No invented results.** Every result comes from a reading or your own answer. Anything not measured says "Not tested".
- **Every limit is explained.** Each check says where its pass mark comes from, and whether that is physics, Apple or our own choice.
- **Private.** There is no account and no tracking, and nothing is sent to us. Reports leave out serial numbers, phone numbers and the phone's name.

## What it does

**The phone in front of you**

| | |
|---|---|
| Device page | Model, iOS, activation and Activation Lock, part number and sales region, battery, storage and its chip, modem, SIM and more. Each line says where it comes from |
| Phone Checkup | Decides whether to keep a new phone or buy a used one, with most of the work done for you |
| 72 automatic checks | 48 from the Mac and 24 on the iPhone: battery, charging, storage, identity, software, security, cameras, sound, Face ID, touch, sensors and radios |
| Battery and charging | Wear forecast, drain, heat, and a fair comparison of your chargers and cables |
| Restart Reports | Reads why an iPhone restarted by itself and names the part to look at first |
| Crash Reports and System Log | What has been crashing, and what iOS is writing right now, with search |
| Repair Centre | Compares the phone before and after a repair |

**What is on it**

| | |
|---|---|
| Apps and Home Screen | Every app with its icon, size and growth, and the Home Screen as you arranged it |
| Files | Browse the phone's media area and copy any file to the Mac |
| Photo Rescue | Copies every photo and video in original quality, and carries on if the cable comes out |
| Backup | A full local backup, the same kind Finder makes |

**Firmware and recovery**

| | |
|---|---|
| iOS & Firmware | Every iOS release for every iPhone, which ones Apple still allows, and downloads straight from Apple that are kept only if the checksum matches |
| SHSH Blobs | Saves real signing blobs for the versions Apple still signs, finds blobs already on the Mac, and says plainly whether a downgrade is possible |
| Recovery & DFU | Warns you when an iPhone is stuck, tries to restart it, and says when iOS needs reinstalling |
| Jailbreak | Lists the public jailbreaks for any model and iOS version, and looks for signs of one on a used phone |

**Without a phone**

| | |
|---|---|
| Models | 47 iPhones, from the 6 to the 18 Pro Max and the Duo, in every colour, with Apple's specifications and hardware details. Compare up to four |
| Teardown | A 3D drawing of each model that you can open and turn. Your phone's parts are marked by its test results |
| Guides | 19 step-by-step guides, from the first connection to a wet phone or preparing one for sale |
| Toolbox | Convert HEIC photos to JPEG without their location, and make ringtones |
| Reports | PDF, JSON and CSV without personal identifiers |
| `flynn` | The same checks in Terminal, with JSON for your own tools |

![The page for the iPhone Duo, with its picture, dates and Apple's specifications](docs/images/model-page.jpg)

![The teardown view, showing an iPhone 15 separated into 14 labelled parts](docs/images/teardown.png)

## Install

You need a Mac with macOS 14 or later. It has only been tried on an Apple silicon Mac with macOS 26, so please report problems on others.

1. Download the `.dmg` from [Releases](https://github.com/YourGranpa849/FlynnTools/releases/latest) and drag FlynnTools to Applications. It is a large download (about 400 MB, 820 MB once installed), because the device helper and 800 pictures of iPhones are inside, so nothing has to be installed or fetched later.
2. Open it. Apple has not checked this app, because that needs a paid developer account, so macOS blocks it the first time. Open System Settings, Privacy & Security, scroll down and choose Open Anyway.
3. Connect the iPhone with a cable, unlock it and tap Trust.

Later versions install from Settings, Updates. Each download must match its checksum and a FlynnTools signature before it is used. **Coming from 0.4 or earlier?** Those versions refuse downloads this big, so install the latest one by hand once.

### Build it yourself

This needs Xcode or the Command Line Tools. The app appears in `build/FlynnTools.app`.

```bash
./Tools/build.sh
```

That build asks you to install the device helper, and draws each iPhone picture the first time it is needed. To build them in, as the download does, run these first. The pictures can take an hour or more.

```bash
./Tools/python.sh
```

```bash
./Tools/renders.sh
```

### iPhone app

This needs Xcode 27, `brew install xcodegen` and a free Apple developer account. Set your own signing team first, as shown in [CONTRIBUTING.md](CONTRIBUTING.md#iphone-app). Then use the phone's name from Finder:

```bash
./Tools/phone.sh "iPhone name"
```

The first time, allow the developer on the iPhone in Settings, General, VPN & Device Management. With a free account the app stops opening after 7 days. Run the command again to renew it.

## Check a phone

1. Open **Phone Checkup** on the Mac.
2. Open FlynnTools on the iPhone, tap **Start** and follow the prompts. If a line says "Not sure", tap **Try again** beside it.
3. Choose New or Used on the Mac and do what is left. It then says whether to keep it, return it or buy it, or what to check first.

It does not cover wireless charging, phone calls or NFC.

## Use it in Terminal

```bash
build/FlynnTools.app/Contents/Helpers/flynn check
```

Add `--json` for other programs, as described in [docs/JSON.md](docs/JSON.md). The exit code is 0 with no concerns, 1 with a concern and 2 if the iPhone could not be read. The command only reads. It cannot restart or erase a phone.

## Tested phones

| Phone | Mac checks | iPhone app | 3D model |
|---|---|---|---|
| iPhone 15 | Tested on one phone, iOS 27.2 | Tested on one phone | Outside and 14 parts |
| Every other model, iPhone 6 to iPhone 18 Pro Max | Recognised, not tested | Not tested. Needs iOS 18 or later | Outside and inside |

Sizes, cameras and buttons in the 3D models follow Apple's specifications. Inside, the parts are drawn to suit each model, and only the iPhone 15's layout follows photos of the real thing.

**Have another model?** Adding it takes a few minutes and is the most useful thing you can do. See [Add your iPhone](CONTRIBUTING.md#add-your-iphone).

## Known limits

- FlynnTools is new. Its own pass marks come from very few phones.
- A full backup has never been run to the end on a real phone. Check that yours appears in Finder before you rely on it.
- The helper for Intel Macs has only been run on an Apple silicon Mac through Rosetta.
- The USB-C port checks read counters Apple does not document, so they are marked experimental.
- Restart Reports has not been tried on a phone that really had one. Which part each sensor sits on comes from repairers, not Apple.
- The jailbreak list was collected on 17 December 2026 and is updated with the app. FlynnTools does not contain or run a jailbreak.
- The wear forecast needs readings from 8 different days before it says anything.
- iOS does not give a Mac the Wi-Fi, Bluetooth or mobile signal strength.
- Battery health is an estimate. Apple's figure in Settings may differ.
- It cannot judge rattles, small scratches or colour tint, and it cannot prove a part is genuine.
- Restart and power off have never been tried on a real phone.
- Entering and exiting recovery mode has been tried once, on an iPhone 15. The advice after failed attempts has only been tried with a simulated phone.
- DFU mode is not detected on iPhone 14 Pro, iPhone 15 and later.
- On iPhone Duo, the iPhone app tests only the screen it is open on.
- The 3D parts are drawn from published photos and measurements. They are illustrations, not Apple's designs.

## Privacy

There is no account, no tracking and no FlynnTools server. One feature sends anything about your phone: saving SHSH blobs gives Apple the phone's signing identifiers, as Finder does when it updates a phone. The Mac app goes online only when you ask it to: to check for updates, to see which iOS versions Apple allows, to download iOS, to save SHSH blobs, or to open a link. The serial number, IMEI and the phone's name are read only when you press Reveal, and are never saved. The iPhone app opens one short connection over Wi-Fi and one over mobile data to prove that each works.

[PRIVACY.md](PRIVACY.md) lists everything FlynnTools reads, what it keeps and every address it contacts.

## Licence

FlynnTools is free software under the [GNU General Public License 3.0](LICENSE). It talks to the iPhone through [pymobiledevice3](https://github.com/doronz88/pymobiledevice3), also GPL 3.0. The list of jailbreaks, iOS releases and hardware details comes from [AppleDB](https://appledb.dev) (MIT), and iOS signing status from [ipsw.me](https://ipsw.me). Everything that is bundled, with its licence, is in [docs/THIRD-PARTY.md](docs/THIRD-PARTY.md).

FlynnTools is not connected with or approved by Apple. iPhone and iOS are trademarks of Apple Inc.
