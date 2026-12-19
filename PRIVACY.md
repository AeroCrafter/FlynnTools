# Privacy

FlynnTools has no account, no analytics, no tracking and no server of its own. What it reads about you and your iPhone stays on your Mac.

## What it reads from the iPhone

Model, iOS version, battery and charging figures, storage, activation and security settings, carrier settings, crash report names and times, and the other readings shown on the device page. The helper on the Mac drops identifiers before the app receives anything.

These are read only when you press **Reveal**, are shown on screen and are never saved: serial number, IMEI, the phone's name. The signing identifiers needed for SHSH blobs (ECID and nonces) are read only on the SHSH Blobs page, when you save blobs.

The **Apps** and **Home Screen** pages read which apps are installed, the space each one uses, how the Home Screen is arranged and each app's icon. That stays on the Mac and is never added to reports.

FlynnTools does not look at messages, contacts, photos, passwords, Health data, location history or anything inside apps. Two features copy data off the phone, only when you start them, and only into the folder you choose: **Backup** makes the same full backup Finder makes, and **Files** and **Photo Rescue** copy files you pick. FlynnTools does not open or read what they copy. FlynnTools cannot unlock a phone, bypass a passcode or Activation Lock, or change security settings.

## What is saved on this Mac

- Readings and test results from earlier sessions, in `~/Library/Application Support/FlynnTools`, so you can compare before and after a repair. Delete any of them from History, which moves it to the Bin.
- Backups, copied files and firmware, only in the folders you choose.
- Pictures of phones FlynnTools draws, in its own folder.
- App icons, in `~/Library/Application Support/FlynnTools/icons`, so they are read from the phone only once.

## When it goes online

Only when you ask, and only to these places:

| What you do | Where it connects | What it sends |
|---|---|---|
| Check for updates, or turn on the daily check | github.com | Nothing about you or your phone |
| Check which iOS versions Apple allows | api.ipsw.me | The model code, such as iPhone15,4 |
| Download iOS | Apple's servers | Nothing beyond the download request |
| Save SHSH blobs | Apple's signing server | The phone's signing identifiers, as Finder sends when it updates a phone |
| Install the device helper (only when the built-in one cannot start) | pypi.org | Nothing about you or your phone |
| Open a link | That website, in your browser | What your browser sends |

## Reports

Reports (PDF, JSON, CSV) leave out the serial number, IMEI, phone number, the phone's name and network addresses. You decide whether to share them.

## The iPhone app

It runs its tests on the phone. Camera frames are measured and dropped. Test recordings are deleted once measured. It opens one short connection over Wi-Fi and one over mobile data to prove each works. Your position stays on the iPhone. Its results are saved in its own folder, where the Mac app reads them over the cable.

## Questions

Open an issue on [GitHub](https://github.com/YourGranpa849/FlynnTools/issues). For anything sensitive, see [SECURITY.md](SECURITY.md).
