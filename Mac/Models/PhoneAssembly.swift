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

struct PhoneFinish: Identifiable, Equatable { var id: String { name }; let name: String, frame: Int, back: Int }

enum PhoneAssembly {
    static func finishes(_ m: PhoneShape) -> [PhoneFinish] {
        switch m.name {
        case "iPhone 15": [.init(name: "Black", frame: 0x2B2D30, back: 0x2A2C2F), .init(name: "Blue", frame: 0xB9C6CE, back: 0xCFDDE3), .init(name: "Green", frame: 0xBFC9B5, back: 0xD2DCC8), .init(name: "Yellow", frame: 0xD8CFA6, back: 0xEBE3C3), .init(name: "Pink", frame: 0xDBBFBF, back: 0xEBD3D3)]
        case "iPhone 17": [.init(name: "Black", frame: 0x26282B, back: 0x1D1F22), .init(name: "White", frame: 0xD9DADB, back: 0xECEDED), .init(name: "Mist blue", frame: 0x8FA3BC, back: 0xA6B8CE), .init(name: "Sage", frame: 0x98A488, back: 0xAAB69A), .init(name: "Lavender", frame: 0xC3B7D3, back: 0xD4C9E2)]
        default: [.init(name: "Graphite (illustrative)", frame: 0x3A3C40, back: 0x2A2C30), .init(name: "Silver (illustrative)", frame: 0xC9CACC, back: 0xDEDFE1)]
        }
    }

    static func parts(_ m: PhoneShape) -> [TeardownPart] {
        let d = m.d / 2
        var p: [TeardownPart] = [
            .init(id: "display", name: "Display", role: "OLED panel, touch layer and cover glass, sealed to the frame with adhesive.", faults: "Dead or tinted pixels, lines, flicker, missed touches, lifted edges, lost auto-brightness or True Tone after a swap.",
                  home: SCNVector3(0, 0, d - 0.8), away: SCNVector3(0, 0, 104), order: 0, section: .display, checks: ["TCH-001", "TCH-002", "DSP-001"], caution: "The seal is broken when the display is lifted. Water resistance cannot be assumed afterwards.") { $0.display() },
            .init(id: "frame", name: "Frame and buttons", role: "Metal side band, buttons, antennas, speaker and microphone openings.", faults: "Bent frame, stuck buttons, blocked openings, weak signal after impact.",
                  home: SCNVector3(0, 0, 0), away: SCNVector3(0, 0, 0), order: 0.5, section: .manual, checks: ["BTN-001"]) { $0.enclosure() },
            .init(id: "back", name: m.name == "iPhone 18 Pro" ? "Back and camera plateau" : "Back glass", role: "Rear cover with the camera housing, lens covers and flash window.", faults: "Cracks, a loose lens cover, dust or moisture under a lens, weak wireless charging.",
                  home: SCNVector3(0, 0, -d + 0.42), away: SCNVector3(0, 0, -104), order: 0.1, section: .camera, checks: []) { $0.backGlass() }]
        guard m.internals else { return p }
        p += [
            .init(id: "truedepth", name: "TrueDepth camera", role: "Front camera, infrared camera, dot projector and flood illuminator on one bracket.", faults: "Face ID unavailable, blurred or tilted selfies, dust behind the glass.",
                  home: SCNVector3(0, 66.5, 1.0), away: SCNVector3(0, 10, 66), order: 0.16, section: .trueDepth, checks: ["CAM-004", "FID-001", "FID-002", "FID-003", "AUD-003"], caution: "Parts of Face ID are paired to the phone. A replacement may not restore it.") { _ in ClaudeParts.trueDepth() },
            .init(id: "battery", name: "Battery", role: "Lithium-ion cell with its own protection board, held by pull-tab adhesive.", faults: "Short runtime, shutdowns under load, heat, swelling that lifts the display.",
                  home: SCNVector3(-11.2, -8, 0.6), away: SCNVector3(-26, -4, 42), order: 0.4, section: .battery, checks: ["BAT-001", "BAT-002", "BAT-003", "BAT-004", "BAT-005", "BAT-006", "BAT-007", "BAT-008", "BAT-009", "BAT-010"], caution: "Never bend, pierce or heat the cell. If it is swollen, stop charging and take it to a technician.") { _ in ClaudeParts.battery() },
            .init(id: "board", name: "Logic board", role: "Processor, storage, modem and power management on two stacked boards.", faults: "No power, boot loops, restarts, lost signal, overheating.",
                  home: SCNVector3(22.4, 0.5, 0.2), away: SCNVector3(30, 2, 34), order: 0.46, section: .performance, checks: ["STO-001", "STO-002", "SYS-001", "STO-003", "DEV-001", "DEV-003", "SEN-001", "SEN-002", "SEN-003", "SEN-004", "WIF-001", "BLU-001"]) { _ in ClaudeParts.logicBoard() },
            .init(id: "camera", name: "Rear cameras", role: "Main and ultra wide modules on one bracket, with their own flexes.", faults: "Will not focus, shake, rattling, spots, one lens softer than the other.",
                  home: SCNVector3(17, 53, -0.45), away: SCNVector3(8, 26, -40), order: 0.34, section: .camera, checks: ["CAM-001", "CAM-002", "CAM-003", "CAM-005", "AUD-004"]) { _ in ClaudeRearCamera().make() },
            .init(id: "taptic", name: "Taptic Engine", role: "Linear actuator that produces every vibration and button-like click.", faults: "Weak, buzzing or missing vibration, rattling after a repair.",
                  home: SCNVector3(-16.8, -59.4, 0.3), away: SCNVector3(-16, -24, 40), order: 0.28, section: .haptics, checks: ["HAP-001"]) { _ in ClaudeParts.taptic() },
            .init(id: "speaker", name: "Loudspeaker", role: "Bottom speaker in a sealed acoustic chamber.", faults: "Quiet, crackling or one-sided sound, blocked mesh.",
                  home: SCNVector3(20.4, -59.2, 0.2), away: SCNVector3(18, -24, 40), order: 0.24, section: .audio, checks: ["AUD-001"]) { _ in ClaudeParts.speaker() },
            .init(id: "usbc", name: "USB-C port", role: "Charging and data port, sharing a flex with the bottom microphones.", faults: "Loose plug, slow or dropped charging, no data, muffled calls.",
                  home: SCNVector3(0, -69.6, 0), away: SCNVector3(0, -40, 14), order: 0.56, section: .charging, checks: ["CHG-001", "CHG-002", "CHG-003", "CON-001", "CHG-004", "AUD-002"]) { _ in ClaudeParts.usbC() },
            .init(id: "sim", name: "SIM reader and tray", role: "Reads a physical SIM. Phones sold in the US have none.", faults: "No SIM detected, a stuck or bent tray.",
                  home: SCNVector3(-23.4, 47.6, 0.3), away: SCNVector3(-40, 14, 30), order: 0.5, section: .connectivity, checks: ["CEL-001", "CEL-002", "CEL-003"]) { _ in ClaudeParts.sim() },
            .init(id: "midplate", name: "Midframe plate", role: "Structural plate that carries the parts and spreads heat.", faults: "Bends, missing screws or standoffs after a repair.",
                  home: SCNVector3(0, 0, -1.9), away: SCNVector3(0, 0, -26), order: 0.62, section: .repair, checks: []) { $0.midplate() },
            .init(id: "magsafe", name: "MagSafe coil", role: "Charging coil inside a ring of alignment magnets.", faults: "No wireless charging, weak hold, heat while charging.",
                  home: SCNVector3(0, 6, -2.7), away: SCNVector3(0, -8, -66), order: 0.2, section: .charging, checks: ["CHG-001"]) { _ in ClaudeParts.magSafe() },
            .init(id: "screws", name: "Bottom screws", role: "Two pentalobe screws, the first thing out in a repair.", faults: "Stripped, missing or mismatched heads are a sign of an earlier repair.",
                  home: SCNVector3(0, -m.h / 2, 0), away: SCNVector3(0, -22, 0), order: 0, section: .repair, checks: []) { _ in
                let n = SCNNode(); for s: CGFloat in [-1, 1] { let h = SCNNode(); h.position.x = s * 7.2; h.eulerAngles.x = .pi / 2; n.addChildNode(h); Kit.screw(0.75, x: 0, y: 0, z: 0.06, length: 5.4, in: h) }; return n }]
        return p
    }
}
