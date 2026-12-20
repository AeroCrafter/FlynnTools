import Foundation

/// Terminal version of FlynnTools. It only reads: restart, power off and recovery are left to the app, which asks first.
@main enum Flynn {
    static let help = """
    flynn check [--json]   Run every automatic check on the connected iPhone
    flynn battery [--json] Show battery readings
    flynn info [--json]    Show model, software and storage
    flynn report           Print a report for adding your model to FlynnTools
    flynn panics           Explain each time the iPhone restarted by itself
    flynn apps             List installed apps as a spreadsheet (CSV)
    flynn photos <folder>  Copy every photo and video to a folder. Run again to carry on
    flynn watch            Print charge, power and temperature until you press Control-C
    flynn signs            Look for signs of a jailbreak

    Without an iPhone:
    flynn models [name]             List every model, or show one
    flynn compare <model> <model>   Show what differs between two models
    flynn jailbreak <model> <iOS>   List public jailbreaks for that pair
    flynn firmware <model>          Ask api.ipsw.me which iOS versions Apple still allows
    flynn setup                     Install the device helper in FlynnTools' own folder
    flynn help                      Show this list

    Put model names in quotes: flynn compare "iPhone 13" "iPhone 17"

    Exit codes: 0 no concerns, 1 at least one concern, 2 the iPhone could not be read, 64 unknown command.
    """
    static func fail(_ text: String, _ code: Int32) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(code) }

    static func main() async {
        var args = Array(CommandLine.arguments.dropFirst()); let json = args.contains("--json"); args.removeAll { $0 == "--json" }
        let command = args.first ?? "help"
        if json && !["check", "battery", "info"].contains(command) {
            fail("--json is available for check, battery and info only.", 64)
        }
        let rest = Array(args.dropFirst()), wants = ["models": 0...1, "compare": 2...2, "jailbreak": 2...2, "firmware": 1...1, "photos": 1...1]
        guard ["check", "battery", "info", "report", "panics", "apps", "photos", "watch", "signs", "models", "compare", "jailbreak", "firmware", "setup", "help", "--help", "-h"].contains(command), (wants[command] ?? 0...0).contains(rest.count) else { fail("Unknown command, or the wrong number of words after it.\n\n" + help, 64) }
        if command.hasSuffix("help") || command == "-h" { print(help); return }
        if await offline(command, rest) { return }
        let bridge = DeviceBridge()
        do {
            if try await ask(bridge, command, rest) { await bridge.stop(); return }
            let s = try await read(bridge, all: command == "check")
            await bridge.stop()
            switch command {
            case "check": exit(await check(s, json: json))
            case "battery" where json: printJSON(BatteryOutput(s))
            case "info" where json: printJSON(InfoOutput(s))
            case "battery": show(s, ["Battery", "Charging"])
            case "info": show(s, ["Identity", "Software", "Processor", "Storage", "Cellular"])
            default: report(s) }
        } catch let e as BridgeError {
            if e.kind == .noDevice, let p = try? await bridge.send("recovery", timeout: 15).data["phones"]?.array?.first { fail("\(p["model"]?.string ?? "A device") is in \(p["mode"]?.string == "dfu" ? "DFU" : "recovery") mode. Open FlynnTools for help getting it out.", 2) }
            fail("\(e.message)\n\(e.recovery)", 2) } catch { fail(error.localizedDescription, 2) }
    }

    static func model(_ name: String) -> PhoneSpec {
        let low = name.lowercased(), names = low.hasPrefix("iphone") ? [low] : [low, "iphone " + low]
        if let m = PhoneSpec.all.first(where: { m in names.contains(m.name.lowercased()) || m.identifiers.contains { $0.lowercased() == low } }) { return m }
        let near = PhoneSpec.all.filter { $0.name.lowercased().contains(low) }.map(\.name)
        fail("No model is called \(name)." + (near.isEmpty ? " Run flynn models to see them all." : " Did you mean \(near.joined(separator: ", "))?"), 64)
    }
    static func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s + " " : s.padding(toLength: n, withPad: " ", startingAt: 0) }
    /// Commands that need no iPhone.
    static func offline(_ command: String, _ a: [String]) async -> Bool {
        switch command {
        case "setup":
            if DeviceBridge.interpreter() != nil { print("The device helper is ready."); return true }
            do { try HelperSetup.install { print($0) }; print("The device helper is ready.") } catch { fail(error.localizedDescription, 1) }
        case "models":
            if let n = a.first { let m = model(n); print(m.name + "\n"); for f in m.facts + [("Newest iOS", IOSRelease.newest(for: m.identifiers)?.version ?? "Unknown")] { print(pad(f.0, 22) + f.1.replacingOccurrences(of: "\n", with: "; ")) }; print(pad("Source", 22) + m.source) }
            else { for m in PhoneSpec.all { print(pad(String(m.year), 6) + pad(m.name, 24) + pad(m.chip, 20) + m.identifiers.joined(separator: ", ")) } }
        case "compare":
            let x = model(a[0]), y = model(a[1]); print(pad("", 22) + pad(x.name, 46) + y.name)
            for (f, g) in zip(x.facts, y.facts) where f.1 != g.1 { let l = f.1.split(separator: "\n").map(String.init), r = g.1.split(separator: "\n").map(String.init); for i in 0..<max(l.count, r.count) { print(pad(i == 0 ? f.0 : "", 22) + pad(i < l.count ? l[i] : "", 46) + (i < r.count ? r[i] : "")) } }
        case "jailbreak":
            let m = model(a[0]), code = m.identifiers.first { !Jailbreak.tools($0, a[1]).isEmpty } ?? m.identifiers[0]
            guard IOSRelease.list(for: m.identifiers).contains(where: { $0.version == a[1] }) else { fail("iOS \(a[1]) was never released for the \(m.name).", 64) }
            switch Jailbreak.answer(code, a[1]) {
            case .possible(let t): for j in t { print("\(j.name)\(j.version.map { " \($0)" } ?? ""), \(j.kind.lowercased()). \(Jailbreak.explain(j.kind))\n  \(j.site)\(j.notes.isEmpty ? "" : "\n  " + j.notes)") }; print("\nWhat it costs"); Jailbreak.costs(m, t).forEach { print("- " + $0) }
            case .none(let v): print("No public jailbreak supports the \(m.name) on iOS \(a[1]). " + (v.map { "The newest version with one is \($0)." } ?? "None has ever been released for this model.")) }
            print("\nFrom AppleDB, collected \(IOSRelease.collected).")
        case "firmware":
            for code in model(a[0]).identifiers { do { let l = try await Online.firmware(code).filter(\.signed); print("\(code): " + (l.isEmpty ? "nothing can be installed right now" : l.map { "iOS \($0.version) (\($0.build))" }.joined(separator: ", "))) } catch { fail(error.localizedDescription, 2) } }
        default: return false }
        return true
    }
    /// Commands that read one thing from the phone.
    static func ask(_ b: DeviceBridge, _ command: String, _ a: [String]) async throws -> Bool {
        switch command {
        case "panics":
            let all = (try await b.send("panics", timeout: 90).data["panics"]?.array ?? []).enumerated().map { Panic($1, $0) }
            print(Panic.verdict(all)); for p in all { print("\n\(p.time)\(p.system.map { ", iOS \($0)" } ?? "")\n\(p.title)\n\(p.meaning)") }; if !all.isEmpty { print("\nGuide: \(Panic.guide)") }
        case "signs": print(JailbreakSigns(try await b.send("jailbreak_signs", timeout: 60).data).summary)
        case "apps": print(AppList.csv(try await b.send("apps", timeout: 120).data["apps"]?.array ?? []), terminator: "")
        case "watch":
            print("Time      Charge  Current    Power in  Battery"); var last: Double?
            while true {
                var s = Snapshot(); s.battery = try await b.send("battery").data
                if let t = s.battery?["UpdateTime"]?.double, t != last || last == nil { last = t
                    print(pad(Date.now.formatted(date: .omitted, time: .standard), 10) + pad(s.percent.map { "\(Int($0))%" } ?? "?", 8) + pad(s.milliamps.map { String(format: "%+.0f mA", $0) } ?? "?", 11) + pad(s.battery?["power"]?["SystemPowerIn"]?.double.map { String(format: "%.1f W", $0 / 1000) } ?? "?", 10) + (s.celsius.map { String(format: "%.1f °C", $0) } ?? "?")); fflush(stdout) }
                try await Task.sleep(for: .seconds(5))
            }
        case "photos":
            let folder = URL(fileURLWithPath: (a[0] as NSString).expandingTildeInPath); var dir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &dir), dir.boolValue else { fail("There is no folder at \(folder.path).", 64) }
            FileHandle.standardError.write(Data("Counting photos and videos. A full phone takes a few minutes.\n".utf8))
            let r = try await b.send("media_list", timeout: 900), all = MediaFile.list(r.data), todo = MediaFile.remaining(all, in: folder); var bad = 0
            print("\(all.count) files on the iPhone, \(todo.count) to copy (\(Snapshot.gb(Double(todo.map(\.size).reduce(0, +)))))")
            for (i, f) in todo.enumerated() { guard let to = f.target(in: folder) else { continue }; do { _ = try await b.send("media_copy", device: r.device, args: ["path": .string(f.path), "to": .string(to.path)], timeout: max(120, Double(f.size) / 400_000)); print("\(i + 1)/\(todo.count) \(f.relative)") } catch { bad += 1; print("\(i + 1)/\(todo.count) \(f.relative) failed: \(error.localizedDescription)"); if (error as? BridgeError)?.kind == .noDevice { throw error } } }
            print(bad == 0 ? "Finished. Every file arrived at its full size." : "\(bad) not copied. Run the same command again to retry them."); if bad > 0 { exit(1) }
        default: return false }
        return true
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
    // Keep the machine-readable fields explicit. A snapshot can also contain device identifiers.
    struct BatteryOutput: Encodable {
        let version = 1
        let percent, celsius, volts, milliamps, designCapacityMAh, nominalCapacityMAh, estimatedHealthPercent: Double?
        let cycles: Int?
        let charging, externalPower: Bool?
        init(_ s: Snapshot) {
            percent = s.percent; celsius = s.celsius; volts = s.volts; milliamps = s.milliamps
            designCapacityMAh = s.designCapacity; nominalCapacityMAh = s.nominalCapacity; estimatedHealthPercent = s.healthEstimate
            cycles = s.cycles; charging = s.charging; externalPower = s.external
        }
    }
    struct InfoOutput: Encodable {
        let version = 1
        let model, productType, system, build, architecture: String?
        let capacityBytes, availableBytes: Double?
        init(_ s: Snapshot) {
            model = s.modelName; productType = s.info?["ProductType"]?.string
            system = s.info?["ProductVersion"]?.string; build = s.info?["BuildVersion"]?.string
            architecture = s.info?["CPUArchitecture"]?.string
            capacityBytes = s.storage?["TotalDiskCapacity"]?.double; availableBytes = s.storage?["TotalDataAvailable"]?.double
        }
    }
    static func printJSON(_ value: some Encodable) {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else { fail("The readings could not be written.", 2) }
        print(String(decoding: data, as: UTF8.self))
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
