import SceneKit

/// iPhone Duo, drawn opened flat with the inside screen facing +Z. The outside follows Apple's sizes.
/// Apple states two batteries, a titanium body, Touch ID in the side button and two rear cameras. The hinge and the layout inside are drawn by eye.
extension PhoneAssembly {
    /// Width and height opened flat, in mm.
    static let foldingOpen: (w: CGFloat, h: CGFloat) = (164.6, 117.8)
    static func folding(_ m: PhoneShape) -> [TeardownPart] {
        let w: CGFloat = foldingOpen.w, h: CGFloat = foldingOpen.h, d: CGFloat = 5.2, half = w / 2, r: CGFloat = 10.5, k: CGFloat = 0.52
        let metal = Mat.pbr(m.frame, metal: 0.92, rough: 0.36)
        func leaf(_ s: CGFloat, _ inset: CGFloat) -> NSBezierPath { Kit.squircle(half - 1.2 - inset * 2, h - inset * 2, max(r - inset, 2), cx: s * (half / 2 + 0.4)) }
        func thin(_ n: SCNNode, turn: CGFloat = 0) -> SCNNode { let o = SCNNode(); o.name = n.name; n.scale = SCNVector3(1, 1, k); if turn != 0 { n.eulerAngles.z = turn }; o.addChildNode(n); return o }
        func glass(_ n: SCNNode, _ path: NSBezierPath, _ pw: CGFloat, _ ph: CGFloat, _ text: String) {
            Kit.extrude(path, 0.5, chamfer: 0.15, Mat.pbr(0x010102, metal: 0, rough: 0.5), name: "Cover", in: n)
            let img = Tex.draw(1200, Int(1200 * ph / pw)) { c in
                let z = CGSize(width: 1200, height: 1200 * ph / pw); NSBezierPath(roundedRect: NSRect(origin: .zero, size: z), xRadius: 70, yRadius: 70).addClip()
                c.drawLinearGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [Mat.color(0x07142A).cgColor, Mat.color(0x1C4E7C).cgColor, Mat.color(0xD98A4E).cgColor] as CFArray, locations: [0, 0.6, 1])!, start: .zero, end: CGPoint(x: z.width, y: z.height), options: [])
                let s = text as NSString, f = NSFont.systemFont(ofSize: 84, weight: .semibold), q = s.size(withAttributes: [.font: f]); s.draw(at: NSPoint(x: (z.width - q.width)/2, y: z.height * 0.74), withAttributes: [.font: f, .foregroundColor: NSColor.white])
            }
            let p = SCNPlane(width: pw, height: ph), mat = SCNMaterial(); mat.lightingModel = .constant; mat.diffuse.contents = img; mat.diffuse.mipFilter = .linear; p.materials = [mat]; let s = SCNNode(geometry: p); s.name = "Screen"; s.position.z = 0.27; n.addChildNode(s)
        }
        func cell(_ id: String, _ name: String, _ s: CGFloat) -> TeardownPart {
            .init(id: id, name: name, role: "One of two lithium-ion cells, one in each half.", faults: "Short runtime, shutdowns under load, heat, swelling that lifts the screen.", home: SCNVector3(s * 43, s > 0 ? -16 : -8, 0.2), away: SCNVector3(s * 26, -10, 46), order: 0.4, section: .battery, checks: ["BAT-001", "BAT-002", "BAT-003", "BAT-004", "BAT-005", "BAT-006"], caution: "Never bend, pierce or heat a cell. If it is swollen, stop charging and take it to a repair shop.") { _ in thin(ClaudeParts.battery(w: 56, h: s > 0 ? 58 : 76)) }
        }
        return [
            .init(id: "display", name: "Inside display", role: "7.6-inch folding OLED panel.", faults: "A deepening crease, dead lines at the fold, lifting at the edges, missed touches.", home: SCNVector3(0, 0, d/2 - 0.5), away: SCNVector3(0, 0, 96), order: 0, section: .display, checks: ["TCH-001", "TCH-002", "DSP-001"], caution: "A folding panel is much softer than glass. Do not press on the crease or peel off its top layer.") { _ in
                let n = SCNNode(); n.name = "Inside display"; glass(n, Kit.squircle(w - 2.6, h - 2.6, r - 1.2), 157.7, 110.9, "FlynnTools"); Kit.extrude(Kit.squircle(w - 6, h - 6, 8), 0.3, Mat.pbr(0x202225, metal: 0.7, rough: 0.42), z: -0.4, name: "Panel back", in: n)
                for i in 0..<26 { Kit.box(0.25, h - 14, 0.08, Mat.darkSteel, x: -4.4 + CGFloat(i) * 0.35, z: -0.57, r: 0.02, in: n) }; return n },
            .init(id: "frame", name: "Frames and buttons", role: "Titanium frame in two halves, with Touch ID in the side button.", faults: "Bent halves, stuck buttons, Touch ID unavailable.", home: SCNVector3(0, 0, 0), away: SCNVector3(0, 0, 0), order: 0.5, section: .manual, checks: ["BTN-001", "FID-001"]) { _ in
                let n = SCNNode(); n.name = "Frames"; for s: CGFloat in [-1, 1] { Kit.extrude(Kit.cut(leaf(s, 0), [leaf(s, 1.7)]), d - 1.2, chamfer: 0.6, metal, name: "Half", in: n) }
                func button(_ y: CGFloat, _ len: CGFloat, _ name: String) { let b = SCNNode(); b.name = name; b.position = SCNVector3(half, y, 0); b.eulerAngles.y = .pi/2; n.addChildNode(b); Kit.extrude(Kit.roundedRect(2.5, len, 1.25), 0.8, chamfer: 0.25, metal, in: b) }
                button(12, 17, "Side button with Touch ID"); button(-30, 14, "Camera Control"); button(40, 9, "Volume up"); button(29, 9, "Volume down"); return n },
            .init(id: "hinge", name: "Hinge", role: "Lets the halves fold while keeping the screen in a gentle curve.", faults: "Grinding, a gap when shut, halves that do not line up, grit under the screen.", home: SCNVector3(0, 0, -0.5), away: SCNVector3(0, 0, -40), order: 0.5, section: .repair, checks: [], caution: "Keep sand and dust away. Stop folding it if it grinds or catches.") { _ in
                let n = SCNNode(); n.name = "Hinge"; Kit.box(9.4, h - 8, 0.5, Mat.steel, z: -1.2, r: 0.2, in: n)
                for i in 0..<9 { let y = -h/2 + 12 + CGFloat(i) * 11.7; for s: CGFloat in [-1, 1] { Kit.box(6.6, 4.4, 1.3, Mat.darkSteel, x: s * 3.4, y: y + s * 2.4, r: 0.3, in: n); Kit.screw(0.8, x: s * 5.2, y: y + s * 2.4, z: 0.75, in: n) }; let c = SCNNode(geometry: SCNCylinder(radius: 0.8, height: 9.6)); c.geometry!.materials = [Mat.screw]; c.position = SCNVector3(0, y, 0.1); n.addChildNode(c) }; return n },
            cell("battery", "Battery, right half", 1), cell("battery2", "Battery, left half", -1),
            .init(id: "board", name: "Logic board", role: "Processor, storage, modem and power management.", faults: "No power, boot loops, restarts, lost signal, overheating.", home: SCNVector3(44, 25, 0), away: SCNVector3(40, 30, 34), order: 0.46, section: .performance, checks: ["STO-001", "SYS-001", "DEV-001", "SEN-001", "WIF-001", "BLU-001"]) { _ in thin(ClaudeParts.logicBoard(), turn: .pi / 2) },
            .init(id: "camera", name: "Rear cameras", role: "Main and Ultra Wide on one bracket.", faults: "Will not focus, shake, rattling, spots, one lens softer than the other.", home: SCNVector3(58, 44, -0.6), away: SCNVector3(16, 30, -46), order: 0.34, section: .camera, checks: ["CAM-001", "CAM-002", "CAM-005"]) { _ in thin(ClaudeRearCamera().make([.init(x: -9, y: 0, r: 7.4, name: "Main camera"), .init(x: 9, y: 0, r: 7.4, name: "Ultra Wide camera")])) },
            .init(id: "taptic", name: "Taptic Engine", role: "Linear actuator that produces every vibration and button-like click.", faults: "Weak, buzzing or missing vibration.", home: SCNVector3(-26, -52, 0), away: SCNVector3(-10, -30, 40), order: 0.28, section: .haptics, checks: ["HAP-001"]) { _ in thin(ClaudeParts.taptic()) },
            .init(id: "speaker", name: "Loudspeakers", role: "One sealed speaker in each half, for stereo sound.", faults: "Quiet, crackling or one-sided sound, blocked mesh.", home: SCNVector3(0, -51, 0), away: SCNVector3(0, -34, 30), order: 0.24, section: .audio, checks: ["AUD-001"]) { _ in let n = SCNNode(); for s: CGFloat in [-1, 1] { let a = ClaudeParts.speaker(); a.position.x = s * 64; n.addChildNode(a) }; return thin(n) },
            .init(id: "usbc", name: "USB-C port", role: "Charging and data port, sharing a flex with microphones.", faults: "Loose plug, slow or dropped charging, no data.", home: SCNVector3(42, -54.6, 0), away: SCNVector3(0, -40, 14), order: 0.56, section: .charging, checks: ["CHG-001", "CHG-002", "CHG-003", "CON-001", "CHG-004"]) { _ in thin(ClaudeParts.usbC()) },
            .init(id: "magsafe", name: "MagSafe coil", role: "Charging coil inside a ring of alignment magnets.", faults: "No wireless charging, weak hold, heat while charging.", home: SCNVector3(42, -8, -1.7), away: SCNVector3(10, -10, -60), order: 0.2, section: .charging, checks: ["CHG-001"]) { _ in ClaudeParts.magSafe() },
            .init(id: "outer", name: "Outside display", role: "5.4-inch OLED screen for using the phone closed.", faults: "Cracks, lines, missed touches.", home: SCNVector3(-half/2 - 0.4, 0, -d/2 + 0.4), away: SCNVector3(-24, 0, -92), order: 0.1, section: .display, checks: []) { m in let n = SCNNode(); n.name = "Outside display"; let a = SCNNode(); a.eulerAngles.y = .pi; n.addChildNode(a); glass(a, Kit.squircle(half - 3.2, h - 2.2, r - 1.1), m.spec.screen[0], m.spec.screen[1], "9:15"); return n },
            .init(id: "back", name: "Back and camera plateau", role: "Rear cover with the raised camera bar, lens covers and flash window.", faults: "Cracks, a loose lens cover, dust under a lens, weak wireless charging.", home: SCNVector3(half/2 + 0.4, 0, -d/2 + 0.4), away: SCNVector3(24, 0, -92), order: 0.1, section: .camera, checks: []) { let n = SCNNode(), g = $0.backGlass(); g.scale.x = 0.965; n.addChildNode(g); return n }]
    }
}
