import SwiftUI

// MARK: Overview

struct OverviewView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var editing = false
    static let names = ["battery": "Battery condition", "charge": "Charge history", "concerns": "Needs attention", "storage": "Storage", "link": "Connection", "identity": "This iPhone"]
    var body: some View {
        Page("Overview", app.device.isConnected ? "Live readings from the connected iPhone." : "Connect an iPhone for live readings.") {
            if !app.device.isConnected { Away() }
            HStack {
                Button(editing ? "Done" : "Arrange widgets") { editing.toggle() }.buttonStyle(FTButton())
                if editing { Menu("Add widget") { ForEach(Self.names.keys.sorted().filter { !app.widgets.contains($0) }, id: \.self) { k in Button(Self.names[k]!) { app.widgets.append(k) } } }.fixedSize().disabled(app.widgets.count == Self.names.count); Text("Drag a widget onto another to move it.").font(t.font(12)).foregroundStyle(t.cDim) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340 * t.widgetScale), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                ForEach(app.widgets, id: \.self) { k in
                    widget(k)
                        .overlay(alignment: .topTrailing) { if editing { Button { app.widgets.removeAll { $0 == k } } label: { Image(systemName: "minus.circle.fill") }.buttonStyle(.plain).foregroundStyle(t.cBad).padding(8).accessibilityLabel("Remove \(Self.names[k] ?? k)") } }
                        .draggable(k) { Text(Self.names[k] ?? k).padding(8) }
                        .dropDestination(for: String.self) { items, _ in
                            guard let from = items.first, from != k, let a = app.widgets.firstIndex(of: from), let b = app.widgets.firstIndex(of: k) else { return false }
                            app.widgets.move(fromOffsets: [a], toOffset: b > a ? b + 1 : b); return true
                        }
                }
            }
        }
    }
    @ViewBuilder private func widget(_ k: String) -> some View {
        let s = app.device.snap
        switch k {
        case "battery":
            Panel("Battery condition", trailing: { Button("Open Battery Lab") { app.go(.battery) }.buttonStyle(.plain).font(t.font(12)).foregroundStyle(t.cAccent) }) {
                HStack(alignment: .center, spacing: 18) {
                    HealthDial(value: s.healthEstimate).frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 9) {
                        Fact(label: "Cycles", value: s.cycles.map { c in "\(c.formatted())" + (s.ratedCycles.map { " of \($0.formatted()) rated" } ?? "") })
                        Fact(label: "Capacity now", value: s.nominalCapacity.map { String(format: "%.0f mAh", $0) })
                        Fact(label: "Capacity when new", value: s.designCapacity.map { String(format: "%.0f mAh", $0) })
                    }
                }
                Text("Estimated from the battery gauge. Apple's figure in Settings may differ.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        case "charge":
            let pts = app.device.currentSamples.filter { $0.time > .now.addingTimeInterval(-86400) }.compactMap { p in p.percent.map { (p.time, $0) } }
            Panel("Charge, last 24 hours") { Series(points: pts, unit: "%", height: 148) }
        case "concerns":
            Panel("Needs attention", trailing: { Button(app.currentResults.isEmpty ? "Run a scan" : "See all") { if app.currentResults.isEmpty { app.go(.automated); Task { await app.scan(.standard) } } else { app.go(.intelligence) } }.buttonStyle(.plain).font(t.font(12)).foregroundStyle(t.cAccent) }) {
                if app.currentResults.isEmpty { Text("No scan has been run on this iPhone since FlynnTools opened.").font(t.font(13)).foregroundStyle(t.cDim) }
                else if app.concerns.isEmpty { Text("The automatic checks raised no concerns. Screen, cameras, sound and buttons still need your own checks.").font(t.font(13)).foregroundStyle(t.cDim) }
                ForEach(app.concerns.prefix(4)) { c in VStack(alignment: .leading, spacing: 2) { HStack { Text(c.name).font(t.font(13, .medium)).foregroundStyle(t.cText); Spacer(); StateMark(state: c.outcome.state) }; Text(c.outcome.detected).font(t.font(12)).foregroundStyle(t.cDim) } }
            }
        case "storage":
            Panel("Storage") {
                HStack { Fact(label: "Capacity", value: s.storage?["TotalDiskCapacity"]?.double.map(Snapshot.gb)); Fact(label: "Free now", value: s.storage?["AmountDataAvailable"]?.double.map(Snapshot.gb)); Fact(label: "Available", value: s.storage?["TotalDataAvailable"]?.double.map(Snapshot.gb)) }
                Text("The iPhone reports two free space figures. Settings, General, iPhone Storage is the one to trust.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        case "link":
            Panel("Connection") {
                let x = s.pings.sorted()
                HStack { Fact(label: "Link", value: app.device.transport); Fact(label: "Typical reply", value: x.isEmpty ? nil : String(format: "%.0f ms", x[x.count/2])); Fact(label: "Slowest reply", value: x.last.map { String(format: "%.0f ms", $0) }) }
                ForEach(app.device.events.prefix(3), id: \.time) { e in Text("\(e.time.formatted(date: .omitted, time: .standard))  \(e.text)").font(t.digits(11.5, .regular)).foregroundStyle(t.cDim) }
            }
        case "identity":
            Panel("This iPhone") {
                HStack { Fact(label: "Model", value: s.modelName); Fact(label: "iOS", value: s.info?["ProductVersion"]?.string); Fact(label: "Chip", value: s.spec?.chip) }
                HStack { Fact(label: "Activation", value: s.info?["ActivationState"]?.string); Fact(label: "Supervised", value: s.management?["supervised"]?.bool.map { $0 ? "Yes" : "No" }); Fact(label: "Part number", value: s.info?["ModelNumber"]?.string) }
            }
        default: EmptyView()
        }
    }
}

struct HealthDial: View {
    @Environment(\.ft) private var t
    let value: Double?
    var body: some View {
        let v = value ?? 0, c = value == nil ? t.cDim : v >= 80 ? t.cGood : t.cWarn
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(t.cLine, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * min(v, 100) / 100).stroke(c, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(135))
            // Marks Apple's 80% design point
            Rectangle().fill(t.cText).frame(width: 2, height: 13).offset(y: -52).rotationEffect(.degrees(-135 + 270 * 0.8))
            VStack(spacing: 0) { Text(value.map { String(format: "%.0f%%", $0) } ?? "–").font(t.digits(25, .semibold)).foregroundStyle(t.cText); Text("estimated").font(t.font(10.5)).foregroundStyle(t.cDim) }
        }.padding(5).accessibilityElement(children: .ignore).accessibilityLabel(value.map { "Estimated battery health \(Int($0)) percent" } ?? "Battery health not available")
    }
}

// MARK: Information

struct InformationView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var open: Set<String> = []
    @State private var q = ""
    var body: some View {
        let all = app.device.snap.readings.filter { q.isEmpty || ($0.group + $0.label + ($0.value ?? "")).localizedCaseInsensitiveContains(q) }
        Page("Device Information", "Select a row to see what it means, where it came from and what would be worrying.") {
            if app.device.snap.info == nil { Away() } else {
                HStack {
                    TextField("Filter", text: $q).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                    Spacer()
                    Button(app.device.identity == nil ? "Reveal name and serial" : "Hide name and serial") { if app.device.identity == nil { Task { await app.device.revealIdentity() } } else { app.device.hideIdentity() } }.buttonStyle(FTButton())
                }
                if let i = app.device.identity { Panel { HStack { Fact(label: "Name", value: i["DeviceName"]?.string); Fact(label: "Serial number", value: i["SerialNumber"]?.string) }; Text("Shown only here. Never saved or exported.").font(t.font(11.5)).foregroundStyle(t.cDim) } }
                ForEach(Array(Set(all.map(\.group))).sorted { a, b in all.firstIndex { $0.group == a }! < all.firstIndex { $0.group == b }! }, id: \.self) { g in
                    Panel(g) { VStack(spacing: 0) { ForEach(all.filter { $0.group == g }) { r in row(r) } } }
                }
                if let s = app.device.snap.spec { Panel("Published details for \(s.name)") {
                    Bullets(title: "Display", items: [s.display]); Bullets(title: "Rear cameras", items: s.rearCameras); Bullets(title: "Front camera", items: [s.front]); Bullets(title: "Buttons", items: s.buttons); Bullets(title: "Sources", items: s.sources)
                } }
            }
        }
    }
    private func row(_ r: Reading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { if open.contains(r.id) { open.remove(r.id) } else { open.insert(r.id) } } label: {
                HStack { Image(systemName: open.contains(r.id) ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(t.cDim).frame(width: 12)
                    Text(r.label).foregroundStyle(t.cDim); Spacer(); Text(r.value ?? "Not supplied").font(t.digits(13)).foregroundStyle(r.value == nil ? t.cDim : t.cText) }
                    .font(t.font(13)).padding(.vertical, app.compact ? 4 : 7).contentShape(Rectangle())
            }.buttonStyle(.plain).contextMenu { if let v = r.value { Button("Copy value") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(v, forType: .string) } } }
            if open.contains(r.id) || app.audience == .technician && !q.isEmpty {
                Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 4) {
                    detail("Meaning", r.meaning); detail("Why it matters", r.matters); detail("Worrying if", r.concern); detail("What to do", r.action)
                    if app.audience != .beginner { detail("Type", r.kind.rawValue); detail("Source", r.source) }
                    detail("Read", r.time?.formatted(date: .abbreviated, time: .standard) ?? "Not yet")
                }.padding(.leading, 20).padding(.bottom, 10)
            }
            Rectangle().fill(t.cLine.opacity(0.6)).frame(height: 1)
        }
    }
    private func detail(_ k: String, _ v: String) -> some View { GridRow { Text(k).foregroundStyle(t.cDim).frame(width: 96, alignment: .leading); Text(v).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }.font(t.font(12)) }
}

// MARK: Explorer

struct ExplorerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    struct Row: Identifiable { let id: String, name: String, version: String, app: Double, data: Double; let change: Double?; var total: Double { app + data }; var grew: Double { change ?? 0 } }
    @State private var q = ""
    @State private var order = [KeyPathComparator(\Row.total, order: .reverse)]
    private var list: [Row] {
        let old = app.device.earlierSizes
        return app.device.apps.compactMap { a -> Row? in
            guard let id = a["bundle"]?.string else { return nil }
            let size = a["appBytes"]?.double ?? 0, data = a["dataBytes"]?.double ?? 0
            return Row(id: id, name: a["name"]?.string ?? id, version: a["version"]?.string ?? "", app: size, data: data, change: old.map { size + data - ($0.sizes[id] ?? 0) })
        }
    }
    var body: some View {
        let rows = list.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }.sorted(using: order)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) { Text("Device Explorer").font(t.font(25, .semibold)).foregroundStyle(t.cText); Text("Apps you installed and the space each one uses. This list stays on your Mac and is never added to reports.").font(t.font(13)).foregroundStyle(t.cDim) }
            if !app.device.isConnected { Away() }
            HStack {
                Button(app.device.apps.isEmpty ? "Load apps" : "Reload") { Task { await app.device.loadApps() } }.buttonStyle(FTButton(prominent: app.device.apps.isEmpty)).disabled(!app.device.isConnected || app.device.loadingApps)
                if app.device.loadingApps { ProgressView().controlSize(.small); Text("Measuring app sizes. This can take a minute.").font(t.font(12)).foregroundStyle(t.cDim) }
                Spacer()
                if !app.device.apps.isEmpty { Button("Save as spreadsheet") { let p = NSSavePanel(); p.allowedContentTypes = [.commaSeparatedText]; p.nameFieldStringValue = "iPhone apps.csv"; guard p.runModal() == .OK, let u = p.url else { return }; try? AppList.csv(app.device.apps).write(to: u, atomically: true, encoding: .utf8) }.buttonStyle(FTButton()).help("Useful as a list of what to reinstall") }
                if !rows.isEmpty { Text("\(rows.count) apps, \(Snapshot.gb(rows.map(\.total).reduce(0, +)))").font(t.digits(12)).foregroundStyle(t.cDim); TextField("Filter apps", text: $q).textFieldStyle(.roundedBorder).frame(width: 200) }
            }
            if let p = app.device.problems["apps"] { Text(p).font(t.font(12.5)).foregroundStyle(t.cWarn) }
            if !app.device.apps.isEmpty {
                Table(rows, sortOrder: $order) {
                    TableColumn("App", value: \.name); TableColumn("Version", value: \.version).width(90)
                    TableColumn("App size", value: \.app) { Text(Snapshot.gb($0.app)).monospacedDigit() }.width(90)
                    TableColumn("Data", value: \.data) { Text(Snapshot.gb($0.data)).monospacedDigit() }.width(90)
                    TableColumn("Total", value: \.total) { Text(Snapshot.gb($0.total)).monospacedDigit() }.width(90)
                    TableColumn(app.device.earlierSizes.map { "Since \($0.date.formatted(.dateTime.day().month(.abbreviated)))" } ?? "Growth", value: \.grew) { r in Text(r.change.map { abs($0) < 1e6 ? "Same" : String(format: "%+.0f MB", $0 / 1e6) } ?? "Next visit").monospacedDigit().foregroundStyle((r.change ?? 0) > 2e8 ? t.cWarn : t.cDim) }.width(90)
                }.scrollContentBackground(.hidden).clipShape(RoundedRectangle(cornerRadius: t.radius)).overlay(RoundedRectangle(cornerRadius: t.radius).strokeBorder(t.cLine))
            } else { Spacer() }
        }.padding(24)
    }
}

// MARK: Commands

struct CommandView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    struct Entry: Identifiable { let id = UUID(); let command: String; var output: String; var ok: Bool?; var ms: Double? }
    @State private var log: [Entry] = []
    @State private var line = ""
    @State private var selected: String? = FlynnCommand.all[0].id
    @State private var confirm: FlynnCommand?
    var body: some View {
        HStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(["Device", "Diagnostics", "Power"], id: \.self) { g in
                    SwiftUI.Section(g) { ForEach(FlynnCommand.all.filter { $0.group == g }) { c in Label(c.name, systemImage: c.icon).font(t.font(12.5)).foregroundStyle(t.cText).tag(c.id) } }
                }
            }.scrollContentBackground(.hidden).frame(width: 230)
            Rectangle().fill(t.cLine).frame(width: 1)
            VStack(alignment: .leading, spacing: 14) {
                if let c = FlynnCommand.all.first(where: { $0.id == selected }) { card(c).layoutPriority(1) }
                ScrollViewReader { p in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            if log.isEmpty { Text("Results appear here. Type a command below, or choose one on the left.").foregroundStyle(t.cDim) }
                            ForEach(log) { e in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("› \(e.command)").foregroundStyle(t.cAccent)
                                    Text(e.output).foregroundStyle(e.ok == false ? t.cWarn : t.cText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                    if let ok = e.ok { Text((ok ? "Done" : "Did not run") + (e.ms.map { String(format: ", %.0f ms", $0) } ?? "")).foregroundStyle(t.cDim) } else { ProgressView().controlSize(.mini) }
                                }.id(e.id)
                            }
                        }.font(.system(size: 12 * t.textScale, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    }.onChange(of: log.count) { if let l = log.last { p.scrollTo(l.id, anchor: .bottom) } }
                }.background(t.cBackground.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: t.radius)).overlay(RoundedRectangle(cornerRadius: t.radius).strokeBorder(t.cLine))
                TextField("flynn device info", text: $line).textFieldStyle(.plain).font(.system(size: 13, design: .monospaced)).padding(10).overlay(RoundedRectangle(cornerRadius: t.radius).strokeBorder(t.cLine)).onSubmit(typed).accessibilityLabel("Command")
            }.padding(22)
        }
        .onAppear { if let p = app.pendingCommand { selected = p; app.pendingCommand = nil } }
        .onChange(of: app.pendingCommand) { if let p = app.pendingCommand { selected = p; app.pendingCommand = nil } }
        .confirmationDialog(confirm.map { "\($0.name)?" } ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), presenting: confirm) { c in
            Button(c.name, role: .destructive) { power(c) }
            Button("Cancel", role: .cancel) {}
        } message: { c in Text("\(c.consequence)\n\nThis affects the connected \(app.device.snap.modelName ?? "iPhone").") }
    }
    private func card(_ c: FlynnCommand) -> some View {
        Panel(c.name, trailing: { Text(c.syntax).font(.system(size: 12, design: .monospaced)).foregroundStyle(t.cDim).textSelection(.enabled) }) {
            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 5) {
                row("Available", c.place == .iphone && !app.device.isConnected ? "No. The iPhone is not connected." : "Yes")
                row("Requires", c.requirement); row("Expected", c.expect); row("Consequence", c.consequence)
            }
            Button(c.power == nil ? "Run" : "\(c.name)…") { start(c) }.buttonStyle(FTButton(prominent: c.power == nil)).disabled((c.place == .iphone && !app.device.isConnected))
        }
    }
    private func row(_ k: String, _ v: String) -> some View { GridRow { Text(k).foregroundStyle(t.cDim).frame(width: 88, alignment: .leading); Text(v).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }.font(t.font(12.5)) }
    private func typed() {
        let q = line.trimmingCharacters(in: .whitespaces).lowercased(); guard !q.isEmpty else { return }; line = ""
        if q == "help" || q == "flynn help" { log.append(Entry(command: q, output: FlynnCommand.all.map(\.syntax).joined(separator: "\n"), ok: true)); return }
        guard let c = FlynnCommand.all.first(where: { $0.syntax == q }) else { log.append(Entry(command: q, output: "Unknown command. Type \u{201C}help\u{201D} for the list.", ok: false)); return }
        selected = c.id; start(c)
    }
    private func start(_ c: FlynnCommand) {
        if c.power != nil { confirm = c; return }
        guard let run = c.run else { return }
        execute(c) { try await run(app) }
    }
    private func power(_ c: FlynnCommand) {
        guard let a = c.power, let phone = app.device.snap.phone else { return }
        execute(c) { _ = try await app.device.bridge.send("power", device: phone, args: ["action": .string(a), "confirmed": .string("USER-CONFIRMED-" + a)]); return "The iPhone accepted the request." }
    }
    private func execute(_ c: FlynnCommand, _ work: @escaping @MainActor () async throws -> String) {
        let e = Entry(command: c.syntax, output: "Running"); log.append(e)
        Task {
            let t0 = Date(); var out = "", ok = true
            do { out = try await work() } catch let x as BridgeError { out = "\(x.message)\n\(x.recovery)"; ok = false } catch { out = error.localizedDescription; ok = false }
            if let i = log.firstIndex(where: { $0.id == e.id }) { log[i].output = out; log[i].ok = ok; log[i].ms = Date().timeIntervalSince(t0) * 1000 }
        }
    }
}

// MARK: Scans

struct ScanView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var category: String?
    @State private var problemsOnly = false
    var body: some View {
        Page("Automated Diagnostics", "Checks FlynnTools can make by itself over the cable or Wi-Fi. It takes seconds because nothing is padded with fake waiting.") {
            if !app.device.isConnected { Away() }
            Panel {
                HStack {
                    Button("Run standard scan") { Task { await app.scan(.standard) } }.buttonStyle(FTButton(prominent: true)).disabled(app.scanning || !app.device.isConnected)
                    Button("Repeat concerns only") { Task { await app.device.refreshAll(); app.concerns.compactMap { Registry.check($0.checkID) }.forEach(app.run) } }.buttonStyle(FTButton()).disabled(app.concerns.isEmpty || app.scanning)
                    Spacer()
                    if let n = app.scanNote { Text(n).font(t.font(12)).foregroundStyle(t.cDim) }
                }
                Text("\(Registry.checks.count) automatic checks are built so far. The long-term goal is \(Registry.target.formatted()). \(Registry.checks.filter { $0.maturity == .validated }.count) have been run against a real iPhone 15.").font(t.font(12)).foregroundStyle(t.cDim)
            }
            HStack {
                Picker("Category", selection: $category) { Text("All categories").tag(String?.none); ForEach(Array(Set(Registry.checks.map(\.category))).sorted(), id: \.self) { Text($0).tag(Optional($0)) } }.fixedSize()
                Toggle("Concerns only", isOn: $problemsOnly).font(t.font(12.5))
            }
            let shown = Registry.checks.filter { c in (category == nil || c.category == category) && (!problemsOnly || app.concerns.contains { $0.checkID == c.id }) }
            ForEach(shown) { CheckCard(check: $0) }
        }
    }
}

struct CheckCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    let check: DiagnosticCheck
    @State private var open = false
    @State private var busy = false
    var body: some View {
        let r = app.resultsPhone == app.device.snap.phone ? app.results[check.id] : nil
        Panel {
            Button { open.toggle() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: open ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(t.cDim)
                    VStack(alignment: .leading, spacing: 2) { Text(check.name).font(t.font(13.5, .medium)).foregroundStyle(t.cText); Text(r?.outcome.detected ?? (app.audience == .beginner ? check.plain : check.purpose)).font(t.font(12.5)).foregroundStyle(t.cDim).multilineTextAlignment(.leading) }
                    Spacer(); StateMark(state: r?.outcome.state ?? .notTested)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    Bullets(title: "What this checks", items: [check.plain])
                    if let o = r?.outcome { Explain(outcome: o) }
                    Bullets(title: "Limits used", items: [check.basis])
                    if app.audience != .beginner { Bullets(title: "Details", items: ["\(check.id), \(check.maturity.rawValue)", "Passes: \(check.pass)", "Concern: \(check.warn)", "Fails: \(check.fail)"] + (r.map { ["Run \($0.time.formatted(date: .abbreviated, time: .standard))"] } ?? [])) }
                    HStack {
                        Button(busy ? "Testing" : r == nil ? "Run" : "Retest") { busy = true; Task { await app.retest(check); busy = false } }.buttonStyle(FTButton()).disabled(busy || !app.device.isConnected)
                        ForEach(check.related.compactMap(Registry.check)) { k in Button(k.name) { app.run(k) }.buttonStyle(FTButton()).help("Run this related check") }
                    }
                }.padding(.leading, 19)
            }
        }.onAppear { if app.focusCheck == check.id { open = true; app.focusCheck = nil } }
    }
}

struct Explain: View {
    let outcome: Outcome
    var body: some View {
        Bullets(title: "Evidence", items: outcome.evidence); Bullets(title: "Also checked", items: outcome.crossChecks); Bullets(title: "Possible causes", items: outcome.causes); Bullets(title: "Other explanations", items: outcome.alternatives)
        Bullets(title: "Confidence", items: [outcome.confidence.rawValue]); if !outcome.next.isEmpty { Bullets(title: "Next step", items: [outcome.next]) }
        if outcome.technician { Bullets(title: "Professional inspection", items: ["Recommended if a retest gives the same result."]) }
    }
}

struct IntelligenceView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        Page("Diagnostic Intelligence", "Each concern with its evidence, what else was checked, and other explanations. One unusual reading is never treated as proof of a fault.") {
            if app.currentResults.isEmpty { Panel("Nothing to explain yet") { Text("Run a scan first.").font(t.font(13)).foregroundStyle(t.cDim); Button("Run standard scan") { Task { await app.scan(.standard) } }.buttonStyle(FTButton(prominent: true)).disabled(!app.device.isConnected || app.scanning) } }
            else if app.concerns.isEmpty { Panel("No concerns from the automatic checks") { Text("This covers only what the iPhone reports about itself. Use Manual Diagnostics for the screen, cameras, sound and buttons.").font(t.font(13)).foregroundStyle(t.cDim) } }
            ForEach(app.concerns) { r in
                Panel(r.name, trailing: { StateMark(state: r.outcome.state) }) {
                    Text(r.outcome.detected).font(t.font(15)).foregroundStyle(t.cText)
                    if let c = Registry.check(r.checkID) { Text(c.plain).font(t.font(12.5)).foregroundStyle(t.cDim) }
                    Explain(outcome: r.outcome)
                    if let c = Registry.check(r.checkID) { Button("Retest") { Task { await app.retest(c) } }.buttonStyle(FTButton()).disabled(!app.device.isConnected) }
                }
            }
            let rest = app.currentResults.filter { [.manual, .inconclusive].contains($0.outcome.state) }
            if !rest.isEmpty { Panel("Needs your judgement") { ForEach(rest) { r in VStack(alignment: .leading, spacing: 2) { HStack { Text(r.name).font(t.font(13, .medium)).foregroundStyle(t.cText); Spacer(); StateMark(state: r.outcome.state) }; Text(r.outcome.detected + " " + r.outcome.next).font(t.font(12.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) } } } }
        }
    }
}
