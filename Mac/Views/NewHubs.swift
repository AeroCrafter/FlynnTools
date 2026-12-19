import SwiftUI
import UniformTypeIdentifiers

// MARK: - Files

struct FilesView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var pickFolder: FilesStore.Entry?
    var body: some View {
        let f = app.files
        Page("Files", "The iPhone's media area: photos and videos, downloads from some apps, recordings and books. Browse it and copy files to this Mac. Nothing on the phone is changed or deleted.") {
            if !app.device.isConnected { Away() } else {
                HStack(spacing: 8) {
                    Button { if let p = f.parent { Task { await f.open(p, device: app.device.snap.phone) } } } label: { Image(systemName: "chevron.left") }.buttonStyle(FTButton()).disabled(f.parent == nil || f.loading).accessibilityLabel("Up one folder")
                    Text(f.path).font(t.digits(13, .medium)).foregroundStyle(t.cText).lineLimit(1).truncationMode(.middle)
                    if f.loading { ProgressView().controlSize(.small) }
                    Spacer()
                    Text("\(f.entries.count) items").font(t.font(12)).foregroundStyle(t.cDim)
                    Button("Refresh") { Task { await f.open(f.path, device: app.device.snap.phone) } }.buttonStyle(FTButton())
                }
                if let n = f.note { Text(n).font(t.font(12.5)).foregroundStyle(t.cDim).textSelection(.enabled) }
                VStack(spacing: 0) {
                    ForEach(f.entries) { e in
                        HStack(spacing: 10) {
                            Image(systemName: e.folder ? "folder.fill" : icon(e.name)).foregroundStyle(e.folder ? t.cAccent : t.cDim).frame(width: 20)
                            Text(e.name).font(t.font(13)).foregroundStyle(t.cText).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            if !e.folder { Text(Self.size(e.size)).font(t.digits(12, .regular)).foregroundStyle(t.cDim).frame(width: 80, alignment: .trailing) }
                            Text(e.time?.formatted(date: .abbreviated, time: .shortened) ?? "").font(t.font(12)).foregroundStyle(t.cDim).frame(width: 150, alignment: .trailing)
                            if e.folder { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.cDim).frame(width: 70) }
                            else if f.copying == e.name { ProgressView().controlSize(.small).frame(width: 70) }
                            else { Button("Copy…") { pickFolder = e }.buttonStyle(FTButton()).disabled(f.copying != nil).frame(width: 70) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Rectangle())
                        .onTapGesture { if e.folder { Task { await f.open(f.child(e), device: app.device.snap.phone) } } }
                        Rectangle().fill(t.cLine.opacity(0.6)).frame(height: 1)
                    }
                    if f.entries.isEmpty, !f.loading { Text("This folder is empty.").font(t.font(12.5)).foregroundStyle(t.cDim).padding(20) }
                }.card(t)
                Text("Copies keep the original file, byte for byte. A copy only gets its real name once it is complete, so an interrupted copy never looks finished.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        }
        .task(id: app.device.snap.phone) { if app.device.isConnected { await f.open("/", device: app.device.snap.phone) } }
        .fileImporter(isPresented: Binding(get: { pickFolder != nil }, set: { if !$0 { pickFolder = nil } }), allowedContentTypes: [.folder]) { r in
            if case .success(let u) = r, let e = pickFolder { let ok = u.startAccessingSecurityScopedResource(); Task { await f.copy(e, to: u, device: app.device.snap.phone); if ok { u.stopAccessingSecurityScopedResource() } } }
            pickFolder = nil
        }
    }
    static func size(_ n: Int) -> String { let f = ByteCountFormatter(); f.countStyle = .file; f.allowsNonnumericFormatting = false; return f.string(fromByteCount: Int64(n)) }
    private func icon(_ n: String) -> String {
        switch (n as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg", "heic", "png", "dng", "gif": "photo"; case "mov", "mp4", "m4v": "film"; case "m4a", "mp3", "wav", "aac": "waveform"
        case "pdf", "epub": "book"; case "plist", "json", "db", "sqlite", "sqlitedb": "doc.text"; default: "doc" }
    }
}

// MARK: - Backup

struct BackupView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var choosing = false
    @State private var confirm = false
    var body: some View {
        let b = app.backups, s = app.device.snap
        Page("Backup", "A full backup of the iPhone to this Mac, the same kind Finder makes and restores from. Reading the phone for a backup changes nothing on it.") {
            Panel("Back up now") {
                if !app.device.isConnected { Text("Connect an iPhone to back it up.").font(t.font(13)).foregroundStyle(t.cDim) } else {
                    HStack(spacing: 16) {
                        Fact(label: "iPhone", value: s.modelName)
                        Fact(label: "Backup encryption", value: (s.backup?["encrypted"]?.bool ?? s.details?["backup"]?["WillEncrypt"]?.bool).map { $0 ? "On" : "Off" })
                        Fact(label: "iCloud Backup", value: (s.backup?["cloud"]?.bool ?? s.details?["backup"]?["CloudBackupEnabled"]?.bool).map { $0 ? "On" : "Off" })
                        Fact(label: "Connection", value: app.device.transport)
                    }
                    if (s.backup?["encrypted"]?.bool ?? s.details?["backup"]?["WillEncrypt"]?.bool) == false {
                        Label("This iPhone makes unencrypted backups. They leave out saved passwords, Health and Activity data. To encrypt them, connect it to Finder once and turn on \u{201C}Encrypt local backup\u{201D}.", systemImage: "lock.open").font(t.font(12.5)).foregroundStyle(t.cWarn).fixedSize(horizontal: false, vertical: true)
                    }
                    if app.device.transport == "Wi-Fi" { Label("Over Wi-Fi a backup is slow and stops if the iPhone sleeps. A cable is much better.", systemImage: "wifi.exclamationmark").font(t.font(12.5)).foregroundStyle(t.cWarn) }
                    if b.running {
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(value: b.percent, total: 100).tint(t.cAccent)
                            HStack { Text(String(format: "%.0f%%", b.percent)).font(t.digits(13, .semibold)).foregroundStyle(t.cText); if let sec = b.seconds { Text("· \(Int(sec / 60)) min \(Int(sec) % 60) s").font(t.digits(12, .regular)).foregroundStyle(t.cDim) }; Spacer(); Button("Stop") { Task { await b.cancel() } }.buttonStyle(FTButton()) }
                            Text("Keep the iPhone unlocked and connected until it finishes.").font(t.font(12)).foregroundStyle(t.cDim)
                        }
                    } else {
                        HStack {
                            Button("Back up to FlynnTools Backups") { confirm = true }.buttonStyle(FTButton(prominent: true))
                            Button("Choose another folder…") { choosing = true }.buttonStyle(FTButton())
                        }
                    }
                    if let n = b.note { Text(n).font(t.font(12.5)).foregroundStyle(n.hasPrefix("Backup finished") ? t.cGood : t.cWarn).textSelection(.enabled) }
                }
            }
            Panel("Backups on this Mac", trailing: { Button("Refresh") { b.scan() }.buttonStyle(FTButton()) }) {
                if b.saved.isEmpty { Text("No backups found in FlynnTools Backups\(b.finderNote == nil ? " or in Finder's folder" : "").").font(t.font(13)).foregroundStyle(t.cDim) }
                ForEach(b.saved) { x in
                    HStack(spacing: 12) {
                        Image(systemName: x.encrypted == true ? "lock.fill" : "externaldrive.fill").foregroundStyle(x.encrypted == true ? t.cGood : t.cAccent).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text([x.model, x.ios.map { "iOS " + $0 }].compactMap { $0 }.joined(separator: ", ")).font(t.font(13, .semibold)).foregroundStyle(t.cText)
                            Text([x.date.map { $0.formatted(date: .abbreviated, time: .shortened) }, x.encrypted.map { $0 ? "Encrypted" : "Not encrypted" }, x.id.path.contains("MobileSync") ? "Finder" : "FlynnTools"].compactMap { $0 }.joined(separator: " · ")).font(t.font(12)).foregroundStyle(t.cDim)
                        }
                        Spacer()
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([x.id]) }.buttonStyle(FTButton())
                    }
                }
                if let n = b.finderNote { Text(n).font(t.font(12)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
                Text("To restore, connect the iPhone and use Finder, Restore Backup. FlynnTools does not restore backups, because a restore replaces everything on the phone.").font(t.font(12)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { b.scan() }
        .alert("Back up this iPhone?", isPresented: $confirm) {
            Button("Back up") { Task { await b.start(device: s.phone, into: BackupStore.folder) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("A full backup of \(s.modelName ?? "the iPhone") goes into Documents, FlynnTools Backups. It can take a long time and needs as much free space on this Mac as the phone uses.") }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { r in
            if case .success(let u) = r { let ok = u.startAccessingSecurityScopedResource(); Task { await b.start(device: s.phone, into: u); if ok { u.stopAccessingSecurityScopedResource() } } }
        }
    }
}

// MARK: - Firmware

struct FirmwareView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var model = ""
    @State private var betas = false
    @State private var target: Online.Signed?
    var body: some View {
        let s = app.device.snap
        let code = model.isEmpty ? (s.info?["ProductType"]?.string ?? "iPhone15,4") : model
        let name = PhoneSpec.find(code)?.name ?? AppleDB.device(code)?.name ?? code
        let history = AppleDB.releases(code, betas: betas)
        let signed = app.lookups.firmware.flatMap { $0.model == code ? $0.rows : nil }
        Page("iOS & Firmware", "Which iOS versions exist for each iPhone, which ones Apple still allows, and downloads straight from Apple's servers.") {
            HStack(spacing: 10) {
                Picker("iPhone", selection: Binding(get: { code }, set: { model = $0 })) {
                    ForEach(PhoneModel.all.filter { $0.productType.hasPrefix("iPhone") }.reduce(into: [PhoneModel]()) { a, m in if !a.contains(where: { $0.productType == m.productType }) { a.append(m) } }.sorted { ($0.name) < ($1.name) }, id: \.productType) { m in Text("\(m.name) (\(m.productType))").tag(m.productType) }
                }.frame(width: 340)
                if app.device.isConnected, let c = s.info?["ProductType"]?.string, c != code { Button("Use connected iPhone") { model = c }.buttonStyle(FTButton()) }
                Spacer()
            }
            if code == s.info?["ProductType"]?.string, let now = s.info?["ProductVersion"]?.string {
                Panel("This iPhone") {
                    let newest = AppleDB.latest(code)
                    HStack(spacing: 16) {
                        Fact(label: "Installed", value: now + (s.info?["BuildVersion"]?.string.map { " (\($0))" } ?? ""))
                        Fact(label: "Newest for this model", value: newest.map { $0.version + ($0.released.map { ", \($0)" } ?? "") })
                        Fact(label: "Modem, reported", value: s.info?["BasebandVersion"]?.string)
                        Fact(label: "Modem, expected", value: AppleDB.baseband(code, build: s.info?["BuildVersion"]?.string))
                    }
                    if let exp = AppleDB.baseband(code, build: s.info?["BuildVersion"]?.string), let got = s.info?["BasebandVersion"]?.string {
                        Label(exp == got ? "The modem firmware matches what this iOS build ships with." : "The modem firmware differs from what this iOS build normally ships with. After a repair this can point to a swapped or faulty modem board.", systemImage: exp == got ? "checkmark.seal" : "exclamationmark.triangle").font(t.font(12.5)).foregroundStyle(exp == got ? t.cGood : t.cWarn).fixedSize(horizontal: false, vertical: true)
                    }
                    if let n = newest, Version(n.version) > Version(now) { Text("iOS \(n.version) is available. Update in Settings, General, Software Update.").font(t.font(13)).foregroundStyle(t.cText) }
                }
            }
            Panel("Versions Apple allows now") {
                if let signed {
                    let ok = signed.filter(\.signed)
                    Text(ok.isEmpty ? "Apple allows no version for \(name) right now." : "Apple allows \(ok.map(\.version).joined(separator: ", ")) on \(name). Nothing older can be installed.").font(t.font(13.5, .semibold)).foregroundStyle(t.cText)
                    ForEach(ok) { r in
                        HStack(spacing: 10) {
                            Text("iOS \(r.version) (\(r.build))").font(t.digits(13, .medium)).foregroundStyle(t.cText)
                            if let b = r.bytes { Text(ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file)).font(t.font(12)).foregroundStyle(t.cDim) }
                            Spacer()
                            download(r)
                        }
                    }
                } else { Text("Ask Apple's servers which versions they will still install on \(name).").font(t.font(13)).foregroundStyle(t.cDim) }
                Asking(key: "firmware", title: signed == nil ? "Check now" : "Check again", needsPhone: false) { await app.lookups.askApple(code) }
                Text("Asks api.ipsw.me, a public index of Apple's servers, sending only the model code. Downloads come straight from Apple and are checked against Apple's published checksum before they are kept.").font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            }
            Panel("Every iOS version for \(name)", trailing: { Toggle("Show betas", isOn: $betas).toggleStyle(.switch).controlSize(.small) }) {
                if history.isEmpty { Text("No releases are recorded for this model.").font(t.font(13)).foregroundStyle(t.cDim) }
                else {
                    if let r = AppleDB.range(code) { Text("\(history.count) releases, from iOS \(r.first) to iOS \(r.last).").font(t.font(12.5)).foregroundStyle(t.cDim) }
                    VStack(spacing: 0) {
                        ForEach(history.prefix(400)) { r in
                            HStack(spacing: 10) {
                                Text(r.version).font(t.digits(12.5, .medium)).foregroundStyle(t.cText).frame(width: 90, alignment: .leading)
                                Text(r.build).font(t.digits(12, .regular)).foregroundStyle(t.cDim).frame(width: 90, alignment: .leading)
                                Text(r.released ?? "").font(t.digits(12, .regular)).foregroundStyle(t.cDim).frame(width: 90, alignment: .leading)
                                if r.isBeta { Text("Beta").font(t.font(10.5, .semibold)).foregroundStyle(t.cWarn) }
                                if signed?.first(where: { $0.build == r.build })?.signed == true { Text("Signed").font(t.font(10.5, .semibold)).foregroundStyle(t.cGood) }
                                if r.version == s.info?["ProductVersion"]?.string, code == s.info?["ProductType"]?.string { Text("Installed").font(t.font(10.5, .semibold)).foregroundStyle(t.cAccent) }
                                Spacer()
                                if let m = r.baseband?[code] { Text("Modem \(m)").font(t.digits(11, .regular)).foregroundStyle(t.cDim) }
                                if let n = r.notes, let u = URL(string: n), u.host?.hasSuffix("apple.com") == true { Link("Notes", destination: u).font(t.font(11.5)) }
                            }.padding(.vertical, 4)
                            Rectangle().fill(t.cLine.opacity(0.5)).frame(height: 1)
                        }
                    }
                    Text("From AppleDB, a community database (MIT licence), as collected on \(AppleDB.data?.commit?.split(separator: " ").last.map(String.init) ?? "the build date"). Signed status comes from Apple's servers when you press Check.").font(t.font(11.5)).foregroundStyle(t.cDim)
                }
            }
        }
        .fileImporter(isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }), allowedContentTypes: [.folder]) { r in
            if case .success(let u) = r, let x = target { app.firmware.start(x, into: u) }
            target = nil
        }
    }
    @ViewBuilder private func download(_ r: Online.Signed) -> some View {
        if let j = app.firmware.jobs[r.build] {
            switch j.state {
            case .downloading: HStack { ProgressView(value: j.fraction).frame(width: 140); Text(String(format: "%.0f%%", j.fraction * 100)).font(t.digits(11.5)).foregroundStyle(t.cDim); Button("Stop") { app.firmware.cancel(r.build) }.buttonStyle(FTButton()) }
            case .checking: HStack { ProgressView().controlSize(.small); Text("Checking against Apple's checksum").font(t.font(12)).foregroundStyle(t.cDim) }
            case .done(let u): HStack { Label("Checked and saved", systemImage: "checkmark.seal.fill").foregroundStyle(t.cGood).font(t.font(12)); Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([u]) }.buttonStyle(FTButton()) }
            case .failed(let why): HStack { Text(why).font(t.font(12)).foregroundStyle(t.cWarn).lineLimit(2); Button("Try again") { target = r }.buttonStyle(FTButton()) }
            case .cancelled: Button("Download…") { target = r }.buttonStyle(FTButton())
            }
        } else if FirmwareStore.allowed(r.url) != nil { Button("Download…") { target = r }.buttonStyle(FTButton()).help("From Apple's servers") }
        else { Text("No Apple download link").font(t.font(12)).foregroundStyle(t.cDim) }
    }
}

// MARK: - Recovery and DFU

struct RecoveryHelpView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @Environment(\.openWindow) private var open
    var body: some View {
        let r = app.recovery
        Page("Recovery & DFU", "For an iPhone that will not start up, or that is stuck on the Apple logo or the computer-and-cable screen.") {
            Panel("Right now") {
                if r.isActive {
                    Label("\(r.tracker.phone?.model ?? "A device") is in recovery mode.", systemImage: "exclamationmark.triangle.fill").font(t.font(15, .semibold)).foregroundStyle(t.cWarn)
                    Button("Show recovery options") { open(id: "recovery") }.buttonStyle(FTButton(prominent: true))
                } else {
                    Label("No iPhone in recovery mode is connected by cable.", systemImage: "checkmark.circle").font(t.font(13.5)).foregroundStyle(t.cDim)
                    Text("FlynnTools watches for one all the time. When it sees one, it can restart it normally without erasing anything.").font(t.font(12.5)).foregroundStyle(t.cDim)
                }
            }
            HStack(alignment: .top, spacing: 14) {
                ForEach(["forcerestart", "recovery", "dfu"], id: \.self) { id in
                    if let g = Guide.all.first(where: { $0.id == id }) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(g.title, systemImage: g.icon).font(t.font(14, .semibold)).foregroundStyle(t.cText)
                            Text(g.summary).font(t.font(12)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                            ForEach(Array(g.steps.prefix(3).enumerated()), id: \.offset) { n, s in Text("\(n + 1). \(s)").font(t.font(12)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }
                            Button("Full guide") { app.openGuide(id) }.buttonStyle(FTButton())
                        }.padding(14).frame(maxWidth: .infinity, alignment: .topLeading).card(t)
                    }
                }
            }
            Panel("Which to use") {
                Bullets(title: "", items: [
                    "Frozen, but it still starts: force restart. Nothing is erased.",
                    "Stuck on the Apple logo, or an update failed: recovery mode, then Update in Finder. Your data stays.",
                    "Recovery mode did not help: Restore in Finder. This erases the phone, so it needs a backup.",
                    "DFU is a last resort for technicians. It always erases, and the screen stays black, which is easy to mistake for a dead phone.",
                ])
            }
        }
    }
}

// MARK: - Crash reports

struct CrashesView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var q = ""
    var body: some View {
        let reports = (app.device.snap.crashes?["reports"]?.array ?? []).compactMap { r -> (String, Date?)? in
            guard let p = r["process"]?.string else { return nil }
            return (p, r["time"]?.string.flatMap { Self.stamp.date(from: $0) })
        }
        let groups = Self.group(reports, q)
        Page("Crash Reports", "Reports iOS keeps when an app or system process stops unexpectedly. FlynnTools reads their names and times, not what is inside them.") {
            if app.device.snap.crashes == nil { Away() } else {
                HStack(spacing: 16) {
                    Fact(label: "Reports stored", value: "\(reports.count)")
                    Fact(label: "Different processes", value: "\(Set(reports.map(\.0)).count)")
                    Fact(label: "Newest", value: reports.compactMap(\.1).max()?.formatted(date: .abbreviated, time: .shortened))
                    Fact(label: "Last 7 days", value: "\(reports.filter { ($0.1 ?? .distantPast) > .now.addingTimeInterval(-7 * 86400) }.count)")
                }.padding(16).card(t)
                Text("Most entries are routine diagnostics iOS collects, not faults. One app crashing again and again is worth a look. The restart reports, on their own page, are the ones that point to hardware.").font(t.font(12.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                TextField("Filter processes", text: $q).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                VStack(spacing: 0) {
                    ForEach(groups, id: \.name) { g in
                        HStack {
                            Text(g.name).font(t.font(13)).foregroundStyle(t.cText)
                            Spacer()
                            Text(g.last?.formatted(date: .abbreviated, time: .shortened) ?? "").font(t.font(12)).foregroundStyle(t.cDim)
                            Text("\(g.count)").font(t.digits(13, .semibold)).foregroundStyle(g.count >= 5 ? t.cWarn : t.cText).frame(width: 44, alignment: .trailing)
                        }.padding(.horizontal, 12).padding(.vertical, 7)
                        Rectangle().fill(t.cLine.opacity(0.5)).frame(height: 1)
                    }
                    if groups.isEmpty { Text(reports.isEmpty ? "No crash reports are stored on this iPhone." : "Nothing matches.").font(t.font(12.5)).foregroundStyle(t.cDim).padding(20) }
                }.card(t)
            }
        }
    }
    struct Group { let name: String, count: Int, last: Date? }
    static func group(_ reports: [(String, Date?)], _ q: String) -> [Group] {
        var by: [String: [Date?]] = [:]
        for (n, d) in reports { by[n, default: []].append(d) }
        let all: [Group] = by.map { k, v in Group(name: k, count: v.count, last: v.compactMap { $0 }.max()) }
        let shown: [Group] = all.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }
        return shown.sorted { a, b in a.count != b.count ? a.count > b.count : a.name < b.name }
    }
    static let stamp: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd-HHmmss"; return f }()
}

// MARK: - Compare

struct CompareView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var picks: [String] = []
    var body: some View {
        let chosen = (picks.isEmpty ? defaults : picks).compactMap(PhoneSpec.named)
        Page("Compare", "Up to four iPhones side by side, from Apple's published specifications and AppleDB. Differences are highlighted.") {
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { i in
                    Picker("", selection: Binding(get: { i < chosen.count ? chosen[i].name : "" }, set: { n in var p = chosen.map(\.name); if i < p.count { if n.isEmpty { p.remove(at: i) } else { p[i] = n } } else if !n.isEmpty { p.append(n) }; picks = p })) {
                        Text(i < 2 ? "Choose" : "None").tag("")
                        ForEach(PhoneSpec.all.sorted { $0.year > $1.year }, id: \.name) { Text($0.name).tag($0.name) }
                    }.labelsHidden().frame(maxWidth: .infinity)
                }
            }
            if chosen.count >= 2 {
                HStack(alignment: .bottom, spacing: 0) {
                    Color.clear.frame(width: 150, height: 1)
                    ForEach(chosen, id: \.name) { s in
                        VStack(alignment: .leading, spacing: 6) { PhonePicture(spec: s, colour: PhoneAssembly.finishes(s).first?.name ?? "", angle: .frontSide).frame(width: 120, height: 150); Text(s.name).font(t.font(14, .semibold)).foregroundStyle(t.cText) }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(.horizontal, 12)
                VStack(spacing: 0) {
                    ForEach(CompareRows.rows, id: \.0) { label, value in
                        let vals = chosen.map { value($0) ?? "–" }, same = Set(vals).count == 1
                        HStack(alignment: .top, spacing: 0) {
                            Text(label).font(t.font(12)).foregroundStyle(t.cDim).frame(width: 150, alignment: .leading)
                            ForEach(Array(vals.enumerated()), id: \.offset) { _, v in Text(v).font(t.font(12.5, same ? .regular : .medium)).foregroundStyle(same ? t.cDim : t.cText).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
                        }.padding(.vertical, 7).padding(.horizontal, 12).background(same ? Color.clear : t.cAccent.opacity(0.06))
                        Rectangle().fill(t.cLine.opacity(0.5)).frame(height: 1)
                    }
                }.card(t)
                Text("Sizes, screens, cameras and battery come from Apple's technical specifications. Cores, memory and release dates come from AppleDB, a community database, and are marked as such on each model's page.").font(t.font(11.5)).foregroundStyle(t.cDim)
            }
        }
    }
    private var defaults: [String] {
        let mine = app.device.snap.spec?.name, newest = PhoneSpec.all.sorted { $0.year > $1.year }.map(\.name)
        var out = [mine].compactMap { $0 }
        for n in newest where out.count < 2 && !out.contains(n) { out.append(n) }
        return out
    }
}

enum CompareRows {
    static func db(_ s: PhoneSpec, _ type: String, _ key: String) -> String? {
        guard let id = s.identifiers.first, let v = AppleDB.device(id)?.block(type)?[key] else { return nil }
        if let x = v.string { return x.replacingOccurrences(of: #"(\d)(GB|MB|TB)\b"#, with: "$1 $2", options: .regularExpression) }; if let x = v.int { return "\(x)" }; if let a = v.array { return a.compactMap(\.string).joined(separator: ", ") }
        return nil
    }
    static let rows: [(String, (PhoneSpec) -> String?)] = [
        ("Year", { "\($0.year)" }), ("Chip", { $0.chip }),
        ("CPU cores", { db($0, "Cores", "CPU_Core_Count") }), ("GPU cores", { db($0, "Cores", "GPU_Core_Count") }), ("Neural Engine", { db($0, "Cores", "Neural_Engine_Core_Count").map { "\($0) cores" } }),
        ("Memory (AppleDB)", { db($0, "Memory", "RAM") }),
        ("Display", { $0.display }), ("Size", { $0.size }), ("Weight", { "\($0.grams) g" }),
        ("Rear cameras", { $0.rear.joined(separator: "; ") }), ("Front camera", { $0.front }),
        ("Storage", { $0.storage.joined(separator: ", ") }), ("Colours", { $0.colours.joined(separator: ", ") }),
        ("Unlock", { $0.touchID ? "Touch ID" : "Face ID" }), ("Buttons", { $0.buttons.joined(separator: ", ") }),
        ("Port", { $0.port }), ("Wireless charging", { $0.wireless ?? "No" }), ("Fast charge to 50%", { $0.fast.map { "\($0) min" } }),
        ("Video playback", { $0.video.map { "Up to \($0) hours" } }), ("Water resistance", { $0.water ?? "Not rated" }), ("SIM", { $0.sim }),
        ("Wi-Fi", { db($0, "Connectivity", "Wi-Fi") }), ("Bluetooth", { db($0, "Connectivity", "Bluetooth") }), ("Ultra-wideband", { db($0, "Connectivity", "Ultra-wideband") }),
        ("Headphone jack", { $0.jack ? "Yes" : "No" }), ("LiDAR", { $0.lidar ? "Yes" : "No" }),
        ("Battery rated for", { "\($0.ratedCycles.formatted()) cycles to 80%" }),
        ("Released", { s in s.identifiers.first.flatMap { AppleDB.device($0)?.released } }),
        ("Last iOS", { s in s.identifiers.first.flatMap { AppleDB.range($0)?.last } }),
    ]
}

// MARK: - Home Screen

struct HomeScreenView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var page = 0
    @State private var open: HomeScreenStore.Item?
    var body: some View {
        let h = app.homeScreen, mine = h.phone != nil && h.phone == app.device.snap.phone
        Page("Home Screen", "The iPhone's Home Screen as its owner arranged it, with the real app icons. FlynnTools only reads it: nothing is moved.") {
            if !app.device.isConnected { Away() } else {
                HStack {
                    Button(mine ? "Reload" : "Read the Home Screen") { Task { await h.load(device: app.device.snap.phone) } }.buttonStyle(FTButton(prominent: !mine)).disabled(h.loading)
                    if h.loading { ProgressView().controlSize(.small); Text("Reading the layout and icons. The first time takes about a minute.").font(t.font(12)).foregroundStyle(t.cDim) }
                    Spacer()
                    if mine { Text("\(h.pages.count) pages, \(Set((h.dock + h.pages.flatMap { $0 }).flatMap(\.bundles)).count) apps and widgets").font(t.font(12)).foregroundStyle(t.cDim) }
                }
                if let n = h.note { Text(n).font(t.font(12.5)).foregroundStyle(t.cWarn) }
                if mine, !h.pages.isEmpty {
                    let p = min(page, h.pages.count - 1)
                    HStack(alignment: .top, spacing: 28) {
                        screen(h.pages[p], dock: h.dock, columns: h.columns)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Button { page = max(p - 1, 0) } label: { Image(systemName: "chevron.left") }.buttonStyle(FTButton()).disabled(p == 0).accessibilityLabel("Previous page")
                                Text("Page \(p + 1) of \(h.pages.count)").font(t.font(14, .semibold)).foregroundStyle(t.cText).frame(minWidth: 110)
                                Button { page = min(p + 1, h.pages.count - 1) } label: { Image(systemName: "chevron.right") }.buttonStyle(FTButton()).disabled(p == h.pages.count - 1).accessibilityLabel("Next page")
                            }
                            HStack(spacing: 6) { ForEach(0..<h.pages.count, id: \.self) { i in Circle().fill(i == p ? t.cText : t.cDim.opacity(0.4)).frame(width: 7, height: 7).onTapGesture { page = i } } }
                            if case .folder(let name, let apps)? = open {
                                Panel(name) {
                                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(70), spacing: 10), count: 4), spacing: 12) { ForEach(Array(apps.enumerated()), id: \.offset) { _, a in tile(a) } }
                                    Button("Close folder") { open = nil }.buttonStyle(FTButton())
                                }.frame(width: 360)
                            } else { Text("Click a folder to see what is inside.").font(t.font(12.5)).foregroundStyle(t.cDim) }
                            Text("Icons are the app makers' own, read from this iPhone and kept only on this Mac.").font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .onChange(of: app.device.snap.phone) { page = 0; open = nil }
    }
    private func screen(_ items: [HomeScreenStore.Item], dock: [HomeScreenStore.Item], columns: Int) -> some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 14), count: max(columns, 1)), alignment: .center, spacing: 16) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, i in tile(i) }
            }.padding(.top, 34).padding(.horizontal, 18)
            Spacer(minLength: 16)
            HStack(spacing: 18) { ForEach(Array(dock.enumerated()), id: \.offset) { _, i in tile(i, label: false) } }
                .padding(12).background(RoundedRectangle(cornerRadius: 26).fill(.white.opacity(0.14))).padding(.bottom, 14)
        }
        .frame(width: 340, height: 700)
        .background(RoundedRectangle(cornerRadius: 46).fill(LinearGradient(colors: [Color(rgb: 0x1E3A5F), Color(rgb: 0x0B1426)], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 46).strokeBorder(Color(rgb: 0x2A2A2E), lineWidth: 8))
        .accessibilityElement(children: .contain).accessibilityLabel("Home Screen page")
    }
    @ViewBuilder private func tile(_ i: HomeScreenStore.Item, label: Bool = true) -> some View {
        let h = app.homeScreen
        VStack(spacing: 4) {
            switch i {
            case .app(let b, _): icon(h.icons[b])
            case .folder(_, let apps):
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(14), spacing: 3), count: 3), spacing: 3) { ForEach(Array(apps.prefix(9).enumerated()), id: \.offset) { _, a in if case .app(let b, _) = a, let img = h.icons[b] { Image(nsImage: img).resizable().frame(width: 14, height: 14).clipShape(RoundedRectangle(cornerRadius: 3.5)) } else { RoundedRectangle(cornerRadius: 3.5).fill(.white.opacity(0.3)).frame(width: 14, height: 14) } } }
                    .padding(8).frame(width: 60, height: 60).background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.22))).onTapGesture { open = i }
            case .widget(let w, _): ZStack { RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.16)); if let b = w.first, let img = h.icons[b] { Image(nsImage: img).resizable().frame(width: 26, height: 26).clipShape(RoundedRectangle(cornerRadius: 6)) } else { Image(systemName: "square.grid.2x2").foregroundStyle(.white.opacity(0.7)) } }.frame(width: 60, height: 60)
            case .clip: ZStack { RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.85)); Image(systemName: "globe").foregroundStyle(.blue) }.frame(width: 60, height: 60)
            }
            if label { Text(name(i)).font(.system(size: 10, weight: .medium)).foregroundStyle(.white).lineLimit(1).frame(width: 66) }
        }.help(name(i))
    }
    private func icon(_ img: NSImage?) -> some View {
        Group { if let img { Image(nsImage: img).resizable().interpolation(.high) } else { RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.2)) } }.frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 14))
    }
    private func name(_ i: HomeScreenStore.Item) -> String {
        switch i {
        case .app(let b, let n): return n ?? b
        case .folder(let n, _): return n
        case .widget(let w, _):
            // A widget is named after its app, when that app is on the Home Screen too.
            let names = Dictionary((app.homeScreen.dock + app.homeScreen.pages.flatMap { $0 }).flatMap { x -> [(String, String)] in
                switch x { case .app(let b, let n?): [(b, n)]; case .folder(_, let a): a.compactMap { if case .app(let b, let n?) = $0 { (b, n) } else { nil } }; default: [] } }, uniquingKeysWith: { a, _ in a })
            return w.first.flatMap { names[$0] }.map { "\($0) widget" } ?? "Widget"
        case .clip(let n): return n
        }
    }
}
