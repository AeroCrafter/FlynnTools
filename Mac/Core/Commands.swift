import Foundation

struct FlynnCommand: Identifiable {
    enum Where { case iphone, mac }
    var id: String { syntax }
    let name: String, syntax: String, icon: String, group: String
    let place: Where
    let expect: String
    var consequence = "None. Reads only."
    /// Non-nil for actions that interrupt the phone. These always ask first.
    var power: String? = nil
    var run: (@MainActor (AppModel) async throws -> String)? = nil
    var requirement: String { switch place { case .iphone: "Paired iPhone over USB or Wi-Fi"; case .mac: "This Mac only" } }

    @MainActor private static func read(_ app: AppModel, _ labels: [String]) async throws -> String {
        await app.device.refreshAll()
        guard app.device.isConnected else { throw BridgeError(kind: .noDevice, message: "The iPhone is not reachable.") }
        return app.device.snap.readings.filter { labels.contains($0.group) }.map { "\($0.label): \($0.value ?? "not supplied")" }.joined(separator: "\n")
    }

    static let all: [FlynnCommand] = [
        .init(name: "Device information", syntax: "flynn device info", icon: "info.circle", group: "Device", place: .iphone, expect: "Lists identity, software and processor details.", run: { try await read($0, ["Identity", "Software", "Processor"]) }),
        .init(name: "Check availability", syntax: "flynn device ping", icon: "dot.radiowaves.left.and.right", group: "Device", place: .iphone, expect: "Measures one round trip to the iPhone.", run: { app in
            let r = try await app.device.bridge.send("ping", device: app.device.snap.phone); return String(format: "Answered in %.1f ms over %@", r.data["roundTripMs"]?.double ?? .nan, r.data["transport"]?.string ?? "unknown") }),
        .init(name: "Battery report", syntax: "flynn battery report", icon: "battery.75percent", group: "Device", place: .iphone, expect: "Lists battery and charging readings.", run: { try await read($0, ["Battery", "Charging"]) }),
        .init(name: "Storage report", syntax: "flynn storage report", icon: "internaldrive", group: "Device", place: .iphone, expect: "Lists storage figures.", run: { try await read($0, ["Storage"]) }),
        .init(name: "List crash reports", syntax: "flynn logs list", icon: "doc.text.magnifyingglass", group: "Device", place: .iphone, expect: "Counts stored reports by process. Contents stay on the phone.", run: { app in
            let r = try await app.device.bridge.send("crashes", device: app.device.snap.phone)
            let names = (r.data["reports"]?.array ?? []).compactMap { $0["process"]?.string }
            return names.isEmpty ? "No reports stored." : Dictionary(grouping: names) { $0 }.sorted { $0.value.count > $1.value.count }.map { "\($0.value.count) × \($0.key)" }.joined(separator: "\n") }),
        .init(name: "Standard scan", syntax: "flynn diagnostics full", icon: "bolt.badge.checkmark", group: "Diagnostics", place: .iphone, expect: "Runs every automatic check and saves a session.", run: { app in
            guard let s = await app.scan(.standard) else { throw BridgeError(kind: .noDevice, message: app.scanNote ?? "No scan was run.") }
            return CheckState.allCases.compactMap { k in s.count(k) > 0 ? "\(k.rawValue): \(s.count(k))" : nil }.joined(separator: "\n") }),
        .init(name: "Repeat failed checks", syntax: "flynn diagnostics retry", icon: "arrow.counterclockwise", group: "Diagnostics", place: .iphone, expect: "Runs again only the checks that raised a concern.", run: { app in
            let ids = app.concerns.map(\.checkID); guard !ids.isEmpty else { return "No concerns to repeat." }
            await app.device.refreshAll(); ids.compactMap(Registry.check).forEach(app.run)
            return ids.compactMap { app.results[$0] }.map { "\($0.name): \($0.outcome.state.rawValue)" }.joined(separator: "\n") }),
        .init(name: "Before-repair snapshot", syntax: "flynn repair snapshot", icon: "camera.metering.center.weighted", group: "Diagnostics", place: .iphone, expect: "Saves the phone's condition before a repair.", run: { app in
            guard let s = await app.scan(.before) else { throw BridgeError(kind: .noDevice, message: app.scanNote ?? "No snapshot was saved.") }; return "Saved with \(s.results.count) results." }),
        .init(name: "Sleep display", syntax: "flynn device sleep", icon: "moon", group: "Power", place: .iphone, expect: "The screen turns off and the phone locks.", consequence: "Interrupts what is on screen.", power: "sleep"),
        .init(name: "Restart", syntax: "flynn device reboot", icon: "restart", group: "Power", place: .iphone, expect: "The phone restarts. FlynnTools reconnects after you unlock it.", consequence: "Unsaved work in apps is lost. Calls and downloads stop.", power: "restart"),
        .init(name: "Power off", syntax: "flynn device shutdown", icon: "power", group: "Power", place: .iphone, expect: "The phone turns off.", consequence: "It stays off until you press the side button. FlynnTools cannot turn it on.", power: "shutdown"),
        .init(name: "Enter recovery mode", syntax: "flynn device recovery", icon: "lifepreserver", group: "Power", place: .iphone, expect: "The screen shows a cable and computer.", consequence: "The phone is unusable until it leaves recovery. FlynnTools then offers to take it out. Back up first.", power: "enter_recovery"),
        .init(name: "Check for iOS updates", syntax: "flynn device update", icon: "arrow.down.circle", group: "Device", place: .iphone, expect: "Compares with the versions Apple allows now.", consequence: "Sends the model code to api.ipsw.me. Changes nothing on the phone.", run: { app in
            await app.device.refreshAll(); guard let p = app.device.snap.info?["ProductType"]?.string, let now = app.device.snap.info?["ProductVersion"]?.string else { throw BridgeError(kind: .noDevice, message: "The iPhone is not reachable.") }
            let open = try await Online.firmware(p).filter(\.signed).map(\.version); guard let top = open.first else { return "Apple lists no installable version right now." }
            return (Version(top) > Version(now) ? "iOS \(top) is available. This iPhone has \(now)." : "This iPhone has the newest version, \(now).") + "\nInstallable now: \(open.joined(separator: ", "))" }),
        .init(name: "Restart reports", syntax: "flynn logs panics", icon: "arrow.clockwise.circle", group: "Device", place: .iphone, expect: "Explains each time the phone restarted by itself.", run: { app in
            await app.lookups.readPanics(app.device); if let p = app.lookups.problem["panics"] { throw BridgeError(kind: .other, message: p) }
            let all = app.lookups.panics ?? []; return ([Panic.verdict(all)] + all.map { "\($0.time): \($0.title)" }).joined(separator: "\n") }),
        .init(name: "Look for a jailbreak", syntax: "flynn device jailbreak", icon: "lock.open", group: "Device", place: .iphone, expect: "Looks for known jailbreak apps and open file access.", run: { app in
            await app.lookups.lookForJailbreak(app.device); if let p = app.lookups.problem["signs"] { throw BridgeError(kind: .other, message: p) }; return app.lookups.signs?.summary ?? "No answer." }),
    ]
}
