import Foundation

/// Terminal version of FlynnTools. It only reads: restart, power off and recovery are left to the app, which asks first.
@main enum Flynn {
    static let help = """
    flynn check [--json]   Run every automatic check on the connected iPhone
    flynn battery          Show battery readings
    flynn info             Show model, software and storage
    flynn report           Print a report for adding your model to FlynnTools
    flynn help             Show this list

    Exit codes: 0 no concerns, 1 at least one concern, 2 the iPhone could not be read, 64 unknown command.
    """
    static func fail(_ text: String, _ code: Int32) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(code) }

    static func main() async {
        var args = Array(CommandLine.arguments.dropFirst()); let json = args.contains("--json"); args.removeAll { $0 == "--json" }
        let command = args.first ?? "help"
        guard args.count <= 1, ["check", "battery", "info", "report", "help", "--help", "-h"].contains(command) else { fail("Unknown command.\n\n" + help, 64) }
        if command.hasSuffix("help") || command == "-h" { print(help); return }
        let bridge = DeviceBridge()
        do {
            let s = try await read(bridge, all: command == "check")
            await bridge.stop()
            switch command {
            case "check": exit(await check(s, json: json))
            case "battery": show(s, ["Battery", "Charging"])
            case "info": show(s, ["Identity", "Software", "Processor", "Storage", "Cellular"])
            default: report(s) }
        } catch let e as BridgeError {
            if e.kind == .noDevice, let p = try? await bridge.send("recovery", timeout: 15).data["phones"]?.array?.first { fail("\(p["model"]?.string ?? "A device") is in \(p["mode"]?.string == "dfu" ? "DFU" : "recovery") mode. Open FlynnTools for help getting it out.", 2) }
            fail("\(e.message)\n\(e.recovery)", 2) } catch { fail(error.localizedDescription, 2) }
    }

    static func read(_ b: DeviceBridge, all: Bool) async throws -> Snapshot {
        var s = Snapshot()
        let info = try await b.send("info"); s.phone = info.device; s.info = info.data; s.infoTime = .now
        // One part failing leaves that part empty, so its checks say so instead of guessing.
        let phone = s.phone
        func part(_ c: String) async -> JSON? { let r = try? await b.send(c, device: phone); return r?.device == phone ? r?.data : nil }
        s.battery = await part("battery"); s.batteryTime = .now
        s.storage = await part("storage"); s.storageTime = .now
        s.management = await part("management"); s.managementTime = .now
        guard all else { return s }
        s.crashes = await part("crashes"); s.crashTime = .now
        s.companion = await part("companion"); s.companionTime = .now
        for _ in 0..<10 { if let v = await part("ping")?["roundTripMs"]?.double { s.pings.append(v) } }
        return s
    }

    struct Row: Encodable { let id, name, category, state, detected, next: String }
    struct Output: Encodable { let version = 1; let model: String, system: String?, date: Date; let results: [Row] }
    @MainActor static func check(_ s: Snapshot, json: Bool) -> Int32 {
        let model = s.modelName ?? "iPhone"
        let rows = Registry.checks.map { c in let o = c.run(s); return (o.state, Row(id: c.id, name: c.name, category: c.category, state: o.state.rawValue, detected: o.detected, next: o.next)) }
        let concerns = rows.filter { [.failed, .investigate, .minor].contains($0.0) }.count
        if json {
            let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let d = try? e.encode(Output(model: model, system: s.info?["ProductVersion"]?.string, date: .now, results: rows.map(\.1))) else { fail("The results could not be written.", 2) }
            print(String(decoding: d, as: UTF8.self))
        } else {
            print("\(model), iOS \(s.info?["ProductVersion"]?.string ?? "unknown")\n")
            for (state, r) in rows where state != .notTested { print("\(r.state.padding(toLength: 29, withPad: " ", startingAt: 0))\(r.name): \(r.detected)") }
            let passed = rows.filter { $0.0 == .passed }.count, idle = rows.filter { $0.0 == .notTested }.count, other = rows.count - passed - concerns - idle
            print("\n\(passed) passed, \(concerns) concern\(concerns == 1 ? "" : "s"), \(other) for you to judge, \(idle) not tested.")
            if s.companion?["lines"] == nil { print("Run the check in FlynnTools on the iPhone to test its screen, cameras and sound.") }
        }
        return concerns == 0 ? 0 : 1
    }
    static func show(_ s: Snapshot, _ groups: [String]) {
        for r in s.readings where groups.contains(r.group) { print("\(r.label.padding(toLength: 20, withPad: " ", startingAt: 0))\(r.value ?? "not supplied")") }
    }
    /// Only facts shared by phones of the same model. Nothing here identifies one phone.
    static func report(_ s: Snapshot) {
        func v(_ k: String) -> String { s.info?[k]?.string ?? "not supplied" }
        print("""
        FlynnTools device report
        ProductType: \(v("ProductType"))
        HardwareModel: \(v("HardwareModel"))
        HardwarePlatform: \(v("HardwarePlatform"))
        DesignCapacity: \(s.designCapacity.map { String(format: "%.0f mAh", $0) } ?? "not supplied")
        Storage: \((s.storage?["TotalDiskCapacity"]?.double).map(Snapshot.gb) ?? "not supplied")
        iOS: \(v("ProductVersion"))
        Battery replaced: (yes, no or not sure)
        """)
    }
}
