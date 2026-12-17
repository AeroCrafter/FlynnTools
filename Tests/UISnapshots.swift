import SwiftUI
import SceneKit

/// Drives the teardown through a full Expand and back, checks where the parts end up, and runs a scan on the connected iPhone.
/// Tests/Pages.swift draws the other pages.
/// Usage: UISnapshots <output folder> [teardown]
@main @MainActor enum UISnapshots {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { print(ok ? "ok   " : "FAIL ", what); if !ok { failures += 1 } }
    static func spin(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func find<T: NSView>(_ v: NSView, _ type: T.Type) -> T? { if let m = v as? T { return m }; for c in v.subviews { if let m = find(c, type) { return m } }; return nil }

    static func main() {
        guard ProcessInfo.processInfo.environment["FT_HOME"] != nil, CommandLine.arguments.count > 1 else { print("Set FT_HOME and pass an output folder."); exit(64) }
        setvbuf(stdout, nil, _IOLBF, 0)
        let out = URL(fileURLWithPath: CommandLine.arguments[1]), only = Set(CommandLine.arguments.dropFirst(2))
        let ns = NSApplication.shared; ns.setActivationPolicy(.prohibited); ns.finishLaunching()
        let app = AppModel(); app.section = .overview
        let size = NSSize(width: 1280, height: 820)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true; window.titleVisibility = .hidden
        struct Root: View { let app: AppModel; var body: some View { Shell().environment(app).environment(\.ft, app.themes.current) } }
        let host = NSHostingView(rootView: Root(app: app)); window.contentView = host
        window.setFrameOrigin(NSPoint(x: -9000, y: -9000)); window.orderBack(nil)
        app.device.start()
        func shot(_ name: String, settle: Double = 1.0) {
            window.setContentSize(size); host.layoutSubtreeIfNeeded(); spin(settle)
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds), let g = NSGraphicsContext(bitmapImageRep: rep), let layer = host.layer else { return expect(false, "\(name) could not be drawn") }
            // Render the layer tree: cacheDisplay leaves scroll views blank.
            g.cgContext.saveGState(); if host.isFlipped { g.cgContext.translateBy(x: 0, y: host.bounds.height); g.cgContext.scaleBy(x: 1, y: -1) }
            layer.render(in: g.cgContext); g.cgContext.restoreGState()
            // SceneKit draws on the GPU, so its picture is added separately.
            if let v = find(host, SCNView.self) {
                let img = v.snapshot(), f = v.convert(v.bounds, to: host), g = NSGraphicsContext(bitmapImageRep: rep)!
                NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g; img.draw(in: NSRect(x: f.minX, y: host.isFlipped ? host.bounds.height - f.maxY : f.minY, width: f.width, height: f.height))
                if let c = find(v, CalloutView.self), let layer = c.bitmapImageRepForCachingDisplay(in: c.bounds) { c.cacheDisplay(in: c.bounds, to: layer); layer.draw(in: NSRect(x: f.minX, y: host.isFlipped ? host.bounds.height - f.maxY : f.minY, width: f.width, height: f.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil) }
                NSGraphicsContext.restoreGraphicsState()
            }
            try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name + ".png"))
        }
        let wait = Date(); while app.device.snap.battery == nil, Date().timeIntervalSince(wait) < 60 { spin(0.5) }
        print("iPhone connected:", app.device.isConnected, " battery data:", app.device.snap.battery != nil)

        if only.isEmpty || only.contains("teardown") {
            app.section = .teardown; spin(1)
            let begin = Date(); var stage = (find(host, SCNView.self) as? StageView.Surface)?.stage
            while stage?.ready != true, Date().timeIntervalSince(begin) < 120 { spin(0.2); stage = (find(host, SCNView.self) as? StageView.Surface)?.stage }
            print(String(format: "Model ready after %.1f s", Date().timeIntervalSince(begin)))
            if let stage {
                expect(stage.parts.count == 14, "teardown has 14 parts")
                func run(_ s: Double) -> Double { let t = Date(); var left = s; var n = 0.0; while left > 0 { stage.step(1.0/60); left -= 1.0/60; n += 1 }; return Date().timeIntervalSince(t) / n * 1000 }
                _ = run(2); shot("teardown-closed", settle: 0.3)
                stage.toggleExpand(motion: 1)
                for i in 1...4 { let ms = run(1.9); shot("teardown-\(i)", settle: 0.2); if i == 1 { print(String(format: "Frame preparation %.2f ms", ms)) } }
                _ = run(4); shot("teardown-open", settle: 0.3)
                expect(stage.expansion == 1 && !stage.sweeping, "Expand finishes fully separated")
                expect(!stage.step(1.0/60), "the scene settles, so it stops drawing")
                stage.selected = "battery"; _ = run(3); shot("teardown-battery", settle: 0.5)
                stage.selected = "board"; stage.isolate = false; _ = run(3); shot("teardown-board", settle: 0.5); stage.isolate = true
                stage.selected = nil; stage.toggleExpand(motion: 1); _ = run(7); expect(stage.expansion == 0, "Assemble closes the phone again")
                stage.look(.back); _ = run(3); shot("teardown-back", settle: 0.3)
                stage.toggleExpand(motion: 0); expect(stage.expansion == 1 && !stage.sweeping, "reduced motion skips the sweep")
                app.section = .overview; spin(0.5); app.wantedModel = "iPhone 13 Pro"; app.wantedPart = "battery"; app.section = .teardown; spin(0.5)
                var other = (find(host, SCNView.self) as? StageView.Surface)?.stage; let again = Date()
                while other?.ready != true, Date().timeIntervalSince(again) < 120 { spin(0.2); other = (find(host, SCNView.self) as? StageView.Surface)?.stage }
                expect(other?.shape.name == "iPhone 13 Pro" && other?.selected == "battery" && other?.expansion == 1, "another page can open a model on one part")
                app.section = .overview; spin(0.5); app.section = .models; spin(0.5); app.wantedModel = "iPhone 8"; spin(0.5); expect(app.wantedModel == nil, "the models page takes a request while it is open")
            } else { expect(false, "teardown stage exists") }
        }
        let pages = Section.allCases.filter { $0 != .teardown && (only.isEmpty || only.contains($0.rawValue)) }
        if !pages.isEmpty {
            var done = false; Task { await app.scan(.standard); done = true }
            let t = Date(); while !done, Date().timeIntervalSince(t) < 90 { spin(0.2) }
            print("Scan:", app.scanNote ?? "none", " checks:", app.currentResults.count)
        }
        print(failures == 0 ? "TEARDOWN CHECKS PASSED" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
    }
}
