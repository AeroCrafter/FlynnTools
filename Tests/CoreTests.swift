import Foundation
import CryptoKit
import AppKit
import ImageIO
import AVFoundation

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
        s.signs = json(#"{"apps":[],"afc2":false}"#)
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
        let fifteen = PhoneSpec.named("iPhone 15")!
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
        expect(Set(PhoneModel.all.map { $0.productType + $0.board }).count == PhoneModel.all.count, "every model and board is listed once")
        expect(PhoneSpec.all.count == 47 && PhoneSpec.all.allSatisfy { !$0.identifiers.isEmpty && $0.w > 55 && $0.h > 110 && $0.screen.count == 2 && !$0.rear.isEmpty && !$0.colours.isEmpty }, "all 47 models have a code, sizes, cameras and colours")
        expect(DeviceReference.all.allSatisfy { r in PhoneModel.find(r.productType).map { $0.board == r.board && $0.platform == r.platform } ?? false }, "codes read from real phones match the list")
        expect(PhoneSpec.all.allSatisfy { p in p.identifiers.allSatisfy { PhoneModel.find($0)?.name == p.name } }, "detailed models use the same names")
        func model(_ type: String, _ board: String, _ chip: String) -> Snapshot { var s = fixture(); s.info = json("{\"ProductType\":\"\(type)\",\"HardwareModel\":\"\(board)\",\"HardwarePlatform\":\"\(chip)\"}"); return s }
        expect(state("DEV-001", model("iPhone8,1", "N71mAP", "s8003")) == .passed && state("DEV-001", model("iPhone8,1", "N71AP", "s8000")) == .passed, "both iPhone 6s boards are recognised")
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
        expect(HelperSetup.base { _ in false } == nil && HelperSetup.base { $0.contains("homebrew") } == "/opt/homebrew/bin/python3.13" && HelperSetup.base { $0.contains("CommandLineTools") } == "/usr/bin/python3", "setup finds a Python, and never opens Apple's dialog by surprise")
print("iOS versions and jailbreaks")
        expect(Version("18.7.10") > Version("18.7.9") && Version("27.0") == Version("27") && Version("0.10") > Version("0.9"), "versions compare as numbers")
        expect(IOSRelease.newest(for: ["iPhone7,2"])?.version.hasPrefix("12.5") == true, "an iPhone 6 stops at iOS 12.5")
        expect(PhoneSpec.all.allSatisfy { IOSRelease.newest(for: $0.identifiers) != nil }, "every model has a list of iOS versions")
        func names(_ p: String, _ v: String) -> [String] { Jailbreak.tools(p, v).map(\.name) }
        expect(names("iPhone15,4", "27.2.1").isEmpty, "no jailbreak is offered for an iPhone 15 on iOS 27.2.1")
        expect(names("iPhone15,4", "17.0") == ["Dopamine"] && names("iPhone10,3", "16.7.10").contains("palera1n") && !names("iPhone11,2", "16.0").contains("palera1n"), "tools match their chips")
        if case .none(let v) = Jailbreak.answer("iPhone19,2", "27.2") { expect(v == nil, "an iPhone 18 Pro has never had one") } else { expect(false, "an iPhone 18 Pro has never had one") }
        expect(Jailbreak.all.allSatisfy { $0.site.hasPrefix("https://") && URL(string: $0.site) != nil && !$0.kind.isEmpty }, "every tool has a safe link and a kind")
        expect(Jailbreak.costs(PhoneSpec.named("iPhone X")!, Jailbreak.tools("iPhone10,3", "16.5"))[0].contains("Face ID"), "an iPhone X is warned about Face ID")
        expect(JailbreakSigns(json(#"{"apps":["Sileo"],"afc2":false}"#)).found && !JailbreakSigns(json(#"{"apps":[],"afc2":false}"#)).found, "known apps are a sign")
        print("Updates")
        do {
            let repo = "https://github.com/\(Online.repo)/releases"
            func release(_ tag: String, _ host: String = repo) -> Data { Data(#"{"tag_name":"\#(tag)","html_url":"\#(repo)/tag/\#(tag)","body":"Notes","assets":[{"name":"FlynnTools-0.9.dmg","size":10,"browser_download_url":"\#(host)/download/a.dmg"},{"name":"FlynnTools-0.9.dmg.sha256","browser_download_url":"\#(host)/download/a.sha256"}]}"#.utf8) }
            let r = try? AppRelease.parse(release("v0.9")); expect(r?.version == "0.9" && r?.signature == nil && r?.isNewer(than: "0.10") == false && r?.isNewer(than: "0.2") == true, "a release is read and compared")
            let big = AppRelease(version: "9", notes: "", page: URL(string: "https://github.com")!, image: URL(string: "https://github.com")!, checksum: URL(string: "https://github.com")!, signature: nil, size: 420_000_000)
        expect(big.mostBytes > 420_000_000 && big.mostBytes < 430_000_000, "a large update is allowed, but no more than the size GitHub lists")
        expect((try? AppRelease.parse(release("v0.9", "https://example.com"))) == nil, "a download from another site is refused")
            expect((try? AppRelease.parse(release("v0.9; rm"))) == nil, "an odd version is refused")
            let key = Curve25519.Signing.PrivateKey(), pub = key.publicKey.rawRepresentation.base64EncodedString(), sum = String(repeating: "ab", count: 32)
            let sig = try! key.signature(for: UpdateCheck.message(version: "0.9", sha256: sum)).base64EncodedString()
            func check(_ s: String?, _ v: String = "0.9", _ file: String? = nil) -> String? { UpdateCheck.problem(version: v, sha256: sum, checksumFile: (file ?? sum) + "  FlynnTools-0.9.dmg\n", signature: s, key: pub) }
            expect(check(sig) == nil, "a correct checksum and signature pass")
            expect(check(sig, "0.9", String(repeating: "cd", count: 32)) != nil, "a wrong checksum is refused")
            expect(check(nil) != nil && check("junk") != nil, "a missing or damaged signature is refused")
            expect(check(sig, "1.0") != nil, "an old download cannot pose as a newer version")
            expect(UpdateCheck.problem(version: "0.9", sha256: sum, checksumFile: sum, signature: sig) != nil, "a signature from another key is refused")
            expect(Installer.blocked(URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/y/d/FlynnTools.app")) != nil && Installer.blocked(URL(fileURLWithPath: "/System/Applications/Chess.app")) != nil, "it will not replace an app it cannot write to")
        }
        print("Restart reports")
        let panic = Panic(json(#"{"time":"2026-12-01-101112","kind":"missing-sensor","missing":["PRS0"],"os":"27.2"}"#), 0)
        expect(panic.meaning.contains("charging port") && panic.date != nil, "a silent sensor points at its cable")
        expect(Panic(json(#"{"kind":"missing-sensor","missing":["ZZ9"]}"#), 0).meaning.contains("does not know"), "an unknown sensor is not guessed")
        expect(Panic.verdict([panic, panic, panic]).contains("one cause") && Panic.verdict([panic]).contains("not a fault"), "only a repeat is called a pattern")
        print("Trends and alerts")
        func day(_ n: Int, _ cap: Double, pct: Double = 50, ext: Bool = false, at: Double = 0) -> BatterySample { .init(time: Date(timeIntervalSince1970: 1_780_000_000 + Double(n) * 86400 + at), phone: "a", percent: pct, volts: 4, milliamps: -200, celsius: 30, watts: -1, cycles: 1, nominal: cap, external: ext) }
        if case .wait = Trends.wear((0..<10).map { day($0, 3000) }, design: 3000) { expect(true, "ten days is too short for a forecast") } else { expect(false, "ten days is too short for a forecast") }
        if case .steady = Trends.wear((0..<60).map { day($0, 2900 + ($0 % 2 == 0 ? 20 : -20)) }, design: 3000) { expect(true, "wobble is not called wear") } else { expect(false, "wobble is not called wear") }
        if case .falling(let w) = Trends.wear((0..<100).map { day($0, 3000 - Double($0) * 1.0) }, design: 3000, now: day(99, 0).time) { expect(abs(w.perYear - 12.17) < 0.1 && abs((w.months ?? 0) - 16.5) < 0.5, "a steady fall gives the right forecast") } else { expect(false, "a steady fall gives the right forecast") }
        let idle = (0..<70).map { day(0, 3000, pct: 90 - Double($0) / 10, at: Double($0) * 60) }
        expect(abs((Trends.drain(idle, since: .distantPast)?.perHour ?? 0) - 6) < 0.1, "drain is worked out per hour"); expect(Trends.drain(Array(idle.prefix(20)), since: .distantPast) == nil, "twenty minutes is too short for drain")
        var rules = AlertRules(); rules.on = true
        func at(_ p: Double, _ c: Double = 25, ext: Bool = true, usb: Bool = false) -> AlertRules.State { .init(percent: p, celsius: c, external: ext, usb: usb) }
        expect(rules.alerts(from: at(79), to: at(80)).map(\.id) == ["full"] && rules.alerts(from: at(80), to: at(81)).isEmpty, "the charge alert fires once")
        expect(rules.alerts(from: at(21, ext: false), to: at(20, ext: false)).map(\.id) == ["low"] && rules.alerts(from: at(50, 39), to: at(50, 41)).map(\.id) == ["hot"], "low and hot alerts fire")
        rules.on = false; expect(rules.alerts(from: at(79), to: at(80)).isEmpty, "alerts are silent when off")
        print("Photos, apps and chargers")
        let found = MediaFile.list(json(#"{"files":[{"path":"/DCIM/100APPLE/IMG_0001.HEIC","size":3},{"path":"/DCIM/../secret","size":1},{"path":"/Other/x","size":1}]}"#))
        expect(found.map(\.relative) == ["100APPLE/IMG_0001.HEIC"], "only files inside the photo folder are used")
        let box = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try! FileManager.default.createDirectory(at: box.appendingPathComponent("100APPLE"), withIntermediateDirectories: true)
        expect(MediaFile.remaining(found, in: box).count == 1, "a missing photo is copied"); try! Data("ab".utf8).write(to: box.appendingPathComponent("100APPLE/IMG_0001.HEIC")); expect(MediaFile.remaining(found, in: box).count == 1, "a different photo does not count as copied"); expect(found[0].target(in: box)?.lastPathComponent == "IMG_0001 (2).HEIC", "another phone's photo with the same name is kept")
        try! Data("abc".utf8).write(to: box.appendingPathComponent("100APPLE/IMG_0001.HEIC")); expect(MediaFile.remaining(found, in: box).isEmpty, "a complete photo is skipped"); expect(MediaFile(path: found[0].path, size: 3, time: 1000).target(in: box)?.lastPathComponent == "IMG_0001 (2).HEIC", "the same name and size at another time is a different photo"); try? FileManager.default.removeItem(at: box)
        expect(AppList.csv([json(#"{"name":"=HYPERLINK(\"x\")","version":"1","bundle":"a.b","appBytes":1500000}"#)]).contains("\"'=HYPERLINK(\"\"x\"\")\",\"1\",\"a.b\",\"\",1.5,"), "an app name cannot become a formula")
        expect(ChargerRun.make(name: "", phone: "a", start: .now, watts: [1, 2], agreed: nil, kind: nil, percent: 1, celsius: nil, drops: 0) == nil, "two readings are not enough to rate a charger")
                var full = fixture(); expect(abs((ChargeTime.minutes(full) ?? 0) - 48.6) < 0.1, "time to 80% follows the current"); full.battery = json(#"{"ExternalConnected":false}"#); expect(ChargeTime.minutes(full) == nil, "no charger, no estimate")
        let sale = SaleSummary.text(fixture(), concerns: [], checked: 10) ?? ""; expect(sale.contains("128 GB") && sale.contains("900 charge cycles") && !sale.contains("fixture"), "a sale description has facts and no identity")
        let one = AppSizes(date: .now.addingTimeInterval(-3 * 86400), sizes: ["a": 1]), two = AppSizes(date: .now, sizes: ["a": 5]); let kept = AppSizes.add(two, to: [one, two]); expect(kept.previous == one && kept.kept.count == 2, "app growth compares with an earlier day")
        expect(BatterySample.csv([day(0, 3000)]).split(separator: "\n").last?.split(separator: ",", omittingEmptySubsequences: false).count == 9, "battery history has nine columns")
        func old(_ d: Double) -> Session { Session(date: .now.addingTimeInterval(-d * 86400), kind: .standard, snapshot: fixture(), results: []) }
        expect(Weekly.due([old(8)], phone: "fixture") && !Weekly.due([old(2)], phone: "fixture") && Weekly.due([old(2)], phone: "other"), "the weekly check is per phone")
        expect(state("SW-006", fixture()) == .passed && state("SW-006", Snapshot()) == .inconclusive, "no app list never reads as clean")
        var jb = fixture(); jb.signs = json(#"{"apps":["Sileo"],"afc2":false}"#); expect(finish(quick(jb)).verdict(fifteen).advice == .sendBack, "a jailbroken phone sold as new is returned")
        func usedQuick(_ s: Snapshot) -> QuickCheck { var q = QuickCheck(phone: "fixture", model: "iPhone 15"); q.used = true; q.read(s, transport: "USB"); QuickCheck.actions(fifteen, used: true).forEach { q.answer($0.id, true) }; return q }
        expect(usedQuick(fixture(nominal: 2900, cycles: 600)).verdict(fifteen).advice == .keep, "a used phone may have a worn battery")
        expect(usedQuick(fixture(nominal: 2200, cycles: 900)).verdict(fifteen).advice == .recheck, "a used phone under 80% gets a warning, not a refusal")
        var locked = usedQuick(fixture()); locked.answer("lock", false); expect(locked.verdict(fifteen).advice == .sendBack && locked.verdict(fifteen).advice.title(used: true) == "Do not buy it", "a phone locked to someone else is refused at once")
        expect(state("SW-008", fixture()) == .minor, "an old iOS is a minor concern")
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
        func spec(_ n: String) -> PhoneSpec { PhoneSpec.named(n)! }
        print("Downgrade honesty")
        let signed = [Online.Signed(version: "27.3", build: "24C69", signed: true), Online.Signed(version: "27.2.1", build: "24B156", signed: true)]
        let modern = Downgrade.assess(spec("iPhone 15"), signed: signed, current: "27.2.1")
        expect(!modern.canUseBlobs && modern.headline.contains("cannot be downgraded"), "A16 phone cannot be downgraded")
        expect(modern.possible.contains { $0.contains("Update to the newest signed") }, "but a signed update is offered")
        expect(Downgrade.generation("A17 Pro") == 17 && Downgrade.generation("A16") == 16, "chip generation parses")
        let old = Downgrade.assess(spec("iPhone 7"), signed: [], current: "15.8")
        expect(old.canUseBlobs, "an A10 phone is in the era where a downgrade could be possible")
        print("SHSH blob parsing")
        let bdir = FileManager.default.temporaryDirectory.appendingPathComponent("ft-blob-\(UUID())")
        try FileManager.default.createDirectory(at: bdir, withIntermediateDirectories: true)
        let blobFile = bdir.appendingPathComponent("123456789abcde_iPhone15,4_D37AP_27.2.1-24B156.shsh2")
        try PropertyListSerialization.data(fromPropertyList: ["ApImg4Ticket": Data(repeating: 7, count: 100)], format: .xml, options: 0).write(to: blobFile)
        try Data("not a blob".utf8).write(to: bdir.appendingPathComponent("notes.txt"))
        try Data("{}".utf8).write(to: bdir.appendingPathComponent("random.shsh2"))
        let blobs = BlobFile.scan([bdir])
        expect(blobs.count == 1, "only real blob files are listed")
        if let b = blobs.first {
            expect(b.model == "iPhone15,4" && b.modelName == "iPhone 15" && b.version == "27.2.1" && b.build == "24B156", "the file name is read correctly")
            expect(b.hasTicket && b.ecid == "0x123456789abcde", "the ticket and ECID are found")
        }
        try FileManager.default.removeItem(at: bdir)
        print("Device facts")
        expect(DeviceFacts.region("ZP/A") == "Hong Kong and Macau" && DeviceFacts.region("LL/A") != nil && DeviceFacts.region("QQ/Z") == nil, "sales regions, and unknown codes stay unknown")
        expect(DeviceFacts.partOrigin("MTP03") != nil && DeviceFacts.partOrigin("FTP03") != nil && DeviceFacts.partOrigin("3TP03") == nil, "part number origin letters")
        expect(DeviceFacts.carrier("Optus_au") == "Optus (AU)" && DeviceFacts.country(mcc: "505") == "Australia" && DeviceFacts.country(mcc: "999") == nil, "carrier bundles and network countries")
        let m1 = DeviceFacts.madeIn(serial: "ABCQ7DEFGHJK", launched: 2015)
        expect(m1?.year == 2015 && m1?.week == 33, "a made-up 2015 serial decodes to the second half of 2015")
        let m2 = DeviceFacts.madeIn(serial: "ABCC1DEFGHJK", launched: 2019)
        expect(m2?.year == 2020 && m2?.week == 1, "the decade comes from the launch year")
        expect(DeviceFacts.madeIn(serial: "ABCDEFGHJK", launched: 2022) == nil, "random 10-character serials say nothing")
        let disk: JSON = .object(["TotalDiskCapacity": .number(128e9), "TotalDataCapacity": .number(111.6e9), "TotalDataAvailable": .number(82.1e9), "AmountDataAvailable": .number(5.4e9), "TotalSystemCapacity": .number(8.5e9)])
        if let st = DeviceFacts.storage(disk, .object(["disk": .object(["PhotoUsage": .number(11.6e9)])])) {
            expect(abs(st.system - 16.4e9) < 1e6 && abs(st.free - 5.4e9) < 1e6 && abs(st.clearable - 76.7e9) < 1e6, "storage: system volumes, free and purgeable")
            expect(abs(st.used - 29.5e9) < 1e6 && abs(st.other - 17.9e9) < 1e6, "storage: the parts add up to the capacity")
            expect(abs(st.system + st.used + st.clearable + st.free - 128e9) < 1e6, "storage bar fills exactly")
        } else { expect(false, "storage parses") }
        expect(DeviceFacts.capacityName(127.9e9) == "128 GB" && DeviceFacts.capacityName(1e12) == "1 TB" && DeviceFacts.capacityName(255.8e9) == "256 GB", "capacity names")
        print("Hubs and guides")
        for s in Section.allCases { expect(Hub.allCases.filter { $0.sections.contains(s) }.count == 1, "\(s.rawValue) is in exactly one hub") }
        expect(Hub.allCases.allSatisfy { h in !h.sections.isEmpty && h.sections.allSatisfy { s in s.hub == h } }, "each section's hub lists it")
        expect(Set(Guide.all.map(\.id)).count == Guide.all.count && Guide.all.allSatisfy { !$0.steps.isEmpty }, "guides have unique IDs and steps")
        print("AppleDB")
        expect(AppleDB.data != nil, "the bundled AppleDB file decodes")
        expect(AppleDB.device("iPhone15,4")?.board == "D37AP" && AppleDB.device("iPhone15,4")?.soc == "A16", "AppleDB agrees with the phone's own board and chip")
        expect(AppleDB.releases("iPhone15,4").count > 40 && AppleDB.releases("iPhone15,4").allSatisfy { !$0.isBeta }, "public releases for the iPhone 15")
        expect(AppleDB.range("iPhone15,4")?.first.hasPrefix("17") == true, "the iPhone 15 shipped with iOS 17")
        expect(AppleDB.baseband("iPhone15,4", build: "24B156") == "4.02.05", "the expected modem for iOS 27.2.1 matches the live phone")
        for m in PhoneModel.all where AppleDB.device(m.productType) != nil { expect(AppleDB.device(m.productType)?.board?.uppercased().components(separatedBy: ", ").contains(m.board.uppercased()) == true, "\(m.productType) \(m.board) matches AppleDB") }
        print("Identity and security checks")
        var live = fixture()
        live.info = json(#"{"ProductType":"iPhone15,4","HardwareModel":"D37AP","HardwarePlatform":"t8120","BuildVersion":"24B156","ProductVersion":"27.2.1","BasebandVersion":"4.02.05","PasswordProtected":false}"#)
        live.details = json(#"{"RegulatoryModelNumber":"A3090","activationLock":true,"developerMode":true,"setupDone":true,"autoBoot":true,"screen":{"ScreenWidth":1179,"ScreenHeight":2556},"backup":{"WillEncrypt":false}}"#)
        expect(["DEV-004", "DEV-005", "DEV-006", "STO-004", "CEL-004"].allSatisfy { state($0, live) == .passed }, "the live iPhone 15's identity checks pass")
        expect(state("SEC-001", live) == .manual && state("SEC-002", live) == .inconclusive && state("SEC-003", live) == .manual && state("SEC-004", live) == .minor, "its security settings are reported, not failed, and an unlocked phone is never said to have no passcode")
        expect(["SW-009", "SW-010", "DEV-007"].allSatisfy { state($0, live) == .passed }, "a public build, finished set-up and normal start-up pass")
        var parts = live
        parts.storage = json(#"{"TotalDiskCapacity":128000000000,"chip":{"status":"Ready","capacity":128000000000,"vendor":"Toshiba","cellType":"TLC","dies":4,"firmware":"591.40.3"}}"#)
        parts.battery = json(#"{"port":{"PortControllerShortDetectCount":0,"PortControllerI2cErrCount":0,"PortControllerHvEnRecoveryCount":0,"PortControllerInpFetEnFailCount":0,"PortControllerHardResetCount":0}}"#)
        expect(["STO-005", "STO-006", "CHG-006", "CHG-007"].allSatisfy { state($0, parts) == .passed }, "the live storage chip and port counters pass")
        expect(DeviceFacts.chipLine(parts.storage!["chip"]!) == "Toshiba TLC storage chip, 4 dies, firmware 591.40.3, status Ready", "the storage chip is described plainly")
        parts.storage = json(#"{"TotalDiskCapacity":128000000000,"chip":{"status":"Failed","capacity":256000000000}}"#)
        parts.battery = json(#"{"port":{"PortControllerShortDetectCount":2,"PortControllerI2cErrCount":5}}"#)
        expect(state("STO-005", parts) == .investigate && state("STO-006", parts) == .investigate && state("CHG-006", parts) == .minor && state("CHG-007", parts) == .minor, "a failing or swapped chip and port errors are reported")
        expect(["STO-005", "STO-006", "CHG-006", "CHG-007"].allSatisfy { state($0, Snapshot()) == .inconclusive }, "no storage or port claim without a reading")
        var beta = live
        beta.info = json(#"{"ProductType":"iPhone15,4","BuildVersion":"24C5058a","ProductVersion":"27.3"}"#)
        beta.details = json(#"{"setupDone":false,"autoBoot":false}"#)
        expect(state("SW-009", beta) == .manual && state("SW-010", beta) == .manual && state("DEV-007", beta) == .investigate, "a beta, unfinished set-up and a phone that will stop in recovery are reported")
        beta.info = json(#"{"ProductType":"iPhone15,4","BuildVersion":"24Z999","ProductVersion":"27.2.1"}"#)
        expect(state("SW-009", beta) == .manual, "an unknown build for a known version needs a look")
        beta.info = json(#"{"ProductType":"iPhone15,4","BuildVersion":"30A100","ProductVersion":"30.0"}"#)
        expect(state("SW-009", beta) == .inconclusive, "a build newer than the list is not called wrong")
        var odd = live
        odd.info = json(#"{"ProductType":"iPhone15,4","HardwarePlatform":"t8130","BuildVersion":"24B156","BasebandVersion":"3.02.03","PasswordProtected":true}"#)
        odd.details = json(#"{"RegulatoryModelNumber":"A9999","activationLock":false,"developerMode":false,"screen":{"ScreenWidth":1290,"ScreenHeight":2796},"backup":{"WillEncrypt":true}}"#)
        odd.storage = json(#"{"TotalDiskCapacity":1000000000000}"#)
        expect(state("DEV-004", odd) == .investigate && state("DEV-005", odd) == .manual && state("DEV-006", odd) == .manual && state("STO-004", odd) == .investigate && state("CEL-004", odd) == .investigate, "a swapped board, chip, modem or storage is flagged")
        expect(["SEC-001", "SEC-002", "SEC-003", "SEC-004"].allSatisfy { state($0, odd) == .passed }, "safe settings pass")
        expect(["DEV-004", "DEV-005", "DEV-006", "DEV-007", "STO-004", "CEL-004", "SEC-001", "SEC-002", "SEC-003", "SEC-004", "SW-009", "SW-010"].allSatisfy { state($0, Snapshot()) == .inconclusive }, "nothing is claimed without a reading")
        expect(Set(Registry.checks.map(\.id)).count == Registry.checks.count, "check IDs are unique")
        expect(JailbreakSigns.count(json(#"{"apps":[],"afc2":false}"#)) == 0 && JailbreakSigns.count(json(#"{"apps":["Sileo"],"afc2":true}"#)) == 2 && JailbreakSigns.count(nil) == nil, "the device page counts jailbreak signs from the helper's real reply")
        print("Icon cache")
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<64 { for y in 0..<64 { rep.setColor(NSColor(red: CGFloat(x) / 64, green: CGFloat(y) / 64, blue: CGFloat((x * y) % 64) / 64, alpha: 1), atX: x, y: y) } }
        let png = rep.representation(using: .png, properties: [:])!
        expect(HomeScreenStore.whole(png), "a whole icon is kept")
        var swapped = png; swapped.swapAt(png.count / 2, png.count / 2 + 1); var flipped = png; flipped[png.count / 2] ^= 1
        expect(!HomeScreenStore.whole(flipped) && (swapped == png || !HomeScreenStore.whole(swapped)), "an icon with damage in the middle is refused")
        expect(!HomeScreenStore.whole(png.prefix(png.count / 2)) && !HomeScreenStore.whole(Data("GIF89a".utf8)) && !HomeScreenStore.whole(Data()), "a cut-short or foreign file is refused")
        expect(HomeScreenStore.file("com.example.app") == "com.example.app.png" && !HomeScreenStore.file("../../etc/x").contains("..") && !HomeScreenStore.file("a/b").contains("/"), "icon file names stay inside the cache folder")
        print("Toolbox")
        let tbox = FileManager.default.temporaryDirectory.appendingPathComponent("ft-toolbox-\(UUID())"); try FileManager.default.createDirectory(at: tbox, withIntermediateDirectories: true)
        let tb_heic = tbox.appendingPathComponent("IMG_0001.heic")
        let tb_pic = rep.cgImage!, tb_dst = CGImageDestinationCreateWithURL(tb_heic as CFURL, "public.heic" as CFString, 1, nil)!
        CGImageDestinationAddImage(tb_dst, tb_pic, [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 37.8, kCGImagePropertyGPSLatitudeRef: "S", kCGImagePropertyGPSLongitude: 144.9, kCGImagePropertyGPSLongitudeRef: "E"], kCGImagePropertyOrientation: 6] as CFDictionary)
        expect(CGImageDestinationFinalize(tb_dst) && MediaTools.hasLocation(tb_heic), "a test HEIC with a location is made")
        let tb_clean = try MediaTools.jpeg(tb_heic, into: tbox), tb_kept = try MediaTools.jpeg(tb_heic, into: tbox, removeLocation: false)
        let tb_props = { (u: URL) in CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithURL(u as CFURL, nil)!, 0, nil) as! [CFString: Any] }
        expect(tb_clean.lastPathComponent == "IMG_0001.jpg" && tb_kept.lastPathComponent == "IMG_0001 2.jpg", "copies never replace a file")
        expect(!MediaTools.hasLocation(tb_clean) && MediaTools.hasLocation(tb_kept), "the location is removed only when asked")
        expect(tb_props(tb_clean)[kCGImagePropertyOrientation] as? Int == 6 && (tb_props(tb_clean)[kCGImagePropertyPixelWidth] as? Int) == 64, "the copy keeps its size and orientation")
        expect(FileManager.default.fileExists(atPath: tb_heic.path) && (try? FileManager.default.contentsOfDirectory(atPath: tbox.path).filter { $0.hasSuffix(".part") }.isEmpty) == true, "the original stays and no partial file is left")
        expect((try? MediaTools.jpeg(tbox.appendingPathComponent("missing.heic"), into: tbox)) == nil, "a missing picture is an error, not an empty file")
        let tb_wav = tbox.appendingPathComponent("tone.caf")
        do {
            let fmt = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!, file = try AVAudioFile(forWriting: tb_wav, settings: fmt.settings)
            let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 44100 * 5)!; buf.frameLength = 44100 * 5
            for i in 0..<Int(buf.frameLength) { buf.floatChannelData![0][i] = Float(sin(Double(i) * 2 * .pi * 440 / 44100) * 0.3) }
            try file.write(from: buf)
        }
        func tb_wait<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) -> T? {
            let done = DispatchSemaphore(value: 0); nonisolated(unsafe) var out: T?
            Task.detached { out = try? await work(); done.signal() }; done.wait(); return out
        }
        let tb_tone = tb_wait { try await MediaTools.ringtone(tb_wav, start: 1, length: 2, into: tbox) }
        let tb_len = tb_tone.flatMap { u in tb_wait { await MediaTools.duration(u) } } ?? nil
        expect(tb_tone?.pathExtension == "m4r" && tb_tone?.lastPathComponent == "tone ringtone.m4r", "a ringtone is saved as .m4r")
        expect(tb_len.map { abs($0 - 2) < 0.15 } == true, "it is the length asked for (\(tb_len.map { String(format: "%.2f", $0) } ?? "none") s)")
        expect(tb_wait { try await MediaTools.ringtone(tb_heic, start: 0, length: 5, into: tbox) } == nil, "a picture is refused as a sound")
        try FileManager.default.removeItem(at: tbox)
        print("Firmware downloads")
        expect(FirmwareStore.allowed("https://updates.cdn-apple.com/2026/x/iPhone_6.1_27.2.1_24B156_Restore.ipsw") != nil, "Apple's download host is allowed")
        expect(FirmwareStore.allowed("https://evil.example/apple.com/x.ipsw") == nil && FirmwareStore.allowed("http://updates.cdn-apple.com/x.ipsw") == nil && FirmwareStore.allowed("https://notapple.com/x.ipsw") == nil && FirmwareStore.allowed("https://updates.cdn-apple.com/x.zip") == nil, "anything else is refused")
        let dg = FileManager.default.temporaryDirectory.appendingPathComponent("ft-digest-\(UUID())")
        try Data("abc".utf8).write(to: dg)
        expect(try FirmwareStore.digest(dg, sha256: false) == "a9993e364706816aba3e25717850c26c9cd0d89d" && FirmwareStore.digest(dg, sha256: true) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "checksums match the standard test vectors")
        try FileManager.default.removeItem(at: dg)
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
    }
}
