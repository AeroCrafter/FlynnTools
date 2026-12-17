import SwiftUI
import Observation

struct FTTheme: Codable, Identifiable, Equatable {
    enum GraphStyle: String, Codable, CaseIterable { case line, area, step }
    enum Face: String, Codable, CaseIterable {
        case standard, rounded, serif, mono
        var design: Font.Design { switch self { case .standard: .default; case .rounded: .rounded; case .serif: .serif; case .mono: .monospaced } }
    }
    var id = UUID()
    var name: String
    var note = ""
    var dark = true
    var background: Int, panel: Int, line: Int, text: Int, dim: Int
    var accent: Int, accent2: Int, good: Int, warn: Int, bad: Int
    var radius: Double = 8
    var face: Face = .standard
    var textScale: Double = 1
    var panelOpacity: Double = 1
    var glass = false
    var motion: Double = 1            // 0 turns animation off
    var graph: GraphStyle = .area
    var widgetScale: Double = 1
    var sidebarTint = false
    var backgroundImage: String? = nil
    var builtIn = true

    static func color(_ v: Int) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 255)/255, green: Double((v >> 8) & 255)/255, blue: Double(v & 255)/255)
    }
    var cBackground: Color { Self.color(background) }
    var cPanel: Color { Self.color(panel).opacity(panelOpacity) }
    var cLine: Color { Self.color(line) }
    var cText: Color { Self.color(text) }
    var cDim: Color { Self.color(dim) }
    var cAccent: Color { Self.color(accent) }
    var cAccent2: Color { Self.color(accent2) }
    var cGood: Color { Self.color(good) }
    var cWarn: Color { Self.color(warn) }
    var cBad: Color { Self.color(bad) }

    func font(_ size: Double, _ weight: Font.Weight = .regular) -> Font { .system(size: size * textScale, weight: weight, design: face.design) }
    func digits(_ size: Double, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size * textScale, weight: weight, design: face == .mono ? .monospaced : face.design).monospacedDigit()
    }

    /// WCAG contrast ratio, used by the editor to warn about unreadable combinations.
    static func contrast(_ a: Int, _ b: Int) -> Double {
        func lum(_ v: Int) -> Double {
            func c(_ s: Int) -> Double { let x = Double((v >> s) & 255) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            return 0.2126 * c(16) + 0.7152 * c(8) + 0.0722 * c(0)
        }
        let x = lum(a), y = lum(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static func fixed(_ n: Int) -> UUID { UUID(uuidString: String(format: "F1A7F1A7-0000-4000-8000-%012d", n))! }

    static let presets: [FTTheme] = [
        .init(id: fixed(1), name: "Midnight", note: "OLED black and electric blue", background: 0x000000, panel: 0x0B0E14, line: 0x1D2430, text: 0xEEF3FB, dim: 0x8D99AC, accent: 0x3D8BFF, accent2: 0x7C5CFF, good: 0x3ECF8E, warn: 0xF2B53C, bad: 0xFF5D5D),
        .init(id: fixed(2), name: "Carbon", note: "Matte black and orange", background: 0x121212, panel: 0x1B1B1B, line: 0x303030, text: 0xF2EFEA, dim: 0x9D978E, accent: 0xFF8A2A, accent2: 0xE0B089, good: 0x6CC57A, warn: 0xFFC247, bad: 0xFF5A48, radius: 4),
        .init(id: fixed(3), name: "Arctic", note: "White, silver and ice blue", dark: false, background: 0xEEF2F6, panel: 0xFFFFFF, line: 0xD3DCE5, text: 0x14202C, dim: 0x57677A, accent: 0x0B6FB8, accent2: 0x5C86A8, good: 0x1B7F4D, warn: 0x9A6200, bad: 0xBF2F2F, radius: 10),
        .init(id: fixed(4), name: "Aurora", note: "Purple, blue and green", background: 0x0D0A1A, panel: 0x171230, line: 0x2C2550, text: 0xF0ECFF, dim: 0x9F97C4, accent: 0x49E3B0, accent2: 0xA374FF, good: 0x5BE08C, warn: 0xF5C65A, bad: 0xFF6E8A, radius: 12),
        .init(id: fixed(5), name: "Terminal", note: "Black and technical green", background: 0x020502, panel: 0x071007, line: 0x15331A, text: 0xB9F5C0, dim: 0x62A56D, accent: 0x38E05A, accent2: 0x9BE564, good: 0x38E05A, warn: 0xE5D84A, bad: 0xFF6A55, radius: 0, face: .mono, graph: .step),
        .init(id: fixed(6), name: "Titanium", note: "Metallic grey", background: 0x2A2B2D, panel: 0x36383B, line: 0x4B4E52, text: 0xF4F3F0, dim: 0xB0B1B3, accent: 0xD9C7A8, accent2: 0x9FB4C7, good: 0x8FD19E, warn: 0xF0C36A, bad: 0xFF8877, radius: 7),
        .init(id: fixed(7), name: "Aviation", note: "Instrument-inspired displays", background: 0x0A0D10, panel: 0x12171C, line: 0x2A343D, text: 0xF5F7F2, dim: 0x93A0A8, accent: 0x35D6E8, accent2: 0xE64DD8, good: 0x3BE06E, warn: 0xFFB01F, bad: 0xFF4B3E, radius: 3, face: .mono, graph: .line),
        .init(id: fixed(8), name: "Holographic", note: "Cyan and translucent surfaces", background: 0x031218, panel: 0x0A2A35, line: 0x1C5564, text: 0xDDFBFF, dim: 0x7FB9C4, accent: 0x2BE4FF, accent2: 0x8BA6FF, good: 0x52EBB1, warn: 0xFFD166, bad: 0xFF6F91, radius: 14, panelOpacity: 0.55, glass: true),
        .init(id: fixed(9), name: "Sunset", note: "Orange, pink and purple", background: 0x1B0E1E, panel: 0x2A1630, line: 0x4A2850, text: 0xFFF0EA, dim: 0xC9A0B5, accent: 0xFF8552, accent2: 0xF45BA5, good: 0x7FD6A0, warn: 0xFFCB5C, bad: 0xFF5C6C, radius: 12, face: .rounded),
        .init(id: fixed(10), name: "Liquid Glass", note: "Native translucent materials", background: 0x14181F, panel: 0x2A313C, line: 0x424B58, text: 0xF6F8FB, dim: 0xB2BCC9, accent: 0x6DB3FF, accent2: 0xB7C6DA, good: 0x62D79A, warn: 0xF7C757, bad: 0xFF7A73, radius: 18, panelOpacity: 0.35, glass: true),
        .init(id: fixed(11), name: "Emergency", note: "Dark grey and red", background: 0x161314, panel: 0x221C1D, line: 0x41302F, text: 0xFAF0EE, dim: 0xB39C99, accent: 0xFF4438, accent2: 0xFFB199, good: 0x79CE8B, warn: 0xFFC042, bad: 0xFF4438, radius: 4),
        .init(id: fixed(12), name: "Monochrome", note: "Minimal black and white", dark: false, background: 0xFFFFFF, panel: 0xFFFFFF, line: 0x1A1A1A, text: 0x000000, dim: 0x555555, accent: 0x000000, accent2: 0x6A6A6A, good: 0x000000, warn: 0x444444, bad: 0x000000, radius: 0, graph: .line),
        .init(id: fixed(13), name: "Professional", note: "Restrained business interface", dark: false, background: 0xF4F4F2, panel: 0xFCFCFB, line: 0xD9D8D3, text: 0x1F2421, dim: 0x5F6662, accent: 0x1F5A4A, accent2: 0x8A6D3B, good: 0x22703F, warn: 0x8F5B00, bad: 0xA8322B, radius: 6),
        .init(id: fixed(14), name: "High Contrast", note: "Accessibility-focused", background: 0x000000, panel: 0x000000, line: 0xFFFFFF, text: 0xFFFFFF, dim: 0xE6E6E6, accent: 0xFFE600, accent2: 0x00E5FF, good: 0x5CFF8F, warn: 0xFFE600, bad: 0xFF9C9C, radius: 4, textScale: 1.1, motion: 0, graph: .line),
    ]
}

@MainActor @Observable final class ThemeStore {
    private(set) var custom: [FTTheme] = []
    var current: FTTheme { didSet { persist() } }
    var lastError: String?
    var all: [FTTheme] { FTTheme.presets + custom }

    private struct Saved: Codable { var custom: [FTTheme]; var current: FTTheme }
    private let url = FTPaths.support.appendingPathComponent("themes.json")

    init() {
        current = FTTheme.presets[0]
        if let d = try? Data(contentsOf: url) {
            if let s = try? JSONDecoder().decode(Saved.self, from: d) { custom = s.custom; current = s.current }
            else {
                // Keep the unreadable file instead of overwriting the user's themes.
                let kept = url.deletingPathExtension().appendingPathExtension("unreadable.json")
                try? FileManager.default.removeItem(at: kept)
                try? FileManager.default.moveItem(at: url, to: kept)
                lastError = "Saved themes could not be read. The file was kept as \(kept.lastPathComponent)."
            }
        }
    }
    private func persist() {
        do { try JSONEncoder().encode(Saved(custom: custom, current: current)).write(to: url, options: .atomic) }
        catch { lastError = "Themes could not be saved: \(error.localizedDescription)" }
    }
    func select(_ t: FTTheme) { current = t }
    func duplicate(_ t: FTTheme) {
        var c = t; c.id = UUID(); c.builtIn = false
        c.name = uniqueName(t.builtIn ? "Custom \(t.name)" : t.name)
        custom.append(c); current = c
    }
    func update(_ t: FTTheme) {
        guard !t.builtIn, let i = custom.firstIndex(where: { $0.id == t.id }) else { return }
        custom[i] = t; current = t
    }
    func delete(_ t: FTTheme) {
        custom.removeAll { $0.id == t.id }
        current = current.id == t.id ? FTTheme.presets[0] : current
    }
    func export(_ t: FTTheme, to url: URL) throws {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        var copy = t; copy.backgroundImage = nil     // a local path is private and useless elsewhere
        try e.encode(copy).write(to: url, options: .atomic)
    }
    func load(from url: URL) throws {
        var t = try JSONDecoder().decode(FTTheme.self, from: Data(contentsOf: url))
        t.id = UUID(); t.builtIn = false; t.backgroundImage = nil; t.name = uniqueName(t.name)
        t.radius = min(max(t.radius, 0), 28); t.textScale = min(max(t.textScale, 0.85), 1.35)
        t.panelOpacity = min(max(t.panelOpacity, 0.2), 1); t.motion = min(max(t.motion, 0), 2); t.widgetScale = min(max(t.widgetScale, 0.8), 1.4)
        custom.append(t); current = t
    }
    private func uniqueName(_ base: String) -> String {
        var n = base, i = 2
        while all.contains(where: { $0.name == n }) { n = "\(base) \(i)"; i += 1 }
        return n
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = FTTheme.presets[0] }
extension EnvironmentValues { var ft: FTTheme { get { self[ThemeKey.self] } set { self[ThemeKey.self] = newValue } } }

enum FTPaths {
    static let support: URL = {
        // Tests point this at a temporary folder so they never touch real history.
        let test = ProcessInfo.processInfo.environment["FT_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        let base = test ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FlynnTools", isDirectory: true)
        // Readable by this user only: it holds inspection history.
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return base
    }()
}
