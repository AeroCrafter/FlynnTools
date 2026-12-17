# FlynnTools

Check an iPhone properly before you buy it, keep it or repair it. FlynnTools reads the phone from a Mac, and a companion app on the iPhone tests its own cameras, microphones, sensors and screen.

![The FlynnTools teardown view, showing an iPhone 15 separated into 14 labelled parts](docs/images/teardown.png)

- **No invented results.** Every result comes from a reading or your own answer. Anything not measured says "Not tested".
- **Every limit is explained.** Each check says where its pass mark comes from, and whether that is physics, Apple or our own choice.
- **Private.** There is no account, no tracking and no upload. Reports leave out serial numbers, phone numbers and the phone's name.

## What it does

| | |
|---|---|
| New Phone Checkup | Decides whether to keep or return a phone, with most of the work done for you |
| 54 automatic checks | 30 from the Mac and 24 on the iPhone: battery, charging, storage, software, cameras, sound, Face ID, touch, sensors and radios |
| Teardown | A 3D iPhone you can open and turn, with each part marked by its test results |
| Repair Centre | Compares the phone before and after a repair |
| Recovery mode | Warns you when an iPhone is stuck, tries to restart it, and says when iOS needs reinstalling |
| Reports | PDF, JSON and CSV without personal identifiers |
| `flynn` | The same checks in Terminal, with JSON for your own tools |

## Install

You need a Mac with macOS 14 or later. It has only been tried on an Apple silicon Mac with macOS 26, so please report problems on others.

1. Install the device helper. If you do not have `uv`, run `brew install uv` first.

   ```bash
   uv tool install pymobiledevice3
   ```

2. Build the app. This needs Xcode or the Command Line Tools.

   ```bash
   ./Tools/build.sh
   ```

3. Open `build/FlynnTools.app`, connect the iPhone with a cable, unlock it and tap Trust.

`./Tools/package.sh` makes a disk image instead. It is not notarised by Apple, so macOS blocks it on other Macs until the owner allows it in System Settings, Privacy & Security.

### iPhone app

This needs Xcode 27, `brew install xcodegen` and a free Apple developer account. Set your own signing team first, as shown in [CONTRIBUTING.md](CONTRIBUTING.md#iphone-app). Then use the phone's name from Finder:

```bash
./Tools/phone.sh "iPhone name"
```

The first time, allow the developer on the iPhone in Settings, General, VPN & Device Management. With a free account the app stops opening after 7 days. Run the command again to renew it.

## Check a phone

1. Open **New Phone Checkup** on the Mac.
2. Open FlynnTools on the iPhone, tap **Start** and follow the prompts. If a line says "Not sure", tap **Try again** beside it.
3. Do what is left on the Mac. It then says Keep it, Return it, Check this first or Not finished yet.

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
| iPhone 17, iPhone 18 Pro | Recognised, not tested | Not tested | Outside only |
| Every other model since iPhone 8 | Recognised, not tested | Not tested. Needs iOS 18 or later | None |

**Have another model?** Adding it takes a few minutes and is the most useful thing you can do. See [Add your iPhone](CONTRIBUTING.md#add-your-iphone).

## Known limits

- FlynnTools is new. Its own pass marks come from very few phones.
- iOS does not give a Mac the Wi-Fi, Bluetooth or mobile signal strength.
- Battery health is an estimate. Apple's figure in Settings may differ.
- It cannot judge rattles, small scratches or colour tint, and it cannot prove a part is genuine.
- Restart and power off have never been tried on a real phone.
- Entering and exiting recovery mode has been tried once, on an iPhone 15. The advice after failed attempts has only been tried with a simulated phone.
- DFU mode is not detected on iPhone 14 Pro, iPhone 15 and later.
- On iPhone Duo, the iPhone app tests only the screen it is open on.
- The 3D parts are drawn from published photos and measurements. They are illustrations, not Apple's designs.

## Privacy

Nothing is uploaded. The helper removes identifiers before the Mac app receives anything. The serial number and the phone's name are read only when you press Reveal, and are never saved. The iPhone app opens one short connection to Apple over Wi-Fi and one over mobile data to prove that each works. Camera frames are measured and dropped. Test recordings are deleted once measured. Photos and videos are saved only when you choose to. Your position stays on the iPhone.

## Licence

FlynnTools is free software under the [GNU General Public License 3.0](LICENSE). It talks to the iPhone through [pymobiledevice3](https://github.com/doronz88/pymobiledevice3), also GPL 3.0. FlynnTools is not connected with or approved by Apple.
