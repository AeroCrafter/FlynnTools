import SceneKit
import AppKit

/// Geometry and material toolkit for the teardown models.
/// Units are millimetres. +Z faces the display, +Y the top of the phone.
enum Kit {
    // MARK: Paths

    static func roundedRect(_ w: CGFloat, _ h: CGFloat, _ r: CGFloat, cx: CGFloat = 0, cy: CGFloat = 0) -> NSBezierPath {
        let p = NSBezierPath(roundedRect: NSRect(x: cx - w/2, y: cy - h/2, width: w, height: h), xRadius: r, yRadius: r)
        p.flatness = 0.02
        return p
    }

    /// Superellipse-style corners, the continuous curve Apple uses on enclosures.
    static func squircle(_ w: CGFloat, _ h: CGFloat, _ r: CGFloat, cx: CGFloat = 0, cy: CGFloat = 0, steps: Int = 22) -> NSBezierPath {
        let p = NSBezierPath()
        p.flatness = 0.01
        let n: CGFloat = 2.5
        let k = min(r * 1.18, min(w, h) / 2)
        var first = true, start0 = NSPoint.zero, last = NSPoint.zero
        let corners: [(CGFloat, CGFloat, CGFloat)] = [(1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)]
        for (sx, sy, start) in corners {
            for i in 0...steps {
                let a = (start + 90 * CGFloat(i) / CGFloat(steps)) * .pi / 180
                let c = cos(a), s = sin(a)
                let x = pow(abs(c), 2 / n) * k * (c < 0 ? -1 : 1)
                let y = pow(abs(s), 2 / n) * k * (s < 0 ? -1 : 1)
                let pt = NSPoint(x: cx + sx * (w/2 - k) + x, y: cy + sy * (h/2 - k) + y)
                // Bunched points at the ends of each corner make ragged bevels, so keep them apart.
                if first { p.move(to: pt); first = false; start0 = pt; last = pt } else if hypot(pt.x - last.x, pt.y - last.y) > 0.06, hypot(pt.x - start0.x, pt.y - start0.y) > 0.06 { p.line(to: pt); last = pt }
            }
        }
        p.close()
        return p
    }

    static func circle(_ r: CGFloat, cx: CGFloat = 0, cy: CGFloat = 0) -> NSBezierPath {
        let p = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: 2*r, height: 2*r))
        p.flatness = 0.01
        return p
    }

    static func polygon(_ pts: [(CGFloat, CGFloat)], radius: CGFloat = 0) -> NSBezierPath {
        let p = NSBezierPath()
        p.flatness = 0.02
        let v = pts.map { NSPoint(x: $0.0, y: $0.1) }
        guard v.count >= 3 else { return p }
        guard radius > 0 else {
            p.move(to: v[0]); v.dropFirst().forEach { p.line(to: $0) }; p.close(); return p
        }
        let n = v.count
        p.move(to: NSPoint(x: (v[n-1].x + v[0].x)/2, y: (v[n-1].y + v[0].y)/2))
        for i in 0..<n { p.appendArc(from: v[i], to: v[(i+1) % n], radius: radius) }
        p.close()
        return p
    }

    /// Cuts holes using the even-odd rule.
    static func cut(_ outer: NSBezierPath, _ holes: [NSBezierPath]) -> NSBezierPath {
        let p = outer.copy() as! NSBezierPath
        p.flatness = 0.01   // the outer path's value also applies to the holes, so keep it fine
        holes.forEach { p.append($0) }
        p.windingRule = .evenOdd
        return p
    }

    // MARK: Nodes

    @discardableResult
    static func extrude(_ path: NSBezierPath, _ depth: CGFloat, chamfer: CGFloat = 0, _ mat: SCNMaterial,
                        side: SCNMaterial? = nil, z: CGFloat = 0, name: String? = nil, in parent: SCNNode? = nil) -> SCNNode {
        let s = SCNShape(path: path, extrusionDepth: depth)
        s.chamferRadius = chamfer
        s.chamferMode = .both
        if chamfer > 0 {
            // Quarter-round edge, so bevels catch light like machined metal.
            let c = NSBezierPath()
            c.move(to: NSPoint(x: 0, y: 1))
            c.curve(to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
            c.flatness = 0.04
            s.chamferProfile = c
        }
        // front, back, sides, front chamfer, back chamfer
        let sd = side ?? mat
        s.materials = [mat, mat, sd, sd, sd]
        let n = SCNNode(geometry: s)
        n.position.z = z
        n.name = name
        parent?.addChildNode(n)
        return n
    }

    /// Revolves a profile of (radius, z) points around Z. Edges sharper than 28° stay crisp.
    static func lathe(_ profile: [(CGFloat, CGFloat)], segments: Int = 128, _ mat: SCNMaterial,
                      name: String? = nil, in parent: SCNNode? = nil) -> SCNNode {
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], uvs: [CGPoint] = [], index: [Int32] = []
        let count = profile.count
        func faceNormal(_ i: Int) -> (CGFloat, CGFloat) {
            let a = profile[i], b = profile[i + 1]
            let dr = b.0 - a.0, dz = b.1 - a.1
            let l = max(hypot(dr, dz), 1e-6)
            return (dz / l, -dr / l)
        }
        for i in 0..<(count - 1) {
            let n = faceNormal(i)
            func blended(_ j: Int) -> (CGFloat, CGFloat) {
                guard j >= 0, j < count - 1 else { return n }
                let m = faceNormal(j)
                guard m.0 * n.0 + m.1 * n.1 > 0.88 else { return n }
                let x = m.0 + n.0, y = m.1 + n.1, l = max(hypot(x, y), 1e-6)
                return (x / l, y / l)
            }
            let na = blended(i - 1), nb = blended(i + 1)
            let base = Int32(vertices.count)
            for s in 0...segments {
                let t = CGFloat(s) / CGFloat(segments) * 2 * .pi
                let c = cos(t), q = sin(t)
                for (pt, nn, v) in [(profile[i], na, CGFloat(i)), (profile[i + 1], nb, CGFloat(i + 1))] {
                    vertices.append(SCNVector3(pt.0 * c, pt.0 * q, pt.1))
                    normals.append(SCNVector3(nn.0 * c, nn.0 * q, nn.1))
                    uvs.append(CGPoint(x: CGFloat(s) / CGFloat(segments) * 8, y: v / CGFloat(count - 1)))
                }
            }
            for s in 0..<Int32(segments) {
                let a = base + s * 2
                index += [a, a + 2, a + 1, a + 1, a + 2, a + 3]
            }
        }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals),
                                      SCNGeometrySource(textureCoordinates: uvs)],
                            elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
        g.materials = [Mat.twoSided(mat)]
        let n = SCNNode(geometry: g)
        n.name = name
        parent?.addChildNode(n)
        return n
    }

    @discardableResult
    static func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ mat: SCNMaterial, x: CGFloat = 0, y: CGFloat = 0, z: CGFloat = 0,
                    r: CGFloat = 0.05, in parent: SCNNode) -> SCNNode {
        let b = SCNBox(width: w, height: h, length: d, chamferRadius: min(r, min(w, h, d) * 0.48))
        b.chamferSegmentCount = 3
        b.materials = [mat]
        let n = SCNNode(geometry: b)
        n.position = SCNVector3(x, y, z)
        parent.addChildNode(n)
        return n
    }

    /// A flat image laid on a surface (laser etching, printed labels, silkscreen).
    @discardableResult
    static func decal(_ image: NSImage, _ w: CGFloat, _ h: CGFloat, x: CGFloat, y: CGFloat, z: CGFloat, facingBack: Bool = false,
                      metal: CGFloat = 0, rough: CGFloat = 0.6, in parent: SCNNode) -> SCNNode {
        let p = SCNPlane(width: w, height: h)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = image
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.metalness.contents = metal
        m.roughness.contents = rough
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        p.materials = [m]
        let n = SCNNode(geometry: p)
        n.position = SCNVector3(x, y, z)
        if facingBack { n.eulerAngles.y = .pi }
        n.renderingOrder = 5
        parent.addChildNode(n)
        return n
    }

    /// Phillips or tri-point screw, head facing -Z unless flipped.
    static func screw(_ r: CGFloat, x: CGFloat, y: CGFloat, z: CGFloat, up: Bool = true, length: CGFloat = 1.6, tri: Bool = false, in parent: SCNNode) {
        let n = SCNNode()
        n.name = "Screw"
        let s: CGFloat = up ? 1 : -1
        _ = lathe([(0, -0.22), (r*0.42, -0.22), (r*0.46, 0), (r*0.86, 0), (r, -0.1), (r, -0.34), (r*0.55, -0.36), (r*0.5, -length), (0, -length)],
                  segments: 36, Mat.screw, in: n)
        for i in 0..<(tri ? 3 : 2) {
            let slot = box(r * (tri ? 0.55 : 1.05), r*0.2, 0.06, Mat.blackMatte, z: 0.005, r: 0.01, in: n)
            slot.eulerAngles.z = CGFloat(i) * (tri ? 2 * .pi / 3 : .pi / 2) + 0.4
            if tri { slot.position.x = cos(slot.eulerAngles.z) * r * 0.25; slot.position.y = sin(slot.eulerAngles.z) * r * 0.25 }
        }
        if s < 0 { n.eulerAngles.y = .pi }
        n.position = SCNVector3(x, y, z)
        parent.addChildNode(n)
    }

    /// Ribbon cable that follows a 3D centre line, with a real bend instead of a flat strip.
    static func ribbon(_ pts: [(CGFloat, CGFloat, CGFloat)], width: CGFloat, thickness: CGFloat = 0.14, _ mat: SCNMaterial,
                       across: SCNVector3 = SCNVector3(1, 0, 0), name: String? = nil, in parent: SCNNode) {
        // Catmull-Rom smoothing
        var line: [SCNVector3] = []
        func at(_ i: Int) -> (CGFloat, CGFloat, CGFloat) { pts[min(max(i, 0), pts.count - 1)] }
        for i in 0..<(pts.count - 1) {
            let a = at(i-1), b = at(i), c = at(i+1), d = at(i+2)
            for s in 0..<14 {
                let t = CGFloat(s) / 14
                func f(_ p0: CGFloat, _ p1: CGFloat, _ p2: CGFloat, _ p3: CGFloat) -> CGFloat {
                    let linear = (p2 - p0) * t
                    let quad = (2*p0 - 5*p1 + 4*p2 - p3) * t * t
                    let cubic = (3*p1 - p0 - 3*p2 + p3) * t * t * t
                    return 0.5 * (2*p1 + linear + quad + cubic)
                }
                line.append(SCNVector3(f(a.0, b.0, c.0, d.0), f(a.1, b.1, c.1, d.1), f(a.2, b.2, c.2, d.2)))
            }
        }
        let e = pts.last!
        line.append(SCNVector3(e.0, e.1, e.2))
        var v: [SCNVector3] = [], n: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = []
        let ax = simd_normalize(simd_float3(across))
        for side: Float in [1, -1] {
            let base = Int32(v.count)
            for (i, p) in line.enumerated() {
                let q = simd_float3(line[min(i+1, line.count-1)]) - simd_float3(line[max(i-1, 0)])
                let normal = simd_normalize(simd_cross(ax, simd_normalize(q))) * side
                for s: Float in [-1, 1] {
                    v.append(SCNVector3(simd_float3(p) + ax * s * Float(width/2) + normal * Float(thickness/2)))
                    n.append(SCNVector3(normal))
                    uv.append(CGPoint(x: CGFloat(s + 1) / 2, y: CGFloat(i) / CGFloat(line.count - 1) * 4))
                }
            }
            for i in 0..<Int32(line.count - 1) {
                let a = base + i*2
                idx += side > 0 ? [a, a+1, a+2, a+1, a+3, a+2] : [a, a+2, a+1, a+1, a+2, a+3]
            }
        }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n), SCNGeometrySource(textureCoordinates: uv)],
                            elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        g.materials = [Mat.twoSided(mat)]
        let node = SCNNode(geometry: g)
        node.name = name
        parent.addChildNode(node)
    }

    /// Board-to-board press connector with two rows of plated contacts.
    static func connector(_ w: CGFloat, _ h: CGFloat, pins: Int, x: CGFloat, y: CGFloat, z: CGFloat, faceUp: Bool = true, turned: Bool = false, in parent: SCNNode) {
        let n = SCNNode()
        n.name = "Connector"
        extrude(cut(roundedRect(w, h, 0.25), [roundedRect(w - 0.7, h - 0.75, 0.15)]), 0.62, chamfer: 0.06, Mat.connector, z: 0.31, in: n)
        box(w - 0.6, h - 0.65, 0.24, Mat.connector, z: 0.12, in: n)
        box(w - 1.3, h * 0.22, 0.46, Mat.connector, z: 0.26, in: n)
        let pitch = (w - 1.3) / CGFloat(max(pins - 1, 1))
        for i in 0..<pins {
            for s: CGFloat in [-1, 1] {
                box(pitch * 0.52, h * 0.2, 0.1, Mat.gold, x: -(w - 1.3)/2 + CGFloat(i) * pitch, y: s * h * 0.26, z: 0.31, r: 0.02, in: n)
            }
        }
        for s: CGFloat in [-1, 1] { box(0.34, h * 0.8, 0.5, Mat.gold, x: s * (w/2 - 0.12), z: 0.28, r: 0.05, in: n) }
        n.position = SCNVector3(x, y, z)
        if !faceUp { n.eulerAngles.y = .pi }
        if turned { n.eulerAngles.z = .pi / 2 }
        parent.addChildNode(n)
    }
}

// MARK: - Materials

enum Mat {
    static func pbr(_ hex: Int, metal: CGFloat, rough: CGFloat, coat: CGFloat = 0, alpha: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color(hex)
        m.metalness.contents = metal
        m.roughness.contents = rough
        if coat > 0 { m.clearCoat.contents = coat; m.clearCoatRoughness.contents = 0.05 }
        if alpha < 1 { m.transparency = alpha; m.blendMode = .alpha; m.writesToDepthBuffer = false }
        return m
    }
    static func color(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
    }
    /// One shared two-sided copy per material, so merged meshes stay few.
    private static let copies = NSMapTable<SCNMaterial, SCNMaterial>.strongToStrongObjects()
    private static let gate = NSLock()
    static func twoSided(_ m: SCNMaterial) -> SCNMaterial {
        if m.isDoubleSided { return m }
        gate.lock(); defer { gate.unlock() }
        if let c = copies.object(forKey: m) { return c }
        let c = m.copy() as! SCNMaterial; c.isDoubleSided = true; copies.setObject(c, forKey: m); return c
    }
    private static func textured(_ m: SCNMaterial, normal: NSImage, scale: CGFloat, strength: CGFloat) -> SCNMaterial {
        m.normal.contents = normal
        m.normal.intensity = strength
        m.normal.wrapS = .repeat; m.normal.wrapT = .repeat
        m.normal.mipFilter = .linear
        m.normal.contentsTransform = SCNMatrix4MakeScale(scale, scale, 1)
        return m
    }
    static let steel = textured(pbr(0xC9CACB, metal: 1, rough: 0.3), normal: Tex.brushed, scale: 0.06, strength: 0.07)
    static let nickel = textured(pbr(0xB9B6AE, metal: 1, rough: 0.36), normal: Tex.grain, scale: 1.2, strength: 0.08)
    static let darkSteel = textured(pbr(0x6C6E72, metal: 1, rough: 0.38), normal: Tex.grain, scale: 1.2, strength: 0.1)
    static let screw = pbr(0xD8D6D0, metal: 1, rough: 0.2)
    static let gold = pbr(0xF2C36B, metal: 1, rough: 0.22)
    static let copper = pbr(0xC77B4A, metal: 1, rough: 0.32)
    static let graphite = textured(pbr(0x2B2C2F, metal: 0.35, rough: 0.5), normal: Tex.grain, scale: 1.2, strength: 0.15)
    static let blackMatte = textured(pbr(0x0B0B0C, metal: 0, rough: 0.72), normal: Tex.grain, scale: 1.2, strength: 0.12)
    static let blackSatin = pbr(0x0E0F11, metal: 0.1, rough: 0.34)
    static let anodised = textured(pbr(0x1B1C1F, metal: 0.85, rough: 0.36), normal: Tex.grain, scale: 1.2, strength: 0.08)
    static let connector = pbr(0x141417, metal: 0, rough: 0.45)
    static let polyimide: SCNMaterial = {
        let m = pbr(0xFFFFFF, metal: 0.05, rough: 0.42, coat: 0.35)
        m.diffuse.contents = Tex.flex; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8
        m.diffuse.wrapT = .repeat
        return m
    }()
    static let blackFlex: SCNMaterial = {
        let m = pbr(0xFFFFFF, metal: 0.05, rough: 0.46, coat: 0.25)
        m.diffuse.contents = Tex.flexBlack; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8
        m.diffuse.wrapT = .repeat
        return m
    }()
    static func glass(_ tint: Int, alpha: CGFloat) -> SCNMaterial {
        // The tint colours the reflection, the way an anti-reflective coating does, not the glass body.
        let m = pbr(tint, metal: 1, rough: 0.03, alpha: alpha)
        m.isDoubleSided = true
        return m
    }
}

// MARK: - Procedural textures

enum Tex {
    /// Deterministic noise, so a model looks the same on every launch.
    struct Rand { var s: UInt64; mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF) } }

    static func draw(_ w: Int, _ h: Int, _ body: (CGContext) -> Void) -> NSImage {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = NSGraphicsContext(cgContext: c, flipped: false)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g
        body(c)
        NSGraphicsContext.restoreGraphicsState()
        return NSImage(cgImage: c.makeImage()!, size: NSSize(width: w, height: h))
    }

    static func normalMap(_ n: Int, _ height: [CGFloat], _ k: CGFloat) -> NSImage {
        var px = [UInt8](repeating: 255, count: n * n * 4)
        for y in 0..<n { for x in 0..<n {
            let dx = (height[y*n + (x+1) % n] - height[y*n + (x+n-1) % n]) * k
            let dy = (height[((y+1) % n)*n + x] - height[((y+n-1) % n)*n + x]) * k
            let l = sqrt(dx*dx + dy*dy + 1)
            px[(y*n + x)*4] = UInt8((-dx/l*0.5 + 0.5) * 255)
            px[(y*n + x)*4 + 1] = UInt8((-dy/l*0.5 + 0.5) * 255)
            px[(y*n + x)*4 + 2] = UInt8((1/l*0.5 + 0.5) * 255)
        } }
        let data = CGDataProvider(data: Data(px) as CFData)!
        let img = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n*4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        return NSImage(cgImage: img, size: NSSize(width: n, height: n))
    }
    static let grain: NSImage = {
        var r = Rand(s: 7)
        return normalMap(256, (0..<256*256).map { _ in r.next() }, 0.8)
    }()
    static let brushed: NSImage = {
        var r = Rand(s: 11); let n = 256
        var h = [CGFloat](repeating: 0, count: n*n)
        for y in 0..<n { var v = r.next(); for x in 0..<n { if r.next() > 0.94 { v = r.next() }; h[y*n + x] = v } }
        return normalMap(n, h, 0.7)
    }()
    private static func flexImage(_ base: Int, _ trace: Int) -> NSImage {
        draw(256, 512) { c in
            c.setFillColor(Mat.color(base).cgColor); c.fill(CGRect(x: 0, y: 0, width: 256, height: 512))
            c.setStrokeColor(Mat.color(trace).cgColor)
            for i in 0..<17 { c.setLineWidth(i % 5 == 0 ? 9 : 5); let x = 18 + CGFloat(i) * 13.8; c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x, y: 512)); c.strokePath() }
            c.setStrokeColor(Mat.color(0x000000, 0.35).cgColor); c.setLineWidth(6); c.stroke(CGRect(x: 2, y: -10, width: 252, height: 540))
        }
    }
    static let flex = flexImage(0xA8601F, 0xC27A35)
    static let flexBlack = flexImage(0x17171A, 0x232327)

    static func text(_ lines: [(String, CGFloat, Bool)], w: Int, h: Int, ink: NSColor, mono: Bool = false) -> NSImage {
        draw(w, h) { _ in
            var y = CGFloat(h)
            for (s, size, bold) in lines {
                let f = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .medium) : NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
                y -= size * 1.28
                (s as NSString).draw(at: NSPoint(x: 8, y: y), withAttributes: [.font: f, .foregroundColor: ink])
            }
        }
    }
    /// Decorative data-matrix pattern. It encodes nothing.
    static func matrix(_ seed: UInt64, ink: NSColor, n: Int = 18) -> NSImage {
        var r = Rand(s: seed)
        return draw(n*8, n*8) { c in
            c.setFillColor(ink.cgColor)
            for y in 0..<n { for x in 0..<n where x == 0 || y == 0 || (x == n-1 && y % 2 == 0) || (y == n-1 && x % 2 == 0) || r.next() > 0.52 {
                c.fill(CGRect(x: x*8, y: y*8, width: 8, height: 8)) } }
        }
    }
}

// MARK: - Studio

enum Studio {
    /// Float environment with softboxes brighter than white, so metal gets real highlights.
    static let environment: CGImage = {
        let w = 1024, h = 512
        var px = [Float](repeating: 1, count: w*h*4)
        // centre (u, v), half size, brightness, warmth
        let lights: [(Float, Float, Float, Float, Float, Float)] = [
            (0.20, 0.24, 0.06, 0.12, 3.4, 1.0), (0.52, 0.14, 0.12, 0.035, 2.8, 0.98), (0.80, 0.30, 0.035, 0.16, 3.0, 1.03),
            (0.36, 0.55, 0.010, 0.22, 1.8, 1.0), (0.66, 0.60, 0.010, 0.2, 1.5, 1.0), (0.95, 0.12, 0.05, 0.04, 2.4, 0.97)]
        for y in 0..<h { for x in 0..<w {
            let u = Float(x)/Float(w), v = Float(y)/Float(h)
            let sky: Float = 0.26 - 0.2 * v
            var rgb = SIMD3<Float>(sky, sky * 1.01, sky * 1.05)
            for (cx, cy, hw, hh, b, warm) in lights {
                var dx = abs(u - cx); dx = min(dx, 1 - dx)
                let ex = max(dx - hw, 0) / 0.02, ey = max(abs(v - cy) - hh, 0) / 0.03
                let f = exp(-(ex*ex + ey*ey)) * b
                rgb += SIMD3(f * warm, f, f * (2 - warm))
            }
            let i = (y*w + x)*4
            px[i] = rgb.x; px[i+1] = rgb.y; px[i+2] = rgb.z
        } }
        let data = px.withUnsafeBytes { Data($0) } as CFData
        return CGImage(width: w, height: h, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: w*16,
                       space: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()

    static func scene(background: NSColor = NSColor(white: 0.055, alpha: 1)) -> SCNScene {
        let s = SCNScene()
        s.background.contents = background
        s.lightingEnvironment.contents = environment
        s.lightingEnvironment.intensity = 1.0
        let key = SCNNode(); key.light = SCNLight()
        key.light!.type = .directional; key.light!.intensity = 420; key.light!.castsShadow = true
        key.light!.shadowMode = .forward; key.light!.shadowSampleCount = 24; key.light!.shadowRadius = 4; key.light!.shadowBias = 2
        key.light!.shadowMapSize = CGSize(width: 2048, height: 2048); key.light!.automaticallyAdjustsShadowProjection = true
        key.light!.shadowColor = NSColor(white: 0, alpha: 0.6)
        key.name = "Key light"
        key.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        s.rootNode.addChildNode(key)
        return s
    }

    static func camera(fov: CGFloat = 26) -> SCNNode {
        let n = SCNNode(); let c = SCNCamera()
        c.fieldOfView = fov; c.zNear = 1; c.zFar = 4000
        c.wantsHDR = true; c.wantsExposureAdaptation = false; c.exposureOffset = 0
        // SSAO is off: it left dotted edges on fine geometry. Shadows and bevels carry the depth.
        c.bloomIntensity = 0.05; c.bloomThreshold = 1.4; c.bloomBlurRadius = 6
        n.camera = c
        return n
    }
}
