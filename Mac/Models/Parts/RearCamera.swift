import SceneKit
import AppKit

/// iPhone 15 rear dual camera assembly.
/// A visual reconstruction: overall form follows published photos, while buried optics,
/// pin counts and circuit traces are illustrative. No CAD tolerances are claimed.
struct ClaudeRearCamera {
    func make() -> SCNNode {
        let root = SCNNode()
        root.name = "iPhone 15 rear cameras (illustrative)"
        // Built with the lenses facing +Z, then turned to face the back of the phone.
        let a = SCNNode()
        a.eulerAngles.y = .pi
        root.addChildNode(a)

        bracket(in: a)
        module(main: false, x: -7.1, y: 7.1, in: a)
        module(main: true, x: 6.9, y: -6.9, in: a)

        // Flexes leave the display side of each can, fold over, and run down to the logic board.
        Kit.ribbon([(6.9, -13.6, -2.2), (6.9, -15.4, -2.5), (6.9, -17.2, -3.1), (6.9, -19.6, -3.2), (6.9, -22, -3.2)], width: 6.4, Mat.polyimide, name: "Main flex", in: a)
        tail(x: 6.9, y: -22.6, z: -3.2, w: 9.4, pins: 22, in: a)
        Kit.ribbon([(-7.1, 1.9, -2.2), (-7.1, -0.4, -2.5), (-7.1, -4, -3.0), (-7.1, -11, -3.1), (-7.1, -16.4, -3.2)], width: 5.2, Mat.polyimide, name: "Ultra Wide flex", in: a)
        tail(x: -7.1, y: -17, z: -3.2, w: 7.6, pins: 17, in: a)
        return root
    }

    /// Any other phone: one module per lens on a plain bracket, sized to fit between its neighbours.
    func make(_ lenses: [PhoneShape.Lens]) -> SCNNode {
        let root = SCNNode(), a = SCNNode(); root.name = "Rear cameras (illustrative)"; a.eulerAngles.y = .pi; root.addChildNode(a)
        var holes: [NSBezierPath] = [], box = NSRect.null
        for (i, l) in lenses.enumerated() {
            let near = lenses.enumerated().filter { $0.offset != i }.map { max(abs($0.element.x - l.x), abs($0.element.y - l.y)) }.min() ?? 99, main = l.name.hasPrefix("Main")
            let size = min(main ? 15.4 : 12.2, near - 0.8, l.r * 2.2), k = size / (main ? 15.4 : 12.2)
            let m = SCNNode(); m.position = SCNVector3(l.x, l.y, 0); m.scale = SCNVector3(k, k, 1); a.addChildNode(m); module(main: main, x: 0, y: 0, label: l.name.replacingOccurrences(of: " camera", with: "").uppercased(), in: m)
            holes.append(Kit.roundedRect(size + 0.3, size + 0.3, 1.3 * k, cx: l.x, cy: l.y)); box = box.union(NSRect(x: l.x - size/2 - 1.2, y: l.y - size/2 - 1.2, width: size + 2.4, height: size + 2.4))
            let end = (lenses.map(\.y).min() ?? 0) - size/2 - 6 - CGFloat(i % 2) * 4, x = l.x + (lenses.contains { $0.y < l.y - 1 && abs($0.x - l.x) < 2 } ? -size * 0.2 : 0)
            Kit.ribbon([(x, l.y - size/2 + 1, -2.2), (x, l.y - size/2 - 1, -2.6), (x, (l.y - size/2 + end)/2, -3.1), (x, end, -3.2)], width: size * 0.4, Mat.polyimide, name: "Flex", in: a); tail(x: x, y: end - 0.6, z: -3.2, w: size * 0.56, pins: 14, in: a)
        }
        Kit.extrude(Kit.cut(Kit.roundedRect(box.width, box.height, 1.6, cx: box.midX, cy: box.midY), holes), 0.42, chamfer: 0.09, Mat.steel, z: 0.9, name: "Stamped bracket", in: a)
        return root
    }

    private func tail(x: CGFloat, y: CGFloat, z: CGFloat, w: CGFloat, pins: Int, in p: SCNNode) {
        Kit.extrude(Kit.roundedRect(w + 1, 3.6, 0.7, cx: x, cy: y), 0.22, chamfer: 0.04, Mat.polyimide, z: z, in: p)
        Kit.extrude(Kit.roundedRect(w + 0.4, 3.1, 0.5, cx: x, cy: y), 0.3, chamfer: 0.08, Mat.steel, z: z + 0.24, name: "Stiffener", in: p)
        Kit.connector(w, 2.5, pins: pins, x: x, y: y, z: z - 0.1, faceUp: false, in: p)
        for i in 0..<5 { Kit.box(0.6, 0.32, 0.3, i % 2 == 0 ? Mat.copper : Mat.connector, x: x - 1.8 + CGFloat(i) * 0.9, y: y + 2.5, z: z + 0.2, in: p) }
    }

    private func bracket(in p: SCNNode) {
        // One stamped plate holding both modules, with openings for the cans and screw ears.
        let outline = Kit.polygon([(-14.9, 14.9), (0.7, 14.9), (0.7, 2.5), (16.1, 2.5), (16.1, -16.1), (-2.5, -16.1), (-2.5, -0.7), (-14.9, -0.7)], radius: 1.1)
        let holes = [Kit.roundedRect(12.5, 12.5, 1.3, cx: -7.1, cy: 7.1), Kit.roundedRect(15.7, 15.7, 1.4, cx: 6.9, cy: -6.9),
                     Kit.circle(0.45, cx: -14.05, cy: 14.05), Kit.circle(0.45, cx: 15.35, cy: -15.35)]
        Kit.extrude(Kit.cut(outline, holes), 0.42, chamfer: 0.09, Mat.steel, z: 0.9, name: "Stamped bracket", in: p)
        let ears: [(CGFloat, CGFloat, CGFloat)] = [(3.2, 12.9, 0), (-5.1, -13.6, 0), (14.3, 5.0, 0)]
        for (x, y, _) in ears {
            Kit.extrude(Kit.cut(Kit.circle(1.75, cx: x, cy: y), [Kit.circle(0.85, cx: x, cy: y)]), 0.42, chamfer: 0.09, Mat.steel, z: 0.9, in: p)
            Kit.screw(1.15, x: x, y: y, z: 1.35, in: p)
        }
        Kit.box(2.6, 1.9, 0.42, Mat.steel, x: 1.1, y: 12.9, z: 0.9, r: 0.08, in: p)
        Kit.box(1.9, 2.2, 0.42, Mat.steel, x: -3.0, y: -13.6, z: 0.9, r: 0.08, in: p)
        Kit.box(1.9, 2.0, 0.42, Mat.steel, x: 14.3, y: 2.9, z: 0.9, r: 0.08, in: p)
        // Earthing springs
        for (x, y) in [(CGFloat(-12.2), CGFloat(-1.0)), (11.8, -16.4), (-2.2, 14.5)] {
            Kit.ribbon([(x, y, 1.1), (x, y + 0.5, 1.5), (x, y + 1.1, 1.75), (x, y + 1.7, 1.45)], width: 1.0, thickness: 0.12, Mat.gold, in: p)
        }
    }

    private func module(main: Bool, x: CGFloat, y: CGFloat, label: String? = nil, in p: SCNNode) {
        let m = SCNNode()
        m.name = main ? "Main camera" : "Ultra Wide camera"
        m.position = SCNVector3(x, y, 0)
        p.addChildNode(m)
        let s: CGFloat = main ? 15.4 : 12.2
        let r: CGFloat = main ? 5.75 : 4.5

        // Sensor substrate, then the stamped can over it
        Kit.extrude(Kit.roundedRect(s + 0.5, s + 0.5, 0.9), 0.5, chamfer: 0.05, Mat.blackSatin, z: -2.1, name: "Sensor board", in: m)
        Kit.extrude(Kit.roundedRect(s, s, 1.2), 3.3, chamfer: 0.35, Mat.steel, z: -0.2, name: "Shield can", in: m)
        // Seam and spot welds around the can
        Kit.extrude(Kit.cut(Kit.roundedRect(s + 0.14, s + 0.14, 1.25), [Kit.roundedRect(s - 0.3, s - 0.3, 1.1)]), 0.16, chamfer: 0.04, Mat.darkSteel, z: -1.15, in: m)
        for i in 0..<7 {
            let t = (CGFloat(i) - 3) * s / 8.4
            for q: CGFloat in [-1, 1] {
                let w1 = SCNNode(geometry: SCNSphere(radius: 0.2)); w1.geometry!.materials = [Mat.darkSteel]
                w1.scale = SCNVector3(1, 1, 0.3); w1.position = SCNVector3(t, q * s / 2, -0.5); w1.eulerAngles.x = .pi / 2
                m.addChildNode(w1)
                let w2 = w1.clone(); w2.position = SCNVector3(q * s / 2, t, -0.5); w2.eulerAngles = SCNVector3(0, CGFloat.pi / 2, 0)
                m.addChildNode(w2)
            }
        }
        // Moulded actuator cover with corner pockets
        let pockets = [(1, 1), (-1, 1), (-1, -1), (1, -1)].map { Kit.circle(0.75, cx: CGFloat($0.0) * (s/2 - 1.6), cy: CGFloat($0.1) * (s/2 - 1.6)) }
        Kit.extrude(Kit.cut(Kit.squircle(s - 0.9, s - 0.9, 1.9), [Kit.circle(r + 0.5)] + pockets), 0.75, chamfer: 0.16, Mat.blackMatte, z: 1.72, name: "Actuator cover", in: m)
        for (i, j) in [(1, 1), (-1, 1), (-1, -1), (1, -1)] {
            let px = CGFloat(i) * (s/2 - 1.6), py = CGFloat(j) * (s/2 - 1.6)
            _ = Kit.lathe([(0, 1.62), (0.5, 1.62), (0.62, 1.5), (0.62, 1.2)], segments: 32, Mat.gold, in: place(px, py, m))
        }
        if main {
            // Suspension wires of the sensor-shift stage, visible in the gap round the barrel
            for k in 0..<4 {
                let t = CGFloat(k) * .pi / 2 + .pi / 4
                Kit.box(1.5, 0.22, 0.18, Mat.copper, x: cos(t) * (r + 0.75), y: sin(t) * (r + 0.75), z: 2.12, in: m).eulerAngles.z = t + .pi / 2
            }
        }
        lens(r: r, main: main, in: m)
        etch(main: main, s: s, label: label, in: m)
    }

    private func place(_ x: CGFloat, _ y: CGFloat, _ p: SCNNode) -> SCNNode {
        let n = SCNNode(); n.position = SCNVector3(x, y, 0); p.addChildNode(n); return n
    }

    private func lens(r: CGFloat, main: Bool, in m: SCNNode) {
        let top: CGFloat = main ? 5.0 : 4.5
        let clear = r * (main ? 0.56 : 0.46)   // clear aperture of the front element
        // Barrel: seat, knurled grip, shoulder, polished lip, then the stepped light baffle inside
        var barrel: [(CGFloat, CGFloat)] = [(r + 0.35, 1.5), (r + 0.35, 2.35), (r + 0.12, 2.5)]
        for i in 0..<6 { let z = 2.6 + CGFloat(i) * 0.2; barrel += [(r + 0.1, z), (r + 0.1, z + 0.09), (r - 0.02, z + 0.11), (r - 0.02, z + 0.18)] }
        barrel += [(r - 0.05, 3.9), (r - 0.1, top - 0.35), (r - 0.25, top - 0.1), (r - 0.5, top), (r - 0.85, top)]
        _ = Kit.lathe(barrel, segments: 160, Mat.anodised, name: "Lens barrel", in: m)
        var baffle: [(CGFloat, CGFloat)] = [(r - 0.85, top)]
        let steps = 7
        for i in 0..<steps {
            let f = CGFloat(i + 1) / CGFloat(steps)
            let rr = (r - 0.85) + (clear - (r - 0.85)) * f
            let z = top - 1.15 * f
            baffle += [(baffle.last!.0, z), (rr, z)]
        }
        _ = Kit.lathe(baffle, segments: 160, Mat.blackMatte, name: "Baffle", in: m)
        _ = Kit.lathe([(r - 0.5, top + 0.01), (r - 0.56, top + 0.05), (r - 0.7, top + 0.05), (r - 0.76, top + 0.01)], segments: 160, Mat.darkSteel, in: m)

        // Glass stack: curved elements with separate coatings, so reflections shift as it turns.
        func element(_ rad: CGFloat, z: CGFloat, sag: CGFloat, tint: Int, alpha: CGFloat, name: String) {
            let pts = (0...26).map { i -> (CGFloat, CGFloat) in
                let q = CGFloat(i) / 26
                return (rad * q, z - sag * q * q)
            }
            _ = Kit.lathe(pts, segments: 128, Mat.glass(tint, alpha: alpha), name: name, in: m)
        }
        func spacer(_ outer: CGFloat, _ inner: CGFloat, z: CGFloat) {
            _ = Kit.lathe([(outer, z), (inner + 0.12, z), (inner, z - 0.1), (inner, z - 0.28)], segments: 128, Mat.blackSatin, in: m)
        }
        element(clear, z: top - 1.0, sag: main ? 0.45 : 0.8, tint: 0x7F9BD8, alpha: 0.16, name: "Front element")
        spacer(clear, clear * 0.8, z: top - 1.7)
        element(clear * 0.82, z: top - 1.75, sag: -0.3, tint: 0x9A6AD0, alpha: 0.2, name: "Second element")
        spacer(clear * 0.84, clear * 0.62, z: top - 2.3)
        element(clear * 0.64, z: top - 2.2, sag: 0.35, tint: 0x57B79A, alpha: 0.22, name: "Third element")
        spacer(clear * 0.66, clear * 0.42, z: top - 2.8)
        element(clear * 0.44, z: top - 2.75, sag: 0.2, tint: 0x3A2A66, alpha: 0.5, name: "Stop")
        // Dark sensor well at the bottom
        _ = Kit.lathe([(clear, top - 3.1), (0, top - 3.1)], segments: 64, Mat.pbr(0x05060A, metal: 0.2, rough: 0.15, coat: 1), in: m)
    }

    private func etch(main: Bool, s: CGFloat, label: String?, in m: SCNNode) {
        // Markings on the display side of the can. Decorative: not real part or serial numbers.
        let ink = NSColor(white: 0.16, alpha: 0.85)
        let z: CGFloat = -2.37
        Kit.extrude(Kit.roundedRect(s - 1.4, s - 1.4, 0.8), 0.12, chamfer: 0.03, Mat.nickel, z: z + 0.04, name: "Rear plate", in: m)
        Kit.decal(Tex.matrix(main ? 91 : 57, ink: ink), 3.1, 3.1, x: s/2 - 3.2, y: s/2 - 3.2, z: z - 0.04, facingBack: true, in: m)
        let t = Tex.text([(label ?? (main ? "MAIN" : "ULTRA WIDE"), 54, true), ("ILLUSTRATIVE", 34, false), ("NOT A PART No.", 34, false)], w: 420, h: 190, ink: ink, mono: true)
        Kit.decal(t, 6.6, 2.98, x: s/2 - 4.8, y: -s/2 + 2.8, z: z - 0.04, facingBack: true, in: m)
    }
}
