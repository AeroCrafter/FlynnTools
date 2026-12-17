import SceneKit
import AppKit

/// Outer shape of one model. Size and screen come from Apple's specification. Corner radius, bevels and camera positions are drawn by eye.
struct PhoneShape {
    enum Cameras { case corner, across, down, square, diagonal, triple, pill, single, plateau, bar }
    enum Face { case home, notch, island }
    struct Lens { let x: CGFloat, y: CGFloat, r: CGFloat, name: String }        // seen from behind, from the centre of the phone
    let spec: PhoneSpec
    var frame: Int, back: Int, front = 0x010102
    let cameras: Cameras
    var name: String { spec.name }
    var w: CGFloat { spec.w }; var h: CGFloat { spec.h }; var d: CGFloat { spec.d }
    var action: Bool { spec.buttons.contains("Action button") }; var cameraControl: Bool { spec.buttons.contains("Camera Control") }
    private func from(_ year: Int) -> Bool { spec.year >= year }
    var small: Bool { w < 60 }
    var face: Face { spec.buttons.contains("Home button") ? .home : !from(2022) || ["iPhone 14", "iPhone 14 Plus", "iPhone 16e", "iPhone 17e"].contains(name) ? .notch : .island }
    /// Rounded sides until the iPhone 11, apart from the first SE. Flat since the iPhone 12.
    var flat: Bool { small || (from(2020) && face != .home) }
    var r: CGFloat { small ? 8.6 : face == .home ? 10.2 : !from(2020) ? 11 : from(2025) && spec.hasFaceID && !name.hasSuffix("e") ? 12.2 : 11.2 }
    /// Aluminium backs ended with the iPhone 7.
    var glassBack: Bool { from(2017) }
    var polished: Bool { ["iPhone X", "iPhone XS", "iPhone XS Max"].contains(name) || (name.contains("Pro") && (2019...2022).contains(spec.year)) }
    /// How much thinner or thicker the inside is than an iPhone 15.
    var deep: CGFloat { (d - 2) / 5.8 }

    init(_ s: PhoneSpec, finish: PhoneFinish? = nil) {
        spec = s; let f = finish ?? PhoneAssembly.finishes(s)[0]; frame = f.frame; back = f.back; front = f.front
        cameras = switch s.name {
        case "iPhone 7 Plus", "iPhone 8 Plus": .across
        case "iPhone X", "iPhone XS", "iPhone XS Max": .down
        case "iPhone 11", "iPhone 12", "iPhone 12 mini": .square
        case "iPhone 16", "iPhone 16 Plus", "iPhone 17": .pill
        case "iPhone 16e", "iPhone 17e": .single
        case "iPhone Air", "iPhone Duo": .bar
        case "iPhone 17 Pro", "iPhone 17 Pro Max", "iPhone 18 Pro", "iPhone 18 Pro Max": .plateau
        default: s.name.contains("Pro") ? .triple : s.year >= 2021 && s.hasFaceID ? .diagonal : .corner }
    }
    static let all = PhoneSpec.all.map { PhoneShape($0) }
    static let fifteen = all.first { $0.name == "iPhone 15" }!

    /// How far the lenses stand out from the back.
    var bump: CGFloat { switch cameras { case .corner: spec.hasFaceID ? 0.5 : 0; case .across: 0.3; case .down: 0.9; case .single: 0.6; case .plateau, .bar: 2.1; default: 1.5 } }
    /// Centre of the camera group, seen from behind.
    var housing: (x: CGFloat, y: CGFloat) {
        let l = -w / 2, t = h / 2
        return switch cameras { case .corner: (l + (spec.hasFaceID ? 14 : small ? 8.6 : 10.4), t - (spec.hasFaceID ? 15 : small ? 8.4 : 10.2)); case .across: (l + 17.6, t - 10.8); case .down: (l + 12, t - 19.4); case .square: (l + 18.4, t - 19)
            case .diagonal: (l + 18.8, t - 20.8); case .triple: (l + 20.4, t - 21.2); case .pill: (l + 15.2, t - 25); case .single: (l + 14.6, t - 15.4); case .plateau: (0, t - 22.5); case .bar: (0, t - 15.5) }
    }
    var lenses: [Lens] {
        let c = housing, wide = "Ultra Wide camera", main = "Main camera", tele = "Telephoto camera"
        func at(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ n: String) -> Lens { Lens(x: c.x + x, y: c.y + y, r: r, name: n) }
        return switch cameras {
        case .corner: [at(0, 0, spec.hasFaceID ? 6.6 : small ? 3.9 : 4.9, main)]
        case .across: [at(-6.4, 0, 4.7, main), at(6.4, 0, 4.7, tele)]
        case .down: [at(0, 8.6, 5, main), at(0, -8.6, 5, tele)]
        case .square: [at(-6.8, 7.2, 6.4, wide), at(-6.8, -7.2, 6.4, main)]
        case .diagonal: [at(-7.1, 7.1, 7.1, wide), at(6.9, -6.9, 7.1, main)]
        case .triple: [at(-8, 8.2, 7.3, tele), at(-8, -8.2, 7.3, main), at(7.6, 0, 7.3, wide)]
        case .pill: [at(0, 9, 7.5, wide), at(0, -9, 7.5, main)]
        case .single: [at(0, 0, 6.9, main)]
        case .plateau: [at(-22, 9.4, 8.3, main), at(-22, -9.4, 8.3, wide), at(-5.2, 0, 8.3, tele)]
        case .bar: spec.folds ? [at(-24, 0, 7.4, main), at(-6, 0, 7.4, wide)] : [at(-24, 0, 8, main)] }
    }

    private var metal: SCNMaterial { let m = Mat.pbr(frame, metal: polished ? 1 : 0.9, rough: polished ? 0.14 : 0.42); m.normal.contents = Tex.grain; m.normal.intensity = 0.05; m.normal.wrapS = .repeat; m.normal.wrapT = .repeat; return m }

    func enclosure() -> SCNNode {
        let n = SCNNode(); n.name = "Frame"
        let m = metal, band = d - 1.56   // the glass on both sides sits proud of the band
        Kit.extrude(Kit.cut(Kit.squircle(w, h, r), [Kit.squircle(w - 3.2, h - 3.2, r - 1.5)]), band, chamfer: flat ? 0.85 : 2.1, m, name: "Side band", in: n)
        Kit.extrude(Kit.cut(Kit.squircle(w - 2.6, h - 2.6, r - 1.2), [Kit.squircle(w - 6, h - 6, r - 2.6)]), 1.1, Mat.pbr(0x55585C, metal: 0.9, rough: 0.5), z: 0.6, name: "Inner ledge", in: n)
        // Antenna breaks
        let line = Mat.pbr(0x3C3E41, metal: 0, rough: 0.5)
        for s: CGFloat in [-1, 1] { for y in [h/2 - r - 3.5, -h/2 + r + 3.5] { Kit.box(1.72, 1.0, band - (flat ? 1.2 : 3.6), line, x: s * (w/2 - 0.84), y: y, r: 0.05, in: n) } }
        for y: CGFloat in [-1, 1] { Kit.box(1.0, 1.72, band - (flat ? 1.2 : 3.6), line, x: y * -(w/2 - r - 4), y: y * (h/2 - 0.84), r: 0.05, in: n) }
        func button(_ side: CGFloat, _ y: CGFloat, _ len: CGFloat, _ wide: CGFloat = 2.9, flush: Bool = false, name: String) {
            let b = SCNNode(); b.name = name; b.position = SCNVector3(side * w/2, y, 0); b.eulerAngles.y = .pi/2; n.addChildNode(b)
            Kit.extrude(Kit.roundedRect(wide + 0.45, len + 0.45, wide/2), 0.1, Mat.blackMatte, in: b)
            Kit.extrude(Kit.roundedRect(wide, len, wide/2), flush ? 0.16 : 0.9, chamfer: flush ? 0.05 : 0.28, flush ? Mat.pbr(0x1A1B1E, metal: 0.4, rough: 0.12, coat: 1) : m, in: b)
        }
        // Older and smaller phones carry the same buttons closer to the top.
        let k: CGFloat = small ? 0.62 : face == .home ? 0.76 : from(2020) ? 1 : 0.94
        if small {
            let e = SCNNode(); e.position = SCNVector3(w/2 - 14, h/2, 0); e.eulerAngles.x = -.pi/2; n.addChildNode(e); Kit.extrude(Kit.roundedRect(9.6, 2.6, 1.3), 0.9, chamfer: 0.28, m, name: "Side button", in: e)
            for (i, name) in ["Volume up", "Volume down"].enumerated() { let b = SCNNode(); b.name = name; b.position = SCNVector3(-w/2, h/2 - 27 - CGFloat(i) * 10, 0); b.eulerAngles.y = .pi/2; n.addChildNode(b); Kit.extrude(Kit.circle(2.5), 0.9, chamfer: 0.28, m, in: b) }
        } else { button(1, h/2 - 51 * k, face == .home ? 10.5 : 17, name: "Side button"); button(-1, h/2 - 45 * k, 9.6, name: "Volume up"); button(-1, h/2 - 58 * k, 9.6, name: "Volume down") }
        if action { button(-1, h/2 - 32.5, 7.2, name: "Action button") } else { button(-1, h/2 - (small ? 17 : 32.5 * k), 5.6, 2.5, name: "Ring/Silent switch") }
        if cameraControl { button(1, -h/2 + 52, 15.5, 2.7, flush: true, name: "Camera Control") }
        // Bottom edge: USB-C opening, screws, and drilled speaker and microphone holes
        let e = SCNNode(); e.position.y = -h/2; e.eulerAngles.x = .pi/2; n.addChildNode(e)
        let usb = spec.port == "USB-C", pw: CGFloat = usb ? 8.8 : 7.2, ph: CGFloat = usb ? 2.8 : 2.1, dark = Mat.pbr(0x020203, metal: 0, rough: 0.9)
        Kit.extrude(Kit.cut(Kit.roundedRect(pw + 0.7, ph + 0.7, (ph + 0.7) / 2 - 0.01), [Kit.roundedRect(pw, ph, ph / 2 - 0.01)]), 0.14, chamfer: 0.05, m, in: e); Kit.extrude(Kit.roundedRect(pw, ph, ph / 2 - 0.01), 0.06, dark, in: e)
        if usb { Kit.box(6.6, 0.6, 0.08, Mat.connector, z: 0.02, in: e) }
        if spec.jack { _ = Kit.lathe([(1.75, 0.02), (1.95, 0.08), (2.3, 0.08), (2.4, -0.1)], segments: 48, m, in: spot(-w/2 + 13.2, 0, e)); _ = Kit.lathe([(1.75, 0.04), (0, 0.04)], segments: 40, dark, name: "Headphone jack", in: spot(-w/2 + 13.2, 0, e)) }
        for s: CGFloat in [-1, 1] {
            _ = Kit.lathe([(0, -0.02), (0.75, -0.02), (0.9, 0.05), (0.9, -0.1)], segments: 30, Mat.screw, in: spot(s * 7.2, 0, e))
            for i in 0..<(s > 0 ? 6 : 5) where 12 + CGFloat(i) * 2.5 < w/2 - r * 0.75 && !(spec.jack && s < 0) { _ = Kit.lathe([(0, 0.035), (0.66, 0.035), (0.8, 0.06), (0.8, -0.1)], segments: 28, Mat.pbr(0x050506, metal: 0.2, rough: 0.7), in: spot(s * (12 + CGFloat(i) * 2.5), 0, e)) }
        }
        return n
    }

    /// The structural plate every part is fixed to.
    func midplate() -> SCNNode {
        let n = SCNNode(); n.name = "Midframe plate"
        let x = w/2, y = h/2, c = housing
        let p = Kit.cut(Kit.squircle(w - 3.4, h - 3.4, r - 1.6), [cameras == .plateau || cameras == .bar ? Kit.squircle(w - 16, 30, 5, cy: c.y) : Kit.squircle(min(33, (w/2 + c.x - 3.4) * 2), min(34, (y - c.y - 3.4) * 2), 4, cx: -c.x, cy: c.y), Kit.circle(1.4, cx: x - 6.8, cy: -y + 21.8), Kit.circle(1.4, cx: -x + 5.8, cy: -y + 21.8), Kit.roundedRect(14, 5, 2, cx: -x + 15.8, cy: -y + 13.8), Kit.roundedRect(5, 22, 2, cx: -x + 6.8, cy: 10)])
        Kit.extrude(p, 0.6, chamfer: 0.08, Mat.pbr(0x8C9095, metal: 0.95, rough: 0.46), in: n)
        for (px, py) in [(-x + 6.8, 30), (x - 5.8, 20), (x - 5.8, -20), (-x + 5.8, -30), (x - 5.8, -y + 11.8)] as [(CGFloat, CGFloat)] { _ = Kit.lathe([(0.7, 1.2), (1.5, 1.2), (1.7, 1.0), (1.7, 0.2)], segments: 30, Mat.gold, in: spot(px, py, n)) }
        Kit.extrude(Kit.roundedRect(w * 0.56, h * 0.53, 3, cx: w * 0.15, cy: -12), 0.08, Mat.graphite, z: 0.35, name: "Heat spreader", in: n)
        for i in 0..<9 { Kit.box(0.5, 3 + CGFloat(i % 3) * 2, 0.12, Mat.darkSteel, x: -x + 4.8 + CGFloat(i) * 2.2, y: -42, z: 0.36, in: n) }
        return n
    }

    func display() -> SCNNode {
        let n = SCNNode(); n.name = "Display"
        let gw = w - 1.5, gh = h - 1.5
        Kit.extrude(Kit.squircle(gw, gh, r - 0.7), 0.75, chamfer: 0.22, Mat.pbr(front, metal: 0, rough: 0.6), side: Mat.pbr(front == 0x010102 ? 0x08080A : front, metal: 0, rough: 0.5), z: 0.4, name: "Cover glass", in: n)
        // Lit screen: an original wallpaper, not Apple artwork
        let sw: CGFloat = spec.screen[0], sh: CGFloat = spec.screen[1], px = 900, py = Int(900 * sh / sw), round: CGFloat = face == .home ? 0 : CGFloat(px) * (r - 1.4) / sw * 1.05
        let wall = Tex.draw(px, py) { c in
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: px, height: py), xRadius: round, yRadius: round).addClip()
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
        let black = SCNMaterial(); black.lightingModel = .constant; black.diffuse.contents = NSColor(white: 0.004, alpha: 1)
        func eye(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat = 1.45) { _ = Kit.lathe((0...12).map { i in (r * CGFloat(i)/12, 0.806) }, segments: 48, { let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = Mat.color(0x0A0F1E); return m }(), in: spot(x, y, n)) }
        switch face {
        case .island: Kit.extrude(Kit.roundedRect(20.6, 5.9, 2.95, cy: gh/2 - 5.9), 0.012, black, z: 0.795, name: "Dynamic Island", in: n); eye(7.2, gh/2 - 5.9)
        case .notch:
            let nw: CGFloat = from(2021) ? 26.6 : 34.8, ny = sh/2
            Kit.extrude(Kit.polygon([(-nw/2, ny - 5.3), (nw/2, ny - 5.3), (nw/2, ny + 2), (-nw/2, ny + 2)], radius: 1.9), 0.012, black, z: 0.795, name: "Notch", in: n); eye(nw/2 - 5.4, ny - 2.5)
            Kit.extrude(Kit.roundedRect(8.4, 0.9, 0.45, cy: from(2021) ? gh/2 - 1.1 : ny - 2.4), 0.02, Mat.pbr(0x1A1A1C, metal: 0.4, rough: 0.6), z: 0.8, name: "Ear speaker", in: n)
        case .home:
            let dark = Mat.pbr(0x141416, metal: 0.3, rough: 0.6), top = (gh + sh) / 4
            Kit.extrude(Kit.roundedRect(10.6, 1.3, 0.65, cy: top), 0.02, dark, z: 0.785, name: "Ear speaker", in: n); eye(small ? 0 : -10.6, small ? top + 3.4 : top, 1.2)
            _ = Kit.lathe([(5.5, 0.77), (5.45, 0.83), (5.0, 0.83), (4.9, 0.78)], segments: 96, Mat.pbr(frame, metal: 1, rough: 0.2), name: "Touch ID ring", in: spot(0, -top, n))
            _ = Kit.lathe([(4.9, 0.785), (0, 0.765)], segments: 72, Mat.pbr(front, metal: 0, rough: 0.2, coat: 1), name: "Home button", in: spot(0, -top, n))
        }
        // Rear: shield foil, driver board, tape and flexes
        Kit.extrude(Kit.squircle(gw - 2, gh - 2, r - 1.5), 0.42, chamfer: 0.06, Mat.pbr(0x202225, metal: 0.7, rough: 0.42), z: -0.15, name: "Panel back", in: n)
        Kit.extrude(Kit.squircle(gw - 8, gh - 34, 4, cy: -4), 0.06, Mat.pbr(0x6E4A35, metal: 0.85, rough: 0.4), z: -0.39, name: "Copper foil", in: n)
        Kit.extrude(Kit.roundedRect(44, 9, 1.2, cx: 0, cy: -gh/2 + 11), 0.16, Mat.blackFlex, z: -0.46, in: n)
        Kit.extrude(Kit.roundedRect(17, 2.2, 0.3, cx: 0, cy: -gh/2 + 11), 0.5, chamfer: 0.08, Mat.pbr(0x15161A, metal: 0.1, rough: 0.25, coat: 0.5), z: -0.75, name: "Display driver", in: n)
        for (x, w0, pins) in [(-w/2 + 11.8, 8.6, 20), (-w/2 + 23.3, 6.2, 14)] as [(CGFloat, CGFloat, Int)] {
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
        let matte = !glassBack || from(2023) || (name.contains("Pro") && from(2019))          // frosted glass or bare aluminium
        let glass = Mat.pbr(back, metal: glassBack ? 0.05 : 0.9, rough: !glassBack ? 0.42 : matte ? 0.38 : 0.1, coat: glassBack ? (matte ? 0.12 : 1) : 0); glass.normal.contents = Tex.grain; glass.normal.intensity = 0.04
        let inside = Mat.pbr(0x3A3C40, metal: 0.4, rough: 0.6)
        let sheet = SCNShape(path: Kit.squircle(w - 1.4, h - 1.4, r - 0.6), extrusionDepth: 0.8); sheet.chamferRadius = 0.32; sheet.materials = [glass, inside, glass, glass, glass]; let sh = SCNNode(geometry: sheet); sh.name = "Glass"; a.addChildNode(sh)
        if !glassBack { let line = Mat.pbr(0xC9CACB, metal: 0, rough: 0.6); for s: CGFloat in [-1, 1] { Kit.extrude(Kit.roundedRect(w - 3, 1.1, 0.4, cy: s * (h/2 - (small ? 6.5 : 16.5))), 0.04, line, z: 0.41, name: "Antenna line", in: a) } }
        var top: CGFloat = 0.4          // outer face of whatever the lenses sit in
        func lens(_ x: CGFloat, _ y: CGFloat, _ r0: CGFloat, _ z: CGFloat) {
            let p = spot(x, y, a), ring = Mat.pbr(0x2E3033, metal: 1, rough: 0.2)
            func up(_ v: CGFloat) -> CGFloat { max(z + v, top + 0.02 + v * 0.12) }       // never sinks below that face, or its colour shows through
            _ = Kit.lathe([(r0 + 0.1, z), (r0, z + 0.9), (r0 - 0.18, z + 1.35), (r0 - 0.5, z + 1.5), (r0 - 0.95, z + 1.5), (r0 - 1.05, z + 1.4)], segments: 140, ring, name: "Lens ring", in: p)
            _ = Kit.lathe([(r0 - 1.05, up(1.36)), (r0 * 0.62, up(1.0)), (r0 * 0.6, up(0.6)), (r0 * 0.46, up(0.4)), (r0 * 0.44, up(0.1)), (0, up(0.05))], segments: 110, Mat.pbr(0x07080A, metal: 0.1, rough: 0.3, coat: 1), in: p)
            _ = Kit.lathe((0...18).map { i in let q = CGFloat(i)/18; return (r0 * 0.42 * q, up(0.62 - 0.28 * q * q)) }, segments: 90, Mat.glass(0x4C5FA8, alpha: 0.35), in: p)
            _ = Kit.lathe((0...12).map { i in let q = CGFloat(i)/12; return (r0 * 0.26 * q, up(0.45 - 0.12 * q * q)) }, segments: 70, Mat.glass(0x7C4FB0, alpha: 0.35), in: p)
        }
        func flash(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) {
            let p = spot(x, y, a); _ = Kit.lathe([(3.1, z), (3.1, z + 0.16), (2.8, z + 0.2)], segments: 70, Mat.pbr(0x1A1B1D, metal: 0.4, rough: 0.3), in: p)
            _ = Kit.lathe([(2.8, z + 0.17), (0, z + 0.17)], segments: 60, Mat.pbr(0xE9E4D0, metal: 0, rough: 0.25, coat: 1), name: "Flash", in: p)
            for i in 0..<3 { for j in 0..<3 { Kit.box(0.9, 0.9, 0.06, Mat.pbr(0xE8C95A, metal: 0, rough: 0.35, coat: 0.6), x: -1.1 + CGFloat(i) * 1.1, y: -1.1 + CGFloat(j) * 1.1, z: z + 0.19, in: p) } }
        }
        func mic(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) { _ = Kit.lathe([(0, z + 0.04), (0.55, z + 0.04), (0.7, z + 0.07), (0.7, z - 0.1)], segments: 30, Mat.pbr(0x040405, metal: 0.2, rough: 0.8), name: "Rear microphone", in: spot(x, y, a)) }
        let shine = Mat.pbr(back, metal: 0.05, rough: matte ? 0.1 : 0.3, coat: 1), c = housing
        func box(_ bw: CGFloat, _ bh: CGFloat, _ br: CGFloat) { Kit.extrude(Kit.squircle(bw, bh, br, cx: c.x, cy: c.y), 1.5, chamfer: 0.6, shine, z: 0.75, name: "Camera housing", in: a) }
        var z: CGFloat = 1.45
        switch cameras {
        case .corner: z = spec.hasFaceID ? 0.35 : -0.35; let x = c.x + lenses[0].r; mic(x + 2.6, c.y, 0.42); flash(x + (spec.hasFaceID ? 8 : 7), c.y, 0.4)
        case .across: z = 0.1; top = 1.2; Kit.extrude(Kit.roundedRect(27, 11.6, 5.75, cx: c.x, cy: c.y), 0.9, chamfer: 0.35, metal, z: 0.75, name: "Camera housing", in: a); mic(c.x + 15.6, c.y, 0.42); flash(c.x + 21, c.y, 0.4)
        case .down: Kit.extrude(Kit.roundedRect(12.6, 30.6, 6.2, cx: c.x, cy: c.y), 1.2, chamfer: 0.45, shine, z: 0.7, name: "Camera housing", in: a); z = 0.75; top = 1.3; flash(c.x, c.y, 1.25); mic(c.x, c.y - 3.9, 1.3)
        case .square: box(30, 31.4, 9); flash(c.x + 7.6, c.y, 1.5); mic(c.x + 7.6, c.y - 8.4, 1.5)
        case .diagonal: box(32.5, 34, 9.5); flash(c.x + 7.6, c.y + 7.8, 1.5); mic(c.x - 7.4, c.y - 7.4, 1.5)
        case .triple: box(35.6, 36.6, 10); flash(c.x + 9, c.y + 11.6, 1.5); if spec.lidar { lidar(c.x + 9, c.y - 11.6, 1.45) }; mic(c.x + 0.4, c.y - 14.6, 1.5)
        case .pill: Kit.extrude(Kit.roundedRect(20, 38, 9.9, cx: c.x, cy: c.y), 1.5, chamfer: 0.6, shine, z: 0.75, name: "Camera housing", in: a); flash(c.x + 17, c.y, 0.4); mic(c.x + 4.2, c.y, 1.5)
        case .single: z = 0.5; flash(c.x + 13.6, c.y, 0.4); mic(c.x + 9, c.y, 0.42)
        case .plateau: Kit.extrude(Kit.squircle(w - 5, 39, 13, cy: c.y), 2.2, chamfer: 0.9, metal, z: 1.0, name: "Camera plateau", in: a); z = 2.05; flash(w/2 - 13, c.y + 10, 2.1); mic(w/2 - 13, c.y - 1, 2.1); lidar(w/2 - 13, c.y - 10.5, 2.1)
        case .bar: Kit.extrude(Kit.squircle(w - 7, 22, 10.4, cy: c.y), 2.2, chamfer: 0.9, shine, z: 1.0, name: "Camera plateau", in: a); z = 2.05; flash(w/2 - 16, c.y, 2.1); mic(w/2 - 24, c.y, 2.1)
        }
        for l in lenses { lens(l.x, l.y, l.r, z) }
        func lidar(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) { _ = Kit.lathe([(2.7, z), (2.7, z + 0.18), (2.4, z + 0.2), (0, z + 0.19)], segments: 60, Mat.pbr(0x08080A, metal: 0.1, rough: 0.1, coat: 1), name: "LiDAR", in: spot(x, y, a)) }
        return n
    }
    private func spot(_ x: CGFloat, _ y: CGFloat, _ p: SCNNode) -> SCNNode { let n = SCNNode(); n.position = SCNVector3(x, y, 0); p.addChildNode(n); return n }
}
