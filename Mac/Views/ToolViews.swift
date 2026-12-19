import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

// MARK: Models

struct ModelsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var q = ""
    @State private var picked: String?
    @State private var other = ""
    private var spec: PhoneSpec { PhoneSpec.named(picked ?? "") ?? app.device.snap.spec ?? PhoneSpec.all[0] }
    var body: some View {
        let shown = PhoneSpec.all.filter { q.isEmpty || ($0.name + " " + $0.chip + " " + $0.identifiers.joined(separator: " ")).localizedCaseInsensitiveContains(q) }
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField("Find a model, chip or code", text: $q).textFieldStyle(.roundedBorder).padding(12)
                List(selection: Binding(get: { spec.name }, set: { if let n = $0 { picked = n } })) {
                    ForEach(Array(Set(shown.map(\.year))).sorted(by: >), id: \.self) { y in SwiftUI.Section(String(y)) { ForEach(shown.filter { $0.year == y }, id: \.name) { m in
                        HStack { Text(m.name).foregroundStyle(t.cText); Spacer(); if m.name == app.device.snap.spec?.name { Text("Yours").font(t.font(10.5)).foregroundStyle(t.cGood) } }.font(t.font(12.5)).tag(m.name) } } }
                }.scrollContentBackground(.hidden)
                if shown.isEmpty { Text("No model matches.").font(t.font(12)).foregroundStyle(t.cDim).padding() }
            }.frame(width: 230)
            Rectangle().fill(t.cLine).frame(width: 1)
            Scroller { detail.padding(24).frame(maxWidth: 900, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading) }
        }
        // The section test leaves the request alone when a button here is opening another page with it.
        .onChange(of: app.wantedModel, initial: true) { if app.section == .models, let w = app.wantedModel { picked = w; q = ""; app.wantedModel = nil } }
    }
    private var detail: some View { ModelDetail(spec: spec) }
}

extension Color {
    /// From 0xRRGGBB.
    init(rgb: Int) { self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255) }
}

/// One model: pictures in every colour, Apple's specifications, AppleDB's hardware details and every iOS it can run.
struct ModelDetail: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    let spec: PhoneSpec
    @State private var colour = ""
    @State private var angle = PhoneRender.Angle.frontSide
    var body: some View {
        let finishes = PhoneAssembly.finishes(spec), shown = finishes.contains { $0.name == colour } ? colour : (finishes.first?.name ?? "")
        let codes = spec.identifiers, db = codes.compactMap { AppleDB.device($0) }
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 10) {
                    PhonePicture(spec: spec, colour: shown, angle: angle).frame(width: 240, height: 320)
                    Picker("View", selection: $angle) { Text("Front").tag(PhoneRender.Angle.front); Text("Angle").tag(PhoneRender.Angle.frontSide); Text("Back").tag(PhoneRender.Angle.back); Text("Back angle").tag(PhoneRender.Angle.backSide) }.pickerStyle(.segmented).labelsHidden().frame(width: 260)
                    HStack(spacing: 8) {
                        ForEach(finishes, id: \.name) { f in
                            Button { colour = f.name } label: { Circle().fill(Color(rgb: f.back)).frame(width: 22, height: 22).overlay(Circle().strokeBorder(f.name == shown ? t.cAccent : t.cLine, lineWidth: f.name == shown ? 2.5 : 1)) }.buttonStyle(.plain).help(f.name).accessibilityLabel(f.name)
                        }
                    }
                    Text(shown).font(t.font(12.5, .medium)).foregroundStyle(t.cDim)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(spec.name).font(t.font(28, .bold)).foregroundStyle(t.cText).accessibilityAddTraits(.isHeader)
                    Text("\(String(spec.year)) · \(spec.chip) · \(spec.storage.joined(separator: ", "))").font(t.font(14)).foregroundStyle(t.cDim)
                    if spec.name == app.device.snap.spec?.name { Label("The connected iPhone is this model", systemImage: "checkmark.circle.fill").font(t.font(12.5, .medium)).foregroundStyle(t.cGood) }
                    HStack(spacing: 18) {
                        Fact(label: "Announced", value: db.first?.announced)
                        Fact(label: "Released", value: db.first?.released)
                        Fact(label: "Discontinued", value: db.first.map { $0.discontinued ?? "Still sold" })
                    }.padding(.top, 6)
                    HStack(spacing: 18) {
                        Fact(label: "First iOS", value: codes.compactMap { AppleDB.range($0)?.first }.min { Version($0) < Version($1) })
                        Fact(label: "Newest iOS", value: codes.compactMap { AppleDB.range($0)?.last }.max { Version($0) < Version($1) })
                        Fact(label: "Releases", value: codes.first.map { "\(AppleDB.releases($0).count)" })
                    }
                    HStack(spacing: 10) {
                        Button("Compare") { app.go(.compare) }.buttonStyle(FTButton(prominent: true))
                        Button("iOS versions") { app.go(.firmware) }.buttonStyle(FTButton())
                        Button("3D teardown") { app.wantedModel = spec.name; app.go(.teardown) }.buttonStyle(FTButton())
                        if let u = URL(string: spec.source) { Link("Apple's page", destination: u).buttonStyle(FTButton()) }
                    }.padding(.top, 8)
                }
            }
            Panel("Apple's specifications") {
                Grid(alignment: .topLeading, horizontalSpacing: 18, verticalSpacing: 8) {
                    ForEach(Array(spec.facts.enumerated()), id: \.offset) { _, f in
                        GridRow { Text(f.0).foregroundStyle(t.cDim).frame(width: 150, alignment: .leading); Text(f.1).foregroundStyle(t.cText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }.font(t.font(12.5))
                    }
                }
                Text("From \(spec.source)").font(t.font(11)).foregroundStyle(t.cDim).textSelection(.enabled)
            }
            Panel("Identifiers") {
                Grid(alignment: .topLeading, horizontalSpacing: 18, verticalSpacing: 8) {
                    GridRow { Text("Model code").foregroundStyle(t.cDim); Text("Board").foregroundStyle(t.cDim); Text("Chip ID").foregroundStyle(t.cDim); Text("A-numbers").foregroundStyle(t.cDim) }.font(t.font(11.5, .medium))
                    ForEach(codes, id: \.self) { c in
                        let d = AppleDB.device(c)
                        GridRow {
                            Text(c).font(t.digits(12.5, .medium))
                            Text(d?.board ?? PhoneModel.all.filter { $0.productType == c }.map(\.board).joined(separator: ", ")).font(t.digits(12.5, .regular))
                            Text(d?.cpid ?? "–").font(t.digits(12.5, .regular))
                            Text(d?.models?.joined(separator: ", ") ?? "–").font(t.font(12.5)).fixedSize(horizontal: false, vertical: true)
                        }.foregroundStyle(t.cText).textSelection(.enabled)
                    }
                }
                Text("The model code and board are what the phone itself reports. The A-number is printed on the box and in Settings, General, About. Boards, chip IDs and A-numbers come from AppleDB.").font(t.font(11)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            }
            if let hw = db.first(where: { $0.info?.isEmpty == false }) {
                Panel("Hardware (AppleDB)") {
                    Grid(alignment: .topLeading, horizontalSpacing: 18, verticalSpacing: 8) {
                        ForEach(Self.lines(hw), id: \.0) { k, v in
                            GridRow { Text(k).foregroundStyle(t.cDim).frame(width: 170, alignment: .leading); Text(v).foregroundStyle(t.cText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }.font(t.font(12.5))
                        }
                    }
                    Text("From AppleDB, a community database (MIT licence). Apple does not publish memory sizes, so treat those as reported by others.").font(t.font(11)).foregroundStyle(t.cDim)
                }
            }
        }
        .onChange(of: spec.name) { colour = ""; angle = .frontSide }
    }
    /// AppleDB's blocks as readable lines, in a fixed order.
    static func lines(_ d: AppleDB.Device) -> [(String, String)] {
        let order = ["SoC", "Cores", "Memory", "Power", "Connectivity", "Sensors", "Display"]
        let skip: Set<String> = ["SoC", "Storage"]
        var out: [(String, String)] = []
        for type in order {
            guard let b = d.block(type) else { continue }
            for (k, v) in b.sorted(by: { $0.key < $1.key }) where !skip.contains(k) {
                let text: String? = v.string ?? v.int.map { "\($0)" } ?? v.array?.compactMap(\.string).joined(separator: ", ")
                guard let text, !text.isEmpty else { continue }
                let names = ["CPU_Core_Count": "CPU cores", "GPU_Core_Count": "GPU cores", "Neural_Engine_Core_Count": "Neural Engine cores", "Performance_Cores": "Performance cores", "Efficiency_Cores": "Efficiency cores",
                             "Manufacturing_Process": "Made on", "RAM": "Memory", "Battery_Life": "Battery life", "Back_Camera": "Main camera", "Front_Camera": "Front camera", "Ultrawide_Camera": "Ultra Wide camera",
                             "Telephoto_Camera": "Telephoto camera", "Other": "Other sensors", "Color_Gamut": "Colour range", "Peak_Brightness": "Peak brightness", "Refresh_Rate": "Refresh rate", "Screen_Size": "Screen size"]
                let label = names[k] ?? k.replacingOccurrences(of: "_", with: " ")
                out.append((out.contains { $0.0 == label } ? "\(type) \(label)" : label, text.replacingOccurrences(of: #"(\d)(GB|MB|TB)\b"#, with: "$1 $2", options: .regularExpression)))
            }
        }
        return out
    }
}

// MARK: Jailbreak

struct JailbreakView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var model = ""
    @State private var system = ""
    private var spec: PhoneSpec { PhoneSpec.named(model) ?? PhoneSpec.all[0] }
    private var systems: [String] { IOSRelease.list(for: spec.identifiers).map(\.version) }
    private var code: String {
        if app.device.isConnected, app.device.snap.spec?.name == spec.name, let p = app.device.snap.info?["ProductType"]?.string { return p }
        return spec.identifiers.first { Jailbreak.versions(for: $0).contains(system) } ?? spec.identifiers.first ?? ""
    }
    var body: some View {
        Page("Jailbreak", "Which public jailbreaks fit a given iPhone and iOS version, what each one costs you, and how to spot a phone that has already been jailbroken. FlynnTools gives information only. It does not contain or run a jailbreak.") {
            Panel("Your iPhone and iOS") {
                HStack(spacing: 14) {
                    Picker("iPhone", selection: $model) { ForEach(PhoneSpec.all, id: \.name) { Text($0.name).tag($0.name) } }.frame(width: 290)
                    Picker("iOS", selection: $system) { ForEach(systems, id: \.self) { Text($0).tag($0) } }.frame(width: 170)
                    if app.device.isConnected, app.device.snap.spec != nil { Button("Use connected iPhone") { useConnected() }.buttonStyle(FTButton()) }
                }.font(t.font(13))
                switch Jailbreak.answer(code, system) {
                case .possible(let list):
                    Text("\(list.count) public jailbreak\(list.count == 1 ? "" : "s") support\(list.count == 1 ? "s" : "") the \(spec.name) on iOS \(system).").font(t.font(17, .semibold)).foregroundStyle(t.cText)
                case .none(let newest):
                    Text("No public jailbreak supports the \(spec.name) on iOS \(system).").font(t.font(17, .semibold)).foregroundStyle(t.cText)
                    Text((newest.map { "The newest iOS version with one for this model is \($0). " } ?? "None has ever been released for this model. ") + "Be very wary of any site that claims to have one. Apple normally lets you install only its newest versions, so going back is rarely possible.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                }
                Text("List collected from AppleDB on \(IOSRelease.collected). Newer tools or iOS versions may exist.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
            if case .possible(let list) = Jailbreak.answer(code, system) {
                Panel("What it costs") { ForEach(Jailbreak.costs(spec, list), id: \.self) { s in Label { Text(s).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(t.cWarn) }.font(t.font(13)) } }
                ForEach(list) { j in
                    Panel(j.name) {
                        Text("\(j.kind)\(j.version.map { ", version \($0)" } ?? ""). \(Jailbreak.explain(j.kind))").font(t.font(13)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
                        if !j.notes.isEmpty { Text("Note from AppleDB: \(j.notes)").font(t.font(12.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
                        if let u = URL(string: j.site) { HStack { Link("Open the project's site", destination: u).buttonStyle(FTButton()); Text(u.host() ?? "").font(t.font(12)).foregroundStyle(t.cDim).textSelection(.enabled) } }
                    }
                }
            }
            Panel("Has this iPhone been jailbroken?") {
                Text("Looks for known jailbreak apps and for open file access over the cable. Useful before you buy a used phone.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                if let s = app.lookups.signs { Label(s.summary, systemImage: s.found ? "exclamationmark.triangle.fill" : "checkmark.circle").font(t.font(13)).foregroundStyle(s.found ? t.cWarn : t.cText).fixedSize(horizontal: false, vertical: true) }
                Asking(key: "signs", title: "Check the connected iPhone") { await app.lookups.lookForJailbreak(app.device) }
            }
            Panel("Stay safe") {
                Bullets(title: "Before", items: ["Make a full backup in Finder, with encryption on so that passwords and Health are included.", "Know your Apple Account password. You need it after a restore.", "Never jailbreak the phone you rely on for banking or work."])
                Bullets(title: "Fakes", items: ["A real jailbreak never costs money, asks for your Apple Account password on a website, or makes you finish a survey or an offer.", "Use only the project's own site. Copies on video sites and app mirrors often carry malware."])
                Bullets(title: "Undoing it", items: ["Restore the iPhone in Finder. This erases it and installs the newest iOS. Then use your backup."])
            }
        }
        .onAppear { if let w = app.wantedModel { model = w; app.wantedModel = nil; system = systems.first ?? "" } else if model.isEmpty { app.device.snap.spec == nil ? (model = PhoneSpec.all[0].name) : useConnected(); if !systems.contains(system) { system = systems.first ?? "" } } }
        .onChange(of: model) { if !systems.contains(system) { system = systems.first ?? "" } }
        .onChange(of: app.device.snap.phone) { app.lookups.see(app.device.snap.phone) }
    }
    private func useConnected() { guard let s = app.device.snap.spec else { return }; model = s.name; if let v = app.device.snap.info?["ProductVersion"]?.string, systems.contains(v) { system = v } }
}

/// A button that reads something from the phone once, with its progress and any error beside it.
struct Asking: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    let key: String, title: String
    var needsPhone = true
    let act: () async -> Void
    var body: some View {
        HStack(spacing: 10) {
            Button(title) { Task { await act() } }.buttonStyle(FTButton()).disabled((needsPhone && !app.device.isConnected) || app.lookups.busy.contains(key))
            if app.lookups.busy.contains(key) { ProgressView().controlSize(.small) }
            if needsPhone && !app.device.isConnected { Text("Connect an iPhone first.").font(t.font(12)).foregroundStyle(t.cDim) }
            if let p = app.lookups.problem[key] { Text(p).font(t.font(12.5)).foregroundStyle(t.cWarn).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: Restart reports

struct PanicView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        Page("Restart Reports", "When an iPhone restarts by itself it writes a report. FlynnTools reads the cause from each one and says which part to look at first. Only the cause leaves the phone, not the full report.") {
            Panel {
                Asking(key: "panics", title: app.lookups.panics == nil ? "Read the reports" : "Read again") { await app.lookups.readPanics(app.device) }
                if let p = app.lookups.panics { Text(Panic.verdict(p)).font(t.font(16, .semibold)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }
            }
            ForEach(app.lookups.panics ?? []) { p in
                Panel(p.title) {
                    Text(p.meaning).font(t.font(13)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text([p.date?.formatted(date: .abbreviated, time: .shortened), p.system.map { "iOS \($0)" }].compactMap { $0 }.joined(separator: ", ")).font(t.font(12)).foregroundStyle(t.cDim)
                        Spacer()
                        if let part = p.missing.compactMap({ Panic.place($0)?.component }).first { Button("Show the part in 3D") { app.wantedPart = part; app.go(.teardown) }.buttonStyle(FTButton()) }
                    }
                }
            }
            Panel("How sure is this?") {
                Text("The sensor names come from the phone. Which part each one sits on comes from repairers, not from Apple, and differs between models. Check the connector before you buy a part.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                Link("iFixit's guide to these reports", destination: Panic.guide).font(t.font(13))
            }
        }.onAppear { app.lookups.see(app.device.snap.phone) }.onChange(of: app.device.snap.phone) { app.lookups.see(app.device.snap.phone) }
    }
}

// MARK: Photo rescue

struct RescueView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let m = app.media, mine = m.phone != nil && m.phone == app.device.snap.phone
        Page("Photo Rescue", "Copies every photo and video off the iPhone in original quality, before a repair, a sale or a restore. Nothing on the phone is changed or deleted.") {
            Panel {
                HStack(spacing: 10) {
                    Button(m.files.isEmpty || !mine ? "Find photos and videos" : "Count again") { Task { await m.find(app.device.snap.phone) } }.buttonStyle(FTButton(prominent: m.files.isEmpty || !mine)).disabled(!app.device.isConnected || m.working)
                    if !m.files.isEmpty { Button("Choose a folder and copy") { choose() }.buttonStyle(FTButton(prominent: mine)).disabled(!mine || m.working) }
                    if m.working { if m.total > 0 { Button("Stop") { m.cancel() }.buttonStyle(FTButton()) }; ProgressView().controlSize(.small) }
                    if !app.device.isConnected { Text("Connect an iPhone first. A cable is many times faster than Wi-Fi.").font(t.font(12)).foregroundStyle(t.cDim) }
                }
                if !m.files.isEmpty { Text("\(m.files.count.formatted()) files, \(Snapshot.gb(Double(m.bytes)))").font(t.digits(17, .semibold)).foregroundStyle(t.cText) }
                if m.total > 0 {
                    ProgressView(value: Double(m.doneBytes), total: Double(max(m.totalBytes, 1)))
                    Text("\(m.done.formatted()) of \(m.total.formatted()) copied, \(Snapshot.gb(Double(m.doneBytes))) of \(Snapshot.gb(Double(m.totalBytes)))").font(t.digits(12)).foregroundStyle(t.cDim)
                }
                if !m.state.isEmpty { Text(m.state).font(t.font(13)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }
                if !m.failed.isEmpty { Bullets(title: "Not copied", items: Array(m.failed.prefix(20)) + (m.failed.count > 20 ? ["and \(m.failed.count - 20) more"] : [])) }
            }
            BackupNote()
            Panel("Good to know") {
                Bullets(title: "", items: ["Only photos stored on the phone can be copied. If Optimise iPhone Storage is on, the full versions are in iCloud, not here.", "A Live Photo arrives as two files with the same name, a picture and a short video.", "Edited photos arrive as the original, with the edit beside it in a separate file.", "If the cable comes out, copy to the same folder again. Finished files are skipped, and nothing already there is replaced."])
            }
        }
    }
    private func choose() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = "Copy here"; p.message = "Choose a folder for the photos and videos."
        guard p.runModal() == .OK, let u = p.url else { return }; Task { await app.media.copy(to: u) }
    }
}

/// Shown before anything that could lose data.
struct BackupNote: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        if app.device.isConnected, let on = app.device.snap.backup?["cloud"]?.bool {
            Label(on ? "iCloud Backup is on. The iPhone does not tell a Mac when it last ran. Check in Settings, your name, iCloud, iCloud Backup." : "iCloud Backup is off on this iPhone. Make a backup in Finder before a repair, a restore or a sale.", systemImage: on ? "icloud" : "exclamationmark.icloud")
                .font(t.font(13)).foregroundStyle(on ? t.cDim : t.cWarn).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: System log

struct LogView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var q = ""
    @State private var errors = false
    @State private var follow = true
    @State private var debug = false
    var body: some View {
        let l = app.log, all = l.matching(q, errors: errors), rows = all.suffix(600)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) { Text("System Log").font(t.font(25, .semibold)).foregroundStyle(t.cText).accessibilityAddTraits(.isHeader)
                Text("What iOS and its apps are writing right now. Start it, make the problem happen, then search for the app's name. It stays in memory unless you save it.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 10) {
                Button(l.running ? "Stop" : "Start") { l.running ? l.stop() : l.start(app.device.snap.phone, debug: debug) }.buttonStyle(FTButton(prominent: !l.running)).disabled(!l.running && !app.device.isConnected)
                TextField("App or words to find", text: $q).textFieldStyle(.roundedBorder).frame(width: 220)
                Toggle("Errors only", isOn: $errors); Toggle("Debug lines", isOn: $debug).disabled(l.running).help("Adds raw sensor values and other fine detail. Choose this before you start."); Toggle("Follow", isOn: $follow)
                Spacer()
                Text("\(all.count.formatted()) lines").font(t.digits(12)).foregroundStyle(t.cDim)
                Button("Clear") { l.clear() }.buttonStyle(FTButton()).disabled(l.lines.isEmpty)
                Button("Save") { save(all) }.buttonStyle(FTButton()).disabled(all.isEmpty)
            }.font(t.font(12.5))
            if let p = l.problem { Text(p).font(t.font(12.5)).foregroundStyle(t.cWarn) }
            if !app.device.isConnected, l.lines.isEmpty { Away() }
            ScrollViewReader { view in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(rows) { r in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(r.time).foregroundStyle(t.cDim); Text(r.process).foregroundStyle(r.isError ? t.cWarn : t.cAccent).frame(width: 130, alignment: .leading).lineLimit(1)
                                Text(r.text).foregroundStyle(t.cText).textSelection(.enabled).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                            }.id(r.id)
                        }
                    }.font(.system(size: 11.5 * t.textScale, design: .monospaced)).padding(12)
                }
                .background(t.cPanel, in: RoundedRectangle(cornerRadius: t.radius)).overlay(RoundedRectangle(cornerRadius: t.radius).strokeBorder(t.cLine))
                .onChange(of: rows.last?.id) { if follow, let i = rows.last?.id { view.scrollTo(i, anchor: .bottom) } }
            }
        }.padding(24).onDisappear { l.stop() }
    }
    private func save(_ rows: [LogLine]) {
        let p = NSSavePanel(); p.allowedContentTypes = [.plainText]; p.nameFieldStringValue = "iPhone log.txt"; p.message = "Logs can mention app names and websites. Read the file before you share it."
        guard p.runModal() == .OK, let u = p.url else { return }
        try? rows.map { "\($0.time) \($0.process) [\($0.level)] \($0.text)" }.joined(separator: "\n").write(to: u, atomically: true, encoding: .utf8)
    }
}

// MARK: Panels added to other pages

struct TrendPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let s = app.device.currentSamples, d = Trends.drain(s, since: .now.addingTimeInterval(-7 * 86400)), h = Trends.heat(s)
        Panel("Wear and habits") {
            switch Trends.wear(s, design: app.device.snap.designCapacity) {
            case .wait(let why): Text("Wear forecast").font(t.font(12.5, .semibold)).foregroundStyle(t.cText); Text(why).font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            case .steady(let days): Text("No measurable wear over \(days) days.").font(t.font(16, .semibold)).foregroundStyle(t.cText)
            case .falling(let w):
                Text(String(format: "Losing about %.1f%% a year", w.perYear)).font(t.font(16, .semibold)).foregroundStyle(t.cText)
                Text((w.months.map { $0 < 1 ? "At this rate it reaches 80% within a month." : $0 > 60 ? "At this rate it stays above 80% for more than five years." : "At this rate it reaches 80% in about \(Int($0.rounded())) months." } ?? "It is already below 80%.") + " A straight-line estimate from \(w.days) days of readings.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Fact(label: "Drain while unplugged, 7 days", value: d.map { String(format: "%.1f%% per hour", $0.perHour) } ?? "Needs an hour unplugged")
                Fact(label: "Time watched", value: h.total >= 1 ? String(format: "%.0f hours", h.total) : "Under an hour")
                Fact(label: "Of that, above 35 °C", value: h.total >= 1 ? String(format: "%.0f%%", h.hot / h.total * 100) : "Not enough yet")
            }
            Text("Apple advises keeping an iPhone below 35 °C. Only time with FlynnTools open and the phone in reach is counted.").font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ChargerPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var name = ""
    var body: some View {
        let c = app.chargers
        Panel("Compare chargers and cables") {
            Text("Measures the power entering the iPhone for 90 seconds. For a fair comparison start each test at a similar charge, below 50%, with a cool phone. Connect over Wi-Fi so the cable can go to the charger.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                TextField("Name, such as \u{201C}White 20 W, long cable\u{201D}", text: $name).textFieldStyle(.roundedBorder).frame(width: 300)
                Button("Measure") { Task { await c.measure(name, app.device); name = "" } }.buttonStyle(FTButton(prominent: true)).disabled(c.left != nil || !app.device.isConnected)
                if let l = c.left { ProgressView().controlSize(.small); Text("\(l) s left").font(t.digits(12)).foregroundStyle(t.cDim) }
            }
            if let n = c.note { Text(n).font(t.font(12.5)).foregroundStyle(t.cWarn) }
            if !c.runs.isEmpty {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                    GridRow { Text("Charger"); Text("Average"); Text("Peak"); Text("Agreed"); Text("Started at"); Text("Dropouts"); Text("") }.font(t.font(11)).foregroundStyle(t.cDim)
                    ForEach(c.runs) { r in
                        let fair = c.runs.filter { $0.comparable(to: r) }, best = fair.count > 1 && r.average == fair.map(\.average).max()
                        GridRow {
                            Text(r.name + (best ? " (fastest)" : "")).foregroundStyle(best ? t.cGood : t.cText)
                            Text(String(format: "%.1f W", r.average)); Text(String(format: "%.1f W", r.peak)); Text(r.agreed.map { String(format: "%.0f W", $0) } ?? "Unknown"); Text("\(Int(r.startPercent))%"); Text("\(r.drops)")
                            Button("Delete") { c.remove(r) }.buttonStyle(.plain).foregroundStyle(t.cDim)
                        }.font(t.digits(12.5)).foregroundStyle(t.cText)
                    }
                }
                Text("\u{201C}Fastest\u{201D} only compares tests of this iPhone that began within 15% charge and 6 °C of each other.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        }
    }
}

struct FirmwarePanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let s = app.device.snap, code = s.info?["ProductType"]?.string, now = s.info?["ProductVersion"]?.string
        if let code, let now {
            let rows = app.lookups.firmware.flatMap { $0.model == code ? $0.rows : nil }, newest = IOSRelease.newest(for: [code])
            Panel("iOS versions") {
                if let rows {
                    let signed = rows.filter(\.signed), top = signed.first?.version
                    Text(top.map { Version($0) > Version(now) ? "iOS \($0) is available. This iPhone has \(now)." : "This iPhone has the newest version, \(now)." } ?? "Apple lists no installable version right now.").font(t.font(16, .semibold)).foregroundStyle(t.cText)
                    Text("Apple currently allows \(signed.map(\.version).joined(separator: ", ")) to be installed on this model. Nothing older can be installed, even from a saved file.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                } else if let n = newest {
                    Text(Version(n.version) > Version(now) ? "iOS \(n.version) came out \(n.date.map { "on \($0)" } ?? "recently"). This iPhone has \(now)." : "This iPhone has \(now). FlynnTools knew of nothing newer on \(IOSRelease.collected).").font(t.font(13)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
                }
                Asking(key: "firmware", title: "Check what Apple allows now", needsPhone: false) { await app.lookups.askApple(code) }
                Text("Asks api.ipsw.me, a public index of Apple's servers. Sends only the model code, \(code).").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        }
    }
}

// MARK: Updates and alerts

struct UpdatePanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var confirm = false
    var body: some View {
        @Bindable var u = app.updates
        Panel("Updates") {
            switch u.phase {
            case .idle: Text("You have version \(UpdateStore.version).").foregroundStyle(t.cText)
            case .checking: HStack { ProgressView().controlSize(.small); Text("Asking GitHub").foregroundStyle(t.cDim) }
            case .current: Text("Version \(UpdateStore.version) is the newest.").foregroundStyle(t.cText)
            case .available(let r):
                Text("FlynnTools \(r.version) is available. You have \(UpdateStore.version).").font(t.font(16, .semibold)).foregroundStyle(t.cText)
                if !r.notes.isEmpty { ScrollView { Text(LocalizedStringKey(r.notes)).font(t.font(12.5)).foregroundStyle(t.cText).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 170) }
                let wait = app.media.working || app.scanning || app.recovery.sending || app.chargers.left != nil
                if wait { Text("Something is still running. The update can be installed when it finishes.").foregroundStyle(t.cDim) }
                HStack { Button("Install and reopen") { confirm = true }.buttonStyle(FTButton(prominent: true)).disabled(wait); Link("View on GitHub", destination: r.page).buttonStyle(FTButton()) }
            case .downloading(let f): ProgressView(value: f) { Text("Downloading").foregroundStyle(t.cDim) }
            case .installing: HStack { ProgressView().controlSize(.small); Text("Checking the download and installing").foregroundStyle(t.cDim) }
            case .ready: Text("Installed. FlynnTools reopens now.").foregroundStyle(t.cText)
            case .failed(let why): Text(why).foregroundStyle(t.cWarn).fixedSize(horizontal: false, vertical: true); Link("Download from GitHub", destination: URL(string: "https://github.com/\(Online.repo)/releases")!) }
            HStack(spacing: 14) {
                Button("Check for updates") { Task { await u.check() } }.buttonStyle(FTButton()).disabled(u.busy)
                Toggle("Check once a day", isOn: $u.daily)
                if let c = u.checked { Text("Last checked \(c.formatted(date: .abbreviated, time: .shortened))").font(t.font(11.5)).foregroundStyle(t.cDim) }
            }
            Text("GitHub sees your internet address, as with any website. Nothing about you or your iPhone is sent. A download is installed only if its checksum and FlynnTools signature are both right.").font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
        }
        .font(t.font(13))
        .confirmationDialog("Install FlynnTools \(u.release?.version ?? "") now?", isPresented: $confirm) {
            Button("Install and reopen") { Task { await u.install(over: Bundle.main.bundleURL); if u.phase == .ready { Installer.reopen(Bundle.main.bundleURL); try? await Task.sleep(for: .seconds(1)); NSApp.terminate(nil) } } }
        } message: { Text("FlynnTools closes and opens again. This version goes to the Trash. Your history and settings stay.") }
    }
}

struct AlertPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        @Bindable var a = app.alerts
        @Bindable var app = app
        Panel("Alerts") {
            Toggle("Check each iPhone once a week, and tell me only if something new turns up", isOn: $app.weekly)
            Toggle("Tell me about the connected iPhone", isOn: $a.rules.on)
            if a.rules.on {
                HStack(spacing: 18) {
                    Picker("Charged to", selection: $a.rules.full) { ForEach([80, 85, 90, 95, 100], id: \.self) { Text("\($0)%").tag($0) } }.frame(width: 170)
                    Picker("Low at", selection: $a.rules.low) { ForEach([10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) } }.frame(width: 140)
                    Picker("Hot at", selection: $a.rules.hot) { ForEach([35.0, 38, 40, 43], id: \.self) { Text("\(Int($0)) °C").tag($0) } }.frame(width: 150)
                    Toggle("Cable unplugged", isOn: $a.rules.unplugged)
                }
                if a.denied { Text("macOS is blocking these. Allow FlynnTools in System Settings, Notifications.").foregroundStyle(t.cWarn) }
                Text("Works while FlynnTools is running, including when only its menu bar icon is showing.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        }.font(t.font(13)).onChange(of: a.rules.on) { a.ask(a.rules.on) }.onChange(of: app.weekly) { a.ask(app.weekly) }
    }
}

@MainActor @Observable final class AlertStore {
    var rules: AlertRules = UserDefaults.standard.data(forKey: "alerts").flatMap { try? JSONDecoder().decode(AlertRules.self, from: $0) } ?? AlertRules() { didSet { if let d = try? JSONEncoder().encode(rules) { UserDefaults.standard.set(d, forKey: "alerts") } } }
    private(set) var denied = false
    func tell(_ id: String, _ title: String, _ body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let c = UNMutableNotificationContent(); c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }
    private var last: (phone: String, state: AlertRules.State)?
    func ask(_ on: Bool) {
        guard on, Bundle.main.bundleIdentifier != nil else { return }
        Task { denied = !((try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false) }
    }
    /// Called after every reading. Compares only readings from the same phone.
    func see(_ d: DeviceStore) {
        guard let phone = d.snap.phone else { return }
        let live = d.isConnected, now = AlertRules.State(percent: live ? d.snap.percent : last?.state.percent, celsius: live ? d.snap.celsius : last?.state.celsius, external: live ? d.snap.external : last?.state.external, usb: live && d.transport == "USB")
        defer { last = (phone, now) }
        guard rules.on, let l = last, l.phone == phone, Bundle.main.bundleIdentifier != nil else { return }
        for a in rules.alerts(from: l.state, to: now) { tell(a.id, a.title, a.body) }
    }
}
