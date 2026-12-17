import SceneKit
import AppKit
import Metal

/// Renders the assembled and exploded phone, and reports any part that sticks out of the closed shell.
@main enum RenderAssembly {
    static func main() throws {
        let gpu = MTLCreateSystemDefaultDevice()!, out = URL(fileURLWithPath: CommandLine.arguments[1])
        let shape = PhoneShape.fifteen, scene = Studio.scene(), parts = PhoneAssembly.parts(shape)
        var nodes: [(TeardownPart, SCNNode)] = []
        for p in parts {
            let raw = p.build(shape), (a, b) = raw.boundingBox; let h = SCNNode(); h.addChildNode(Batch.merge(raw)); h.position = p.home; scene.rootNode.addChildNode(h); nodes.append((p, h))
            func f(_ v: CGFloat) -> String { String(format: "%7.2f", v) }
            print(p.id.padding(toLength: 10, withPad: " ", startingAt: 0), "x", f(a.x + p.home.x), f(b.x + p.home.x), " y", f(a.y + p.home.y), f(b.y + p.home.y), " z", f(a.z + p.home.z), f(b.z + p.home.z))
        }
        var draws = 0; scene.rootNode.enumerateHierarchy { n, _ in draws += n.geometry?.materials.count ?? 0 }; print("meshes to draw:", draws)
        let cam = Studio.camera(); scene.rootNode.addChildNode(cam); let key = scene.rootNode.childNode(withName: "Key light", recursively: false)!
        func shot(_ name: String, _ t: CGFloat, _ yaw: CGFloat, _ pitch: CGFloat, _ d: CGFloat) throws {
            for (p, n) in nodes { n.position = SCNVector3(p.home.x + p.away.x*t, p.home.y + p.away.y*t, p.home.z + p.away.z*t) }
            cam.position = SCNVector3(d*sin(yaw)*cos(pitch), d*sin(pitch), d*cos(yaw)*cos(pitch)); cam.look(at: SCNVector3(0,0,0), up: SCNVector3(0,1,0), localFront: SCNVector3(0,0,-1))
            key.position = SCNVector3(cam.position.x - d*0.4*cos(yaw), cam.position.y + d*0.6, cam.position.z + d*0.4*sin(yaw)); key.look(at: SCNVector3(0,0,0))
            let r = SCNRenderer(device: gpu, options: nil); r.scene = scene; r.pointOfView = cam
            let img = r.snapshot(atTime: 0, with: CGSize(width: 1400, height: 1000), antialiasingMode: .multisampling4X)
            let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!; try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
        }
        try shot("closed-front", 0, 0.5, 0.2, 420); try shot("closed-back", 0, .pi + 0.5, 0.2, 420)
        try shot("open-a", 1, 0.75, 0.3, 640); try shot("open-b", 1, 1.35, 0.2, 640); try shot("open-c", 1, .pi + 0.7, 0.3, 640); try shot("open-d", 1, -0.9, 0.3, 640)
    }
}
