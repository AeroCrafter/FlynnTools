import Foundation

/// Every page in the app, grouped the way the sidebar shows them.
enum Section: String, CaseIterable, Identifiable, Codable {
    case overview, checkup, information, explorer, models, commands, automated, manual
    case teardown, repair, intelligence, reports, history
    case camera, trueDepth, sensors, battery, charging, display, touch, audio, haptics, performance, connectivity, location, software, monitoring
    case rescue, panics, log, jailbreak
    case blobs
    case toolbox, themes, settings
    var id: String { rawValue }
    static let groups: [(String, [Section])] = [
        ("Phone", [.overview, .checkup, .information, .explorer, .models, .commands]),
        ("Inspect", [.automated, .manual, .intelligence, .monitoring]),
        ("Repair", [.teardown, .repair, .reports, .history]),
        ("Tools", [.rescue, .panics, .log, .blobs, .jailbreak]),
        ("Labs", [.battery, .charging, .camera, .trueDepth, .display, .touch, .audio, .haptics, .sensors, .performance, .connectivity, .location, .software]),
        ("FlynnTools", [.toolbox, .themes, .settings])]
    var title: String {
        switch self {
        case .overview: "Overview"; case .checkup: "Phone Checkup"; case .information: "Device Information"; case .explorer: "Device Explorer"; case .models: "iPhone Models"; case .commands: "Command Centre"
        case .automated: "Automated Diagnostics"; case .manual: "Manual Diagnostics"; case .teardown: "Teardown"; case .repair: "Repair Centre"; case .intelligence: "Diagnostic Intelligence"
        case .reports: "Reports"; case .history: "History"; case .camera: "Camera Lab"; case .trueDepth: "TrueDepth Lab"; case .sensors: "Sensor Lab"; case .battery: "Battery Lab"
        case .charging: "Charging Lab"; case .display: "Display Lab"; case .touch: "Touchscreen Lab"; case .audio: "Audio Lab"; case .haptics: "Haptic Lab"; case .performance: "Performance Lab"
        case .connectivity: "Connectivity Lab"; case .location: "Location Lab"; case .software: "Software Health"; case .monitoring: "Live Monitoring"; case .rescue: "Photo Rescue"; case .panics: "Restart Reports"; case .log: "System Log"; case .jailbreak: "Jailbreak"; case .blobs: "SHSH Blobs"; case .toolbox: "Toolbox"; case .themes: "Themes"; case .settings: "Settings" }
    }
    var icon: String {
        switch self {
        case .overview: "gauge.with.dots.needle.50percent"; case .checkup: "shippingbox"; case .information: "info.circle"; case .explorer: "square.grid.3x3"; case .models: "iphone"; case .commands: "terminal"
        case .automated: "bolt.badge.checkmark"; case .manual: "hand.tap"; case .teardown: "square.3.layers.3d.down.right"; case .repair: "wrench.and.screwdriver"; case .intelligence: "brain"
        case .reports: "doc.richtext"; case .history: "clock.arrow.circlepath"; case .camera: "camera"; case .trueDepth: "faceid"; case .sensors: "gyroscope"; case .battery: "battery.75percent"
        case .charging: "powerplug"; case .display: "sun.max"; case .touch: "hand.draw"; case .audio: "waveform"; case .haptics: "iphone.radiowaves.left.and.right"; case .performance: "cpu"
        case .connectivity: "wifi"; case .location: "location"; case .software: "checkmark.shield"; case .monitoring: "waveform.path.ecg"; case .rescue: "photo.on.rectangle.angled"; case .panics: "arrow.clockwise.circle"; case .log: "text.alignleft"; case .jailbreak: "lock.open"; case .blobs: "signature"; case .toolbox: "shippingbox.and.arrow.backward"; case .themes: "paintpalette"; case .settings: "gearshape" }
    }
}
