import SceneKit
import AppKit

/// Outer shell of each supported model, built from published sizes where available.
struct PhoneShape {
    enum Cameras { case diagonal, pill, plateau }
    let name: String, w: CGFloat, h: CGFloat, d: CGFloat, r: CGFloat
    let cameras: Cameras, action: Bool, cameraControl: Bool
    var frame: Int, back: Int
    let polished: Bool
    let internals: Bool
    static let fifteen = PhoneShape(name: "iPhone 15", w: 71.6, h: 147.6, d: 7.8, r: 11.2, cameras: .diagonal, action: false, cameraControl: false, frame: 0x2B2D30, back: 0x2A2C2F, polished: false, internals: true)
    static let seventeen = PhoneShape(name: "iPhone 17", w: 71.5, h: 149.6, d: 7.95, r: 12, cameras: .pill, action: true, cameraControl: true, frame: 0x26282B, back: 0x1D1F22, polished: false, internals: false)
    static let eighteen = PhoneShape(name: "iPhone 18 Pro", w: 71.9, h: 150, d: 8.75, r: 12.4, cameras: .plateau, action: true, cameraControl: true, frame: 0x3A3C40, back: 0x2A2C30, polished: false, internals: false)
    static let all = [fifteen, seventeen, eighteen]

    private var metal: SCNMaterial { let m = Mat.pbr(frame, metal: 0.9, rough: 0.42); m.normal.contents = Tex.grain; m.normal.intensity = 0.05; m.normal.wrapS = .repeat; m.normal.wrapT = .repeat; return m }

    func enclosure() -> SCNNode {
        let n = SCNNode(); n.name = "Frame"
        let m = metal, deep = d - 1.56   // the glass on both sides sits proud of the band
        Kit.extrude(Kit.cut(Kit.squircle(w, h, r), [Kit.squircle(w - 3.2, h - 3.2, r - 1.5)]), deep, chamfer: 0.85, m, name: "Side band", in: n)
        Kit.extrude(Kit.cut(Kit.squircle(w - 2.6, h - 2.6, r - 1.2), [Kit.squircle(w - 6, h - 6, r - 2.6)]), 1.1, Mat.pbr(0x55585C, metal: 0.9, rough: 0.5), z: 0.6, name: "Inner ledge", in: n)
        // Antenna breaks
        let line = Mat.pbr(0x3C3E41, metal: 0, rough: 0.5)
        for s: CGFloat in [-1, 1] { for y in [h/2 - r - 3.5, -h/2 + r + 3.5] { Kit.box(1.72, 1.0, deep - 1.2, line, x: s * (w/2 - 0.84), y: y, r: 0.05, in: n) } }
        for y: CGFloat in [-1, 1] { Kit.box(1.0, 1.72, deep - 1.2, line, x: y * -(w/2 - r - 4), y: y * (h/2 - 0.84), r: 0.05, in: n) }
        func button(_ side: CGFloat, _ y: CGFloat, _ len: CGFloat, _ wide: CGFloat = 2.9, flush: Bool = false, name: String) {
            let b = SCNNode(); b.name = name; b.position = SCNVector3(side * w/2, y, 0); b.eulerAngles.y = .pi/2; n.addChildNode(b)
            Kit.extrude(Kit.roundedRect(wide + 0.45, len + 0.45, wide/2), 0.1, Mat.blackMatte, in: b)
            Kit.extrude(Kit.roundedRect(wide, len, wide/2), flush ? 0.16 : 0.9, chamfer: flush ? 0.05 : 0.28, flush ? Mat.pbr(0x1A1B1E, metal: 0.4, rough: 0.12, coat: 1) : m, in: b)
        }
        button(1, h/2 - 51, 17, name: "Side button"); button(-1, h/2 - 45, 9.6, name: "Volume up"); button(-1, h/2 - 58, 9.6, name: "Volume down")
        if action { button(-1, h/2 - 32.5, 7.2, name: "Action button") } else {
            button(-1, h/2 - 32.5, 5.6, 2.5, name: "Ring/Silent switch")
        }
        if cameraControl { button(1, -h/2 + 52, 15.5, 2.7, flush: true, name: "Camera Control") }
        // Bottom edge: USB-C opening, screws, and drilled speaker and microphone holes
        let e = SCNNode(); e.position.y = -h/2; e.eulerAngles.x = .pi/2; n.addChildNode(e)
        Kit.extrude(Kit.cut(Kit.roundedRect(9.5, 3.5, 1.74), [Kit.roundedRect(8.8, 2.8, 1.39)]), 0.14, chamfer: 0.05, m, in: e); Kit.extrude(Kit.roundedRect(8.8, 2.8, 1.39), 0.06, Mat.pbr(0x020203, metal: 0, rough: 0.9), in: e)
        Kit.box(6.6, 0.6, 0.08, Mat.connector, z: 0.02, in: e)
        for s: CGFloat in [-1, 1] {
            _ = Kit.lathe([(0, -0.02), (0.75, -0.02), (0.9, 0.05), (0.9, -0.1)], segments: 30, Mat.screw, in: spot(s * 7.2, 0, e))
            for i in 0..<(s > 0 ? 6 : 5) { _ = Kit.lathe([(0, 0.035), (0.66, 0.035), (0.8, 0.06), (0.8, -0.1)], segments: 28, Mat.pbr(0x050506, metal: 0.2, rough: 0.7), in: spot(s * (12 + CGFloat(i) * 2.5), 0, e)) }
        }
        return n
    }

    /// The structural plate every part is fixed to.
    func midplate() -> SCNNode {
        let n = SCNNode(); n.name = "Midframe plate"
        let p = Kit.cut(Kit.squircle(w - 3.4, h - 3.4, r - 1.6), [Kit.squircle(33, 34, 5, cx: 16.5, cy: h/2 - 21.5), Kit.circle(1.4, cx: -30, cy: 48), Kit.circle(1.4, cx: 29, cy: -52), Kit.circle(1.4, cx: -30, cy: -52), Kit.roundedRect(14, 5, 2, cx: -20, cy: -60), Kit.roundedRect(5, 22, 2, cx: -29, cy: 10)])
        Kit.extrude(p, 0.6, chamfer: 0.08, Mat.pbr(0x8C9095, metal: 0.95, rough: 0.46), in: n)
        for (x, y) in [(-29, 60), (-29, 30), (30, 20), (30, -20), (-30, -30), (30, -62), (-12, 66)] as [(CGFloat, CGFloat)] { _ = Kit.lathe([(0.7, 1.2), (1.5, 1.2), (1.7, 1.0), (1.7, 0.2)], segments: 30, Mat.gold, in: spot(x, y, n)) }
        Kit.extrude(Kit.roundedRect(40, 78, 3, cx: 11, cy: -12), 0.08, Mat.graphite, z: 0.35, name: "Heat spreader", in: n)
        for i in 0..<9 { Kit.box(0.5, 3 + CGFloat(i % 3) * 2, 0.12, Mat.darkSteel, x: -31 + CGFloat(i) * 2.2, y: -42, z: 0.36, in: n) }
        return n
    }

    func display() -> SCNNode {
        let n = SCNNode(); n.name = "Display"
        let gw = w - 1.5, gh = h - 1.5
        Kit.extrude(Kit.squircle(gw, gh, r - 0.7), 0.75, chamfer: 0.22, Mat.pbr(0x010102, metal: 0, rough: 0.6), side: Mat.pbr(0x08080A, metal: 0, rough: 0.5), z: 0.4, name: "Cover glass", in: n)
        // Lit screen: an original wallpaper, not Apple artwork
        let sw = gw - 2.9, sh = gh - 2.9, px = 900, py = Int(900 * sh / sw)
        let wall = Tex.draw(px, py) { c in
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: px, height: py), xRadius: CGFloat(px) * (r - 2) / sw * 1.05, yRadius: CGFloat(px) * (r - 2) / sw * 1.05).addClip()
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            c.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [Mat.color(0x04101F).cgColor, Mat.color(0x0C3A66).cgColor, Mat.color(0x0A1A33).cgColor] as CFArray, locations: [0, 0.55, 1])!, start: .zero, end: CGPoint(x: 0, y: py), options: [])
            for (i, col) in [0x2F8FE0, 0x55C7E8, 0xF29A4B, 0x1B5FA8].enumerated() {
                let p = CGMutablePath(), y0 = CGFloat(py) * (0.2 + 0.1 * CGFloat(i)); p.move(to: CGPoint(x: -50, y: y0))
                p.addCurve(to: CGPoint(x: CGFloat(px) + 50, y: y0 + 260), control1: CGPoint(x: CGFloat(px) * 0.35, y: y0 + 520), control2: CGPoint(x: CGFloat(px) * 0.6, y: y0 - 320)); p.addLine(to: CGPoint(x: px + 50, y: -50)); p.addLine(to: CGPoint(x: -50, y: -50)); p.closeSubpath()
                c.addPath(p); c.setFillColor(Mat.color(col, 0.2).cgColor); c.fillPath()
            }
            let time = "9:15" as NSString, f = NSFont.systemFont(ofSize: 205, weight: .semibold), z = time.size(withAttributes: [.font: f]); time.draw(at: NSPoint(x: (CGFloat(px) - z.width)/2, y: CGFloat(py) * 0.73), withAttributes: [.font: f, .foregroundColor: NSColor.white])
            let sub = "FlynnTools" as NSString, g = NSFont.systemFont(ofSize: 46, weight: .medium), q = sub.size(withAttributes: [.font: g]); sub.draw(at: NSPoint(x: (CGFloat(px) - q.width)/2, y: CGFloat(py) * 0.845), withAttributes: [.font: g, .foregroundColor: NSColor(white: 1, alpha: 0.85)])
        }
        // Emissive panel: shown at constant brightness so reflections do not wash the picture out.
        let screen = SCNPlane(width: sw, height: sh), sm = SCNMaterial(); sm.lightingModel = .constant; sm.diffuse.contents = wall; sm.diffuse.mipFilter = .linear; sm.diffuse.maxAnisotropy = 8; sm.multiply.contents = NSColor(white: 0.92, alpha: 1); screen.materials = [sm]
        let sn = SCNNode(geometry: screen); sn.name = "Screen"; sn.position.z = 0.782; n.addChildNode(sn)
        let island = SCNMaterial(); island.lightingModel = .constant; island.diffuse.contents = NSColor(white: 0.004, alpha: 1)
        Kit.extrude(Kit.roundedRect(20.6, 5.9, 2.95, cy: gh/2 - 5.9), 0.012, island, z: 0.795, name: "Dynamic Island", in: n)
        _ = Kit.lathe((0...12).map { i in (1.45 * CGFloat(i)/12, 0.806) }, segments: 48, { let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = Mat.color(0x0A0F1E); return m }(), in: spot(7.2, gh/2 - 5.9, n))
        // Rear: shield foil, driver board, tape and flexes
        Kit.extrude(Kit.squircle(gw - 2, gh - 2, r - 1.5), 0.42, chamfer: 0.06, Mat.pbr(0x202225, metal: 0.7, rough: 0.42), z: -0.15, name: "Panel back", in: n)
        Kit.extrude(Kit.squircle(gw - 8, gh - 34, 4, cy: -4), 0.06, Mat.pbr(0x6E4A35, metal: 0.85, rough: 0.4), z: -0.39, name: "Copper foil", in: n)
        Kit.extrude(Kit.roundedRect(44, 9, 1.2, cx: 0, cy: -gh/2 + 11), 0.16, Mat.blackFlex, z: -0.46, in: n)
        Kit.extrude(Kit.roundedRect(17, 2.2, 0.3, cx: 0, cy: -gh/2 + 11), 0.5, chamfer: 0.08, Mat.pbr(0x15161A, metal: 0.1, rough: 0.25, coat: 0.5), z: -0.75, name: "Display driver", in: n)
        for (x, w0, pins) in [(-24.0, 8.6, 20), (-12.5, 6.2, 14)] as [(CGFloat, CGFloat, Int)] {
            Kit.ribbon([(x, 12, -0.45), (x, 18, -0.6), (x, 25, -1.5), (x, 31, -2.1), (x, 35, -2.1)], width: w0 - 1.4, Mat.blackFlex, in: n)
            Kit.extrude(Kit.roundedRect(w0 + 1, 3.4, 0.5, cx: x, cy: 36.4), 0.28, chamfer: 0.06, Mat.steel, z: -1.95, in: n); Kit.connector(w0, 2.4, pins: pins, x: x, y: 36.4, z: -2.15, faceUp: false, in: n)
        }
        let seal = Mat.pbr(0x0A0A0B, metal: 0, rough: 0.8)
        Kit.extrude(Kit.cut(Kit.squircle(gw - 0.4, gh - 0.4, r - 0.9), [Kit.squircle(gw - 2.4, gh - 2.4, r - 1.8)]), 0.3, seal, z: -0.1, name: "Adhesive seal", in: n)
        return n
    }

    /// Rear glass, camera housing, lens covers and flash. Built facing -Z.
    func backGlass() -> SCNNode {
        let n = SCNNode(); n.name = "Back glass"
        let a = SCNNode(); a.eulerAngles.y = .pi; n.addChildNode(a)          // in here, +Z points out of the back and -X is the viewer's left
        let glass = Mat.pbr(back, metal: 0.05, rough: 0.38, coat: 0.12); glass.normal.contents = Tex.grain; glass.normal.intensity = 0.04
        let inside = Mat.pbr(0x3A3C40, metal: 0.4, rough: 0.6)
        let sheet = SCNShape(path: Kit.squircle(w - 1.4, h - 1.4, r - 0.6), extrusionDepth: 0.8); sheet.chamferRadius = 0.32; sheet.materials = [glass, inside, glass, glass, glass]; let sh = SCNNode(geometry: sheet); sh.name = "Glass"; a.addChildNode(sh)
        func lens(_ x: CGFloat, _ y: CGFloat, _ r0: CGFloat, _ z: CGFloat) {
            let p = spot(x, y, a), ring = Mat.pbr(0x2E3033, metal: 1, rough: 0.2)
            _ = Kit.lathe([(r0 + 0.1, z), (r0, z + 0.9), (r0 - 0.18, z + 1.35), (r0 - 0.5, z + 1.5), (r0 - 0.95, z + 1.5), (r0 - 1.05, z + 1.4)], segments: 140, ring, name: "Lens ring", in: p)
            _ = Kit.lathe([(r0 - 1.05, z + 1.36), (r0 * 0.62, z + 1.0), (r0 * 0.6, z + 0.6), (r0 * 0.46, z + 0.4), (r0 * 0.44, z + 0.1), (0, z + 0.05)], segments: 110, Mat.pbr(0x07080A, metal: 0.1, rough: 0.3, coat: 1), in: p)
            _ = Kit.lathe((0...18).map { i in let q = CGFloat(i)/18; return (r0 * 0.42 * q, z + 0.62 - 0.28 * q * q) }, segments: 90, Mat.glass(0x4C5FA8, alpha: 0.35), in: p)
            _ = Kit.lathe((0...12).map { i in let q = CGFloat(i)/12; return (r0 * 0.26 * q, z + 0.45 - 0.12 * q * q) }, segments: 70, Mat.glass(0x7C4FB0, alpha: 0.35), in: p)
        }
        func flash(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) {
            let p = spot(x, y, a); _ = Kit.lathe([(3.1, z), (3.1, z + 0.16), (2.8, z + 0.2)], segments: 70, Mat.pbr(0x1A1B1D, metal: 0.4, rough: 0.3), in: p)
            _ = Kit.lathe([(2.8, z + 0.17), (0, z + 0.17)], segments: 60, Mat.pbr(0xE9E4D0, metal: 0, rough: 0.25, coat: 1), name: "Flash", in: p)
            for i in 0..<3 { for j in 0..<3 { Kit.box(0.9, 0.9, 0.06, Mat.pbr(0xE8C95A, metal: 0, rough: 0.35, coat: 0.6), x: -1.1 + CGFloat(i) * 1.1, y: -1.1 + CGFloat(j) * 1.1, z: z + 0.19, in: p) } }
        }
        func mic(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) { _ = Kit.lathe([(0, z + 0.04), (0.55, z + 0.04), (0.7, z + 0.07), (0.7, z - 0.1)], segments: 30, Mat.pbr(0x040405, metal: 0.2, rough: 0.8), name: "Rear microphone", in: spot(x, y, a)) }
        let shine = Mat.pbr(back, metal: 0.05, rough: 0.1, coat: 1), top = h/2
        switch cameras {
        case .diagonal:
            let cx: CGFloat = -17, cy = top - 20.8
            Kit.extrude(Kit.squircle(32.5, 34, 9.5, cx: cx, cy: cy), 1.5, chamfer: 0.6, shine, z: 0.75, name: "Camera housing", in: a)
            lens(cx - 7.1, cy + 7.1, 7.1, 1.45); lens(cx + 6.9, cy - 6.9, 7.1, 1.45); flash(cx + 7.6, cy + 7.8, 1.5); mic(cx - 7.4, cy - 7.4, 1.5)
        case .pill:
            let cx: CGFloat = -w/2 + 15.2, cy = top - 25
            Kit.extrude(Kit.roundedRect(20, 38, 10, cx: cx, cy: cy), 1.5, chamfer: 0.6, shine, z: 0.75, name: "Camera housing", in: a)
            lens(cx, cy + 9, 7.5, 1.45); lens(cx, cy - 9, 7.5, 1.45); flash(cx + 17, cy, 0.4); mic(cx + 10.2 - 6, cy, 1.5)
        case .plateau:
            let cy = top - 22.5
            Kit.extrude(Kit.squircle(w - 5, 39, 13, cy: cy), 2.2, chamfer: 0.9, metal, z: 1.0, name: "Camera plateau", in: a)
            lens(-22, cy + 9.4, 8.3, 2.05); lens(-22, cy - 9.4, 8.3, 2.05); lens(-5.2, cy, 8.3, 2.05); flash(23, cy + 10, 2.1); mic(23, cy - 1, 2.1)
            _ = Kit.lathe([(2.7, 2.1), (2.7, 2.28), (2.4, 2.3), (0, 2.29)], segments: 60, Mat.pbr(0x08080A, metal: 0.1, rough: 0.1, coat: 1), name: "LiDAR", in: spot(23, cy - 10.5, a))
        }
        return n
    }
    private func spot(_ x: CGFloat, _ y: CGFloat, _ p: SCNNode) -> SCNNode { let n = SCNNode(); n.position = SCNVector3(x, y, 0); p.addChildNode(n); return n }
}
