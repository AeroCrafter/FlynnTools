import SwiftUI

struct Shell: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var filter = ""
    var body: some View {
        @Bindable var app = app
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: Binding(get: { app.section }, set: { if let s = $0 { app.section = s } })) {
                ForEach(Section.groups, id: \.0) { name, items in
                    let shown = items.filter { filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter) }
                    if !shown.isEmpty {
                        SwiftUI.Section {
                            ForEach(shown) { s in
                                Label { HStack { Text(s.title).font(t.font(12.5)); Spacer(); if s == .intelligence, !app.concerns.isEmpty { Text("\(app.concerns.count)").font(t.digits(11, .semibold)).foregroundStyle(t.cWarn).accessibilityLabel("\(app.concerns.count) concerns") } } }
                                icon: { Image(systemName: s.icon).foregroundStyle(app.section == s ? t.cText : t.cAccent) }.tag(s)
                            }
                        } header: { Text(name).font(t.font(11, .semibold)).foregroundStyle(t.cDim) }
                    }
                }
            }
            .searchable(text: $filter, placement: .sidebar, prompt: "Find a section")
            .scrollContentBackground(t.glass ? .automatic : .hidden).background(t.glass ? Color.clear : (t.sidebarTint ? t.cAccent.opacity(0.12) : t.cPanel))
            .navigationSplitViewColumnWidth(min: 190, ideal: 224, max: 300)
        } detail: {
            VStack(spacing: 0) {
                DeviceStrip(columnsHidden: columns == .detailOnly)
                Rectangle().fill(t.cLine).frame(height: 1)
                // A zero minimum stops a tall page from pushing the whole window's content upwards.
                SectionPage(section: app.section).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).clipped().id(app.section).transition(.opacity)
            }
            .ignoresSafeArea(.container, edges: .top)
            .background { background }
            .animation(reduce || t.motion == 0 ? nil : .easeOut(duration: 0.16 / t.motion), value: app.section)
        }
        .tint(t.cAccent).preferredColorScheme(t.dark ? .dark : .light)
        .sheet(isPresented: $app.palette) { Palette().environment(app).environment(\.ft, t) }
    }
    @ViewBuilder private var background: some View {
        ZStack {
            t.cBackground
            if let p = t.backgroundImage, let img = NSImage(contentsOfFile: p) { Image(nsImage: img).resizable().scaledToFill().opacity(0.22).accessibilityHidden(true) }
            if t.glass { LinearGradient(colors: [t.cAccent.opacity(0.16), .clear, t.cAccent2.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing) }
        }.ignoresSafeArea().clipped()
    }
}

/// The page for a section.
struct SectionPage: View {
    let section: Section
    var body: some View {
        switch section {
        case .overview: OverviewView()
        case .checkup: CheckupPage()
        case .information: InformationView()
        case .explorer: ExplorerView()
        case .models: ModelsView()
        case .rescue: RescueView()
        case .panics: PanicView()
        case .log: LogView()
        case .jailbreak: JailbreakView()
        case .blobs: BlobsView()
        case .commands: CommandView()
        case .automated: ScanView()
        case .manual: GuidedPage(title: "Manual Diagnostics", lead: "Guided checks that need your eyes, ears and hands. You decide the result and FlynnTools records it.", groups: nil)
        case .teardown: TeardownView()
        case .repair: RepairView()
        case .intelligence: IntelligenceView()
        case .reports: ReportsView()
        case .history: HistoryView()
        case .battery: BatteryLab()
        case .charging: ChargingLab()
        case .monitoring: MonitoringView()
        case .software: SoftwareView()
        case .connectivity: ConnectivityView()
        case .toolbox: ToolboxView()
        case .themes: ThemesView()
        case .settings: SettingsView()
        case .camera, .trueDepth, .sensors, .display, .touch, .audio, .haptics, .performance, .location: LabPage(section: section)
        }
    }
}

/// Always visible, so the state of the connection is never in doubt.
struct DeviceStrip: View {
    var columnsHidden = false     // leaves room for the window buttons
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @Environment(\.openWindow) private var open
    var body: some View {
        let s = app.device.snap, live = app.device.isConnected
        HStack(spacing: 18) {
            HStack(spacing: 8) {
                Image(systemName: live ? (app.device.transport == "USB" ? "cable.connector" : "wifi") : "cable.connector.slash").foregroundStyle(live ? t.cGood : t.cDim)
                VStack(alignment: .leading, spacing: 0) {
                    Text(live ? (s.modelName ?? "iPhone") : "No iPhone").font(t.font(13, .semibold)).foregroundStyle(t.cText)
                    Text(live ? "iOS \(s.info?["ProductVersion"]?.string ?? "…") over \(app.device.transport ?? "")" : app.device.link == .searching ? "Searching" : "Connect with a cable").font(t.font(11)).foregroundStyle(t.cDim)
                }
            }.accessibilityElement(children: .combine)
            if app.device.phones.count > 1 {
                Menu { ForEach(app.device.phones) { p in Button { app.device.choose(p.id) } label: { if p.id == s.phone { Label(p.name, systemImage: "checkmark") } else { Text(p.name) } } } } label: { Text("\(app.device.phones.count) iPhones") }
                    .menuStyle(.borderlessButton).fixedSize().font(t.font(12)).help("Choose which iPhone to read").disabled(app.scanning)
            }
            if live {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { meter("Charge", s.percent.map { "\(Int($0))%" }); meter("Current", s.milliamps.map { String(format: "%+.0f mA", $0) }); meter("Battery", s.celsius.map { String(format: "%.1f °C", $0) }); meter("Link", s.pings.last.map { String(format: "%.0f ms", $0) }) }
                    HStack(spacing: 18) { meter("Charge", s.percent.map { "\(Int($0))%" }); meter("Battery", s.celsius.map { String(format: "%.1f °C", $0) }) }
                    EmptyView()
                }
            }
            Spacer(minLength: 0)
            if app.recovery.isActive { Button { open(id: "recovery") } label: { Label("Recovery mode", systemImage: "exclamationmark.triangle.fill").foregroundStyle(t.cWarn) }.buttonStyle(FTButton()) }
            if case .available(let r) = app.updates.phase { Button("Version \(r.version) is out") { app.go(.settings) }.buttonStyle(FTButton()) }
            if app.scanning { ProgressView().controlSize(.small); Text("Scanning").font(t.font(12)).foregroundStyle(t.cDim) }
            Button { Task { await app.device.refreshAll() } } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(FTButton()).help("Refresh readings (⌘R)").accessibilityLabel("Refresh readings")
            Button { app.palette = true } label: { Label("Commands", systemImage: "command") }.buttonStyle(FTButton()).help("Command palette (⌘K)")
        }
        .padding(.leading, columnsHidden ? 120 : 24).padding(.trailing, 24).padding(.vertical, 9).background(t.cPanel)
    }
    private func meter(_ l: String, _ v: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text(v ?? "…").font(t.digits(13, .semibold)).foregroundStyle(t.cText); Text(l).font(t.font(10.5)).foregroundStyle(t.cDim) }.fixedSize().accessibilityElement(children: .combine)
    }
}

struct Palette: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var q = ""
    @FocusState private var focus: Bool
    private var hits: [(String, String, String, () -> Void)] {
        let a = Section.allCases.map { s in (s.title, "Open section", s.icon, { app.go(s) }) }
        let b = FlynnCommand.all.map { c in (c.name, c.syntax, c.icon, { app.go(.commands); app.pendingCommand = c.id }) }
        let c = Registry.checks.map { k in (k.name, "Check \(k.id)", "checkmark.circle", { app.focusCheck = k.id; app.run(k); app.go(.automated) }) }
        let d = PhoneSpec.all.map { m in (m.name, "Specifications and 3D model", "iphone", { app.wantedModel = m.name; app.go(.models) }) }
        return (a + b + c + d).filter { q.isEmpty || ($0.0 + " " + $0.1).localizedCaseInsensitiveContains(q) }
    }
    var body: some View {
        VStack(spacing: 0) {
            TextField("Search sections, commands, checks and iPhone models", text: $q).textFieldStyle(.plain).font(t.font(17)).foregroundStyle(t.cText).padding(16).focused($focus)
                .onSubmit { if let h = hits.first { app.palette = false; h.3() } }
            Rectangle().fill(t.cLine).frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(hits.enumerated()), id: \.offset) { i, h in
                        Button { app.palette = false; h.3() } label: {
                            HStack { Image(systemName: h.2).frame(width: 22).foregroundStyle(t.cAccent); Text(h.0).foregroundStyle(t.cText); Spacer(); Text(h.1).foregroundStyle(t.cDim) }
                                .font(t.font(13)).padding(.horizontal, 16).padding(.vertical, 8).background(i == 0 && !q.isEmpty ? t.cLine.opacity(0.6) : .clear).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if hits.isEmpty { Text("Nothing matches \u{201C}\(q)\u{201D}.").font(t.font(13)).foregroundStyle(t.cDim).padding(24) }
                }
            }
        }.frame(width: 580, height: 430).background(t.cBackground).onAppear { focus = true }.onExitCommand { app.palette = false }
    }
}
