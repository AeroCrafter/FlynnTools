import Foundation
import Observation

struct Session: Codable, Identifiable {
    enum Kind: String, Codable, CaseIterable { case instant = "Instant Check", standard = "Standard Scan", before = "Before-Repair Snapshot", after = "Post-Repair Inspection", custom = "Custom Scan" }
    var id = UUID()
    var date = Date()
    var seconds: Double = 0
    var kind: Kind
    var title = ""
    var notes = ""
    var repair = ""
    var snapshot: Snapshot
    var results: [CheckResult]
    var model: String { snapshot.modelName ?? "Unknown iPhone" }
    func count(_ s: CheckState) -> Int { results.filter { $0.outcome.state == s }.count }
}

enum Change: String, CaseIterable {
    case improved = "Improved", unchanged = "Unchanged", expected = "Within expected variation", slightly = "Slightly worse", significantly = "Significantly worse"
    case newIssue = "Newly detected issue", resolved = "Resolved issue", insufficient = "Insufficient evidence"
    var symbol: String {
        switch self { case .improved: "arrow.up.right"; case .unchanged: "equal"; case .expected: "plusminus"; case .slightly: "arrow.down.right"; case .significantly: "arrow.down"
        case .newIssue: "exclamationmark.triangle.fill"; case .resolved: "checkmark.seal.fill"; case .insufficient: "questionmark" }
    }
}
struct Comparison: Identifiable { let id: String; let before: String, after: String; let change: Change; let why: String }

enum Compare {
    static func run(_ a: Session, _ b: Session) -> [Comparison] {
        var out: [Comparison] = []
        guard a.snapshot.phone != nil, a.snapshot.phone == b.snapshot.phone else {
            return [Comparison(id: "Same phone", before: a.model, after: b.model, change: .insufficient, why: "These sessions came from different phones, so they cannot be compared. A repair that replaced the logic board also changes the phone's identity.")]
        }
        // noise: normal change between readings. big: where a drop becomes significant. FlynnTools choices, not Apple limits.
        func metric(_ name: String, _ x: Double?, _ y: Double?, unit: String, digits: Int, higherIsBetter: Bool, noise: Double, big: Double) {
            let f = { (v: Double?) in v.map { String(format: "%.\(digits)f %@", $0, unit) } ?? "Not recorded" }
            guard let x, let y else { out.append(.init(id: name, before: f(x), after: f(y), change: .insufficient, why: "One of the two sessions has no reading.")); return }
            let d = (y - x) * (higherIsBetter ? 1 : -1)
            let c: Change = abs(d) < 0.0005 ? .unchanged : abs(d) <= noise ? .expected : d > 0 ? .improved : -d >= big ? .significantly : .slightly
            out.append(.init(id: name, before: f(x), after: f(y), change: c, why: String(format: "Changes up to %.\(digits)f %@ are treated as normal variation.", noise, unit)))
        }
        metric("Estimated battery health", a.snapshot.healthEstimate, b.snapshot.healthEstimate, unit: "%", digits: 1, higherIsBetter: true, noise: 2, big: 6)
        metric("Battery cycles", a.snapshot.cycles.map(Double.init), b.snapshot.cycles.map(Double.init), unit: "cycles", digits: 0, higherIsBetter: false, noise: 10, big: 100)
        func text(_ name: String, _ x: String?, _ y: String?, _ why: String) {
            guard let x, let y else { out.append(.init(id: name, before: x ?? "Not recorded", after: y ?? "Not recorded", change: .insufficient, why: "One of the two sessions has no reading.")); return }
            out.append(.init(id: name, before: x, after: y, change: x == y ? .unchanged : .insufficient, why: x == y ? "Identical in both sessions." : why))
        }
        text("iOS version", a.snapshot.info?["ProductVersion"]?.string, b.snapshot.info?["ProductVersion"]?.string, "iOS changed between sessions, so other differences may come from the update.")
        text("Design capacity", a.snapshot.designCapacity.map { String(format: "%.0f mAh", $0) }, b.snapshot.designCapacity.map { String(format: "%.0f mAh", $0) }, "A different design capacity means a different battery or gauge. Expected after a battery replacement. It does not show whether the part is genuine.")
        let before = Dictionary(a.results.map { ($0.checkID, $0) }, uniquingKeysWith: { $1 })
        for r in b.results {
            let y = r.outcome.state
            guard let old = before[r.checkID] else { out.append(.init(id: r.name, before: "Not tested", after: y.rawValue, change: .insufficient, why: "Only tested after the repair.")); continue }
            let x = old.outcome.state
            // Two unscored results say nothing about a change.
            guard x.counts, y.counts else { out.append(.init(id: r.name, before: x.rawValue, after: y.rawValue, change: .insufficient, why: "At least one result was not a pass or a concern.")); continue }
            let rank: [CheckState: Int] = [.passed: 0, .minor: 1, .investigate: 2, .failed: 3]
            let dx = rank[x]!, dy = rank[y]!
            let c: Change = dx == dy ? .unchanged : dx == 0 ? .newIssue : dy == 0 ? .resolved : dy < dx ? .improved : dy - dx > 1 ? .significantly : .slightly
            out.append(.init(id: r.name, before: x.rawValue, after: y.rawValue, change: c, why: r.outcome.detected))
        }
        return out
    }
}

@MainActor @Observable final class HistoryStore {
    private(set) var sessions: [Session] = []
    private(set) var unreadable = 0
    var lastError: String?
    private let dir: URL
    init(directory: URL? = nil) {
        dir = directory ?? FTPaths.support.appendingPathComponent("Sessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.pathExtension == "json" {
            if let d = try? Data(contentsOf: f), let s = try? DeviceStore.decoder.decode(Session.self, from: d) { sessions.append(s) } else { unreadable += 1 }
        }
        sessions.sort { $0.date > $1.date }
    }
    func save(_ s: Session) {
        do {
            try DeviceStore.encoder.encode(s).write(to: dir.appendingPathComponent(s.id.uuidString + ".json"), options: .atomic)
            sessions.removeAll { $0.id == s.id }
            sessions.append(s); sessions.sort { $0.date > $1.date }
        } catch { lastError = "The session could not be saved: \(error.localizedDescription)" }
    }
    /// Moves the file to the Trash, so a mistake can be undone.
    func trash(_ s: Session) {
        do { try FileManager.default.trashItem(at: dir.appendingPathComponent(s.id.uuidString + ".json"), resultingItemURL: nil); sessions.removeAll { $0.id == s.id } }
        catch { lastError = "The session could not be moved to the Trash: \(error.localizedDescription)" }
    }
}

// MARK: - Export. Phone fingerprint and notes are left out unless the user includes them.

enum Export {
    static func csv(_ s: Session) -> String {
        func q(_ t: String) -> String {
            // A leading = + - @ would run as a formula in a spreadsheet.
            let safe = t.first.map { "=+-@\t\r".contains($0) } == true ? "'" + t : t
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var rows = ["Section,Item,Value,State,Source,Time"]
        let f = ISO8601DateFormatter()
        for r in s.snapshot.readings { rows.append([r.group, r.label, r.value ?? "Not supplied", r.kind.rawValue, r.source, r.time.map(f.string) ?? ""].map(q).joined(separator: ",")) }
        for c in s.results { rows.append([c.category, "\(c.checkID) \(c.name)", c.outcome.detected, c.outcome.state.rawValue, Registry.check(c.checkID)?.basis ?? "", f.string(from: c.time)].map(q).joined(separator: ",")) }
        return rows.joined(separator: "\r\n")
    }
    static func json(_ s: Session, notes: Bool) throws -> Data {
        var c = s; c.snapshot.phone = nil
        if case .object(var i)? = c.snapshot.info { i["fingerprint"] = nil; c.snapshot.info = .object(i) }
        if !notes { c.notes = "" }
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601
        return try e.encode(c)
    }
}
