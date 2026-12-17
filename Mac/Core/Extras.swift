import Foundation

/// Minutes until a given charge at the present current. Charging slows down after about 80%, so no figure is given past that.
enum ChargeTime {
    static func minutes(_ s: Snapshot, to percent: Double = 80) -> Double? {
        guard s.external == true, let now = s.percent, now < percent, percent <= 80, let cap = s.battery?["AppleRawMaxCapacity"]?.double ?? s.nominalCapacity, cap > 500, let ma = s.milliamps, ma > 100 else { return nil }
        return (percent - now) / 100 * cap / ma * 60
    }
}

/// A ready-to-paste description for selling a phone. Only facts read from the phone, and nothing that identifies it.
enum SaleSummary {
    static func text(_ s: Snapshot, concerns: [CheckResult], checked: Int) -> String? {
        guard let name = s.modelName, s.info != nil else { return nil }
        var l = [name]
        if let b = s.storage?["TotalDiskCapacity"]?.double { l.append("Storage: \(Int((b / 1e9).rounded())) GB") }
        if let v = s.info?["ProductVersion"]?.string { l.append("iOS \(v)") }
        if let h = s.healthEstimate { l.append(String(format: "Battery: about %.0f%% of its original capacity (estimate)", h) + (s.cycles.map { ", \($0) charge cycles" } ?? "")) }
        if let f = s.info?["ModelNumber"]?.string?.first, let w = ["M": "Originally sold new", "F": "Refurbished by Apple", "N": "Replacement unit from Apple", "P": "Originally sold new, engraved"][f] { l.append(w) }
        if s.management?["supervised"]?.bool == false { l.append("Not managed by a company or school") }
        l.append(checked == 0 ? "Not tested with FlynnTools yet" : concerns.isEmpty ? "FlynnTools ran \(checked) checks and raised no concerns" : "FlynnTools raised: " + concerns.map(\.name).joined(separator: ", "))
        return l.joined(separator: "\n")
    }
}

/// Remembers how big each app was, so you can see what grew. Stays on this Mac.
struct AppSizes: Codable, Equatable {
    var date: Date, sizes: [String: Double]
    static func of(_ apps: [JSON], _ date: Date = .now) -> AppSizes { .init(date: date, sizes: Dictionary(apps.compactMap { a in a["bundle"]?.string.map { ($0, (a["appBytes"]?.double ?? 0) + (a["dataBytes"]?.double ?? 0)) } }, uniquingKeysWith: { a, _ in a })) }
    /// Adds today's sizes, replacing an earlier one from the same day, and returns what to compare with.
    static func add(_ new: AppSizes, to old: [AppSizes]) -> (kept: [AppSizes], previous: AppSizes?) {
        let before = old.filter { !Calendar.current.isDate($0.date, inSameDayAs: new.date) }.sorted { $0.date < $1.date }
        return (Array((before + [new]).suffix(20)), before.last)
    }
}

extension BatterySample {
    static func csv(_ s: [BatterySample]) -> String {
        func n(_ v: Double?, _ d: Int) -> String { v.map { String(format: "%.\(d)f", $0) } ?? "" }
        let f = ISO8601DateFormatter()
        return "Time,Charge %,Voltage V,Current mA,Temperature C,Power W,Cycles,Capacity mAh,Charger connected\n" + s.map { x in
            [f.string(from: x.time), n(x.percent, 0), n(x.volts, 3), n(x.milliamps, 0), n(x.celsius, 1), n(x.watts, 2), x.cycles.map(String.init) ?? "", n(x.nominal, 0), x.external.map { $0 ? "Yes" : "No" } ?? ""].joined(separator: ",") }.joined(separator: "\n") + "\n"
    }
}

/// Whether the weekly check is due for this phone.
enum Weekly {
    static func due(_ sessions: [Session], phone: String?, now: Date = .now) -> Bool {
        guard let phone else { return false }
        return !sessions.contains { $0.snapshot.phone == phone && $0.kind == .standard && now.timeIntervalSince($0.date) < 7 * 86400 }
    }
    /// Concerns that the last scan of this phone did not have.
    static func new(_ s: Session, before: Session?) -> [CheckResult] {
        let bad: Set<CheckState> = [.failed, .investigate, .minor], old = Set(before?.results.filter { bad.contains($0.outcome.state) }.map(\.checkID) ?? [])
        return s.results.filter { bad.contains($0.outcome.state) && !old.contains($0.checkID) }
    }
}
