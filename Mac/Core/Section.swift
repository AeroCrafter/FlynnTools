import Foundation

/// Every page in the app. Pages are grouped into hubs, which the top bar shows.
enum Section: String, CaseIterable, Identifiable, Codable {
    case home, information, checkup
    case apps, homeScreen, rescue, files, backup
    case firmware, blobs, recoveryHelp, jailbreak
    case automated, manual, intelligence, monitoring
    case battery, charging, camera, trueDepth, display, touch, audio, haptics, sensors, performance, connectivity, location, software
    case teardown, repair, reports, history
    case log, crashes, panics
    case models, compare
    case guides
    case toolbox, commands, themes, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Device"; case .information: "All Readings"; case .checkup: "Phone Checkup"
        case .apps: "Apps"; case .homeScreen: "Home Screen"; case .rescue: "Photos"; case .files: "Files"; case .backup: "Backup"
        case .firmware: "iOS & Firmware"; case .blobs: "SHSH Blobs"; case .recoveryHelp: "Recovery & DFU"; case .jailbreak: "Jailbreak"
        case .automated: "Automated"; case .manual: "Manual"; case .intelligence: "Findings"; case .monitoring: "Live Monitor"
        case .battery: "Battery"; case .charging: "Charging"; case .camera: "Camera"; case .trueDepth: "Face ID"; case .display: "Display"; case .touch: "Touch"
        case .audio: "Audio"; case .haptics: "Haptics"; case .sensors: "Sensors"; case .performance: "Performance"; case .connectivity: "Connectivity"; case .location: "Location"; case .software: "Software Health"
        case .teardown: "Teardown"; case .repair: "Repair Centre"; case .reports: "Reports"; case .history: "History"
        case .log: "Live Log"; case .crashes: "Crash Reports"; case .panics: "Restart Reports"
        case .models: "Every iPhone"; case .compare: "Compare"
        case .guides: "Guides"
        case .toolbox: "Toolbox"; case .commands: "Command Centre"; case .themes: "Themes"; case .settings: "Settings"
        }
    }
    var icon: String {
        switch self {
        case .home: "iphone.gen3"; case .information: "list.bullet.rectangle"; case .checkup: "shippingbox"
        case .apps: "square.grid.2x2"; case .homeScreen: "apps.iphone"; case .rescue: "photo.on.rectangle.angled"; case .files: "folder"; case .backup: "externaldrive.badge.timemachine"
        case .firmware: "arrow.down.circle"; case .blobs: "signature"; case .recoveryHelp: "lifepreserver"; case .jailbreak: "lock.open"
        case .automated: "bolt.badge.checkmark"; case .manual: "hand.tap"; case .intelligence: "brain"; case .monitoring: "waveform.path.ecg"
        case .battery: "battery.75percent"; case .charging: "powerplug"; case .camera: "camera"; case .trueDepth: "faceid"; case .display: "sun.max"; case .touch: "hand.draw"
        case .audio: "waveform"; case .haptics: "iphone.radiowaves.left.and.right"; case .sensors: "gyroscope"; case .performance: "cpu"; case .connectivity: "wifi"; case .location: "location"; case .software: "checkmark.shield"
        case .teardown: "square.3.layers.3d.down.right"; case .repair: "wrench.and.screwdriver"; case .reports: "doc.richtext"; case .history: "clock.arrow.circlepath"
        case .log: "text.alignleft"; case .crashes: "exclamationmark.bubble"; case .panics: "arrow.clockwise.circle"
        case .models: "iphone"; case .compare: "rectangle.split.2x1"
        case .guides: "book"
        case .toolbox: "shippingbox.and.arrow.backward"; case .commands: "terminal"; case .themes: "paintpalette"; case .settings: "gearshape"
        }
    }
    var hub: Hub { Hub.allCases.first { $0.sections.contains(self) } ?? .home }
}

/// The top bar. Each hub opens on its first page and keeps the others as tabs underneath.
enum Hub: String, CaseIterable, Identifiable {
    case home, apps, files, backup, firmware, diagnostics, repair, logs, models, guides, toolbox
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "Device"; case .apps: "Apps"; case .files: "Files"; case .backup: "Backup"; case .firmware: "Firmware"; case .diagnostics: "Diagnostics"
        case .repair: "Repair"; case .logs: "Logs"; case .models: "Models"; case .guides: "Guides"; case .toolbox: "Toolbox"
        }
    }
    var icon: String {
        switch self {
        case .home: "iphone.gen3"; case .apps: "square.grid.2x2.fill"; case .files: "folder.fill"; case .backup: "externaldrive.fill.badge.timemachine"
        case .firmware: "arrow.down.circle.fill"; case .diagnostics: "stethoscope"; case .repair: "wrench.and.screwdriver.fill"; case .logs: "text.alignleft"
        case .models: "square.stack.3d.up.fill"; case .guides: "book.fill"; case .toolbox: "shippingbox.fill"
        }
    }
    var sections: [Section] {
        switch self {
        case .home: [.home, .information, .checkup]
        case .apps: [.apps, .homeScreen]
        case .files: [.rescue, .files]
        case .backup: [.backup]
        case .firmware: [.firmware, .blobs, .recoveryHelp, .jailbreak]
        case .diagnostics: [.automated, .manual, .intelligence, .monitoring, .battery, .charging, .camera, .trueDepth, .display, .touch, .audio, .haptics, .sensors, .performance, .connectivity, .location, .software]
        case .repair: [.repair, .teardown, .reports, .history]
        case .logs: [.log, .crashes, .panics]
        case .models: [.models, .compare]
        case .guides: [.guides]
        case .toolbox: [.toolbox, .commands, .themes, .settings]
        }
    }
    /// A one-line description for the home screen and the command palette.
    var blurb: String {
        switch self {
        case .home: "Everything about the connected iPhone on one page"
        case .apps: "Installed apps, their sizes, and the Home Screen with real icons"
        case .files: "Copy photos and videos to this Mac safely"
        case .backup: "Back up to this Mac and see the backups you have"
        case .firmware: "What Apple signs, iOS downloads, blobs and recovery"
        case .diagnostics: "Automatic and guided checks for every part"
        case .repair: "Teardown, repair checks, reports and history"
        case .logs: "Live log, crash reports and restart reports"
        case .models: "Every iPhone from the 6 onward, in detail"
        case .guides: "Step-by-step help for the things people get stuck on"
        case .toolbox: "Photo converter, ringtone maker, commands, themes and settings"
        }
    }
}
