import Foundation

/// Replaces the app with a checked download. The old copy goes to the Trash, so an update can be undone by hand.
enum Installer {
    static func run(_ tool: String, _ args: [String]) throws {
        let p = Process(), err = Pipe(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = args; p.standardError = err; p.standardOutput = FileHandle.nullDevice
        try p.run(); let d = err.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw OnlineError(message: "\((tool as NSString).lastPathComponent) failed: \(String(decoding: d.prefix(200), as: UTF8.self))") }
    }
    /// Why this copy cannot replace itself, or nil when it can.
    static func blocked(_ app: URL) -> String? {
        if app.path.contains("/AppTranslocation/") || app.path.hasPrefix("/Volumes/") { return "Move FlynnTools to your Applications folder first, then open it from there." }
        if app.pathExtension != "app" { return "This copy was not started as an app, so it cannot replace itself." }
        return FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) && FileManager.default.isWritableFile(atPath: app.path) ? nil : "Your Mac account cannot change \(app.deletingLastPathComponent().path). Download the update from GitHub instead."
    }
    static func info(_ app: URL) -> [String: Any] { (try? PropertyListSerialization.propertyList(from: Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")), format: nil)) as? [String: Any] ?? [:] }

    /// Call only after UpdateCheck has passed the disk image.
    static func install(_ dmg: URL, version: String, over app: URL) throws {
        if let why = blocked(app) { throw OnlineError(message: why) }
        let fm = FileManager.default
        // On the same disk as the app, so the swap is a rename and cannot stop half way.
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true); defer { try? fm.removeItem(at: work) }
        let mount = work.appendingPathComponent("image"), fresh = work.appendingPathComponent("FlynnTools.app"), old = work.appendingPathComponent(app.deletingPathExtension().lastPathComponent + " (old).app")
        try fm.createDirectory(at: mount, withIntermediateDirectories: true)
        try run("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, dmg.path])
        do { try run("/usr/bin/ditto", [mount.appendingPathComponent("FlynnTools.app").path, fresh.path]) } catch { try? run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path]); throw error }
        try run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path])
        let i = info(fresh)
        guard i["CFBundleIdentifier"] as? String == "au.flynntools.mac", i["CFBundleShortVersionString"] as? String == version else { throw OnlineError(message: "The download is not FlynnTools \(version). Nothing was changed.") }
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path])
        try fm.moveItem(at: app, to: old)
        do { try fm.moveItem(at: fresh, to: app) } catch { try? fm.moveItem(at: old, to: app); throw error }
        try? fm.trashItem(at: old, resultingItemURL: nil)
    }
    /// Opens the new copy once this one has quit.
    static func reopen(_ app: URL) {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "n=0; while kill -0 \"$1\" 2>/dev/null && [ $n -lt 100 ]; do sleep 0.2; n=$((n+1)); done; exec /usr/bin/open \"$2\"", "sh", String(ProcessInfo.processInfo.processIdentifier), app.path]
        try? p.run()
    }
}
