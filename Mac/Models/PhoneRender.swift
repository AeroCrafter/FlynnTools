import SceneKit
import AppKit
import Metal

/// Pictures of a closed iPhone in one of its colours, drawn from FlynnTools' own 3D models (no Apple artwork).
/// The app ships a set made at build time (Tools/renders.sh). Anything missing is drawn here on first use and kept.
enum PhoneRender {
    enum Angle: String, CaseIterable { case front, back, frontSide = "front-side", backSide = "back-side" }

    static func slug(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "").split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-") }
    static func file(_ model: String, _ colour: String, _ angle: Angle) -> String { "\(slug(model))/\(slug(colour))-\(angle.rawValue).png" }

    private static var memory: [String: NSImage] = [:]
    private static var cache: URL { FTPaths.support.appendingPathComponent("renders", isDirectory: true) }

    /// A finished picture, from the app, from this Mac's cache, or nil when it still has to be drawn.
    static func stored(_ spec: PhoneSpec, colour: String, angle: Angle) -> NSImage? {
        let f = file(spec.name, colour, angle)
        if let m = memory[f] { return m }
        let places = [Bundle.main.resourceURL?.appendingPathComponent("Renders/" + f), cache.appendingPathComponent(f)].compactMap { $0 }
        for u in places { if let img = NSImage(contentsOf: u) { memory[f] = img; return img } }
        return nil
    }

    /// Draws, saves to the cache, and returns the picture. Runs on the main thread: SceneKit nodes are built here.
    @MainActor static func draw(_ spec: PhoneSpec, colour: String, angle: Angle, pixels: CGSize = CGSize(width: 900, height: 1200)) -> NSImage? {
        if let s = stored(spec, colour: colour, angle: angle) { return s }
        guard let cg = render(spec, colour: colour, angle: angle, pixels: pixels) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg), f = file(spec.name, colour, angle), u = cache.appendingPathComponent(f)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? rep.representation(using: .png, properties: [:])?.write(to: u, options: .atomic)
        let img = NSImage(size: NSSize(width: pixels.width / 2, height: pixels.height / 2)); img.addRepresentation(rep)
        memory[f] = img
        return img
    }

    /// The raw picture with a transparent background.
    static func render(_ spec: PhoneSpec, colour: String, angle: Angle, pixels: CGSize) -> CGImage? {
        guard let gpu = MTLCreateSystemDefaultDevice() else { return nil }
        let finish = PhoneAssembly.finishes(spec).first { $0.name == colour } ?? PhoneAssembly.finishes(spec).first
        let shape = PhoneShape(spec, finish: finish), scene = Studio.scene(background: .clear)
        for p in PhoneAssembly.parts(shape) { let h = SCNNode(); h.addChildNode(Batch.merge(p.build(shape))); h.position = p.home; scene.rootNode.addChildNode(h) }
        let cam = Studio.camera(fov: 22); scene.rootNode.addChildNode(cam)
        let key = scene.rootNode.childNode(withName: "Key light", recursively: false)
        let yaw: CGFloat = switch angle { case .front: 0; case .back: .pi; case .frontSide: 0.5; case .backSide: .pi + 0.5 }
        // Far enough that the tallest phone fills about 85% of the height.
        // A folding phone is drawn opened flat, so it is framed at its open size.
        let size = spec.folds ? PhoneAssembly.foldingOpen : (w: shape.w, h: shape.h)
        let tall = max(size.h, size.w * pixels.height / pixels.width), d = tall / 0.85 / (2 * tan(11 * .pi / 180)), pitch: CGFloat = 0.06
        cam.position = SCNVector3(d * sin(yaw) * cos(pitch), d * sin(pitch), d * cos(yaw) * cos(pitch))
        cam.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        key?.position = SCNVector3(cam.position.x - d * 0.4 * cos(yaw), cam.position.y + d * 0.6, cam.position.z + d * 0.4 * sin(yaw)); key?.look(at: SCNVector3(0, 0, 0))
        let r = SCNRenderer(device: gpu, options: nil); r.scene = scene; r.pointOfView = cam
        return r.snapshot(atTime: 0, with: pixels, antialiasingMode: .multisampling4X).cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
