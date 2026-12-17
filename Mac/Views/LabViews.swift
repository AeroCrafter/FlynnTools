import SwiftUI

// MARK: Guided checks

struct GuidedList: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    let steps: [GuidedStep]
    @State private var answers: [String: (CheckState, String)] = [:]
    @State private var notes: [String: String] = [:]
    @State private var saved: String?
    var body: some View {
        ForEach(steps) { s in
            Panel {
                HStack(alignment: .firstTextBaseline) { Text(s.title).font(t.font(14.5, .semibold)).foregroundStyle(t.cText); Spacer(); StateMark(state: answers[s.id]?.0 ?? .notTested) }
                Text(s.prompt).font(t.font(13.5)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
                Text("Look for: \(s.look)").font(t.font(12.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Works") { answers[s.id] = (.passed, "You observed no problem.") }.buttonStyle(FTButton())
                    Button("Something's wrong") { answers[s.id] = (.investigate, "You observed a problem.") }.buttonStyle(FTButton())
                    Button("Not sure") { answers[s.id] = (.inconclusive, "You were not sure.") }.buttonStyle(FTButton())
                    if answers[s.id] != nil { Button("Clear") { answers[s.id] = nil }.buttonStyle(FTButton()) }
                    TextField("Note", text: Binding(get: { notes[s.id] ?? "" }, set: { notes[s.id] = $0 })).textFieldStyle(.roundedBorder)
                }
            }
        }
        Panel {
            HStack {
                Button("Save \(answers.count) result\(answers.count == 1 ? "" : "s") to History") { save() }.buttonStyle(FTButton(prominent: true)).disabled(answers.isEmpty)
                Text(saved ?? "Checks you skip are recorded as nothing, never as a pass.").font(t.font(12.5)).foregroundStyle(t.cDim)
            }
        }
    }
    private func save() {
        let r = steps.compactMap { s in answers[s.id].map { a in
            CheckResult(checkID: s.id, name: s.title, category: s.lab.title, time: .now, outcome: Outcome(state: a.0, detected: a.1 + (notes[s.id].map { $0.isEmpty ? "" : " Note: \($0)" } ?? ""), evidence: ["Your own observation"], confidence: .moderate, next: a.0 == .passed ? "" : "Repeat once more. If it happens again, include it in a repair report.")) } }
        app.history.save(Session(kind: .custom, title: "Manual checks", snapshot: app.device.snap, results: r))
        saved = app.history.lastError ?? "Saved \(r.count) results."; answers = [:]; notes = [:]
    }
}

struct GuidedPage: View {
    @Environment(AppModel.self) private var app
    let title: String, lead: String
    let groups: [Section]?
    @State private var lab: Section?
    var body: some View {
        let all = GuidedStep.all(for: app.device.snap.spec)
        Page(title, lead) {
            Picker("Area", selection: $lab) { Text("Everything (\(all.count))").tag(Section?.none); ForEach(Section.allCases.filter { l in all.contains { $0.lab == l } }) { Text($0.title).tag(Optional($0)) } }.fixedSize()
            GuidedList(steps: all.filter { lab == nil || $0.lab == lab }).id(lab)
        }
    }
}

/// Labs whose live measurements need the iPhone companion. The hands-on checks work today.
struct Heading: View {
    @Environment(\.ft) private var t
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(t.font(15, .semibold)).foregroundStyle(t.cText).accessibilityAddTraits(.isHeader) }
}

struct LabPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    let section: Section
    private var measured: [DiagnosticCheck] {
        let kinds: [String] = switch section {
        case .camera: ["Camera"]; case .trueDepth: ["Face ID"]; case .sensors, .location: ["Sensors"]; case .display: ["Display"]
        case .touch: ["Touch", "Buttons"]; case .audio: ["Audio"]; case .haptics: ["Haptics"]; default: [] }
        return PhoneChecks.all.filter { kinds.contains($0.category) && (section != .location || ["SEN-003", "SEN-004"].contains($0.id)) && ($0.id != "CAM-003" || app.device.snap.spec?.rearCameras.contains { $0.contains("Telephoto") } != false) }
    }
    private var limit: String? {
        switch section {
        case .trueDepth: "Apple keeps Face ID data and the individual infrared parts private. No app can read them, so FlynnTools tests whether Face ID works, not how."
        case .display: "Judging brightness, colour accuracy or gamma properly needs a calibrated meter. These checks are visual."
        case .audio: "Phone and room acoustics vary too much to state an exact frequency response without calibrated equipment."
        default: nil }
    }
    var body: some View {
        Page(section.title, (measured.isEmpty ? "Checks for your own eyes and hands" : "What the iPhone app measured, then checks for your own eyes and hands") + ", written for \(app.device.snap.modelName ?? "your iPhone").") {
            if !measured.isEmpty {
                Heading("Measured by the iPhone app")
                if app.device.snap.companion?["lines"] == nil { Text("Open FlynnTools on the iPhone and tap Start. Results appear here within two minutes while the iPhone is connected.").font(t.font(12.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
                ForEach(measured) { CheckCard(check: $0) }
            }
            Heading("Check by hand")
            GuidedList(steps: GuidedStep.all(for: app.device.snap.spec).filter { $0.lab == section }).id(section)
            if let l = limit { Panel("What no app can measure here") { Text(l).font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) } }
        }
        .task(id: app.device.snap.companionTime) { if app.device.snap.companion?["lines"] != nil { measured.forEach(app.run) } }
    }
}

// MARK: Battery

struct BatteryLab: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var hours = 24.0
    var body: some View {
        let s = app.device.snap, d = app.device.currentSamples.filter { $0.time > .now.addingTimeInterval(-hours * 3600) }
        Page("Battery Lab", "The iPhone's battery gauge updates about once a minute. FlynnTools records each update while it is open.") {
            if s.battery == nil { Away() } else {
                HStack(alignment: .top, spacing: 14) {
                    Panel("Condition") { HStack(spacing: 18) { HealthDial(value: s.healthEstimate).frame(width: 112, height: 112); VStack(alignment: .leading, spacing: 8) { Fact(label: "Cycles", value: s.cycles?.formatted()); Fact(label: "Capacity now", value: s.nominalCapacity.map { String(format: "%.0f mAh", $0) }); Fact(label: "When new", value: s.designCapacity.map { String(format: "%.0f mAh", $0) }) } } }
                    Panel("Right now") { HStack { Fact(label: "Charge", value: s.percent.map { "\(Int($0))%" }); Fact(label: "Voltage", value: s.volts.map { String(format: "%.3f V", $0) }) }; HStack { Fact(label: "Current", value: s.milliamps.map { String(format: "%+.0f mA", $0) }); Fact(label: "Temperature", value: s.celsius.map { String(format: "%.1f °C", $0) }) }; if let dr = drain(d) { Fact(label: dr.0, value: dr.1) } }
                }
                ForEach(["BAT-001", "BAT-002"].compactMap(Registry.check)) { CheckCard(check: $0) }
            }
            Picker("Period", selection: $hours) { Text("1 hour").tag(1.0); Text("24 hours").tag(24.0); Text("7 days").tag(168.0); Text("30 days").tag(720.0) }.pickerStyle(.segmented).fixedSize()
            Panel("Charge") { Series(points: d.compactMap { p in p.percent.map { (p.time, $0) } }, unit: "%") }
            HStack(alignment: .top, spacing: 14) {
                Panel("Temperature") { Series(points: d.compactMap { p in p.celsius.map { (p.time, $0) } }, unit: "°C", color: t.cAccent2) }
                Panel("Current") { Series(points: d.compactMap { p in p.milliamps.map { (p.time, $0) } }, unit: "mA", color: t.cAccent2) }
            }
            TrendPanel()
            if !app.device.currentSamples.isEmpty { Button("Save all \(app.device.currentSamples.count.formatted()) readings as a spreadsheet") { let p = NSSavePanel(); p.allowedContentTypes = [.commaSeparatedText]; p.nameFieldStringValue = "Battery history.csv"; guard p.runModal() == .OK, let u = p.url else { return }; try? BatterySample.csv(app.device.currentSamples).write(to: u, atomically: true, encoding: .utf8) }.buttonStyle(FTButton()) }
            Panel("What cannot be read") { Text("iOS does not give the battery's manufacture date or first-use date to a Mac. Find them in Settings, Battery, Battery Health. Wireless charging figures appear only if the iPhone reports them.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
        }
    }
    /// Uses only an unbroken unplugged stretch of at least 20 minutes.
    private func drain(_ d: [BatterySample]) -> (String, String)? {
        var run: [BatterySample] = []
        for s in d.reversed() { guard s.external == false, run.last.map({ $0.time.timeIntervalSince(s.time) < 600 }) ?? true else { break }; run.append(s) }
        guard let new = run.first, let old = run.last, let a = old.percent, let b = new.percent, new.time.timeIntervalSince(old.time) > 1200, a > b else { return nil }
        let h = new.time.timeIntervalSince(old.time) / 3600
        return ("Drain over the last \(Int(h * 60)) minutes", String(format: "%.1f%% per hour", (a - b) / h))
    }
}

// MARK: Charging

struct ChargingLab: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let s = app.device.snap
        Page("Charging Lab", "Tests the port, cable and charger together. Swap one at a time to find the cause of a problem.") {
            CableTest()
            if s.battery == nil { Away() } else {
                Panel("Charger now") { if let m = ChargeTime.minutes(s) { Text("About \(Int(m.rounded())) minutes to 80% at this rate").font(t.font(16, .semibold)).foregroundStyle(t.cText) }; HStack { Fact(label: "Connected", value: s.external.map { $0 ? "Yes" : "No" }); Fact(label: "Agreed maximum", value: s.external == true ? s.battery?["adapter"]?["Watts"]?.double.map { String(format: "%.0f W", $0) } : nil); Fact(label: "Drawing", value: s.external == true ? s.battery?["power"]?["SystemPowerIn"]?.double.map { String(format: "%.1f W", $0 / 1000) } : nil); Fact(label: "Into battery", value: s.milliamps.map { String(format: "%+.0f mA", $0) }) } }
                ForEach(["CHG-001", "CHG-002", "CHG-003"].compactMap(Registry.check)) { CheckCard(check: $0) }
            }
            ChargerPanel()
            Panel("Power into the battery, last 24 hours") { Series(points: app.device.currentSamples.filter { $0.time > .now.addingTimeInterval(-86400) }.compactMap { p in p.watts.map { (p.time, $0) } }, unit: "W") }
        }
    }
}

/// Tells the user what to do, then waits for the iPhone itself to show that it happened.
struct CableTest: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    struct Step { let say: String, detail: String, seconds: Double, want: Bool?, record: String }
    private let steps: [Step] = [
        .init(say: "Plug the iPhone into this Mac", detail: "Use a data cable.", seconds: 60, want: true, record: "Detected on first connection"),
        .init(say: "Leave it still", detail: "Watching for dropouts for 15 seconds.", seconds: 15, want: nil, record: "Steady while still"),
        .init(say: "Unplug it", detail: "Pull the connector straight out of the iPhone.", seconds: 45, want: false, record: "Removal detected"),
        .init(say: "Turn the connector over and plug it back in", detail: "USB-C should work both ways round.", seconds: 60, want: true, record: "Detected with the connector reversed"),
        .init(say: "Hold the plug and wiggle it gently", detail: "Light pressure only, for 15 seconds.", seconds: 15, want: nil, record: "Steady while moved"),
    ]
    @State private var index: Int?
    @State private var left = 0.0
    @State private var found: [(String, Bool, String)] = []
    @State private var task: Task<Void, Never>?
    @State private var blocked: String?
    private var cabled: Bool { app.device.transport == "USB" }
    var body: some View {
        Panel("Cable and port test") {
            if let i = index {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: steps[i].want == false ? "cable.connector.slash" : "cable.connector").font(.system(size: 34)).foregroundStyle(t.cAccent).frame(width: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(steps[i].say).font(t.font(21, .semibold)).foregroundStyle(t.cText).accessibilityAddTraits(.updatesFrequently)
                        Text(steps[i].detail).font(t.font(13)).foregroundStyle(t.cDim)
                        ProgressView(value: max(0, left), total: steps[i].seconds).frame(maxWidth: 360)
                        Text("Step \(i + 1) of \(steps.count), \(Int(max(0, left))) s left. The cable is \(cabled ? "connected" : "not connected").").font(t.digits(12, .regular)).foregroundStyle(t.cDim)
                    }
                    Spacer(); Button("Stop") { finish(stopped: true) }.buttonStyle(FTButton())
                }
            } else {
                Text("Follow the prompts on screen. FlynnTools moves on when the iPhone itself shows the change, so there is nothing to click.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                Button(found.isEmpty ? "Start test" : "Test again") { begin() }.buttonStyle(FTButton(prominent: true))
                if let b = blocked { Text(b).font(t.font(12.5)).foregroundStyle(t.cWarn) }
            }
            ForEach(found, id: \.0) { f in HStack(alignment: .firstTextBaseline) { StateMark(state: f.1 ? .passed : .investigate, short: true); Text(f.0).foregroundStyle(t.cText); Text(f.2).foregroundStyle(t.cDim) }.font(t.font(12.5)) }
        }.onDisappear { if index != nil { finish(stopped: true) } }
    }
    private func begin() {
        found = []; blocked = nil; app.device.fast = true
        task = Task {
            for (i, s) in steps.enumerated() {
                index = i; let start = Date(); var ok = s.want == nil, drops = 0, was = cabled
                while Date().timeIntervalSince(start) < s.seconds {
                    left = s.seconds - Date().timeIntervalSince(start)
                    if let w = s.want { if cabled == w { ok = true; break } } else if was, !cabled { drops += 1; ok = false }
                    was = cabled
                    try? await Task.sleep(for: .milliseconds(250)); if Task.isCancelled { return }
                }
                let took = Date().timeIntervalSince(start)
                found.append((s.record, ok, s.want == nil ? (drops == 0 ? "No dropouts." : "\(drops) dropout\(drops == 1 ? "" : "s").") : ok ? String(format: "After %.0f s.", took) : "Not seen within \(Int(s.seconds)) s."))
                if i == 0, !ok { blocked = "The iPhone was never seen over the cable, so the test stopped. Try a data cable, and unlock the phone."; finish(stopped: true); return }
            }
            finish(stopped: false)
        }
    }
    private func finish(stopped: Bool) {
        task?.cancel(); task = nil; index = nil; app.device.fast = false
        guard !stopped, !found.isEmpty else { return }
        let bad = found.filter { !$0.1 }
        let o = Outcome(state: bad.isEmpty ? .passed : .investigate, detected: bad.isEmpty ? "The connection held in both directions and while moved." : "Problem at: \(bad.map(\.0).joined(separator: ", ")).", evidence: found.map { "\($0.0): \($0.2)" }, causes: bad.isEmpty ? [] : ["Lint in the port", "Worn cable", "Worn port"], alternatives: bad.isEmpty ? [] : ["The cable was moved further than intended"], confidence: .moderate, next: bad.isEmpty ? "No action needed." : "Repeat with a second cable. If the same step fails, have the port inspected.")
        app.history.save(Session(kind: .custom, title: "Cable and port test", snapshot: app.device.snap, results: [CheckResult(checkID: "CHG-G01", name: "Cable and port test", category: "Charging", time: .now, outcome: o)]))
    }
}

// MARK: Monitoring, software, connectivity

struct MonitoringView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let d = app.device.currentSamples.suffix(240)
        Page("Live Monitoring", "Every graph uses readings from the connected iPhone. Gaps mean FlynnTools was closed or the phone was away.") {
            if !app.device.isConnected { Away() }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 14)], spacing: 14) {
                Panel("Charge") { Series(points: d.compactMap { p in p.percent.map { (p.time, $0) } }, unit: "%") }
                Panel("Battery temperature") { Series(points: d.compactMap { p in p.celsius.map { (p.time, $0) } }, unit: "°C", color: t.cAccent2) }
                Panel("Battery voltage") { Series(points: d.compactMap { p in p.volts.map { (p.time, $0) } }, unit: "V") }
                Panel("Battery current") { Series(points: d.compactMap { p in p.milliamps.map { (p.time, $0) } }, unit: "mA", color: t.cAccent2) }
            }
            PingPanel()
        }
    }
}
struct PingPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let p = app.device.snap.pings, x = p.sorted()
        Panel("Reply time, last \(p.count) tries") {
            if x.isEmpty { Text("No replies yet.").font(t.font(12)).foregroundStyle(t.cDim) } else {
                HStack(alignment: .bottom, spacing: 2) { ForEach(Array(p.enumerated()), id: \.offset) { _, v in RoundedRectangle(cornerRadius: 1).fill(t.cAccent).frame(height: max(2, 70 * v / max(x.last!, 1))) } }.frame(height: 72, alignment: .bottom).accessibilityHidden(true)
                HStack { Fact(label: "Fastest", value: String(format: "%.1f ms", x[0])); Fact(label: "Typical", value: String(format: "%.1f ms", x[x.count/2])); Fact(label: "Slowest", value: String(format: "%.1f ms", x.last!)) }
            }
        }
    }
}
struct SoftwareView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let r = app.device.snap.crashes?["reports"]?.array ?? []
        let g = Dictionary(grouping: r.compactMap { $0["process"]?.string }) { $0 }.map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
        Page("Software Health", "The state of iOS, and the reports stored on the iPhone. This page reads their names and times, not their contents.") {
            if app.device.snap.crashes == nil { Away() } else {
                ForEach(["SW-004", "SW-005", "SW-008", "SW-001", "SW-002", "SW-003", "SW-006", "SYS-001"].compactMap(Registry.check)) { CheckCard(check: $0) }
                FirmwarePanel()
                Panel("Stored reports by process (\(r.count))") {
                    Text("Most of these are routine analytics, not faults. A process that appears often is not proof of a problem.").font(t.font(12.5)).foregroundStyle(t.cDim)
                    ForEach(g, id: \.0) { n, c in HStack { Text(n).foregroundStyle(t.cText); Spacer(); Text("\(c)").monospacedDigit().foregroundStyle(t.cDim) }.font(t.font(12.5)) }
                }
            }
        }
    }
}
struct ConnectivityView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        Page("Connectivity Lab", "The link between this Mac and the iPhone, plus what the phone reports about its modem and SIM.") {
            if !app.device.isConnected { Away() }
            PingPanel()
            ForEach(["CON-001", "CEL-001", "CEL-002"].compactMap(Registry.check)) { CheckCard(check: $0) }
            Panel("Connection history") { if app.device.events.isEmpty { Text("Nothing yet.").font(t.font(12)).foregroundStyle(t.cDim) }; ForEach(app.device.events, id: \.time) { e in HStack { Text(e.time.formatted(date: .omitted, time: .standard)).monospacedDigit().foregroundStyle(t.cDim); Text(e.text).foregroundStyle(t.cText) }.font(t.font(12.5)) } }
            Panel("What iOS keeps private") { Text("iPhones do not give a Mac their Wi-Fi signal strength, Bluetooth link quality or mobile signal. Test those on the phone by loading a page on Wi-Fi, then on mobile data, and by playing sound through Bluetooth headphones.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: New phone

struct CheckupPage: View {
    @State private var full = false
    var body: some View {
        if full { VStack(alignment: .leading, spacing: 0) { Button("Back to the quick checkup") { full = false }.buttonStyle(FTButton()).padding([.top, .horizontal], 20); FullCheckup() } } else { QuickCheckupView { full = true } }
    }
}
/// The long checklist, for anyone who wants to test every function by hand.
struct FullCheckup: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        CheckupView(evidence: { step in
            let s = app.device.snap
            guard app.device.isConnected else { return nil }
            switch step.title {
            case "Order match": return "Connected phone reports: \(s.modelName ?? "unknown model"), \(s.storage?["TotalDiskCapacity"]?.double.map { String(format: "%.0f GB", $0 / 1e9) } ?? "unknown storage"), part number starting \(s.info?["ModelNumber"]?.string?.prefix(1) ?? "?")"
            case "Setup": return "Connected phone reports: \(s.info?["ActivationState"]?.string ?? "unknown activation"), supervised: \(s.management?["supervised"]?.bool.map { $0 ? "yes" : "no" } ?? "unknown")"
            case "Battery condition": return "Connected phone reports: \(s.cycles.map { "\($0) cycles" } ?? "no cycle count"), \(s.healthEstimate.map { String(format: "about %.0f%% estimated health", $0) } ?? "no capacity")"
            case "USB-C power": return s.external == true ? "Connected phone reports: \(s.milliamps.map { String(format: "%+.0f mA into the battery", $0) } ?? "charger present")" : "Connected phone reports: no charger"
            case "USB data": return "This Mac sees the phone over \(app.device.transport ?? "nothing")"
            default: return nil }
        }).scrollContentBackground(.hidden)
    }
}
