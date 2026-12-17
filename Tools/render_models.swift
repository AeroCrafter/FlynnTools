import SceneKit
import AppKit
import Metal

/// Draws every model front, back and opened on contact sheets, and reports parts that stick out of the closed phone.
/// Usage: models <output folder> [name filter]
@main enum RenderModels {
    static func main() throws {
        let gpu = MTLCreateSystemDefaultDevice()!, out = URL(fileURLWithPath: CommandLine.arguments[1]), only = CommandLine.arguments.dropFirst(2).first
        let shapes = PhoneShape.all.filter { only == nil || $0.name.contains(only!) }; var bad = 0
        let tile = CGSize(width: 480, height: 400), rows = 4
        for page in stride(from: 0, to: shapes.count, by: rows) {
            let group = Array(shapes[page..<min(page + rows, shapes.count)]), sheet = NSImage(size: NSSize(width: tile.width * 4, height: tile.height * CGFloat(group.count)))
            for (row, shape) in group.enumerated() { try autoreleasepool {
                let scene = Studio.scene(), parts = PhoneAssembly.parts(shape); var nodes: [(TeardownPart, SCNNode)] = []
                let lim = shape.spec.folds ? (82.3, 58.9, 2.6) : (shape.w/2, shape.h/2, shape.d/2)
                for p in parts {
                    let raw = p.build(shape), (a, b) = raw.boundingBox, h = SCNNode(); h.addChildNode(Batch.merge(raw)); h.position = p.home; scene.rootNode.addChildNode(h); nodes.append((p, h))
                    let over = max(-(a.x + p.home.x) - lim.0, b.x + p.home.x - lim.0, -(a.y + p.home.y) - lim.1, b.y + p.home.y - lim.1), front = b.z + p.home.z - lim.2, rear = -(a.z + p.home.z) - lim.2
                    if !["frame", "screws"].contains(p.id), over > 0.3 || front > 0.3 || rear > (["back", "camera", "lidar"].contains(p.id) ? 4.6 : 0.1) { print("OUTSIDE \(shape.name) \(p.id): side \(String(format: "%.1f", over)) front \(String(format: "%.1f", front)) rear \(String(format: "%.1f", rear))"); bad += 1 }
                }
                let cam = Studio.camera(); scene.rootNode.addChildNode(cam); let key = scene.rootNode.childNode(withName: "Key light", recursively: false)!
                func shot(_ col: Int, _ t: CGFloat, _ yaw: CGFloat, _ d: CGFloat) {
                    for (p, n) in nodes { n.position = SCNVector3(p.home.x + p.away.x*t, p.home.y + p.away.y*t, p.home.z + p.away.z*t) }
                    let pitch: CGFloat = 0.2; cam.position = SCNVector3(d*sin(yaw)*cos(pitch), d*sin(pitch), d*cos(yaw)*cos(pitch)); cam.look(at: SCNVector3(0,0,0), up: SCNVector3(0,1,0), localFront: SCNVector3(0,0,-1))
                    key.position = SCNVector3(cam.position.x - d*0.4*cos(yaw), cam.position.y + d*0.6, cam.position.z + d*0.4*sin(yaw)); key.look(at: SCNVector3(0,0,0))
                    let r = SCNRenderer(device: gpu, options: nil); r.scene = scene; r.pointOfView = cam; let img = r.snapshot(atTime: 0, with: CGSize(width: tile.width * 2, height: tile.height * 2), antialiasingMode: .multisampling4X)
                    sheet.lockFocus(); img.draw(in: NSRect(x: CGFloat(col) * tile.width, y: CGFloat(group.count - 1 - row) * tile.height, width: tile.width, height: tile.height))
                    if col == 0 { (shape.name as NSString).draw(at: NSPoint(x: 10, y: CGFloat(group.count - row) * tile.height - 30), withAttributes: [.font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: NSColor.white]) }; sheet.unlockFocus()
                }
                let far: CGFloat = shape.spec.folds ? 470 : 400; shot(0, 0, 0.45, far); shot(1, 0, .pi + 0.45, far); shot(2, 1, 0.8, 640); shot(3, 1, .pi + 0.8, 640)
            } }
            let rep = NSBitmapImageRep(data: sheet.tiffRepresentation!)!; try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8])!.write(to: out.appendingPathComponent(String(format: "models-%02d.jpg", page / rows)))
        }
        print("\(shapes.count) models drawn, \(bad) parts outside their phone"); exit(bad == 0 ? 0 : 1)
    }
}
