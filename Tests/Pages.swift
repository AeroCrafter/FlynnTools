import SwiftUI

/// Draws every page to a picture, with whatever the connected iPhone reports. Works on a locked Mac, because nothing has to be on screen.
/// Usage: Pages <output folder> [section ...], with FT_THEME=Arctic to use another theme.
@main @MainActor enum Pages {
    static func spin(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func main() {
        guard ProcessInfo.processInfo.environment["FT_HOME"] != nil, CommandLine.arguments.count > 1 else { print("Set FT_HOME and pass an output folder."); exit(64) }
        let out = URL(fileURLWithPath: CommandLine.arguments[1]), only = Set(CommandLine.arguments.dropFirst(2)), ns = NSApplication.shared; ns.setActivationPolicy(.prohibited); ns.finishLaunching()
        let app = AppModel(); if let n = ProcessInfo.processInfo.environment["FT_THEME"] { guard let th = app.themes.all.first(where: { $0.name == n }) else { print("No theme is called \(n)."); exit(64) }; app.themes.current = th }
        if let u = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let i = NSImage(contentsOf: u) { ns.applicationIconImage = i }
        let dark = app.themes.current.dark, env = ProcessInfo.processInfo.environment, offline = env["FT_OFFLINE"] != nil, shell = env["FT_SHELL"] != nil
        if !offline { app.device.start() }; let t = Date(); while !offline, app.device.snap.signs == nil, Date().timeIntervalSince(t) < 25 { spin(0.5) }
        if app.device.isConnected { var done = false; Task { await app.scan(.standard); await app.lookups.readPanics(app.device); await app.lookups.lookForJailbreak(app.device); await app.device.loadApps(); done = true }; while !done, Date().timeIntervalSince(t) < 150 { spin(0.2) } }
        print("iPhone connected: \(app.device.isConnected)"); var bad = 0
        for s in Section.allCases where s != .teardown && (only.isEmpty || only.contains(s.rawValue)) {
            app.section = s
            if s == .apps, app.device.isConnected { var done = false; Task { await app.homeScreen.fetchIcons(app.device.apps.compactMap { $0["bundle"]?.string }, device: app.device.snap.phone); done = true }; let f = Date(); while !done, Date().timeIntervalSince(f) < 240 { spin(0.3) } }
            if s == .homeScreen, app.device.isConnected { var done = false; Task { await app.homeScreen.load(device: app.device.snap.phone); done = true }; let f = Date(); while !done, Date().timeIntervalSince(f) < 180 { spin(0.3) } }
            let page: AnyView = shell ? AnyView(Shell().frame(height: 900)) : AnyView(SectionPage(section: s))
            let v = page.environment(app).environment(\.ft, app.themes.current).environment(\.unrolled, !shell).frame(width: 1050).frame(minHeight: 760, alignment: .top).background(app.themes.current.cBackground).preferredColorScheme(dark ? .dark : .light)
            let host = NSHostingView(rootView: v); host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let w = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: 1050, height: 760), styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = host; w.orderBack(nil)
            spin(0.5); if s == .files { let f = Date(); spin(0.3); while app.files.loading, Date().timeIntervalSince(f) < 20 { spin(0.3) } }
            let z = host.fittingSize; w.setContentSize(NSSize(width: 1050, height: min(max(z.height, 760), 6000))); host.layoutSubtreeIfNeeded(); spin(0.4)
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { print("FAIL \(s.rawValue)"); bad += 1; continue }
            host.cacheDisplay(in: host.bounds, to: rep); try? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8])?.write(to: out.appendingPathComponent(s.rawValue + ".jpg"))
            if z.width > 1051 { print("WIDE \(s.rawValue) needs \(z.width) points"); bad += 1 }
            w.orderOut(nil)
        }
        print(bad == 0 ? "PAGES DRAWN" : "\(bad) PAGES WITH PROBLEMS"); exit(bad == 0 ? 0 : 1)
    }
}
