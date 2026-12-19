import SwiftUI

struct Shell: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            TopBar()
            if app.section.hub.sections.count > 1 { SubTabs(hub: app.section.hub); Rectangle().fill(t.cLine).frame(height: 1) }
            // A zero minimum stops a tall page from pushing the whole window's content upwards.
            SectionPage(section: app.section).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).clipped().id(app.section).transition(.opacity)
            StatusBar()
        }
        .ignoresSafeArea(.container, edges: .top)
        .background { background }
        .animation(reduce || t.motion == 0 ? nil : .easeOut(duration: 0.16 / t.motion), value: app.section)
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

/// The hubs, with the connected iPhone on the right. The window's own buttons sit at its left end.
struct TopBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @Environment(\.openWindow) private var open
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                Text("FlynnTools").font(t.font(15, .bold)).foregroundStyle(t.cText).fixedSize()
            }.padding(.leading, 84).padding(.trailing, 14)
            ViewThatFits(in: .horizontal) {
                hubs(labels: true)
                hubs(labels: false)
            }
            Spacer(minLength: 10)
            HStack(spacing: 8) {
                if app.recovery.isActive { Button { open(id: "recovery") } label: { Label("Recovery mode", systemImage: "exclamationmark.triangle.fill").foregroundStyle(t.cWarn) }.buttonStyle(FTButton()) }
                if case .available(let r) = app.updates.phase { Button("\(r.version) is out") { app.go(.settings) }.buttonStyle(FTButton()).help("A new version of FlynnTools is ready to install") }
                if app.scanning { ProgressView().controlSize(.small).help("Scanning") }
                DeviceChip()
                Button { app.palette = true } label: { Image(systemName: "magnifyingglass") }.buttonStyle(FTButton()).help("Search everything (⌘K)").accessibilityLabel("Search everything")
            }.padding(.trailing, 16)
        }
        .frame(height: 62)
        .background { ZStack { t.cPanel; LinearGradient(colors: [t.cAccent.opacity(t.dark ? 0.10 : 0.06), .clear], startPoint: .top, endPoint: .bottom) } }
        .overlay(alignment: .bottom) { Rectangle().fill(t.cLine).frame(height: 1) }
    }
    private func hubs(labels: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(Hub.allCases) { h in
                let on = app.section.hub == h
                Button { app.open(h) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: h.icon).font(.system(size: 16, weight: .medium)).frame(height: 19)
                        if labels { Text(h.title).font(t.font(10.5, on ? .semibold : .medium)).lineLimit(1).fixedSize() }
                    }
                    .foregroundStyle(on ? t.cAccent : t.cDim)
                    .padding(.horizontal, labels ? 9 : 11).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? t.cAccent.opacity(0.14) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(h.blurb).accessibilityLabel(h.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// The connected iPhone, always visible, with a menu when more than one is reachable.
struct DeviceChip: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let s = app.device.snap, live = app.device.isConnected
        Menu {
            if live { Text("\(s.modelName ?? "iPhone") over \(app.device.transport ?? "")") }
            ForEach(app.device.phones) { p in Button { app.device.choose(p.id) } label: { if p.id == s.phone { Label(p.name, systemImage: "checkmark") } else { Text(p.name) } } }
            Divider()
            Button("Refresh readings") { Task { await app.device.refreshAll() } }.keyboardShortcut("r")
            Button("Open the device page") { app.go(.home) }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(live ? (app.device.isReading ? t.cWarn : t.cGood) : t.cDim).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 0) {
                    Text(live ? (s.modelName ?? "iPhone") : app.device.link == .helperMissing ? "Helper missing" : "No iPhone").font(t.font(12, .semibold)).foregroundStyle(t.cText).lineLimit(1)
                    Text(live ? [s.info?["ProductVersion"]?.string.map { "iOS " + $0 }, s.percent.map { "\(Int($0))%" }, app.device.transport].compactMap { $0 }.joined(separator: " · ") : "Connect with a cable").font(t.font(10.5)).foregroundStyle(t.cDim).lineLimit(1)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(t.cLine.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(t.cLine))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("The connected iPhone").disabled(app.scanning)
    }
}

/// The pages in the current hub.
struct SubTabs: View {
    let hub: Hub
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(hub.sections) { s in
                    let on = app.section == s
                    Button { app.go(s) } label: {
                        Label(s.title, systemImage: s.icon).labelStyle(.titleAndIcon).font(t.font(12, on ? .semibold : .regular))
                            .foregroundStyle(on ? t.cText : t.cDim).padding(.horizontal, 11).padding(.vertical, 5)
                            .background(Capsule().fill(on ? t.cLine.opacity(0.9) : .clear))
                            .overlay { if s == .intelligence, !app.concerns.isEmpty { Text("\(app.concerns.count)").font(t.digits(9.5, .bold)).foregroundStyle(.black).padding(.horizontal, 4).background(Capsule().fill(t.cWarn)).offset(x: 8, y: -11).frame(maxWidth: .infinity, alignment: .trailing) } }
                            .contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }.padding(.horizontal, 20).padding(.vertical, 7)
        }
        .background(t.cPanel.opacity(0.6))
    }
}

/// What FlynnTools is talking through, in one line at the bottom of the window.
struct StatusBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        HStack(spacing: 14) {
            let helper = DeviceBridge.helperKind
            Label(helper ?? "Device helper not found", systemImage: helper == nil ? "exclamationmark.triangle" : "cpu").foregroundStyle(helper == nil ? t.cWarn : t.cDim)
            if app.device.isConnected, let ms = app.device.snap.pings.last { Text(String(format: "Reply %.0f ms", ms)) }
            if let e = app.device.events.first { Text("\(e.text), \(e.time.formatted(date: .omitted, time: .shortened))").lineLimit(1) }
            Spacer()
            Text("Everything stays on this Mac").help("FlynnTools sends nothing about your iPhone anywhere unless you export it yourself.")
            Text("FlynnTools \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
        }
        .font(t.font(10.5)).foregroundStyle(t.cDim).padding(.horizontal, 16).frame(height: 24)
        .background(t.cPanel).overlay(alignment: .top) { Rectangle().fill(t.cLine).frame(height: 1) }
    }
}

/// The page for a section.
struct SectionPage: View {
    let section: Section
    var body: some View {
        switch section {
        case .home: HomeView()
        case .checkup: CheckupPage()
        case .information: InformationView()
        case .apps: ExplorerView()
        case .homeScreen: HomeScreenView()
        case .files: FilesView()
        case .backup: BackupView()
        case .firmware: FirmwareView()
        case .recoveryHelp: RecoveryHelpView()
        case .crashes: CrashesView()
        case .compare: CompareView()
        case .guides: GuidesView()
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
