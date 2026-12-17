# FlynnTools

Check an iPhone properly before you buy it, keep it or repair it. FlynnTools reads the phone from a Mac, and a companion app on the iPhone tests its own cameras, microphones, sensors and screen.

![The FlynnTools teardown view, showing an iPhone 15 separated into 14 labelled parts](docs/images/teardown.png)

- **No invented results.** Every result comes from a reading or your own answer. Anything not measured says "Not tested".
- **Every limit is explained.** Each check says where its pass mark comes from, and whether that is physics, Apple or our own choice.
- **Private.** There is no account, no tracking and no upload. Reports leave out serial numbers, phone numbers and the phone's name.

## What it does

| | |
|---|---|
| Phone Checkup | Decides whether to keep a new phone or buy a used one, with most of the work done for you |
| 56 automatic checks | 32 from the Mac and 24 on the iPhone: battery, charging, storage, software, cameras, sound, Face ID, touch, sensors and radios |
| iPhone Models | Every iPhone from the 6 to the 18 Pro Max, 47 in all, with Apple's specifications and a side by side comparison |
| Teardown | A 3D drawing of each model that you can open and turn. Your phone's parts are marked by its test results |
| SHSH Blobs | Saves real signing blobs for the versions Apple still signs, finds blobs already on the Mac, and says plainly whether a downgrade is possible |
| Restart Reports | Reads why an iPhone restarted by itself and names the part to look at first |
| Photo Rescue | Copies every photo and video in original quality, and carries on if the cable comes out |
| Jailbreak | Lists the public jailbreaks for any model and iOS version, and looks for signs of one on a used phone |
| Battery and charging | Wear forecast, drain, heat, and a fair comparison of your chargers and cables |
| System Log | What iOS is writing right now, with search |
| Repair Centre | Compares the phone before and after a repair |
| Recovery mode | Warns you when an iPhone is stuck, tries to restart it, and says when iOS needs reinstalling |
| Alerts | Optional notices about charge, heat and problems found in a weekly check |
| Reports | PDF, JSON and CSV without personal identifiers |
| `flynn` | The same checks in Terminal, with JSON for your own tools |

![Eight of the 47 models FlynnTools can draw, from the iPhone 6 to the iPhone 18 Pro Max](docs/images/models.jpg)

## Install

You need a Mac with macOS 14 or later. It has only been tried on an Apple silicon Mac with macOS 26, so please report problems on others.

1. Download the `.dmg` from [Releases](https://github.com/YourGranpa849/FlynnTools/releases/latest) and drag FlynnTools to Applications.
2. Open it. Apple has not checked this app, because that needs a paid developer account, so macOS blocks it the first time. Open System Settings, Privacy & Security, scroll down and choose Open Anyway.
3. Press **Install the device helper**. This fetches [pymobiledevice3](https://pypi.org/project/pymobiledevice3/) into FlynnTools' own folder.
4. Connect the iPhone with a cable, unlock it and tap Trust.

Later versions install from Settings, Updates. Each download must match its checksum and a FlynnTools signature before it is used.

### Build it yourself

This needs Xcode or the Command Line Tools. The app appears in `build/FlynnTools.app`.

```bash
./Tools/build.sh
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

Nothing about you or your iPhone is uploaded. The Mac app goes online only when you check for updates (or turn on the daily check), ask which iOS versions Apple allows, install the device helper, or open a link. The helper removes identifiers before the Mac app receives anything. The serial number and the phone's name are read only when you press Reveal, and are never saved. The iPhone app opens one short connection to Apple over Wi-Fi and one over mobile data to prove that each works. Camera frames are measured and dropped. Test recordings are deleted once measured. Photos and videos are saved only when you choose to. Your position stays on the iPhone. Photo Rescue writes only to the folder you choose.

## Licence

FlynnTools is free software under the [GNU General Public License 3.0](LICENSE). It talks to the iPhone through [pymobiledevice3](https://github.com/doronz88/pymobiledevice3), also GPL 3.0. The list of jailbreaks and iOS releases comes from [AppleDB](https://appledb.dev) ([MIT licence](docs/THIRD-PARTY.md)), and iOS signing status from [ipsw.me](https://ipsw.me). FlynnTools is not connected with or approved by Apple.
