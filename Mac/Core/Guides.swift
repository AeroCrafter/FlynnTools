import Foundation

/// Step-by-step help, written for FlynnTools. Button sequences follow Apple's own support articles, which each guide names.
struct Guide: Identifiable, Hashable {
    enum Level: String { case everyone = "Everyone", careful = "Take care", advanced = "Advanced" }
    let id: String, title: String, summary: String, icon: String, level: Level, minutes: Int
    let steps: [String]
    var notes: [String] = []
    var source: String? = nil
    /// A FlynnTools page that does this for you, when there is one.
    var opens: Section? = nil

    static let all: [Guide] = [
        Guide(id: "connect", title: "Connect an iPhone to FlynnTools", summary: "The first connection, and what to do when nothing appears.", icon: "cable.connector", level: .everyone, minutes: 2, steps: [
            "Use a cable that carries data. Some cheap charging cables only carry power, and the iPhone never appears.",
            "Plug the iPhone into the Mac and unlock it with its passcode.",
            "If the iPhone asks \u{201C}Trust This Computer?\u{201D}, tap Trust and enter the passcode.",
            "FlynnTools shows \u{201C}Reading\u{201D} while it reads the phone, then the device page.",
            "Still nothing? Try another USB port and another cable, restart the iPhone, and make sure Finder can see it. If Finder cannot, the problem is the cable or the Mac, not FlynnTools.",
        ], notes: ["Over Wi-Fi works too, once it has been set up over a cable. See \u{201C}Connect over Wi-Fi\u{201D}."], source: "Apple Support, on a computer that does not recognise an iPhone"),
        Guide(id: "wifi", title: "Connect over Wi-Fi", summary: "Read the phone without a cable, on the same network.", icon: "wifi", level: .everyone, minutes: 3, steps: [
            "Connect the iPhone with a cable first and trust the Mac.",
            "Open Finder, select the iPhone in the sidebar, and turn on \u{201C}Show this iPhone when on Wi-Fi\u{201D}. Click Apply.",
            "Unplug the cable. Keep both on the same Wi-Fi network, and keep the iPhone unlocked the first time.",
            "FlynnTools finds the phone by itself. The device chip at the top shows \u{201C}Wi-Fi\u{201D}.",
        ], notes: ["Wi-Fi is slower and drops when the iPhone sleeps. Use a cable for backups and long tests."], source: "Apple Support, on syncing with a Mac over Wi-Fi"),
        Guide(id: "buying", title: "Check a used iPhone before you buy", summary: "The checks that catch stolen, locked or quietly repaired phones.", icon: "cart", level: .everyone, minutes: 10, steps: [
            "Meet somewhere with Wi-Fi and bring your Mac with FlynnTools, or at least a cable.",
            "Connect the phone. On the device page, Activation Lock must say Off. If it says On, the seller has to sign out of their Apple Account on the phone, in front of you.",
            "Check that the model, capacity and colour match the advert.",
            "Look at battery health and cycle count. Below 80% means a new battery soon.",
            "On the phone, open Settings, General, About and scroll to Parts and Service History. It lists parts that were replaced, and whether they were genuine Apple parts.",
            "Run Phone Checkup in FlynnTools. It walks you through the screen, cameras, speakers, buttons and Face ID or Touch ID.",
            "Ask your mobile carrier, or the police where that service exists, whether the IMEI is reported lost or stolen. FlynnTools does not send your IMEI anywhere.",
            "Only pay once it has been erased and set up as yours.",
        ], notes: ["A phone that is on but stuck on \u{201C}iPhone Locked to Owner\u{201D} cannot be used by anyone else. Walk away."], source: "Apple Support, on Activation Lock and buying a used iPhone", opens: .checkup),
        Guide(id: "battery", title: "Read battery health properly", summary: "What the numbers mean and when a battery needs replacing.", icon: "battery.75percent", level: .everyone, minutes: 3, steps: [
            "Settings, Battery, Battery Health shows Apple's own figure. It is the one Apple's service uses.",
            "FlynnTools' estimate comes from the battery gauge: the capacity it now holds against the capacity it had when new. The two usually agree within a few points.",
            "Charge cycles count full charges' worth of use. Apple rates most iPhones to keep 80% after 500 cycles, and the iPhone 15 and later after 1,000.",
            "Below 80%, Apple considers the battery worn, and the phone may slow itself to avoid shutting down.",
            "Heat wears a battery fastest. Avoid charging under a pillow or in a hot car.",
        ], source: "Apple Support, on iPhone battery and performance", opens: .battery),
        Guide(id: "backup", title: "Back up to this Mac", summary: "A full local backup before a repair, an update or a sale.", icon: "externaldrive.badge.timemachine", level: .everyone, minutes: 15, steps: [
            "Connect with a cable. Backups over Wi-Fi are slow and stop if the phone sleeps.",
            "Open FlynnTools' Backup page, or Finder and select the iPhone.",
            "Choose to encrypt the backup and set a password you will remember. Only an encrypted backup keeps saved passwords, Health and Activity data.",
            "Keep the iPhone unlocked and connected until the backup finishes.",
            "Check the date of the newest backup on the Backup page before you erase or repair anything.",
        ], notes: ["Lose the password of an encrypted backup and nobody, including Apple, can open it."], source: "Apple Support, on backing up an iPhone", opens: .backup),
        Guide(id: "forcerestart", title: "Force restart", summary: "For a frozen screen. Nothing is erased.", icon: "arrow.clockwise", level: .everyone, minutes: 1, steps: [
            "iPhone 8 and later, including the second and third iPhone SE: press and quickly release volume up, press and quickly release volume down, then hold the side button until the Apple logo appears.",
            "iPhone 7 and 7 Plus: hold volume down and the side button together until the Apple logo appears.",
            "iPhone 6s and the first iPhone SE: hold the Home button and the side or top button together until the Apple logo appears.",
        ], source: "Apple Support, on force restarting an iPhone"),
        Guide(id: "recovery", title: "Recovery mode", summary: "When the iPhone will not start up, or an update failed.", icon: "lifepreserver", level: .careful, minutes: 5, steps: [
            "Connect the iPhone to the Mac with a cable.",
            "iPhone 8 and later: press and release volume up, press and release volume down, then hold the side button. Keep holding through the Apple logo until the computer-and-cable screen appears.",
            "iPhone 7: hold volume down and the side button until the recovery screen appears.",
            "iPhone 6s and earlier: hold the Home button and the side or top button until the recovery screen appears.",
            "Finder offers Update or Restore. Choose Update first: it reinstalls iOS and keeps your data. Restore erases the phone.",
            "To leave recovery mode without changing anything, FlynnTools' Recovery & DFU page can restart it normally.",
        ], notes: ["If the download takes more than 15 minutes, the phone leaves recovery mode by itself. Repeat the button steps."], source: "Apple Support, on recovery mode", opens: .recoveryHelp),
        Guide(id: "dfu", title: "DFU mode", summary: "The deepest restore, for technicians. It always erases the phone.", icon: "bolt.trianglebadge.exclamationmark", level: .advanced, minutes: 5, steps: [
            "Back up first if the phone still works. A DFU restore erases everything.",
            "Connect the iPhone to the Mac.",
            "iPhone 8 and later: press and release volume up, press and release volume down, then hold the side button for 10 seconds.",
            "Keep holding the side button, and also hold volume down for 5 seconds.",
            "Release the side button and keep holding volume down for about 10 more seconds. The screen stays black: that is DFU mode. An Apple logo or recovery screen means it went too far, so start again.",
            "Finder then offers only Restore.",
        ], notes: ["Apple does not publish these timings for consumers. They are the widely used technician sequence, so a recovery-mode restore is the safer first try."]),
        Guide(id: "devmode", title: "Developer Mode", summary: "What it is, and why some tests ask for it.", icon: "hammer", level: .advanced, minutes: 3, steps: [
            "Developer Mode lets developer tools install and debug apps. It also lowers some protections, so leave it off unless you need it.",
            "It only appears after the iPhone has been connected to Xcode, or after a developer app has been installed.",
            "To turn it on: Settings, Privacy & Security, Developer Mode, then restart the phone and confirm.",
            "The device page shows whether it is on.",
        ], source: "Apple Developer documentation, on Developer Mode"),
        Guide(id: "parts", title: "Find replaced parts", summary: "Spot a screen, battery or camera that is not original.", icon: "wrench.and.screwdriver", level: .everyone, minutes: 3, steps: [
            "On the iPhone: Settings, General, About. On the iPhone XR and later, Parts and Service History appears when a part has been replaced. Which parts it can list depends on the model.",
            "\u{201C}Genuine Apple Part\u{201D} means Apple's part, fitted and calibrated. \u{201C}Unknown Part\u{201D} means a part that is not Apple's, or one that was not calibrated.",
            "In FlynnTools, the Teardown shows where each part sits, and the checks for each part help you test it.",
        ], source: "Apple Support, on parts and service history", opens: .teardown),
        Guide(id: "storage", title: "Free up storage", summary: "Where the space went and how to win it back safely.", icon: "internaldrive", level: .everyone, minutes: 5, steps: [
            "The device page shows how the storage is split, including the space iOS can clear by itself.",
            "On the iPhone: Settings, General, iPhone Storage lists apps by size, with suggestions.",
            "Offload Unused Apps removes apps you have not opened in a while but keeps their documents.",
            "Copy photos and videos to this Mac with FlynnTools' Photos page before deleting them from the phone.",
        ], opens: .apps),
        Guide(id: "sell", title: "Prepare an iPhone for sale", summary: "So the next owner can use it and your data is gone.", icon: "hand.wave", level: .careful, minutes: 10, steps: [
            "Back up first.",
            "If you have an Apple Watch, unpair it.",
            "Sign out of your Apple Account: Settings, your name, Sign Out. This turns off Find My and Activation Lock.",
            "Settings, General, Transfer or Reset iPhone, Erase All Content and Settings.",
            "Connect it to FlynnTools afterwards: Activation Lock must say Off.",
        ], source: "Apple Support, on selling or giving away an iPhone"),
        Guide(id: "blobs", title: "SHSH blobs, explained", summary: "What saving blobs can and cannot do on modern iPhones.", icon: "signature", level: .advanced, minutes: 4, steps: [
            "Every iOS install has to be approved by Apple for that one phone. The approval is called an SHSH blob, or ticket.",
            "Apple stops approving an iOS version a few weeks after a newer one comes out. After that, the phone cannot go back to it.",
            "A saved blob is a record of an approval. On iPhones with an A11 chip or older, specialist tools can sometimes use one to install that version later.",
            "From the A12 chip (iPhone XS, XR and later) the Secure Enclave and a one-time check stop saved blobs being reused. FlynnTools says so plainly instead of offering a button that cannot work.",
        ], opens: .blobs),
        Guide(id: "wet", title: "It got wet", summary: "What to do, and what not to do, after liquid gets in.", icon: "drop", level: .everyone, minutes: 3, steps: [
            "Unplug any cable or accessory. Do not charge it by cable while it is wet.",
            "Tap the iPhone gently against your hand with the port facing down, to let liquid out.",
            "Leave it somewhere dry with some airflow.",
            "Do not use a heater or hair dryer, do not push cotton buds or paper into the port, and do not put it in rice. Rice can leave grains and dust inside.",
            "After at least 30 minutes, try charging by cable. If the iPhone says liquid was detected again, there is still liquid in the port: leave it for up to a day.",
            "Wireless charging is fine once the back is dry. Copy your photos off as soon as it works, because corrosion can show up weeks later.",
        ], notes: ["Water resistance is not permanent. It wears down with age and can be lost after a repair."], source: "Apple Support, on the liquid-detected alert on iPhone", opens: .charging),
        Guide(id: "nocharge", title: "It will not charge", summary: "Find out whether it is the cable, the charger, the port or the battery.", icon: "bolt.slash", level: .everyone, minutes: 5, steps: [
            "Look into the port with a light. Lint packs in tightly. With the phone off, ease it out with a wooden toothpick. Never use metal.",
            "Try a second cable, then a second charger, and plug the charger into a wall socket you know works.",
            "Leave it plugged in for half an hour. A completely flat battery can take a while to show the charging picture.",
            "Connect it to this Mac and open Charging Lab. It shows whether power is arriving and why iOS may be holding charging back.",
            "If wireless charging works but the cable does not, the port or its flex cable needs a technician.",
        ], notes: ["\u{201C}Charging on hold\u{201D} at 80% is usually Optimised Battery Charging or heat, not a fault."], source: "Apple Support, on an iPhone that will not charge", opens: .charging),
        Guide(id: "restarts", title: "It restarts by itself", summary: "Tell a software fault from a failing part.", icon: "arrow.clockwise.circle", level: .everyone, minutes: 5, steps: [
            "Connect it and open Restart Reports. Each report says which part or service stopped answering.",
            "The same sensor named again and again points to one part, often a cable or a cheap replacement. Different causes each time point to software.",
            "Update iOS, then note when the restarts happen: while charging, when cold, when using the camera.",
            "Restarts every three minutes or so, starting soon after it boots, usually mean a sensor iOS cannot read. That needs a technician.",
        ], opens: .panics),
        Guide(id: "faceid", title: "Face ID stopped after a repair", summary: "Why it happens and who can fix it.", icon: "faceid", level: .everyone, minutes: 3, steps: [
            "Open Settings, Face ID & Passcode and read the exact message.",
            "Open Settings, General, About and look at Parts and Service History. An unknown or unfinished part shows there.",
            "The Face ID parts are matched to the phone at the factory. Only Apple, an authorised provider or Self Service Repair can finish a replacement.",
            "Take it back to whoever did the repair, with that message.",
        ], source: "Apple Support, on parts and service history", opens: .trueDepth),
        Guide(id: "lifting", title: "The screen is lifting", summary: "Often a swollen battery, which needs care.", icon: "rectangle.portrait.topthird.inset.filled", level: .careful, minutes: 2, steps: [
            "Stop charging and stop using the phone.",
            "Do not press the screen back down. A swollen battery can be damaged by pressure.",
            "Keep it away from heat and from anything that burns.",
            "Take it to Apple or a repair shop and say the screen is lifting.",
        ]),
        Guide(id: "notfound", title: "FlynnTools cannot see my iPhone", summary: "A checklist that fixes nearly every case.", icon: "questionmark.circle", level: .everyone, minutes: 3, steps: [
            "Is the iPhone unlocked? It must be unlocked the first time, and after a restart.",
            "Did it ask \u{201C}Trust This Computer?\u{201D} and did you tap Trust? If you tapped Don't Trust, reset it: Settings, General, Transfer or Reset iPhone, Reset, Reset Location & Privacy.",
            "Try a different cable and port. Data cables matter.",
            "Restart the iPhone and the Mac.",
            "Can Finder see it? If not, it is the cable, the port or the Mac.",
            "Still stuck? The bottom bar of FlynnTools says whether the device helper is running.",
        ]),
    ]
}
