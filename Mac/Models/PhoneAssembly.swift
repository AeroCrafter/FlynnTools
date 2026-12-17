import SceneKit

/// One removable part of the teardown: where it sits, where it travels to, and what it means.
struct TeardownPart: Identifiable {
    let id: String, name: String
    let role: String, faults: String
    let home: SCNVector3, away: SCNVector3
    /// When in the sequence the part moves, 0 first to 1 last.
    let order: Double
    let section: Section, checks: [String]
    var caution: String? = nil
    let build: (PhoneShape) -> SCNNode
}

struct PhoneFinish: Identifiable, Equatable { var id: String { name }; let name: String, frame: Int, back: Int; var front = 0x010102 }

enum PhoneAssembly {
    /// Frame and back colours, matched by eye to Apple's colour names.
    private static let colours: [String: (Int, Int)] = [
        "Black": (0x2B2D30, 0x2A2C2F), "Space Black": (0x2A2A2C, 0x303033), "Jet Black": (0x0A0A0B, 0x0A0A0B), "Midnight": (0x20262F, 0x232A34), "Graphite": (0x54524F, 0x55544F), "Space Gray": (0x6E7074, 0x5A5C60),
        "White": (0xD9DADB, 0xF1F1EF), "Starlight": (0xE3DCCF, 0xF6F1E8), "Silver": (0xD6D7D9, 0xE6E7E8), "Cloud White": (0xE6E6E4, 0xF2F2F0), "Star White": (0xDEDCD6, 0xEFEDE8),
        "Gold": (0xE2C7A1, 0xEBD3B8), "Light Gold": (0xE6D8BC, 0xF0E7D3), "Rose Gold": (0xE1B5AA, 0xE6BDB3), "(PRODUCT)RED": (0xB3122A, 0xB5142C), "Coral": (0xE8705B, 0xF07F68),
        "Blue": (0xB9C6CE, 0xCFDDE3), "Green": (0xBFC9B5, 0xD2DCC8), "Yellow": (0xD8CFA6, 0xEBE3C3), "Pink": (0xDBBFBF, 0xEBD3D3), "Soft Pink": (0xDFC8C8, 0xEFDADA), "Purple": (0xC9BED6, 0xD9D0E4),
        "Midnight Green": (0x4A5750, 0x4E5851), "Pacific Blue": (0x3C5566, 0x2F4A5B), "Sierra Blue": (0x9BB2C8, 0xA5BBCF), "Alpine Green": (0x56654F, 0x58684F), "Deep Purple": (0x594F63, 0x5A5065),
        "Teal": (0x9FC4C2, 0xB2D3D1), "Ultramarine": (0x8290D6, 0x9AA8EC), "Mist Blue": (0x8FA3BC, 0xA6B8CE), "Sky Blue": (0xC6D8E4, 0xDCE9F1), "Sage": (0x98A488, 0xAAB69A), "Lavender": (0xC3B7D3, 0xD4C9E2),
        "Black Titanium": (0x3B3B3D, 0x2E2E30), "White Titanium": (0xD2CFC9, 0xEDEBE6), "Natural Titanium": (0xB3ABA0, 0xB9B2A8), "Blue Titanium": (0x4A5261, 0x3E4757), "Desert Titanium": (0xC2A58F, 0xD6BDA8),
        "Cosmic Orange": (0xE0712F, 0xE57C3B), "Deep Blue": (0x2F3B57, 0x313F5E), "Glacier": (0xB7CBD6, 0xC6D8E1), "Burgundy": (0x5C1F2C, 0x642533), "Night Sky": (0x232B3D, 0x273048)]
    /// Where one colour name was used for two quite different shades.
    private static let shades: [String: [String: (Int, Int)]] = [
        "iPhone XR": ["Blue": (0x3E8FC6, 0x4A9FD8), "Yellow": (0xE9C546, 0xF2D25A)], "iPhone 11": ["Green": (0xA6D8C6, 0xB5E3D2), "Purple": (0xC9C1DC, 0xD6CFE6), "Yellow": (0xEBD66E, 0xFAE488)],
        "iPhone 12": ["Blue": (0x1F4566, 0x1E4A70), "Green": (0xCDE3CD, 0xDBEFD9), "Purple": (0xB5AED6, 0xBDB6DE)], "iPhone 13": ["Blue": (0x2B5C7D, 0x2C6488), "Green": (0x37482F, 0x3B4D33), "Pink": (0xF0D5CF, 0xFADFD9)],
        "iPhone 14": ["Blue": (0x9AB1C4, 0xA9C0D2), "Purple": (0xDCD2E2, 0xE8DFED), "Yellow": (0xEEDD72, 0xFAE97F)], "iPhone 16": ["Pink": (0xE6A3C8, 0xF2B4D6)]]
    static func finishes(_ m: PhoneSpec) -> [PhoneFinish] {
        let pale: Set = ["Silver", "Gold", "Rose Gold", "White", "Starlight"], whiteFront = m.buttons.contains("Home button") && m.year < 2018
        let family = shades.keys.filter { m.name == $0 || m.name.hasPrefix($0 + " ") }.max { $0.count < $1.count }
        return m.colours.map { c in
            let v = family.flatMap { shades[$0]?[c] } ?? colours[c] ?? (0x8A8C90, 0x8A8C90)
            return PhoneFinish(name: c, frame: v.0, back: v.1, front: whiteFront && pale.contains(c) ? 0xE9E9E7 : 0x010102)
        }
    }

    static func parts(_ m: PhoneShape) -> [TeardownPart] {
        if m.spec.folds { return folding(m) }
        let d = m.d / 2, x = m.w / 2, y = m.h / 2, s = m.spec, k = m.deep, boardTall = (m.h - 79.6) / 68, home = m.face == .home
        let c = m.housing, cellW = m.w - 28.6, cellH = m.h - 63.6, cellY: CGFloat = -8, tucked = ["iPhone X", "iPhone XS", "iPhone XS Max", "iPhone 11 Pro", "iPhone 11 Pro Max"].contains(m.name) || (s.rear.contains { $0.contains("Telephoto") } && s.year >= 2021)
        let lensDeep = min(k, (m.d + m.bump - 1.3) / 8.4)      // camera modules fill the space from the display to the lens glass
        func thin(_ n: SCNNode, _ sy: CGFloat = 1, z: CGFloat? = nil) -> SCNNode { let o = SCNNode(); o.name = n.name; n.scale = SCNVector3(1, sy, z ?? k); o.addChildNode(n); return o }
        var p: [TeardownPart] = [
            .init(id: "display", name: "Display", role: (s.oled ? "OLED panel" : "LCD panel with a backlight") + ", touch layer and cover glass, sealed to the frame with adhesive.", faults: "Dead or tinted pixels, lines, flicker, missed touches, lifted edges, lost auto-brightness or True Tone after a swap.",
                  home: SCNVector3(0, 0, d - 0.8), away: SCNVector3(0, 0, 104), order: 0, section: .display, checks: ["TCH-001", "TCH-002", "DSP-001"], caution: s.water == nil ? nil : "The seal is broken when the display is lifted. Water resistance cannot be assumed afterwards.") { $0.display() },
            .init(id: "frame", name: "Frame and buttons", role: "Metal side band, buttons, antennas, speaker and microphone openings.", faults: "Bent frame, stuck buttons, blocked openings, weak signal after impact.",
                  home: SCNVector3(0, 0, 0), away: SCNVector3(0, 0, 0), order: 0.5, section: .manual, checks: ["BTN-001"]) { $0.enclosure() },
            .init(id: "back", name: m.cameras == .plateau || m.cameras == .bar ? "Back and camera plateau" : m.glassBack ? "Back glass" : "Aluminium back", role: m.glassBack ? "Rear cover with the camera housing, lens covers and flash window." : "Rear shell with the antenna lines, lens cover and flash window. On a real phone it is one piece with the frame.", faults: m.glassBack ? "Cracks, a loose lens cover, dust or moisture under a lens\(s.wireless == nil ? "" : ", weak wireless charging")." : "Bends, dents, a scratched lens cover, dust under the lens.",
                  home: SCNVector3(0, 0, -d + 0.42), away: SCNVector3(0, 0, -104), order: 0.1, section: .camera, checks: []) { $0.backGlass() }]
        if home || m.small {
            p.append(.init(id: "frontcam", name: "Front camera and ear speaker", role: "Selfie camera, light and proximity sensors, and the speaker you hold to your ear.", faults: "Blurred selfies, a screen that stays on during calls, quiet calls.",
                  home: SCNVector3(0, y - 7.6, 0.6), away: SCNVector3(0, 10, 66), order: 0.16, section: .camera, checks: ["CAM-004", "SEN-001", "AUD-003"]) { _ in thin(ClaudeParts.frontCamera()) })
            p.append(.init(id: "touchid", name: "Home button and Touch ID", role: "Fingerprint sensor and \(s.year >= 2016 && !m.small ? "a solid button that clicks through the Taptic Engine" : "a button that really moves").", faults: "Touch ID unavailable, a button that does nothing or repeats.",
                  home: SCNVector3(0, -(m.h - 1.5 + s.screen[1]) / 4, 0.7), away: SCNVector3(0, -10, 60), order: 0.14, section: .trueDepth, checks: ["FID-001", "BTN-001"], caution: "Touch ID is paired to the phone. A replacement button does not bring the fingerprint reader back unless Apple pairs it.") { _ in thin(ClaudeParts.homeButton()) })
        } else {
            p.append(.init(id: "truedepth", name: "TrueDepth camera", role: "Front camera, infrared camera, dot projector and flood illuminator on one bracket.", faults: "Face ID unavailable, blurred or tilted selfies, dust behind the glass.",
                  home: SCNVector3(0, y - 7.3, 1.0 * k), away: SCNVector3(0, 10, 66), order: 0.16, section: .trueDepth, checks: ["CAM-004", "FID-001", "FID-002", "FID-003", "AUD-003"], caution: "Parts of Face ID are paired to the phone. A replacement may not restore it.") { _ in thin(ClaudeParts.trueDepth()) })
        }
        if s.jack { p.append(.init(id: "jack", name: "Headphone jack", role: "3.5 mm socket. Apple removed it from the iPhone 7 on.", faults: "One silent ear, crackle, or a phone stuck in headphone mode from lint.", home: SCNVector3(-x + 13.2, -y + 8.4, 0), away: SCNVector3(-10, -40, 14), order: 0.56, section: .audio, checks: []) { _ in thin(ClaudeParts.jack()) }) }
        if s.lidar { p.append(.init(id: "lidar", name: "LiDAR scanner", role: "Measures distance with infrared light, for focus in the dark and 3D scanning.", faults: "Slow focus in the dark, Measure app errors.",
                  home: SCNVector3(m.cameras == .plateau ? -x + 13 : -(c.x + 9), c.y - (m.cameras == .plateau ? 10.5 : 11.6), -d + 0.9), away: SCNVector3(m.cameras == .plateau ? -14 : 24, 12, -46), order: 0.32, section: .camera, checks: []) { _ in ClaudeParts.lidar() }) }
        if s.year >= 2025, m.cameras == .plateau { p.append(.init(id: "vapor", name: "Vapour chamber", role: "Sealed metal plate with a drop of water inside that carries heat away from the processor.", faults: "Heat and slowdowns after a drop or a repair that bent it.", home: SCNVector3(7, -4, -1.35), away: SCNVector3(44, -10, -14), order: 0.6, section: .performance, checks: []) { _ in ClaudeParts.vapour(m.w * 0.55, m.h * 0.5) }) }
        p += [
            .init(id: "battery", name: "Battery", role: "Lithium-ion cell with its own protection board\(s.name.hasPrefix("iPhone 16") || s.year >= 2025 ? "" : ", held by pull-tab adhesive").", faults: "Short runtime, shutdowns under load, heat, swelling that lifts the display.",
                  home: SCNVector3(-x + cellW / 2 + 3.1, cellY, 0.6 * k), away: SCNVector3(-26, -4, 42), order: 0.4, section: .battery, checks: ["BAT-001", "BAT-002", "BAT-003", "BAT-004", "BAT-005", "BAT-006", "BAT-007", "BAT-008", "BAT-009", "BAT-010"], caution: "Never bend, pierce or heat the cell. If it is swollen, stop charging and take it to a technician.") { _ in thin(ClaudeParts.battery(w: cellW, h: cellH, foot: tucked ? 22 : 0)) },
            .init(id: "board", name: "Logic board", role: "Processor, storage, modem and power management\(s.year >= 2017 && !home && s.name != "iPhone XR" && s.name != "iPhone 11" ? " on two stacked boards" : "").", faults: "No power, boot loops, restarts, lost signal, overheating.",
                  home: SCNVector3(x - 13.4, tucked ? y - 38.3 - 35 * boardTall * 0.72 : y - 38.3 - 35 * boardTall, 0.2 * k), away: SCNVector3(30, 2, 34), order: 0.46, section: .performance, checks: ["STO-001", "STO-002", "SYS-001", "STO-003", "DEV-001", "DEV-003", "SEN-001", "SEN-002", "SEN-003", "SEN-004", "WIF-001", "BLU-001"]) { _ in thin(ClaudeParts.logicBoard(), tucked ? boardTall * 0.72 : boardTall) },
            .init(id: "camera", name: m.lenses.count == 1 ? "Rear camera" : "Rear cameras", role: "\(m.lenses.map { $0.name.replacingOccurrences(of: " camera", with: "") }.joined(separator: ", ")) on one bracket, with \(m.lenses.count == 1 ? "its own flex" : "their own flexes").", faults: "Will not focus, shake, rattling, spots, one lens softer than the other.",
                  home: SCNVector3(-c.x, c.y, m.name == "iPhone 15" ? -0.45 : -(d + m.bump - 5.05 * lensDeep)), away: SCNVector3(8, 26, -40), order: 0.34, section: .camera, checks: ["CAM-001"] + (s.rear.contains { $0.contains("Ultra Wide") } ? ["CAM-002"] : []) + (s.rear.contains { $0.contains("Telephoto") } ? ["CAM-003"] : []) + ["CAM-005", "AUD-004"]) { _ in m.name == "iPhone 15" ? ClaudeRearCamera().make() : thin(ClaudeRearCamera().make(m.lenses.map { .init(x: $0.x - c.x, y: $0.y - c.y, r: $0.r, name: $0.name) }), z: lensDeep) },
            .init(id: "taptic", name: s.year == 2014 || m.small ? "Vibration motor" : "Taptic Engine", role: s.year == 2014 || m.small ? "Small motor that shakes the phone for calls and alerts." : "Linear actuator that produces every vibration and button-like click.", faults: "Weak, buzzing or missing vibration, rattling after a repair.",
                  home: SCNVector3(s.jack ? -x + (m.small ? 11.5 : s.year == 2014 ? 14 : 17.6) : -x + 19, -y + (s.jack ? 21 : 14.4), 0.3 * k), away: SCNVector3(-16, -24, 40), order: 0.28, section: .haptics, checks: ["HAP-001"]) { _ in s.year == 2014 || m.small ? thin(ClaudeParts.motor()) : thin(ClaudeParts.taptic()) },
            .init(id: "speaker", name: "Loudspeaker", role: "Bottom speaker in a sealed acoustic chamber.", faults: "Quiet, crackling or one-sided sound, blocked mesh.",
                  home: SCNVector3(x - 15.4, -y + 14.6, 0.2 * k), away: SCNVector3(18, -24, 40), order: 0.24, section: .audio, checks: ["AUD-001"]) { _ in thin(ClaudeParts.speaker()) },
            .init(id: "usbc", name: "\(s.port) port", role: "Charging and data port, sharing a flex with the bottom microphones.", faults: "Loose plug, slow or dropped charging, no data, muffled calls.",
                  home: SCNVector3(0, -y + 4.2, 0), away: SCNVector3(0, -40, 14), order: 0.56, section: .charging, checks: ["CHG-001", "CHG-002", "CHG-003", "CON-001", "CHG-004", "AUD-002"]) { _ in thin(s.port == "USB-C" ? ClaudeParts.usbC() : ClaudeParts.lightning()) },
            .init(id: "sim", name: "SIM reader and tray", role: s.sim.contains("only in some") ? "Reads a physical SIM. Phones sold in the US and some other countries have none." : "Reads a physical SIM.", faults: "No SIM detected, a stuck or bent tray.",
                  home: SCNVector3(-x + 12.4, y - 26.2, 0.3 * k), away: SCNVector3(-40, 14, 30), order: 0.5, section: .connectivity, checks: ["CEL-001", "CEL-002", "CEL-003"]) { _ in thin(ClaudeParts.sim()) },
            .init(id: "midplate", name: "Midframe plate", role: "Structural plate that carries the parts and spreads heat.", faults: "Bends, missing screws or standoffs after a repair.",
                  home: SCNVector3(0, 0, -1.9 * k), away: SCNVector3(0, 0, -26), order: 0.62, section: .repair, checks: []) { $0.midplate() },
            .init(id: "magsafe", name: s.magsafe ? "MagSafe coil" : "Wireless charging coil", role: s.magsafe ? "Charging coil inside a ring of alignment magnets." : "Copper coil that charges the phone from a Qi pad.", faults: "No wireless charging, \(s.magsafe ? "weak hold, " : "")heat while charging.",
                  home: SCNVector3(0, m.cameras == .plateau || m.cameras == .bar ? -8 : 6, -2.7 - (d - 3.9)), away: SCNVector3(0, -8, -66), order: 0.2, section: .charging, checks: ["CHG-001"]) { _ in ClaudeParts.magSafe(magnets: s.magsafe) },
            .init(id: "screws", name: "Bottom screws", role: "Two pentalobe screws, the first thing out in a repair.", faults: "Stripped, missing or mismatched heads are a sign of an earlier repair.",
                  home: SCNVector3(0, -m.h / 2, 0), away: SCNVector3(0, -22, 0), order: 0, section: .repair, checks: []) { _ in
                let n = SCNNode(); for s: CGFloat in [-1, 1] { let h = SCNNode(); h.position.x = s * 7.2; h.eulerAngles.x = .pi / 2; n.addChildNode(h); Kit.screw(0.75, x: 0, y: 0, z: 0.06, length: 5.4, in: h) }; return n }]
        if s.wireless == nil { p.removeAll { $0.id == "magsafe" } }
        if s.sim == "eSIM only" { p.removeAll { $0.id == "sim" } }
        if !m.glassBack { p.removeAll { $0.id == "midplate" } }        // the aluminium back does this job
        return p
    }
}
