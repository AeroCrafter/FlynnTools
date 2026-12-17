import SceneKit
import AppKit
import Metal

@main enum RenderParts {
    static func main() throws {
        guard CommandLine.arguments.count > 1, let gpu = MTLCreateSystemDefaultDevice() else { print("Usage: parts <folder>"); exit(64) }
        let out = URL(fileURLWithPath: CommandLine.arguments[1]), only = Set(CommandLine.arguments.dropFirst(2))
        let f = PhoneShape.fifteen
        let jobs: [(String, () -> SCNNode, CGFloat, CGFloat)] = [
            ("battery", { ClaudeParts.battery() }, 0.45, 0.35), ("board", { ClaudeParts.logicBoard() }, 0.45, 0.4), ("board-back", { ClaudeParts.logicBoard() }, .pi + 0.45, 0.4), ("taptic", { ClaudeParts.taptic() }, 0.4, 0.6), ("speaker", { ClaudeParts.speaker() }, 0.4, 0.6),
            ("usbc", { ClaudeParts.usbC() }, 0.5, -0.5), ("sim", { ClaudeParts.sim() }, 0.4, 0.6), ("truedepth", { ClaudeParts.trueDepth() }, 0.4, 0.5), ("magsafe", { ClaudeParts.magSafe() }, .pi + 0.5, 0.4),
            ("frame", { f.enclosure() }, 0.6, -0.5), ("midplate", { f.midplate() }, 0.4, 0.3), ("display", { f.display() }, 0.4, 0.2), ("display-back", { f.display() }, .pi + 0.5, 0.3),
            ("back15", { f.backGlass() }, .pi + 0.5, 0.35), ("back17", { PhoneShape.all.first { $0.name == "iPhone 17" }!.backGlass() }, .pi + 0.5, 0.35), ("back18", { PhoneShape.all.first { $0.name == "iPhone 18 Pro" }!.backGlass() }, .pi + 0.5, 0.35)]
        for (name, make, yaw, pitch) in jobs where only.isEmpty || only.contains(name) {
            let t0 = Date(), model = make(), (lo, hi) = model.boundingBox
            let scene = Studio.scene(); scene.rootNode.addChildNode(model)
            let c = SCNVector3((lo.x+hi.x)/2, (lo.y+hi.y)/2, (lo.z+hi.z)/2), d = max(hi.x-lo.x, hi.y-lo.y) * 2.45
            let cam = Studio.camera(); cam.position = SCNVector3(c.x + d*sin(yaw)*cos(pitch), c.y + d*sin(pitch), c.z + d*cos(yaw)*cos(pitch)); scene.rootNode.addChildNode(cam); cam.look(at: c, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
            let key = scene.rootNode.childNode(withName: "Key light", recursively: false)!; key.position = SCNVector3(cam.position.x - d*0.4, cam.position.y + d*0.6, cam.position.z); key.look(at: c)
            let r = SCNRenderer(device: gpu, options: nil); r.scene = scene; r.pointOfView = cam
            let img = r.snapshot(atTime: 0, with: CGSize(width: 1600, height: 1200), antialiasingMode: .multisampling4X)
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            let g = NSGraphicsContext(bitmapImageRep: rep)!; g.imageInterpolation = .high; NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g; img.draw(in: NSRect(x: 0, y: 0, width: 800, height: 600)); NSGraphicsContext.restoreGraphicsState()
            try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
            print(name, String(format: "%.1f x %.1f x %.1f mm, %.1f s", hi.x-lo.x, hi.y-lo.y, hi.z-lo.z, Date().timeIntervalSince(t0)))
        }
    }
}
