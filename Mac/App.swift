import SwiftUI

enum Audience: String, CaseIterable, Codable { case beginner = "Beginner", expert = "Expert", technician = "Technician" }

@MainActor @Observable final class AppModel {
    let device = DeviceStore()
    let themes = ThemeStore()
    let history = HistoryStore()
    let quick = QuickCheckStore()
    let recovery = RecoveryStore()
    let updates = UpdateStore()
    let alerts = AlertStore()
    let media = MediaStore()
    let log = LogStore()
    let chargers = ChargerStore()
    let lookups = LookupStore()
    let blobs = BlobStore()
    let firmware = FirmwareStore()
    let files = FilesStore()
    let backups = BackupStore()
    let homeScreen = HomeScreenStore()
    /// Set by a button that opens another page on a certain model.
    var wantedModel: String?
    /// A teardown part to open on, such as "battery".
    var wantedPart: String?
    var section: Section = Section(rawValue: UserDefaults.standard.string(forKey: "section") ?? "") ?? .home {
        didSet { UserDefaults.standard.set(section.rawValue, forKey: "section"); lastInHub[section.hub.rawValue] = section.rawValue }
    }
    /// The page last open in each hub, so going back to a hub returns to it.
    private var lastInHub: [String: String] = UserDefaults.standard.dictionary(forKey: "lastInHub") as? [String: String] ?? [:] { didSet { UserDefaults.standard.set(lastInHub, forKey: "lastInHub") } }
    func open(_ h: Hub) { go(lastInHub[h.rawValue].flatMap(Section.init(rawValue:)).flatMap { h.sections.contains($0) ? $0 : nil } ?? h.sections[0]) }
    /// Set by a button that opens a guide.
    var wantedGuide: String?
    func openGuide(_ id: String) { wantedGuide = id; go(.guides) }
    /// The colour the user chose for a phone. The iPhone does not report it in a form FlynnTools can read.
    func colour(for s: Snapshot) -> String {
        _ = colourVersion
        let all = s.spec.map(PhoneAssembly.finishes)?.map(\.name) ?? []
        if let p = s.phone, let c = UserDefaults.standard.string(forKey: "colour." + p), all.contains(c) { return c }
        return all.first ?? ""
    }
    func setColour(_ c: String, for s: Snapshot) { if let p = s.phone { UserDefaults.standard.set(c, forKey: "colour." + p) }; colourVersion += 1 }
    /// Changes when a colour is chosen, so views that read UserDefaults redraw.
    private(set) var colourVersion = 0
    /// Opens Command Centre on a power command, where it is confirmed before anything is sent.
    func command(power: String) { if let c = FlynnCommand.all.first(where: { $0.power == power }) { pendingCommand = c.id; go(.commands) } }
    var audience: Audience = Audience(rawValue: UserDefaults.standard.string(forKey: "audience") ?? "") ?? .beginner { didSet { UserDefaults.standard.set(audience.rawValue, forKey: "audience") } }
    var compact = UserDefaults.standard.bool(forKey: "compact") { didSet { UserDefaults.standard.set(compact, forKey: "compact") } }
    var palette = false
    var results: [String: CheckResult] = [:]
    var resultsPhone: String?
    var scanning = false
    var scanNote: String?
    var focusCheck: String?
    var pendingCommand: String?
    var reportID: UUID?

    /// Runs a standard scan by itself when a week has passed since the last one for this phone.
    var weekly = UserDefaults.standard.bool(forKey: "weekly") { didSet { UserDefaults.standard.set(weekly, forKey: "weekly") } }
    private var weeklyTried: Date?
    func reading() {
        alerts.see(device)
        guard weekly, !scanning, device.isConnected, device.snap.info != nil, Weekly.due(history.sessions, phone: device.snap.phone), weeklyTried.map({ Date.now.timeIntervalSince($0) > 3600 }) ?? true else { return }
        weeklyTried = .now
        let before = history.sessions.first { $0.snapshot.phone == device.snap.phone && $0.kind == .standard }
        Task {
            guard let s = await scan(.standard, title: "Weekly check") else { return }
            let new = Weekly.new(s, before: before)
            if !new.isEmpty { alerts.tell("weekly", "\(s.model): \(new.count) new concern\(new.count == 1 ? "" : "s")", new.map(\.name).joined(separator: ", ")) }
        }
    }

    func go(_ s: Section) { section = s; palette = false }

    /// Results from another phone are never shown against the one that is connected now.
    var currentResults: [CheckResult] { resultsPhone == device.snap.phone ? Registry.checks.compactMap { results[$0.id] } : [] }
    var concerns: [CheckResult] { currentResults.filter { [.failed, .investigate, .minor].contains($0.outcome.state) } }

    func run(_ c: DiagnosticCheck) {
        if resultsPhone != device.snap.phone { results = [:]; resultsPhone = device.snap.phone }
        results[c.id] = CheckResult(checkID: c.id, name: c.name, category: c.category, time: .now, outcome: c.run(device.snap))
    }
    func retest(_ c: DiagnosticCheck) async { await device.refreshAll(); run(c) }

    @discardableResult
    func scan(_ kind: Session.Kind, only: Set<String>? = nil, title: String = "", repair: String = "", notes: String = "", extra: [CheckResult] = []) async -> Session? {
        guard !scanning else { return nil }
        scanning = true; scanNote = "Reading the iPhone"; defer { scanning = false }
        let start = Date()
        await device.refreshAll()
        guard device.isConnected, device.snap.info != nil else { scanNote = "No scan was run: the iPhone is not answering."; return nil }
        results = [:]; resultsPhone = device.snap.phone
        for c in Registry.checks where only?.contains(c.id) ?? true { run(c) }
        let s = Session(date: start, seconds: Date().timeIntervalSince(start), kind: kind, title: title, notes: notes, repair: repair, snapshot: device.snap, results: currentResults + extra)
        history.save(s)
        scanNote = "Finished in \(String(format: "%.1f", s.seconds)) s and saved to History."
        return s
    }
}
