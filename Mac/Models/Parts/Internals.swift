import SceneKit
import AppKit

/// iPhone 15 internal parts. Visual reconstructions with illustrative markings.
/// Sizes are chosen to fit the published enclosure; nothing here is CAD data.
enum ClaudeParts {
    private static let pcb = Mat.pbr(0x101418, metal: 0.15, rough: 0.42, coat: 0.5)
    private static func etched(_ lines: [(String, CGFloat, Bool)], w: Int = 420, h: Int = 190, ink: NSColor = NSColor(white: 0.2, alpha: 0.8)) -> NSImage { Tex.text(lines, w: w, h: h, ink: ink, mono: true) }

    // MARK: Battery

    static func battery(w: CGFloat = 43, h: CGFloat = 84, d: CGFloat = 3.9, foot: CGFloat = 0) -> SCNNode {
        let n = SCNNode(); n.name = "Battery"
        let pouch = Mat.pbr(0x141517, metal: 0.25, rough: 0.5, coat: 0.15); pouch.normal.contents = Tex.grain; pouch.normal.intensity = 0.1
        // Phones with a short board use an L-shaped battery that reaches under it.
        if foot > 0 { Kit.extrude(Kit.squircle(22, foot, 2.4, cx: w/2 + 10.6, cy: -h/2 + foot/2 + 1.6), d, chamfer: 0.95, pouch, in: n); Kit.box(4, foot - 4, d * 0.7, pouch, x: w/2, y: -h/2 + foot/2 + 1.6, r: 0.3, in: n) }
        // Soft pillowed cell with folded side seams
        Kit.extrude(Kit.squircle(w - 1.6, h - 5, 2.4, cy: -1), d, chamfer: 0.95, pouch, in: n)
        for s: CGFloat in [-1, 1] {
            let seam = Kit.box(0.42, h - 9, d * 0.82, Mat.pbr(0x2A2B2E, metal: 0.55, rough: 0.38), x: s * (w/2 - 0.75), y: -1, r: 0.18, in: n); seam.eulerAngles.y = s * 0.05
        }
        // Sealed terrace at the top with the protection board under tape
        Kit.extrude(Kit.roundedRect(w - 3, 4.4, 0.6, cy: h/2 - 2.4), 1.5, chamfer: 0.2, Mat.blackMatte, z: -0.6, in: n)
        Kit.extrude(Kit.roundedRect(w - 5, 3.5, 0.5, cy: h/2 - 2.4), 0.12, Mat.pbr(0xB98A3A, metal: 0.1, rough: 0.35, coat: 0.6), z: 0.22, in: n)
        for i in 0..<9 { Kit.box(1.5, 1.0, 0.5, i % 3 == 0 ? Mat.nickel : Mat.connector, x: -w/2 + 6 + CGFloat(i) * 3.6, y: h/2 - 2.4, z: 0.35, in: n) }
        // Printed label on the display side
        let label = Tex.draw(760, 1240) { c in
            c.setFillColor(NSColor(white: 0.07, alpha: 1).cgColor); c.fill(CGRect(x: 0, y: 0, width: 760, height: 1240))
            c.setStrokeColor(NSColor(white: 0.5, alpha: 1).cgColor); c.setLineWidth(3); c.stroke(CGRect(x: 26, y: 26, width: 708, height: 1188))
            func put(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ bold: Bool = false) { (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular), .foregroundColor: NSColor(white: 0.82, alpha: 1)]) }
            put("Li-ion battery", 64, 1070, 78, true); put("Rechargeable lithium-ion polymer cell", 66, 1022, 32)
            put("Illustrative label. Live values are in Battery Lab.", 66, 972, 27)
            for (i, s) in ["Do not puncture, bend or heat.", "Do not pull on the cable.", "A swollen cell is a hazard: stop charging,", "stop using the phone and seek service."].enumerated() { put(s, 66, 820 - CGFloat(i) * 46, 31) }
            // Warning triangle and crossed flame, drawn rather than copied from a certification mark
            c.setStrokeColor(NSColor(white: 0.82, alpha: 1).cgColor); c.setLineWidth(9); c.setLineJoin(.round)
            c.move(to: CGPoint(x: 76, y: 470)); c.addLine(to: CGPoint(x: 226, y: 470)); c.addLine(to: CGPoint(x: 151, y: 600)); c.closePath(); c.strokePath(); put("!", 139, 472, 88, true)
            c.draw(Tex.matrix(301, ink: NSColor(white: 0.8, alpha: 1), n: 24).cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: CGRect(x: 500, y: 440, width: 190, height: 190))
            c.setFillColor(NSColor(white: 0.8, alpha: 1).cgColor); var r = Tex.Rand(s: 5); var x: CGFloat = 66
            while x < 690 { let bw = 3 + r.next() * 8; c.fill(CGRect(x: x, y: 130, width: bw, height: 92)); x += bw + 3 + r.next() * 7 }
            put("NOT A SERIAL NUMBER", 66, 84, 27)
        }
        let lw = min(w - 7, (h - 14) * 760 / 1240); Kit.decal(label, lw, lw * 1240 / 760, x: 0, y: -3, z: d/2 + 0.02, rough: 0.42, in: n)
        // Adhesive pull tabs
        for i in 0..<4 where 13.5 < w/2 - 2 || (i > 0 && i < 3) { Kit.ribbon([(-13.5 + CGFloat(i) * 9, -h/2 + 4, -d/2 - 0.02), (-13.5 + CGFloat(i) * 9, -h/2 + 0.6, -d/2 + 0.2), (-13.5 + CGFloat(i) * 9, -h/2 - 0.8, -0.4), (-13.5 + CGFloat(i) * 9, -h/2 + 0.4, 0.9)], width: 5.4, thickness: 0.12, Mat.pbr(i % 2 == 0 ? 0xE9E9E6 : 0x1A1A1A, metal: 0, rough: 0.55), in: n) }
        Kit.ribbon([(w/2 - 7, h/2 - 2, 0.3), (w/2 - 4, h/2 - 2.4, 0.7), (w/2 + 1.5, h/2 - 3, 1.0), (w/2 + 5, h/2 - 3, 0.9)], width: 4.2, Mat.blackFlex, across: SCNVector3(0, 1, 0), in: n)
        Kit.extrude(Kit.roundedRect(4.6, 7, 0.6, cx: w/2 + 6.4, cy: h/2 - 3), 0.35, chamfer: 0.07, Mat.steel, z: 1.05, in: n)
        Kit.connector(5.6, 2.6, pins: 8, x: w/2 + 6.4, y: h/2 - 3, z: 0.85, faceUp: false, turned: true, in: n)
        return n
    }

    // MARK: Logic board

    static func logicBoard() -> SCNNode {
        let n = SCNNode(); n.name = "Logic board"
        let out: [(CGFloat, CGFloat)] = [(-10.8, 35), (4.2, 35), (4.2, 28.5), (10.8, 28.5), (10.8, 9), (9.4, 7.5), (9.4, -4), (10.8, -5.5), (10.8, -29), (6.5, -33), (-10.8, -33), (-10.8, -14), (-9.6, -12.8), (-9.6, -8.6), (-10.8, -7.4)]
        let holes = [Kit.circle(1.1, cx: -8.6, cy: 32.8), Kit.circle(1.1, cx: 8.6, cy: 26.2), Kit.circle(1.1, cx: -8.6, cy: -30.8), Kit.circle(1.0, cx: 8.2, cy: -26.5)]
        let shape = Kit.cut(Kit.polygon(out, radius: 0.9), holes)
        // Two boards with an interposer ring between them
        Kit.extrude(shape, 0.72, chamfer: 0.06, pcb, side: Mat.pbr(0x1E2A22, metal: 0.2, rough: 0.5), z: 1.0, name: "Upper board", in: n)
        Kit.extrude(shape, 0.72, chamfer: 0.06, pcb, side: Mat.pbr(0x1E2A22, metal: 0.2, rough: 0.5), z: -0.8, name: "Lower board", in: n)
        Kit.extrude(Kit.cut(Kit.polygon(out.map { ($0.0 * 0.985, $0.1 * 0.992) }, radius: 0.9), [Kit.roundedRect(16.5, 34, 1, cy: 10), Kit.roundedRect(16.5, 21, 1, cy: -19.5)]), 1.1, Mat.pbr(0x232A20, metal: 0.3, rough: 0.5), z: 0.1, name: "Interposer", in: n)
        // Edge plating
        for i in 0..<30 where !(-15.0 ... -6.0).contains(33 - CGFloat(i) * 2.1) { Kit.box(0.14, 1.0, 0.5, Mat.gold, x: -10.78, y: 33 - CGFloat(i) * 2.1, z: 1.0, r: 0.02, in: n) }
        for h in [(-8.6, 32.8), (8.6, 26.2), (-8.6, -30.8), (8.2, -26.5)] as [(CGFloat, CGFloat)] {
            _ = Kit.lathe([(1.1, 1.38), (1.9, 1.38), (1.9, 1.36)], segments: 40, Mat.gold, in: at(h.0, h.1, n))
            Kit.screw(1.35, x: h.0, y: h.1, z: 1.75, in: n)
        }
        // Copper traces on the bare areas
        let art = Tex.draw(660, 2040) { c in
            var r = Tex.Rand(s: 88)
            c.setStrokeColor(Mat.color(0x2E3A40, 0.9).cgColor); c.setLineCap(.round)
            for _ in 0..<230 { c.setLineWidth(1.5 + r.next() * 2); var p = CGPoint(x: r.next() * 660, y: r.next() * 2040); c.move(to: p); for _ in 0..<3 { let a = CGFloat(Int(r.next() * 8)) * .pi / 4, l = 14 + r.next() * 70; p = CGPoint(x: p.x + cos(a) * l, y: p.y + sin(a) * l); c.addLine(to: p) }; c.strokePath() }
            c.setFillColor(Mat.color(0xC79A4B).cgColor); for _ in 0..<420 { let q = 1.5 + r.next() * 2.4; c.fillEllipse(in: CGRect(x: r.next() * 660, y: r.next() * 2040, width: q * 2, height: q * 2)) }
        }
        for (z, back) in [(1.375, false), (-1.175, true)] as [(CGFloat, Bool)] { Kit.decal(art, 18, 55.6, x: 0, y: -2, z: z, facingBack: back, rough: 0.4, in: n) }

        // Display side: shields and bare packages
        func shield(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ z: CGFloat, _ text: String, seed: UInt64, back: Bool = false) {
            let s = SCNNode(); s.position = SCNVector3(x, y, z); if back { s.eulerAngles.y = .pi }; n.addChildNode(s)
            Kit.extrude(Kit.roundedRect(w, h, 0.5), 0.95, chamfer: 0.2, Mat.nickel, z: 0.48, name: text, in: s)
            Kit.extrude(Kit.cut(Kit.roundedRect(w + 0.5, h + 0.5, 0.6), [Kit.roundedRect(w - 0.2, h - 0.2, 0.4)]), 0.2, Mat.darkSteel, z: 0.1, in: s)
            for i in 0..<Int(h / 2.2) { for q: CGFloat in [-1, 1] { Kit.box(0.08, 0.9, 0.4, Mat.darkSteel, x: q * w/2, y: -h/2 + 1.4 + CGFloat(i) * 2.2, z: 0.4, r: 0.02, in: s) } }
            Kit.decal(etched([(text, 46, true), ("ILLUSTRATIVE", 28, false)], h: 130), min(w - 1.4, 8), min(w - 1.4, 8) * 130/420, x: -w/2 + min(w - 1.4, 8)/2 + 0.7, y: h/2 - 1.8, z: 0.965, in: s)
            Kit.decal(Tex.matrix(seed, ink: NSColor(white: 0.25, alpha: 0.7), n: 14), 2, 2, x: w/2 - 1.8, y: -h/2 + 1.8, z: 0.965, in: s)
        }
        func chip(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ z: CGFloat, _ text: String, back: Bool = false, tall: CGFloat = 0.7) {
            let s = SCNNode(); s.position = SCNVector3(x, y, z); if back { s.eulerAngles.y = .pi }; n.addChildNode(s)
            Kit.extrude(Kit.roundedRect(w, h, 0.2), tall, chamfer: 0.05, Mat.pbr(0x15161A, metal: 0.1, rough: 0.3, coat: 0.3), z: tall/2, name: text, in: s)
            Kit.extrude(Kit.roundedRect(w + 0.35, h + 0.35, 0.25), 0.12, Mat.pbr(0x3A3226, metal: 0, rough: 0.4, coat: 0.8), z: 0.06, in: s)
            Kit.decal(etched([(text, 52, true), ("ILLUSTRATIVE", 30, false)], h: 140, ink: NSColor(white: 0.72, alpha: 0.75)), w * 0.78, w * 0.78 * 140/420, x: 0, y: h * 0.12, z: tall + 0.015, in: s)
            let d = SCNNode(geometry: SCNCylinder(radius: 0.16, height: 0.01)); d.geometry!.materials = [Mat.pbr(0x9A9A9A, metal: 0, rough: 0.5)]; d.eulerAngles.x = .pi/2; d.position = SCNVector3(-w/2 + 0.6, -h/2 + 0.6, tall + 0.01); s.addChildNode(d)
        }
        shield(-0.6, 19.5, 13.8, 13.2, 1.36, "PROCESSOR", seed: 31)
        shield(0, 2.2, 14.6, 10.2, 1.36, "POWER", seed: 32)
        chip(-4.4, -11.2, 8.2, 9.4, 1.36, "STORAGE"); chip(4.8, -9.4, 5.4, 5.4, 1.36, "AUDIO"); chip(4.6, -16, 4.6, 4.2, 1.36, "USB-C")
        shield(0.2, -23.4, 11.8, 6.6, 1.36, "WIRELESS", seed: 33)
        shield(0, 14, 16.4, 24, -1.16, "MODEM", seed: 41, back: true); shield(-0.2, -17.5, 15, 19, -1.16, "RADIO", seed: 42, back: true)
        // Passives, kept off the packages
        var r = Tex.Rand(s: 404)
        let keep: [NSRect] = [.init(x: -8, y: 12.4, width: 15, height: 14.2), .init(x: -7.8, y: -3.4, width: 15.6, height: 11.2), .init(x: -9, y: -16.4, width: 9.2, height: 10.4), .init(x: 1.6, y: -18.6, width: 6.4, height: 12.4), .init(x: -6.2, y: -27.2, width: 12.8, height: 7.6), .init(x: -9.6, y: 26.8, width: 13.4, height: 8)]
        let body = [Mat.pbr(0xA98358, metal: 0, rough: 0.5), Mat.pbr(0x2A2A2C, metal: 0, rough: 0.4), Mat.pbr(0x7A6A58, metal: 0, rough: 0.5)]
        var placed = 0, tries = 0
        while placed < 120, tries < 3000 {
            tries += 1
            let x = -10 + r.next() * 20, y = -32 + r.next() * 64
            guard shape.contains(NSPoint(x: x, y: y)), !keep.contains(where: { $0.contains(NSPoint(x: x, y: y)) }) else { continue }
            let c = SCNNode(); c.position = SCNVector3(x, y, 1.36); if r.next() > 0.5 { c.eulerAngles.z = .pi/2 }; n.addChildNode(c)
            Kit.box(0.5, 0.34, 0.3, body[Int(r.next() * 2.99)], z: 0.15, r: 0.03, in: c); for q: CGFloat in [-1, 1] { Kit.box(0.14, 0.36, 0.32, Mat.nickel, x: q * 0.29, z: 0.15, r: 0.03, in: c) }
            placed += 1
        }
        Kit.connector(8.6, 2.4, pins: 20, x: -3.6, y: 32.4, z: 1.36, in: n); Kit.connector(7, 2.3, pins: 16, x: -4, y: 28.8, z: 1.36, in: n)
        Kit.connector(6, 2.3, pins: 13, x: 3.4, y: -30.8, z: 1.36, in: n); Kit.connector(5.2, 2.2, pins: 10, x: -4, y: -30.6, z: 1.36, in: n)
        return n
    }

    // MARK: Bottom row

    static func taptic() -> SCNNode {
        let n = SCNNode(); n.name = "Taptic Engine"
        Kit.extrude(Kit.squircle(24.5, 10.4, 1.3), 3.3, chamfer: 0.22, Mat.steel, in: n)
        Kit.extrude(Kit.cut(Kit.roundedRect(24.7, 10.6, 1.3), [Kit.roundedRect(24.1, 10, 1.1)]), 0.14, Mat.darkSteel, z: 0.9, in: n)
        Kit.extrude(Kit.roundedRect(17, 6.6, 0.7), 0.14, chamfer: 0.04, Mat.nickel, z: 1.68, in: n)
        for s: CGFloat in [-1, 1] {
            Kit.extrude(Kit.cut(Kit.roundedRect(4.2, 5, 1.4, cx: s * 13.6), [Kit.circle(0.95, cx: s * 14.3)]), 0.5, chamfer: 0.08, Mat.steel, z: -0.6, in: n); Kit.screw(1.35, x: s * 14.3, y: 0, z: -0.1, in: n)
            for i in 0..<4 { let w = SCNNode(geometry: SCNSphere(radius: 0.24)); w.geometry!.materials = [Mat.darkSteel]; w.scale.z = 0.3; w.position = SCNVector3(s * 10.6, -3 + CGFloat(i) * 2, 1.64); n.addChildNode(w) }
        }
        Kit.decal(etched([("TAPTIC ENGINE", 44, true), ("ILLUSTRATIVE", 28, false)], h: 130), 10, 3.1, x: -2.4, y: 0.9, z: 1.77, in: n)
        Kit.decal(Tex.matrix(77, ink: NSColor(white: 0.2, alpha: 0.75), n: 16), 3.2, 3.2, x: 6, y: 0, z: 1.77, in: n)
        Kit.ribbon([(6, 5, 0.6), (6, 6.4, 0.9), (6, 8, 1.5), (6, 9.6, 1.6)], width: 3.4, Mat.polyimide, in: n)
        Kit.extrude(Kit.roundedRect(5, 2.6, 0.4, cx: 6, cy: 10.2), 0.24, chamfer: 0.05, Mat.steel, z: 1.76, in: n); Kit.connector(4, 2, pins: 7, x: 6, y: 10.2, z: 1.56, faceUp: false, in: n)
        return n
    }

    static func speaker() -> SCNNode {
        let n = SCNNode(); n.name = "Loudspeaker"
        let plastic = Mat.pbr(0x141416, metal: 0, rough: 0.55); plastic.normal.contents = Tex.grain; plastic.normal.intensity = 0.12
        let body = Kit.polygon([(-12.5, 6.6), (9, 6.6), (9, 4.4), (12.5, 4.4), (12.5, -6.6), (-8.5, -6.6), (-8.5, -3.6), (-12.5, -3.6)], radius: 1.1)
        Kit.extrude(body, 3.2, chamfer: 0.28, plastic, in: n)
        // Driver window with a metal dome and a woven screen
        Kit.extrude(Kit.cut(Kit.squircle(13.4, 9.2, 2), [Kit.squircle(11.8, 7.6, 1.6)]), 0.4, chamfer: 0.1, Mat.darkSteel, z: 1.66, in: n).position.x = 2.4
        Kit.extrude(Kit.squircle(11.7, 7.5, 1.6), 0.16, chamfer: 0.06, Mat.steel, z: 1.6, in: n).position.x = 2.4
        Kit.extrude(Kit.squircle(7.6, 4, 1.2), 0.4, chamfer: 0.2, Mat.nickel, z: 1.66, in: n).position.x = 2.4
        // Sound outlet with mesh, facing the bottom edge
        Kit.box(11, 0.5, 2.2, Mat.blackMatte, x: 3.6, y: -6.7, r: 0.2, in: n)
        for i in 0..<22 { Kit.box(0.1, 0.12, 1.7, Mat.darkSteel, x: -1.4 + CGFloat(i) * 0.48, y: -6.98, r: 0.02, in: n) }; for i in 0..<5 { Kit.box(10.2, 0.12, 0.1, Mat.darkSteel, x: 3.6, y: -7.0, z: -0.7 + CGFloat(i) * 0.35, r: 0.02, in: n) }
        for i in 0..<3 { Kit.ribbon([(-10.8 + CGFloat(i) * 1.5, 1, 1.6), (-10.8 + CGFloat(i) * 1.5, 2.3, 2.2), (-10.8 + CGFloat(i) * 1.5, 3.6, 2.1), (-10.8 + CGFloat(i) * 1.5, 4.2, 1.7)], width: 1, thickness: 0.12, Mat.gold, in: n) }
        Kit.decal(etched([("SPEAKER", 44, true), ("ILLUSTRATIVE", 28, false)], h: 130, ink: NSColor(white: 0.6, alpha: 0.7)), 4.6, 1.43, x: -4.8, y: -5.6, z: 1.63, in: n)
        Kit.screw(1.2, x: 10.6, y: 2.6, z: 1.75, in: n); Kit.screw(1.2, x: -10.6, y: -2.2, z: 1.75, in: n)
        return n
    }

    static func usbC() -> SCNNode {
        let n = SCNNode(); n.name = "USB-C port"
        // Receptacle opening faces -Y
        let port = SCNNode(); port.eulerAngles.x = .pi / 2; n.addChildNode(port)
        let shell = Kit.cut(Kit.roundedRect(9.4, 3.5, 1.74), [Kit.roundedRect(8.5, 2.6, 1.29)])
        Kit.extrude(shell, 6.8, chamfer: 0.1, Mat.steel, in: port)
        Kit.extrude(Kit.roundedRect(8.5, 2.6, 1.29), 0.6, Mat.blackMatte, z: -3, in: port)
        Kit.extrude(Kit.roundedRect(6.7, 0.7, 0.3), 5.2, chamfer: 0.08, Mat.connector, z: -0.1, in: port)
        for i in 0..<12 { for s: CGFloat in [-1, 1] { Kit.box(0.26, 0.07, 3.4, Mat.gold, x: -2.75 + CGFloat(i) * 0.5, y: s * 0.37, z: 0.6, r: 0.02, in: port) } }
        Kit.extrude(Kit.cut(Kit.roundedRect(16.5, 4.4, 0.8, cy: 1.2), [Kit.circle(0.85, cx: -6.9, cy: 1.2), Kit.circle(0.85, cx: 6.9, cy: 1.2)]), 0.5, chamfer: 0.08, Mat.steel, z: 2.1, in: n)
        for s: CGFloat in [-1, 1] { Kit.screw(1.2, x: s * 6.9, y: 1.2, z: 2.5, in: n) }
        Kit.extrude(Kit.cut(Kit.roundedRect(10.5, 4.6, 2.3), [Kit.roundedRect(9.3, 3.4, 1.7)]), 0.7, chamfer: 0.2, Mat.pbr(0xB4552F, metal: 0, rough: 0.6), z: 2.2, name: "Seal", in: port)
        // Charging flex running up beside the battery, with both bottom microphones
        Kit.ribbon([(0, 3.2, -0.6), (0, 5, -1.1), (-3, 7.4, -1.5), (-10, 8.6, -1.6), (-15, 8.8, -1.6)], width: 5.4, Mat.blackFlex, across: SCNVector3(0.35, 1, 0), in: n)
        for s: CGFloat in [-1, 1] { Kit.extrude(Kit.roundedRect(3.3, 2.5, 0.4, cx: s * 10.2, cy: -1.4), 1.1, chamfer: 0.12, Mat.gold, z: 0.2, name: "Microphone", in: n); _ = Kit.lathe([(0.1, 0.78), (0.42, 0.78), (0.42, 0.75)], segments: 24, Mat.blackMatte, in: at(s * 10.2, -1.4, n)); Kit.box(2.6, 1.8, 0.12, Mat.blackFlex, x: s * 8, y: -0.4, z: -0.5, in: n) }
        return n
    }

    static func sim() -> SCNNode {
        let n = SCNNode(); n.name = "SIM reader and tray"
        Kit.extrude(Kit.cut(Kit.roundedRect(15.4, 14.4, 0.8), [Kit.roundedRect(8, 6, 1, cx: 0.6, cy: 0.6)]), 1.3, chamfer: 0.14, Mat.steel, in: n)
        Kit.extrude(Kit.roundedRect(14.6, 13.6, 0.6), 0.5, Mat.connector, z: -0.5, in: n)
        for i in 0..<3 { for j in 0..<2 { Kit.box(2, 1.3, 0.14, Mat.gold, x: -1.8 + CGFloat(i) * 2.5, y: -0.9 + CGFloat(j) * 2.9, z: -0.18, in: n) } }
        Kit.extrude(Kit.cut(Kit.roundedRect(17, 10.4, 0.9, cx: -2.6), [Kit.roundedRect(12.2, 8.6, 0.7, cx: -1.2)]), 0.8, chamfer: 0.1, Mat.anodised, z: -1.4, name: "Tray", in: n)
        Kit.box(1.1, 13.4, 2.2, Mat.anodised, x: -11.2, z: -1.0, r: 0.5, in: n)
        return n
    }

    // MARK: TrueDepth

    static func trueDepth() -> SCNNode {
        let n = SCNNode(); n.name = "TrueDepth camera system"
        Kit.extrude(Kit.cut(Kit.roundedRect(31, 8.4, 1.6), [Kit.circle(2.6, cx: 9.6), Kit.circle(2.1, cx: -9.8), Kit.roundedRect(3.6, 3.6, 0.5, cx: -3.6), Kit.roundedRect(3, 3, 0.4, cx: 2.2)]), 0.5, chamfer: 0.1, Mat.steel, z: 0.5, in: n)
        func module(_ x: CGFloat, _ s: CGFloat, _ r: CGFloat, tint: Int, name: String) {
            Kit.extrude(Kit.roundedRect(s, s, 0.7, cx: x), 2.6, chamfer: 0.2, Mat.nickel, z: -0.9, name: name, in: n); let a = at(x, 0, n)
            _ = Kit.lathe([(r + 0.25, 0.4), (r + 0.25, 1.1), (r, 1.4), (r - 0.4, 1.5), (r - 0.5, 1.2), (r * 0.62, 0.9), (r * 0.58, 0.7)], segments: 90, Mat.anodised, in: a)
            _ = Kit.lathe((0...16).map { i in let q = CGFloat(i)/16; return (r * 0.64 * q, 1.02 - 0.25 * q * q) }, segments: 72, Mat.glass(tint, alpha: 0.35), in: a); _ = Kit.lathe([(r * 0.64, 0.6), (0, 0.6)], segments: 48, Mat.pbr(0x05060A, metal: 0.1, rough: 0.15, coat: 1), in: a)
        }
        module(9.6, 6.8, 2.35, tint: 0x6F8FD0, name: "Front camera"); module(-9.8, 5.8, 1.8, tint: 0x8A4A6A, name: "Infrared camera")
        Kit.extrude(Kit.roundedRect(3.4, 3.4, 0.4, cx: -3.6), 2.4, chamfer: 0.14, Mat.gold, z: -0.4, name: "Dot projector", in: n); Kit.extrude(Kit.roundedRect(2.3, 2.3, 0.25, cx: -3.6), 0.2, chamfer: 0.05, Mat.pbr(0x28131C, metal: 0.4, rough: 0.08, coat: 1), z: 0.86, in: n)
        Kit.extrude(Kit.roundedRect(2.8, 2.8, 0.3, cx: 2.2), 1.6, chamfer: 0.1, Mat.connector, z: 0.0, name: "Flood illuminator", in: n); Kit.extrude(Kit.roundedRect(1.8, 1.8, 0.2, cx: 2.2), 0.12, Mat.pbr(0xC9C27A, metal: 0, rough: 0.35, coat: 0.6), z: 0.86, in: n)
        for (x, w) in [(CGFloat(9.6), CGFloat(4.4)), (-7, 5.2)] {
            Kit.ribbon([(x, -2.6, -2), (x, -4.4, -2.3), (x, -7.5, -2.7), (x, -11, -2.8)], width: w, Mat.polyimide, in: n)
            Kit.extrude(Kit.roundedRect(w + 1.6, 2.9, 0.5, cx: x, cy: -12), 0.26, chamfer: 0.06, Mat.steel, z: -2.62, in: n); Kit.connector(w + 0.8, 2.2, pins: 12, x: x, y: -12, z: -2.85, faceUp: false, in: n)
        }
        return n
    }

    // MARK: MagSafe

    static func magSafe(magnets: Bool = true) -> SCNNode {
        let n = SCNNode(); n.name = magnets ? "MagSafe coil and magnets" : "Wireless charging coil"
        Kit.extrude(Kit.circle(23), 0.22, Mat.graphite, z: 0.28, name: "Shield", in: n)
        for i in 0..<15 {
            let t = SCNTorus(ringRadius: 10.4 + CGFloat(i) * 0.78, pipeRadius: 0.35); t.ringSegmentCount = 140; t.pipeSegmentCount = 12; t.materials = [Mat.copper]
            let c = SCNNode(geometry: t); c.eulerAngles.x = .pi/2; c.position.z = 0; n.addChildNode(c)
        }
        // Alignment ring, open at the bottom for the coil leads
        let magnet = Mat.pbr(0x8F9296, metal: 1, rough: 0.28)
        for i in 0..<(magnets ? 18 : 0) {
            let a0 = CGFloat(i) * 17.6 - 68, a1 = a0 + 16.7, p = NSBezierPath(); p.flatness = 0.02
            p.appendArc(withCenter: .zero, radius: 27.6, startAngle: a0, endAngle: a1); p.appendArc(withCenter: .zero, radius: 24.1, startAngle: a1, endAngle: a0, clockwise: true); p.close()
            Kit.extrude(p, 0.62, chamfer: 0.1, magnet, in: n)
        }
        if magnets { Kit.extrude(Kit.cut(Kit.roundedRect(5.4, 17, 1.6, cy: -36), [Kit.roundedRect(3, 14.6, 0.9, cy: -36)]), 0.6, chamfer: 0.1, magnet, name: "Orientation magnet", in: n) }
        for s: CGFloat in [-1, 1] { Kit.ribbon([(s * 1, -21, 0), (s * 1.4, -24, 0.35), (s * 4.4, -27, 0.4), (s * 4.6, -30, 0.4)], width: 0.8, thickness: 0.3, Mat.copper, in: n) }
        Kit.extrude(Kit.roundedRect(13, 3.4, 0.6, cx: 0, cy: -29.4), 0.2, Mat.blackFlex, z: 0.45, in: n)
        return n
    }

    // MARK: Parts only some models have

    static func frontCamera() -> SCNNode {
        let n = SCNNode(); n.name = "Front camera and ear speaker"
        Kit.extrude(Kit.roundedRect(16, 5.4, 1, cx: 3), 2.2, chamfer: 0.25, Mat.blackMatte, name: "Ear speaker", in: n); Kit.extrude(Kit.roundedRect(10.4, 1.4, 0.6, cx: 3), 0.14, Mat.darkSteel, z: 1.15, in: n)
        Kit.extrude(Kit.roundedRect(6.2, 6.2, 0.7, cx: -10.6), 2.6, chamfer: 0.2, Mat.nickel, z: -0.2, name: "Front camera", in: n); let a = at(-10.6, 0, n)
        _ = Kit.lathe([(2.5, 1.0), (2.5, 1.5), (2.2, 1.7), (1.7, 1.7), (1.5, 1.4), (1.1, 1.2)], segments: 80, Mat.anodised, in: a); _ = Kit.lathe((0...14).map { i in let q = CGFloat(i)/14; return (1.4 * q, 1.45 - 0.2 * q * q) }, segments: 60, Mat.glass(0x6F8FD0, alpha: 0.35), in: a); _ = Kit.lathe([(1.5, 1.15), (0, 1.15)], segments: 48, Mat.pbr(0x05060A, metal: 0.1, rough: 0.15, coat: 1), in: a)
        Kit.extrude(Kit.roundedRect(3, 2.2, 0.3, cx: -4.6, cy: -4.4), 0.8, chamfer: 0.1, Mat.connector, name: "Light and proximity sensor", in: n)
        Kit.ribbon([(-10.6, -2.6, -0.8), (-9, -5, -1.1), (-7, -8, -1.5), (-7, -12, -1.6)], width: 4.4, Mat.polyimide, in: n); Kit.connector(5.4, 2.2, pins: 13, x: -7, y: -13, z: -1.6, faceUp: false, in: n)
        return n
    }

    static func homeButton() -> SCNNode {
        let n = SCNNode(); n.name = "Home button and Touch ID"
        _ = Kit.lathe([(5.4, 0), (5.4, 0.9), (5.0, 1.1), (4.7, 1.1)], segments: 96, Mat.steel, name: "Detection ring", in: n); _ = Kit.lathe([(4.7, 1.05), (0, 0.95)], segments: 72, Mat.pbr(0x111114, metal: 0, rough: 0.15, coat: 1), name: "Sensor cover", in: n)
        Kit.extrude(Kit.squircle(12.4, 11.6, 2.4), 0.8, chamfer: 0.14, Mat.blackSatin, z: -0.4, in: n); Kit.extrude(Kit.roundedRect(6.4, 6.4, 0.4), 0.5, Mat.pbr(0x15161A, metal: 0.1, rough: 0.3, coat: 0.4), z: -0.95, name: "Fingerprint chip", in: n)
        for s: CGFloat in [-1, 1] { Kit.extrude(Kit.cut(Kit.roundedRect(3.4, 4, 1, cx: s * 7.4), [Kit.circle(0.7, cx: s * 7.8)]), 0.35, chamfer: 0.06, Mat.steel, z: -0.5, in: n); Kit.screw(1, x: s * 7.8, y: 0, z: -0.1, in: n) }
        Kit.ribbon([(-3, 5, -0.8), (-6, 7.4, -1.0), (-12, 8.6, -1.2), (-17, 8.6, -1.3)], width: 3, Mat.blackFlex, across: SCNVector3(0.3, 1, 0), in: n); Kit.connector(4.4, 2, pins: 9, x: -18.4, y: 8.6, z: -1.4, faceUp: false, in: n)
        return n
    }

    static func motor() -> SCNNode {
        let n = SCNNode(); n.name = "Vibration motor"
        Kit.extrude(Kit.squircle(13.4, 7.6, 1), 3.1, chamfer: 0.2, Mat.steel, in: n); Kit.extrude(Kit.roundedRect(9, 4.4, 0.5), 0.12, Mat.nickel, z: 1.6, in: n)
        for s: CGFloat in [-1, 1] { Kit.extrude(Kit.cut(Kit.roundedRect(3, 3.6, 0.9, cx: s * 7.4), [Kit.circle(0.7, cx: s * 7.7)]), 0.4, chamfer: 0.06, Mat.steel, z: -0.6, in: n); Kit.screw(1.05, x: s * 7.7, y: 0, z: -0.2, in: n); Kit.box(1, 0.5, 0.6, Mat.gold, x: s * 2, y: 4, z: -0.8, in: n) }
        return n
    }

    static func lightning() -> SCNNode {
        let n = SCNNode(); n.name = "Lightning port"
        let port = SCNNode(); port.eulerAngles.x = .pi / 2; n.addChildNode(port)
        Kit.extrude(Kit.cut(Kit.roundedRect(8.2, 3.1, 1), [Kit.roundedRect(7, 1.9, 0.8)]), 7, chamfer: 0.12, Mat.blackMatte, in: port); Kit.extrude(Kit.roundedRect(7, 1.9, 0.8), 0.6, Mat.connector, z: -3, in: port)
        for i in 0..<8 { Kit.box(0.42, 0.12, 3.6, Mat.gold, x: -2.45 + CGFloat(i) * 0.7, y: 0.82, z: 0.4, r: 0.02, in: port) }
        for s: CGFloat in [-1, 1] { Kit.box(0.3, 1, 2, Mat.steel, x: s * 3.6, z: 1, r: 0.1, in: port); Kit.extrude(Kit.cut(Kit.roundedRect(3.6, 4, 0.7, cx: s * 6), [Kit.circle(0.75, cx: s * 6.4)]), 0.5, chamfer: 0.08, Mat.steel, z: 0.9, in: n); Kit.screw(1.1, x: s * 6.4, y: 0, z: 1.3, in: n) }
        Kit.ribbon([(0, 3.2, -0.6), (0, 5, -1.1), (-3, 7.4, -1.5), (-10, 8.6, -1.6), (-15, 8.8, -1.6)], width: 5, Mat.blackFlex, across: SCNVector3(0.35, 1, 0), in: n)
        for s: CGFloat in [-1, 1] { Kit.extrude(Kit.roundedRect(3.1, 2.4, 0.4, cx: s * 10, cy: -1.4), 1.1, chamfer: 0.12, Mat.gold, z: 0.2, name: "Microphone", in: n); Kit.box(2.6, 1.8, 0.12, Mat.blackFlex, x: s * 7.8, y: -0.4, z: -0.5, in: n) }
        return n
    }

    static func jack() -> SCNNode {
        let n = SCNNode(); n.name = "Headphone jack"
        let t = SCNNode(); t.eulerAngles.x = .pi / 2; n.addChildNode(t)
        Kit.extrude(Kit.cut(Kit.roundedRect(6.4, 4.9, 1), [Kit.circle(1.75)]), 13.6, chamfer: 0.2, Mat.blackMatte, in: t)
        for i in 0..<4 { Kit.box(1.3, 0.3, 1.6, Mat.gold, x: -2.2 + CGFloat(i % 2) * 4.4, y: 2.5, z: -4.4 + CGFloat(i) * 2.8, r: 0.05, in: t) }
        Kit.extrude(Kit.cut(Kit.circle(2.5), [Kit.circle(1.8)]), 0.5, chamfer: 0.1, Mat.pbr(0xB4552F, metal: 0, rough: 0.6), z: 6.9, name: "Seal", in: t)
        return n
    }

    static func lidar() -> SCNNode {
        let n = SCNNode(); n.name = "LiDAR scanner"; let a = SCNNode(); a.eulerAngles.y = .pi; n.addChildNode(a)
        Kit.extrude(Kit.roundedRect(7.4, 6.2, 0.8), 1.7, chamfer: 0.2, Mat.nickel, z: -0.6, in: a)
        for (x, c) in [(CGFloat(-1.7), 0x28131C), (1.7, 0x101623)] { _ = Kit.lathe([(1.5, 0.2), (1.5, 0.8), (1.25, 0.9), (1.2, 0.7), (0, 0.65)], segments: 50, Mat.pbr(c, metal: 0.4, rough: 0.1, coat: 1), in: at(x, 0, a)) }
        Kit.ribbon([(0, -3, -1), (0, -5, -1.2), (0, -8, -1.3), (0, -10.4, -1.3)], width: 3.2, Mat.polyimide, in: a); Kit.connector(4, 2, pins: 8, x: 0, y: -11, z: -1.3, faceUp: false, in: a)
        return n
    }

    static func vapour(_ w: CGFloat, _ h: CGFloat) -> SCNNode {
        let n = SCNNode(); n.name = "Vapour chamber"
        Kit.extrude(Kit.polygon([(-w/2, h/2), (w/2, h/2), (w/2, -h * 0.15), (w * 0.1, -h * 0.15), (w * 0.1, -h/2), (-w/2, -h/2)], radius: 3), 0.5, chamfer: 0.12, Mat.copper, in: n)
        for i in 0..<5 { for j in 0..<4 { _ = Kit.lathe([(0.9, 0.27), (0.7, 0.24), (0, 0.23)], segments: 24, Mat.darkSteel, in: at(-w * 0.36 + CGFloat(i) * w * 0.18, h * 0.4 - CGFloat(j) * h * 0.14, n)) } }
        return n
    }
    private static func at(_ x: CGFloat, _ y: CGFloat, _ p: SCNNode) -> SCNNode { let n = SCNNode(); n.position = SCNVector3(x, y, 0); p.addChildNode(n); return n }
}
