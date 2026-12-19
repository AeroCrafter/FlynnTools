import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

// MARK: Repair

struct RepairView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    static let repairs: [(String, String, [String])] = [
        ("Screen", "Face ID, proximity, brightness and touch are the usual trouble spots.", ["DSP-M01", "DSP-M02", "DSP-M04", "DSP-M05", "TCH-M01", "TCH-M02", "TCH-M04", "TDP-M01", "TDP-M02", "SEN-M03"]),
        ("Battery", "Check that the new battery reports sensible figures and the screen is seated flat.", ["DSP-M05", "PRF-M02", "TDP-M01"]),
        ("Rear camera", "Check focus, stabilisation and corners on every lens.", ["CAM-M01", "CAM-M02", "CAM-M03", "CAM-M04", "CAM-M05"]),
        ("Front camera", "Face ID hardware is paired to the phone, so test it straight away.", ["CAM-M06", "TDP-M01", "TDP-M02", "TDP-M03"]),
        ("Back glass", "Check wireless charging, the flash and the rear microphone.", ["CAM-M03", "CAM-M05", "AUD-M03", "DSP-M05"]),
        ("Charging port", "Run the cable test in Charging Lab as well. The bottom microphone sits beside the port.", ["AUD-M01", "AUD-M04"]),
        ("Speaker", "Compare both ends of the phone.", ["AUD-M04", "HAP-M01"]),
        ("Microphone", "Each microphone needs its own recording.", ["AUD-M01", "AUD-M02", "AUD-M03"]),
        ("Housing", "Everything was moved, so check everything.", []),
        ("Several parts", "Check everything.", [])]
    @State private var repair = "Screen"
    @State private var notes = ""
    @State private var before: UUID?
    @State private var after: UUID?
    @State private var message: String?
    var body: some View {
        let r = Self.repairs.first { $0.0 == repair }!
        let mine = app.history.sessions.filter { !$0.results.isEmpty && $0.snapshot.phone != nil }
        Page("Repair Centre", "Record the phone's condition before a repair, repeat the same checks afterwards, then compare.") {
            Panel("1. Choose the repair") {
                Picker("Repair", selection: $repair) { ForEach(Self.repairs, id: \.0) { Text($0.0).tag($0.0) } }.fixedSize()
                Text(r.1).font(t.font(13)).foregroundStyle(t.cDim)
                TextField("Existing damage and notes", text: $notes, axis: .vertical).lineLimit(2...5).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Save before-repair snapshot") { snap(.before) }.buttonStyle(FTButton(prominent: true))
                    Button("Save after-repair snapshot") { snap(.after) }.buttonStyle(FTButton())
                    if let m = message { Text(m).font(t.font(12.5)).foregroundStyle(t.cDim) }
                }.disabled(!app.device.isConnected || app.scanning)
                BackupNote()
                if !app.device.isConnected { Text("Connect the iPhone to save a snapshot.").font(t.font(12.5)).foregroundStyle(t.cWarn) }
            }
            Panel("2. Compare") {
                if mine.count < 2 { Text("Save at least two sessions to compare them.").font(t.font(13)).foregroundStyle(t.cDim) } else {
                    HStack { pick("Before", $before, mine); pick("After", $after, mine) }
                    if let a = mine.first(where: { $0.id == before }), let b = mine.first(where: { $0.id == after }) {
                        if a.date > b.date { Text("The \u{201C}before\u{201D} session is newer than the \u{201C}after\u{201D} one.").font(t.font(12.5)).foregroundStyle(t.cWarn) }
                        ForEach(Compare.run(a, b)) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                VStack(alignment: .leading, spacing: 1) { Text(c.id).foregroundStyle(t.cText); Text(c.why).font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
                                Text(c.before).foregroundStyle(t.cDim).frame(width: 150, alignment: .trailing); Text(c.after).foregroundStyle(t.cText).frame(width: 150, alignment: .trailing)
                                Label(c.change.rawValue, systemImage: c.change.symbol).foregroundStyle(tone(c.change)).frame(width: 190, alignment: .leading)
                            }.font(t.font(12.5))
                            Rectangle().fill(t.cLine.opacity(0.6)).frame(height: 1)
                        }
                    }
                }
            }
            Panel("3. Hands-on checks for this repair") { Text("Do these before and after. FlynnTools cannot see the screen or hear the speakers by itself.").font(t.font(13)).foregroundStyle(t.cDim) }
            GuidedList(steps: GuidedStep.all(for: app.device.snap.spec).filter { r.2.isEmpty || r.2.contains($0.id) }).id(repair)
            Panel("Parts and service history") { Text("On the iPhone, open Settings, General, About. After a repair, a Parts and Service History section may list each replaced part, and may offer Repair Assistant to finish setup. FlynnTools cannot read this section and cannot tell whether a part is genuine.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func pick(_ l: String, _ b: Binding<UUID?>, _ s: [Session]) -> some View { Picker(l, selection: b) { Text("Choose").tag(UUID?.none); ForEach(s) { Text("\($0.date.formatted(date: .abbreviated, time: .shortened)), \($0.title.isEmpty ? $0.kind.rawValue : $0.title)").tag(Optional($0.id)) } } }
    private func tone(_ c: Change) -> Color { switch c { case .improved, .resolved: t.cGood; case .significantly, .newIssue: t.cBad; case .slightly: t.cWarn; default: t.cDim } }
    private func snap(_ k: Session.Kind) { Task { if let s = await app.scan(k, title: "\(repair) repair, \(k == .before ? "before" : "after")", repair: repair, notes: notes) { if k == .before { before = s.id } else { after = s.id }; message = "Saved \(s.results.count) results." } else { message = app.scanNote } } }
}

// MARK: History

struct HistoryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var open: UUID?
    @State private var remove: Session?
    var body: some View {
        Page("History", "Every saved session, stored only on this Mac.") {
            if app.history.unreadable > 0 { Panel { Text("\(app.history.unreadable) saved file\(app.history.unreadable == 1 ? "" : "s") could not be read. Nothing was deleted.").font(t.font(13)).foregroundStyle(t.cWarn) } }
            if let e = app.history.lastError { Panel { Text(e).font(t.font(13)).foregroundStyle(t.cWarn) } }
            if app.history.sessions.isEmpty { Panel("No sessions yet") { Text("Scans, repair snapshots and manual checks appear here.").font(t.font(13)).foregroundStyle(t.cDim); Button("Go to Automated Diagnostics") { app.go(.automated) }.buttonStyle(FTButton()) } }
            ForEach(app.history.sessions) { s in
                Panel {
                    Button { open = open == s.id ? nil : s.id } label: {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) { Text(s.title.isEmpty ? s.kind.rawValue : s.title).font(t.font(13.5, .medium)).foregroundStyle(t.cText); Text("\(s.date.formatted(date: .abbreviated, time: .shortened)), \(s.model)").font(t.font(12)).foregroundStyle(t.cDim) }
                            Spacer(); ForEach([CheckState.passed, .minor, .investigate, .failed, .manual], id: \.self) { k in if s.count(k) > 0 { HStack(spacing: 3) { Image(systemName: k.symbol); Text("\(s.count(k))").monospacedDigit() }.font(t.font(12)).foregroundStyle(k.color(t)).help(k.rawValue).accessibilityElement(children: .ignore).accessibilityLabel("\(s.count(k)) \(k.rawValue)") } }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if open == s.id {
                        if !s.notes.isEmpty { Bullets(title: "Notes", items: [s.notes]) }
                        ForEach(s.results) { r in HStack(alignment: .firstTextBaseline) { VStack(alignment: .leading) { Text(r.name).foregroundStyle(t.cText); Text(r.outcome.detected).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }; Spacer(); StateMark(state: r.outcome.state) }.font(t.font(12.5)) }
                        HStack { Button("Make a report") { app.reportID = s.id; app.go(.reports) }.buttonStyle(FTButton()); Button("Move to Trash") { remove = s }.buttonStyle(FTButton()) }
                    }
                }
            }
        }.confirmationDialog("Move this session to the Trash?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }), presenting: remove) { s in Button("Move to Trash", role: .destructive) { app.history.trash(s) } } message: { _ in Text("You can put the file back from the Trash.") }
    }
}

// MARK: Reports

struct ReportsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var notes = false
    @State private var message: String?
    var body: some View {
        @Bindable var app = app
        let s = app.history.sessions.first { $0.id == app.reportID } ?? app.history.sessions.first
        Page("Reports", "Export a session to show a repair shop or keep for your records.") {
            if app.device.isConnected, let sale = SaleSummary.text(app.device.snap, concerns: app.concerns, checked: app.currentResults.count) {
                Panel("Selling it? Copy this description") {
                    Text(sale).font(t.font(13)).foregroundStyle(t.cText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    HStack { Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(sale, forType: .string) }.buttonStyle(FTButton()); Text("No serial number, IMEI or name. Add the colour and any marks yourself.").font(t.font(12)).foregroundStyle(t.cDim) }
                }
            }
            if let s {
                Panel {
                    HStack {
                        Picker("Session", selection: Binding(get: { s.id }, set: { app.reportID = $0 })) { ForEach(app.history.sessions) { Text("\($0.date.formatted(date: .abbreviated, time: .shortened)), \($0.title.isEmpty ? $0.kind.rawValue : $0.title)").tag($0.id) } }.frame(maxWidth: 440)
                        Toggle("Include my notes", isOn: $notes)
                        Spacer()
                        Button("Export PDF") { save(s, .pdf) }.buttonStyle(FTButton(prominent: true)); Button("JSON") { save(s, .json) }.buttonStyle(FTButton()); Button("CSV") { save(s, .commaSeparatedText) }.buttonStyle(FTButton())
                    }
                    Text(message ?? "Reports leave out the phone's name, serial number, IMEI, phone number, app list and location.").font(t.font(12.5)).foregroundStyle(t.cDim)
                }
                ForEach(Array(ReportPDF.pages(s, notes: notes).enumerated()), id: \.offset) { _, p in p.frame(width: 595, height: 842).environment(\.colorScheme, .light).overlay(Rectangle().strokeBorder(t.cLine)).frame(maxWidth: .infinity) }
            } else { Panel("No sessions to report") { Text("Run a scan or save a repair snapshot first.").font(t.font(13)).foregroundStyle(t.cDim); Button("Run standard scan") { Task { await app.scan(.standard) } }.buttonStyle(FTButton(prominent: true)).disabled(!app.device.isConnected || app.scanning) } }
        }
    }
    private func save(_ s: Session, _ type: UTType) {
        let p = NSSavePanel(); p.allowedContentTypes = [type]; p.nameFieldStringValue = "FlynnTools \(s.model) \(s.date.formatted(.iso8601.year().month().day()))"
        guard p.runModal() == .OK, let u = p.url else { return }
        do {
            switch type { case .pdf: try ReportPDF.write(s, notes: notes, to: u); case .json: try Export.json(s, notes: notes).write(to: u, options: .atomic); default: try Data(("\u{FEFF}" + Export.csv(s)).utf8).write(to: u, options: .atomic) }
            message = "Saved \(u.lastPathComponent)."
        } catch { message = "Not saved: \(error.localizedDescription)" }
    }
}

enum ReportPDF {
    /// One page per 11 results, so nothing is cut off at a page edge.
    static func pages(_ s: Session, notes: Bool) -> [ReportPage] {
        let n = 11, chunks = stride(from: 0, to: s.results.count, by: n).map { Array(s.results[$0..<min($0 + n, s.results.count)]) }
        let total = 1 + chunks.count
        return [ReportPage(s: s, notes: notes, results: nil, page: 1, total: total)] + chunks.enumerated().map { ReportPage(s: s, notes: notes, results: $1, page: $0 + 2, total: total) }
    }
    @MainActor static func write(_ s: Session, notes: Bool, to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let c = CGContext(url as CFURL, mediaBox: &box, [kCGPDFContextTitle: "FlynnTools report", kCGPDFContextCreator: "FlynnTools"] as CFDictionary) else { throw CocoaError(.fileWriteUnknown) }
        for p in pages(s, notes: notes) {
            ImageRenderer(content: p.frame(width: 595, height: 842).environment(\.colorScheme, .light)).render { _, draw in c.beginPDFPage(nil); draw(c); c.endPDFPage() }
        }
        c.closePDF()
    }
}

struct ReportPage: View {
    let s: Session, notes: Bool, results: [CheckResult]?, page: Int, total: Int
    private let ink = Color(white: 0.1), dim = Color(white: 0.38)
    private func tone(_ c: CheckState) -> Color { c.color(FTTheme.presets[12]) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) { Text("FlynnTools").font(.system(size: 12, weight: .semibold)); Spacer(); Text("Page \(page) of \(total)").font(.system(size: 9.5)).foregroundStyle(dim) }
            Rectangle().fill(ink).frame(height: 1)
            if let results { ForEach(results) { r in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.system(size: 11, weight: .semibold)); Text(r.outcome.detected).font(.system(size: 10)).lineLimit(2)
                        Text((r.outcome.evidence.prefix(2) + (r.outcome.next.isEmpty ? [] : [r.outcome.next])).joined(separator: ". ")).font(.system(size: 8.5)).foregroundStyle(dim).lineLimit(2)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Label(r.outcome.state.rawValue, systemImage: r.outcome.state.symbol).font(.system(size: 9.5, weight: .medium)).foregroundStyle(tone(r.outcome.state)).frame(width: 150, alignment: .leading)
                }
                Rectangle().fill(Color(white: 0.85)).frame(height: 0.5)
            } } else { front }
            Spacer(minLength: 0)
            Text("Personal identifiers are left out. Limits and their sources are listed in the app. Results describe the moment they were taken and cannot rule out hidden faults.").font(.system(size: 8)).foregroundStyle(dim)
        }.foregroundStyle(ink).padding(42).frame(width: 595, height: 842, alignment: .topLeading).background(Color.white)
    }
    private var front: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) { Text(s.title.isEmpty ? s.kind.rawValue : s.title).font(.system(size: 25, weight: .semibold)); Text("\(s.model), \(s.date.formatted(date: .long, time: .shortened))").font(.system(size: 12)).foregroundStyle(dim) }
            HStack(alignment: .top, spacing: 22) { ForEach(CheckState.allCases.filter { s.count($0) > 0 }, id: \.self) { k in VStack(alignment: .leading, spacing: 2) { Text("\(s.count(k))").font(.system(size: 21, weight: .semibold)).monospacedDigit().foregroundStyle(tone(k)); Text(k.rawValue).font(.system(size: 9)).foregroundStyle(dim).frame(maxWidth: 84, alignment: .leading) } } }
            let rows = s.snapshot.readings.filter { ["Product", "Model number", "iOS version", "Capacity", "Cycle count", "Estimated health", "Nominal capacity", "Design capacity", "Temperature", "Activation", "Supervised"].contains($0.label) }
            VStack(spacing: 0) { ForEach(rows) { r in HStack { Text(r.label).foregroundStyle(dim); Spacer(); Text(r.value ?? "Not supplied").monospacedDigit(); Text(r.kind.rawValue).foregroundStyle(dim).frame(width: 110, alignment: .trailing) }.font(.system(size: 10.5)).padding(.vertical, 5); Rectangle().fill(Color(white: 0.85)).frame(height: 0.5) } }
            let bad = s.results.filter { [.failed, .investigate, .minor].contains($0.outcome.state) }
            if !bad.isEmpty { VStack(alignment: .leading, spacing: 6) { Text("Needs attention").font(.system(size: 13, weight: .semibold)); ForEach(bad.prefix(6)) { r in Text("\(r.name): \(r.outcome.detected) \(r.outcome.next)").font(.system(size: 10)).fixedSize(horizontal: false, vertical: true) } } }
            if notes, !s.notes.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Notes").font(.system(size: 13, weight: .semibold)); Text(s.notes).font(.system(size: 10)).lineLimit(8) } }
        }
    }
}

// MARK: Themes

struct ThemesView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var message: String?
    var body: some View {
        Page("Themes", "Duplicate any theme to change it. Colours, type, corners, motion and graphs apply everywhere.") {
            HStack {
                Button("Duplicate \u{201C}\(t.name)\u{201D}") { app.themes.duplicate(t) }.buttonStyle(FTButton(prominent: true)); Button("Import") { load() }.buttonStyle(FTButton()); Button("Export") { save() }.buttonStyle(FTButton())
                if !t.builtIn { Button("Delete") { app.themes.delete(t) }.buttonStyle(FTButton()) }
                if let m = message ?? app.themes.lastError { Text(m).font(t.font(12.5)).foregroundStyle(t.cDim) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 178), spacing: 12)], spacing: 12) {
                ForEach(app.themes.all) { x in
                    Button { app.themes.select(x) } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(alignment: .bottom, spacing: 3) { ForEach([0.35, 0.6, 0.5, 0.85, 0.7, 1.0], id: \.self) { h in RoundedRectangle(cornerRadius: min(x.radius / 4, 3)).fill(h == 1 ? x.cAccent2 : x.cAccent).frame(width: 13, height: 30 * h) }; Spacer(); ForEach([x.cGood, x.cWarn, x.cBad].indices, id: \.self) { i in Circle().fill([x.cGood, x.cWarn, x.cBad][i]).frame(width: 7, height: 7) } }.frame(height: 32, alignment: .bottom)
                            Text(x.name).font(.system(size: 13, weight: .semibold, design: x.face.design)).foregroundStyle(x.cText)
                            Text(x.note.isEmpty ? "Your theme" : x.note).font(.system(size: 11, design: x.face.design)).foregroundStyle(x.cDim).lineLimit(1).minimumScaleFactor(0.75)
                        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: x.radius).fill(FTTheme.color(x.panel))).overlay(RoundedRectangle(cornerRadius: x.radius).strokeBorder(x.id == t.id ? x.cAccent : x.cLine, lineWidth: x.id == t.id ? 2.5 : 1))
                    }.buttonStyle(.plain).accessibilityLabel("\(x.name) theme").accessibilityAddTraits(x.id == t.id ? .isSelected : [])
                }
            }
            if t.builtIn { Text("Built-in themes cannot be edited. Duplicate this one to make it yours.").font(t.font(12.5)).foregroundStyle(t.cDim) } else { ThemeEditor() }
        }
    }
    private func load() { let p = NSOpenPanel(); p.allowedContentTypes = [.json]; guard p.runModal() == .OK, let u = p.url else { return }; do { try app.themes.load(from: u); message = "Imported." } catch { message = "That file is not a FlynnTools theme." } }
    private func save() { let p = NSSavePanel(); p.allowedContentTypes = [.json]; p.nameFieldStringValue = t.name; guard p.runModal() == .OK, let u = p.url else { return }; do { try app.themes.export(t, to: u); message = "Exported." } catch { message = error.localizedDescription } }
}

struct ThemeEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    private func bind<V>(_ k: WritableKeyPath<FTTheme, V>) -> Binding<V> { Binding(get: { t[keyPath: k] }, set: { var c = t; c[keyPath: k] = $0; app.themes.update(c) }) }
    private func colour(_ l: String, _ k: WritableKeyPath<FTTheme, Int>) -> some View {
        ColorPicker(l, selection: Binding(get: { FTTheme.color(t[keyPath: k]) }, set: { c in
            guard let n = NSColor(c).usingColorSpace(.sRGB) else { return }
            var x = t; x[keyPath: k] = Int((n.redComponent * 255).rounded()) << 16 | Int((n.greenComponent * 255).rounded()) << 8 | Int((n.blueComponent * 255).rounded()); app.themes.update(x) }), supportsOpacity: false).font(t.font(12.5))
    }
    private func slide(_ l: String, _ k: WritableKeyPath<FTTheme, Double>, _ r: ClosedRange<Double>) -> some View { HStack { Text(l).frame(width: 110, alignment: .leading); Slider(value: bind(k), in: r); Text(t[keyPath: k].formatted(.number.precision(.fractionLength(0...2)))).monospacedDigit().frame(width: 40, alignment: .trailing) }.font(t.font(12.5)) }
    var body: some View {
        Panel("Edit \(t.name)") {
            TextField("Name", text: bind(\.name)).textFieldStyle(.roundedBorder).frame(maxWidth: 300)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], alignment: .leading, spacing: 8) { colour("Background", \.background); colour("Panels", \.panel); colour("Lines", \.line); colour("Text", \.text); colour("Secondary text", \.dim); colour("Accent", \.accent); colour("Second graph", \.accent2); colour("Good", \.good); colour("Caution", \.warn); colour("Problem", \.bad) }
            if min(FTTheme.contrast(t.text, t.panel), FTTheme.contrast(t.dim, t.panel)) < 4.5 { Label("Some text will be hard to read against the panels.", systemImage: "exclamationmark.triangle").font(t.font(12.5)).foregroundStyle(t.cWarn) }
            slide("Corners", \.radius, 0...28); slide("Text size", \.textScale, 0.85...1.35); slide("Panel opacity", \.panelOpacity, 0.2...1); slide("Animation speed", \.motion, 0...2)
            HStack { Picker("Typeface", selection: bind(\.face)) { ForEach(FTTheme.Face.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }; Picker("Graphs", selection: bind(\.graph)) { ForEach(FTTheme.GraphStyle.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } } }.frame(maxWidth: 440)
            HStack { Toggle("Dark", isOn: bind(\.dark)); Toggle("Glass panels", isOn: bind(\.glass)); Toggle("Tinted sidebar", isOn: bind(\.sidebarTint)); Button(t.backgroundImage == nil ? "Background image" : "Remove image") { if t.backgroundImage != nil { var c = t; c.backgroundImage = nil; app.themes.update(c) } else { let p = NSOpenPanel(); p.allowedContentTypes = [.image]; if p.runModal() == .OK, let u = p.url { var c = t; c.backgroundImage = u.path; app.themes.update(c) } } }.buttonStyle(FTButton()) }
        }
    }
}

// MARK: Toolbox and settings

struct ToolboxView: View {
    @Environment(\.ft) private var t
    @State private var message: String?
    var body: some View {
        Page("Toolbox", "Small tools that run entirely on this Mac. Nothing is uploaded and your originals are never changed.") {
            PhotoConverter()
            RingtoneMaker()
            Panel("Camera sharpness target") {
                HStack(alignment: .top, spacing: 18) {
                    SharpnessTarget().frame(width: 240, height: 170)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Photograph this square-on with each lens in bright light, then compare the four corners. Take two photos. A fault stays in the same corner; a tilted phone does not.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                        Button("Save as PDF") { let p = NSSavePanel(); p.allowedContentTypes = [.pdf]; p.nameFieldStringValue = "FlynnTools camera target"; guard p.runModal() == .OK, let u = p.url else { return }
                            var box = CGRect(x: 0, y: 0, width: 842, height: 595); guard let c = CGContext(u as CFURL, mediaBox: &box, nil) else { message = "Not saved."; return }
                            ImageRenderer(content: SharpnessTarget().frame(width: 842, height: 595)).render { _, d in c.beginPDFPage(nil); d(c); c.endPDFPage() }; c.closePDF(); message = "Saved." }.buttonStyle(FTButton())
                        if let m = message { Text(m).font(t.font(12)).foregroundStyle(t.cDim) }
                    }
                }
            }
        }
    }
}

/// HEIC (or any picture) to JPEG, with the location taken out of the copies by default.
struct PhotoConverter: View {
    @Environment(\.ft) private var t
    @State private var removeLocation = true
    @State private var busy = false
    @State private var result: String?
    @State private var folder: URL?
    var body: some View {
        Panel("Convert photos to JPEG") {
            Text("iPhone photos are HEIC, which some websites and older computers cannot open. This makes JPEG copies at high quality, keeping the date and camera details.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            Toggle("Remove the location from the copies", isOn: $removeLocation).font(t.font(13))
            HStack(spacing: 10) {
                Button("Choose photos…") { run() }.buttonStyle(FTButton(prominent: true)).disabled(busy)
                if busy { ProgressView().controlSize(.small) }
                if let f = folder, !busy { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([f]) }.buttonStyle(FTButton()) }
            }
            if let r = result { Text(r).font(t.font(12.5)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func run() {
        let pick = NSOpenPanel(); pick.allowsMultipleSelection = true; pick.allowedContentTypes = [.image]; pick.message = "Choose the photos to convert"
        guard pick.runModal() == .OK, !pick.urls.isEmpty else { return }
        let dest = NSOpenPanel(); dest.canChooseDirectories = true; dest.canChooseFiles = false; dest.canCreateDirectories = true; dest.prompt = "Save here"; dest.message = "Choose where the JPEG copies go"
        dest.directoryURL = pick.urls[0].deletingLastPathComponent()
        guard dest.runModal() == .OK, let out = dest.url else { return }
        let files = pick.urls, strip = removeLocation
        busy = true; result = nil; folder = out
        Task.detached {
            var made = 0, located = 0, failed: [String] = []
            for f in files {
                if MediaTools.hasLocation(f) { located += 1 }
                do { _ = try MediaTools.jpeg(f, into: out, removeLocation: strip); made += 1 } catch { failed.append(f.lastPathComponent) }
            }
            let text = "Made \(made) JPEG cop\(made == 1 ? "y" : "ies")." + (located > 0 ? (strip ? " Removed the location from \(located)." : " \(located) still carr\(located == 1 ? "ies" : "y") a location.") : "") + (failed.isEmpty ? "" : " Could not convert: \(failed.prefix(5).joined(separator: ", "))\(failed.count > 5 ? " and \(failed.count - 5) more" : "").")
            await MainActor.run { busy = false; result = text }
        }
    }
}

/// Cut up to 30 seconds of a song or sound into an iPhone ringtone (.m4r).
struct RingtoneMaker: View {
    @Environment(\.ft) private var t
    @State private var source: URL?
    @State private var total: Double = 0
    @State private var start: Double = 0
    @State private var length: Double = 20
    @State private var player: AVAudioPlayer?
    @State private var playing = false
    @State private var stopper: Task<Void, Never>?
    @State private var busy = false
    @State private var result: String?
    @State private var made: URL?
    var body: some View {
        Panel("Make a ringtone") {
            Text("Choose a song or sound you own that is not copy-protected, pick up to 30 seconds, and FlynnTools saves it as an iPhone ringtone.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(source == nil ? "Choose a sound…" : "Choose another…") { choose() }.buttonStyle(FTButton(prominent: source == nil))
                if let s = source { Text(s.lastPathComponent).font(t.font(12.5)).foregroundStyle(t.cText).lineLimit(1); Text(clock(total)).font(t.digits(12)).foregroundStyle(t.cDim) }
            }
            if source != nil, total >= 1 {
                HStack { Text("Starts at").frame(width: 70, alignment: .leading); Slider(value: $start, in: 0...max(total - 1, 0.1)); Text(clock(start)).font(t.digits(12)).frame(width: 52) }.font(t.font(12.5))
                HStack { Text("Length").frame(width: 70, alignment: .leading); Slider(value: $length, in: 1...min(MediaTools.longestTone, max(total - start, 1)), step: 1); Text("\(Int(length)) s").font(t.digits(12)).frame(width: 52) }.font(t.font(12.5))
                HStack(spacing: 10) {
                    Button(playing ? "Stop" : "Play this part") { toggle() }.buttonStyle(FTButton())
                    Button("Save ringtone…") { save() }.buttonStyle(FTButton(prominent: true)).disabled(busy)
                    if busy { ProgressView().controlSize(.small) }
                    if let m = made { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([m]) }.buttonStyle(FTButton()) }
                }
            }
            if let r = result { Text(r).font(t.font(12.5)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }
            if made != nil { Text("To put it on the iPhone, connect it with a cable, select it in Finder's sidebar, and drag the .m4r file onto its window. Then choose it in Settings, Sounds & Haptics.").font(t.font(12)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
        }
        .onDisappear { player?.stop(); stopper?.cancel(); playing = false }
    }
    private func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }
    private func choose() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.audio]; p.message = "Choose a song or sound"
        guard p.runModal() == .OK, let u = p.url else { return }
        player?.stop(); stopper?.cancel(); playing = false; made = nil; result = nil
        Task { let d = await MediaTools.duration(u) ?? 0; source = u; total = d; start = 0; length = min(20, max(1, d.rounded(.down)))
            if d < 1 { result = "That file has no sound FlynnTools can read." } }
    }
    private func toggle() {
        if playing { player?.stop(); stopper?.cancel(); playing = false; return }
        guard let u = source, let p = try? AVAudioPlayer(contentsOf: u) else { result = "That file cannot be played. It may be copy-protected."; return }
        p.currentTime = start; p.play(); player = p; playing = true
        let span = length
        stopper?.cancel(); stopper = Task { try? await Task.sleep(for: .seconds(span)); if !Task.isCancelled { p.stop(); playing = false } }
    }
    private func save() {
        guard let u = source else { return }
        let dest = NSOpenPanel(); dest.canChooseDirectories = true; dest.canChooseFiles = false; dest.canCreateDirectories = true; dest.prompt = "Save here"; dest.directoryURL = u.deletingLastPathComponent()
        guard dest.runModal() == .OK, let out = dest.url else { return }
        busy = true; result = nil
        let from = start, span = length
        Task {
            do { let f = try await MediaTools.ringtone(u, start: from, length: span, into: out); made = f; result = "Saved \(f.lastPathComponent)." }
            catch { result = error.localizedDescription }
            busy = false
        }
    }
}
struct SharpnessTarget: View {
    var body: some View {
        Canvas { c, z in
            c.fill(Path(CGRect(origin: .zero, size: z)), with: .color(.white))
            let r = min(z.width, z.height) * 0.14
            for (x, y) in [(0.13, 0.18), (0.87, 0.18), (0.5, 0.5), (0.13, 0.82), (0.87, 0.82)] {
                let o = CGPoint(x: z.width * x, y: z.height * y)
                for i in 0..<36 { var p = Path(); p.move(to: o); p.addArc(center: o, radius: r, startAngle: .degrees(Double(i) * 10), endAngle: .degrees(Double(i) * 10 + 5), clockwise: false); p.closeSubpath(); c.fill(p, with: .color(.black)) }
            }
            for i in 0..<9 { let w = 0.6 + Double(i) * 0.5; c.fill(Path(CGRect(x: z.width * 0.3 + Double(i) * z.width * 0.045, y: z.height * 0.1, width: w, height: z.height * 0.13)), with: .color(.black)); c.fill(Path(CGRect(x: z.width * 0.3 + Double(i) * z.width * 0.045, y: z.height * 0.77, width: w, height: z.height * 0.13)), with: .color(.black)) }
            c.stroke(Path(CGRect(origin: .zero, size: z).insetBy(dx: 5, dy: 5)), with: .color(.black), lineWidth: 1)
        }.accessibilityLabel("Printed target with five star patterns")
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        @Bindable var app = app
        Page("Settings", "") {
            Panel("Detail") {
                Picker("Explanations", selection: $app.audience) { ForEach(Audience.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).fixedSize()
                Text("Beginner uses plain English. Expert adds sources and limits. Technician also opens matching details when you filter.").font(t.font(12.5)).foregroundStyle(t.cDim)
                Toggle("Compact spacing", isOn: $app.compact).font(t.font(13))
            }
            UpdatePanel()
            AlertPanel()
            Panel("Privacy") {
                Text("FlynnTools stores history in a folder only your Mac account can open, and uploads nothing. It goes online only when you check for updates, ask which iOS versions Apple allows, install the device helper, or open a link. Serial number, IMEI, phone number and Apple Account details are removed before the app receives any reading. The name and serial are read only when you choose Reveal.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                Button("Show stored files") { NSWorkspace.shared.open(FTPaths.support) }.buttonStyle(FTButton())
            }
            Panel("Device helper") { Fact(label: "Status", value: DeviceBridge.interpreter() == nil ? "Not installed" : "Ready"); if DeviceBridge.interpreter() == nil { HelperPanel() }; Text("FlynnTools talks to the iPhone through pymobiledevice3, a separate open-source program (GPL 3.0).").font(t.font(12.5)).foregroundStyle(t.cDim) }
            Panel("What is built") { Text("\(Registry.checks.count) automatic checks, \(GuidedStep.all(for: app.device.snap.spec).count) guided checks for this model and one live cable test. \(Registry.checks.filter { $0.maturity == .validated }.count) of the automatic checks have been run against a real iPhone 15.").font(t.font(13)).foregroundStyle(t.cText) }
        }
    }
}
