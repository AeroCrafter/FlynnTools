import Foundation

/// Plain executable tests: XCTest is not available without Xcode.
@main enum CoreTests {
    @MainActor static var failures = 0
    @MainActor static func expect(_ c: Bool, _ what: String) { print(c ? "  ok   " : "  FAIL ", what); if !c { failures += 1 } }
    static func json(_ t: String) -> JSON { try! JSONDecoder().decode(JSON.self, from: Data(t.utf8)) }

    /// Synthetic fixture for calculations only. Never shown in the app.
    static func fixture(nominal: Double = 2600, cycles: Int = 900, sim: String = "kCTSIMSupportSIMStatusReady", crashes: String = "[]") -> Snapshot {
        var s = Snapshot(); s.phone = "fixture"
        s.info = json(#"{"ProductType":"iPhone15,4","HardwareModel":"D37AP","HardwarePlatform":"t8120","ModelNumber":"MXXXX","ActivationState":"Activated","SIMStatus":"\#(sim)","BasebandVersion":"1.0","ProductVersion":"1.0","fingerprint":"fixture"}"#)
        s.battery = json(#"{"CycleCount":\#(cycles),"DesignCapacity":3000,"NominalChargeCapacity":\#(nominal),"AppleRawMaxCapacity":2700,"AppleRawCurrentCapacity":1350,"CurrentCapacity":50,"Voltage":4000,"Amperage":1000,"BatteryPower":4000,"Temperature":2500,"ExternalConnected":true,"IsCharging":true,"adapter":{"Watts":15},"power":{"SystemPowerIn":9000},"charger":{"TimeChargingThermallyLimited":0}}"#)
        s.storage = json(#"{"TotalDiskCapacity":128000000000,"TotalDataCapacity":100000000000,"AmountDataAvailable":50000000000,"TotalDataAvailable":52000000000}"#)
        s.management = json(#"{"supervised":false,"profileCount":0}"#)
        s.crashes = json(#"{"reports":\#(crashes)}"#)
        return s
    }
    @MainActor static func state(_ id: String, _ s: Snapshot) -> CheckState { Registry.check(id)!.run(s).state }
    @MainActor static func session(_ s: Snapshot) -> Session {
        Session(kind: .standard, snapshot: s, results: Registry.checks.map { CheckResult(checkID: $0.id, name: $0.name, category: $0.category, time: .now, outcome: $0.run(s)) })
    }

    @MainActor static func main() throws {
        print("Registry")
        expect(Set(Registry.checks.map(\.id)).count == Registry.checks.count, "IDs are unique")
        expect(Set(Registry.checks.map(\.name)).count == Registry.checks.count, "names are unique")
        expect(Registry.checks.allSatisfy { !$0.basis.isEmpty && !$0.purpose.isEmpty && !$0.plain.isEmpty }, "every check explains its basis")
        expect(Registry.checks.allSatisfy { $0.related.allSatisfy { Registry.check($0) != nil } }, "related checks exist")
        print("Missing data is never a pass or a fail")
        let empty = Snapshot()
        for c in Registry.checks { let st = c.run(empty).state; expect(!st.counts, "\(c.id) on no data gives \(st.rawValue)") }
        print("Thresholds")
        expect(state("BAT-002", fixture(nominal: 2400)) == .passed, "80.0% passes")
        expect(state("BAT-002", fixture(nominal: 2399)) == .investigate, "just under 80% is investigated")
        expect(fixture(nominal: 9000).healthEstimate == nil, "impossible health is rejected")
        expect(state("BAT-001", fixture(cycles: 1000)) == .passed && state("BAT-001", fixture(cycles: 1001)) == .minor, "cycle rating boundary")
        expect(state("BAT-003", fixture()) == .passed, "4.0 V × 1 A agrees with 4 W")
        expect(state("CEL-002", fixture()) == .passed, "SIM Ready passes")
        expect(state("CEL-002", fixture(sim: "kCTSIMSupportSIMStatusNotReady")) == .manual, "SIM NotReady does not pass")
        expect(state("DEV-001", fixture()) == .passed, "matching hardware codes pass")
        expect(state("SW-004", fixture(crashes: #"[{"process":"panic-full","time":"a"},{"process":"panic-full","time":"b"}]"#)) == .investigate, "two panics are investigated")
        var off = fixture(); off.battery = json(#"{"ExternalConnected":false}"#)
        expect(state("CHG-001", off) == .notTested, "unplugged is not tested, not failed")
        print("New phone checkup")
        let fifteen = PhoneSpec.all[0]
        func quick(_ s: Snapshot, usb: Bool = true) -> QuickCheck { var q = QuickCheck(phone: "fixture", model: "iPhone 15"); q.read(s, transport: usb ? "USB" : "Wi-Fi"); return q }
        func finish(_ q: QuickCheck) -> QuickCheck { var q = q; QuickCheck.actions(fifteen).forEach { q.answer($0.id, true) }; return q }
        let fresh = fixture(nominal: 3000, cycles: 2)
        expect(QuickCheck.actions(fifteen).count <= 5, "asks for five actions at most")
        expect(Set(quick(fresh).lines.keys) == Set(QuickCheck.order), "every automatic line is listed once")
        expect(quick(fresh).verdict(fifteen).advice == .running, "not finished until the actions are done")
        expect(finish(quick(fresh)).verdict(fifteen).advice == .keep, "a new phone with no problems is kept")
        expect(finish(quick(fixture(nominal: 2500, cycles: 900))).verdict(fifteen).advice == .sendBack, "a used battery is returned")
        expect(finish(quick(fixture(nominal: 3000, cycles: 20))).verdict(fifteen).advice == .recheck, "20 cycles asks a question first")
        expect(finish(quick(Snapshot())).verdict(fifteen).advice == .running, "no readings never gives Keep")
        var slip = finish(quick(fresh)); slip.answer("screen", false); expect(slip.verdict(fifteen).advice == .recheck, "one problem asks for a retry")
        slip.answer("screen", false); expect(slip.verdict(fifteen).advice == .sendBack, "the same problem twice is returned")
        var bulge = quick(fresh); bulge.answer("look", false); expect(bulge.verdict(fifteen).advice == .sendBack, "visible damage is returned at once")
        var supervised = fresh; supervised.management = json(#"{"supervised":true,"profileCount":0}"#); expect(finish(quick(supervised)).verdict(fifteen).advice == .sendBack, "a supervised phone is returned")
        var pulled = quick(fresh); pulled.read(fresh, transport: "Wi-Fi"); expect(pulled.lines["USB"]?.mark == .good, "unplugging keeps the cable result")
        expect(finish(quick(fresh, usb: false)).verdict(fifteen).reasons.last?.contains("cable carries data") == true, "an untested cable is listed as not checked")
        var other = fixture(nominal: 2000, cycles: 999); other.phone = "someone else"; var mixed = quick(fresh); mixed.read(other, transport: "USB"); expect(mixed.lines["NEW-BAT"]?.mark == .good, "another phone cannot change the result")
        func withPhone(_ state: String, age: Double = 0) -> Snapshot {
            var s = fresh; let at = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-age))
            let ids = ["touch", "pixels", "face", "sound", "mic-Bottom", "cam-Main camera", "cam-Front camera"]
            s.companion = json("{\"installed\":true,\"finished\":\"\(at)\",\"left\":0,\"lines\":[" + ids.map { "{\"id\":\"\($0)\",\"title\":\"\($0)\",\"state\":\"\($0 == "touch" ? state : "Passed")\",\"detail\":\"\"}" }.joined(separator: ",") + "]}"); return s
        }
        expect(quick(withPhone("Passed")).todo(fifteen).map(\.id) == ["look", "buttons"], "the iPhone app leaves two actions")
        expect(quick(withPhone("Not sure")).todo(fifteen).map(\.id).contains("screen"), "an unsure reading still asks you")
        expect(finish(quick(withPhone("Problem"))).verdict(fifteen).advice == .recheck, "a problem seen by the phone is never Keep")
        expect(quick(withPhone("Passed", age: 200_000)).todo(fifteen).count == 5, "old phone results are ignored")
        print("Measured by the iPhone app")
        for c in PhoneChecks.all { expect(c.run(fresh).state == .notTested, "\(c.id) stays Not tested without the iPhone app") }
        expect(state("TCH-001", withPhone("Passed")) == .passed, "a pass on the phone is a pass here")
        expect(state("TCH-001", withPhone("Problem")) == .investigate, "a problem on the phone is investigated")
        expect(state("TCH-001", withPhone("Not sure")) == .inconclusive, "unsure never becomes a pass")
        expect(state("TCH-001", withPhone("nonsense")) == .notTested, "an unknown word never becomes a pass")
        expect(state("TCH-001", withPhone("Passed", age: 90_000)) == .notTested, "a result over a day old is not reused")
        print("Added battery and charger checks")
        func battery(_ extra: String) -> Snapshot { var s = fixture(); s.battery = json("{\"DesignCapacity\":3329,\"NominalChargeCapacity\":3000,\"AppleRawMaxCapacity\":2990,\"Voltage\":4000,\"AppleRawBatteryVoltage\":4010,\"ExternalConnected\":true,\(extra)}"); return s }
        let good = battery("\"BatteryInstalled\":true,\"adapter\":{\"AdapterVoltage\":9000,\"Current\":2220,\"Watts\":20},\"charger\":{\"NotChargingReason\":0}")
        for id in ["BAT-006", "BAT-007", "BAT-008", "BAT-009", "BAT-010", "CHG-004", "CHG-005"] { expect(state(id, good) == .passed, "\(id) passes on sound readings") }
        let bad = battery("\"BatteryInstalled\":false,\"adapter\":{\"AdapterVoltage\":9000,\"Current\":2220,\"Watts\":60},\"charger\":{\"NotChargingReason\":128}")
        for id in ["BAT-006", "CHG-004", "CHG-005"] { expect(state(id, bad) != .passed, "\(id) does not pass on odd readings") }
        print("Models")
        expect(Set(PhoneModel.all.map(\.productType)).count == PhoneModel.all.count, "every model is listed once")
        expect(DeviceReference.all.allSatisfy { r in PhoneModel.find(r.productType).map { $0.board == r.board && $0.platform == r.platform } ?? false }, "codes read from real phones match the list")
        expect(PhoneSpec.all.allSatisfy { p in p.identifiers.allSatisfy { PhoneModel.find($0)?.name == p.name } }, "detailed models use the same names")
        func model(_ type: String, _ board: String, _ chip: String) -> Snapshot { var s = fixture(); s.info = json("{\"ProductType\":\"\(type)\",\"HardwareModel\":\"\(board)\",\"HardwarePlatform\":\"\(chip)\"}"); return s }
        expect(state("DEV-001", model("iPhone19,2", "V63AP", "t8160")) == .passed, "an iPhone 18 Pro is recognised")
        expect(state("DEV-001", model("iPhone19,2", "D37AP", "t8120")) == .investigate, "a mismatch on an untried model is not called a failure")
        expect(state("DEV-001", model("iPhone15,4", "V63AP", "t8160")) == .failed, "a mismatch on a confirmed model fails")
        expect(state("DEV-001", model("iPhone99,9", "X", "Y")) == .inconclusive, "an unknown model is inconclusive")
        expect(model("iPhone14,5", "", "").ratedCycles == 500 && model("iPhone17,3", "", "").ratedCycles == 1000, "cycle ratings follow the model")
        expect(PhoneSpec.find("iPhone14,6")?.touchID == true && !QuickCheck.actions(PhoneSpec.find("iPhone14,6")).contains { $0.title.contains("look at it") }, "a Home button phone is asked for a fingerprint")
        expect(GuidedStep.all(for: PhoneSpec.find("iPhone16,1")).contains { $0.title == "Action button" } && !GuidedStep.all(for: PhoneSpec.find("iPhone16,1")).contains { $0.title == "Camera Control" }, "an iPhone 15 Pro is not asked about Camera Control")
        expect(PhoneModel.all.allSatisfy { PhoneSpec.find($0.productType) != nil }, "every listed model has known buttons")
        let duo = PhoneSpec.find("iPhone19,4")
        expect(QuickCheck.actions(duo).contains { $0.how.contains("finger on the side button") } && !GuidedStep.all(for: duo).contains { $0.title == "Home button" }, "iPhone Duo uses a fingerprint on the side button, and has no Home button")
        expect(HelperSetup.missingTools { _ in false }.count == 2 && HelperSetup.missingTools { $0 == "uv" } == ["uv tool install pymobiledevice3"], "setup shows only the missing steps")
        print("Recovery mode")
        do {
            let t0 = Date(), p = RecoveryPhone(id: "a", mode: "recovery", model: "iPhone 15", matches: true)
            func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
            var r = RecoveryTracker()
            r.see([], running: ["b"], now: at(0)); expect(r.phase == .none && !r.canExit, "a normal phone shows no warning")
            r.see([p], running: [], now: at(1)); expect(r.phase == .found && r.canExit && !r.suggestReinstall, "recovery mode is noticed")
            func attempt(_ s: Double) { r.began(running: [], now: at(s)); r.see([p], running: [], now: at(s + 2)); r.see([], running: [], now: at(s + 4)); r.see([p], running: [], now: at(s + 20)) }
            r.began(running: [], now: at(10)); r.see([p], running: [], now: at(12)); expect(r.phase == .restarting, "a phone that has not restarted yet is not a failure")
            r.see([], running: [], now: at(14)); r.see([p], running: [], now: at(30)); expect(r.phase == .returned && r.failures == 1, "coming back counts as one failure")
            r.see([p], running: [], now: at(34)); expect(r.failures == 1, "the same failure is counted once")
            attempt(40); expect(r.failures == 2 && !r.suggestReinstall, "2 failures do not suggest reinstalling")
            attempt(80); expect(r.failures == 3 && r.suggestReinstall && r.canExit, "3 failures suggest reinstalling, and trying again is still allowed")
            attempt(120); attempt(160); expect(r.failures == 5 && !r.canExit, "5 failures stop further attempts")
            r.see([], running: [], now: at(200)); r.see([p], running: [], now: at(210)); expect(r.failures == 5, "unplugging does not reset the count")
            r.see([p], running: [], now: at(90_000)); expect(r.failures == 0, "the count clears after a day")
            r.began(running: [], now: at(90_010)); r.see([], running: [], now: at(90_014)); r.see([], running: ["b"], now: at(90_016)); expect(r.phase == .restarting, "another phone is not mistaken for this one")
            r.see([], running: ["a"], now: at(90_040)); expect(r.phase == .out && r.failures == 0, "starting iOS is a success")
            r.close(); r.see([p], running: [], now: at(90_100)); expect(r.phase == .returned && r.failures == 1, "falling back soon after starting counts as a failure")
            r.began(running: [], now: at(90_200)); r.see([], running: [], now: at(90_204)); r.see([], running: [], now: at(90_400)); expect(r.phase == .lost && r.failures == 1, "a phone that vanishes is neither a success nor a failure")
            var d = RecoveryTracker(); d.see([RecoveryPhone(id: "d", mode: "dfu", model: nil, matches: true)], running: [], now: t0); expect(!d.canExit && d.suggestReinstall, "DFU mode offers no restart")
        }
        print("Graphs")
        let t0 = Date(timeIntervalSince1970: 0), mins = [0.0, 1, 2, 65, 66].map { (t0.addingTimeInterval($0 * 60), $0) }
        expect(Stretch.split(mins).map(\.count) == [3, 2], "an hour without readings is left as a gap")
        expect(Stretch.split([]).isEmpty, "no readings, no line")
        print("Vibration")
        var seed: UInt64 = 7
        func noise() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) * 2 - 1 }
        // Uneven hand movement, with or without a short kick sixteen times a second.
        func hand(_ kick: Double) -> [(time: Double, x: Double, y: Double, z: Double)] {
            (0..<200).map { i in let t = Double(i) * 0.01; return (t, 0.02 * noise() + 0.05 * sin(5 * t), 0.02 * noise(), 1 + 0.02 * noise() + ((t * 16).truncatingRemainder(dividingBy: 1) < 0.16 ? kick : 0)) }
        }
        func check(_ kick: Double) -> Bool { Rhythm.passes(still: Rhythm.strength(hand(0), hertz: 16)!, taps: (0..<3).map { _ in Rhythm.strength(hand(kick), hertz: 16)! }) }
        let lucky = (0..<1000).filter { _ in check(0) }.count, real = (0..<100).filter { _ in check(0.1) }.count
        expect(lucky <= 10, "movement alone passes at most 1 time in 100 (\(lucky) of 1000)")
        expect(real >= 95, "real taps pass (\(real) of 100)")
        expect(Rhythm.strength([], hertz: 16) == nil, "no readings, no verdict")
        print("Comparison")
        func change(_ id: String, _ a: Snapshot, _ b: Snapshot) -> Change? { Compare.run(session(a), session(b)).first { $0.id == id }?.change }
        let h = "Estimated battery health"
        expect(change(h, fixture(), fixture()) == .unchanged, "same is unchanged")
        expect(change(h, fixture(nominal: 2600), fixture(nominal: 2570)) == .expected, "1 point is normal variation")
        expect(change(h, fixture(nominal: 2300), fixture(nominal: 3000)) == .improved, "new battery is improved")
        expect(change(h, fixture(nominal: 2900), fixture(nominal: 2400)) == .significantly, "16 point drop is significant")
        expect(change("Estimated battery health", fixture(), empty) == nil, "different phones are not compared")
        expect(Compare.run(session(fixture()), session(empty)).first?.change == .insufficient, "different phones give insufficient evidence")
        expect(change("SIM ready", fixture(), fixture(sim: "kCTSIMSupportSIMStatusNotReady")) == .insufficient, "unscored result is insufficient evidence")
        print("Export")
        let s = session(fixture()), j = String(decoding: try Export.json(s, notes: false), as: UTF8.self)
        expect(!j.contains("\"fixture\""), "JSON export has no phone fingerprint")
        expect(Export.csv(s).contains("BAT-002"), "CSV lists checks")
        print("Storage")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ft-\(UUID())")
        let st = HistoryStore(directory: dir); st.save(s)
        try Data("broken".utf8).write(to: dir.appendingPathComponent("bad.json"))
        let again = HistoryStore(directory: dir)
        expect(again.sessions.count == 1 && again.sessions[0].results.count == Registry.checks.count, "session survives a reload")
        expect(again.unreadable == 1, "a damaged file is counted, not hidden")
        try FileManager.default.removeItem(at: dir)
        print("Themes")
        for t in FTTheme.presets {
            let text = FTTheme.contrast(t.text, t.panel), dim = FTTheme.contrast(t.dim, t.panel)
            expect(text >= 7 && dim >= 4.5, String(format: "%@ text %.1f:1, secondary %.1f:1", t.name, text, dim))
        }
        expect(Set(FTTheme.presets.map(\.id)).count == FTTheme.presets.count, "theme IDs are unique")
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
    }
}
