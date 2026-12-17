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
    /// Set by a button that opens another page on a certain model.
    var wantedModel: String?
    /// A teardown part to open on, such as "battery".
    var wantedPart: String?
    var section: Section = Section(rawValue: UserDefaults.standard.string(forKey: "section") ?? "") ?? .overview { didSet { UserDefaults.standard.set(section.rawValue, forKey: "section") } }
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
    var widgets: [String] = UserDefaults.standard.stringArray(forKey: "widgets") ?? ["battery", "charge", "concerns", "storage", "link", "identity"] { didSet { UserDefaults.standard.set(widgets, forKey: "widgets") } }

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
