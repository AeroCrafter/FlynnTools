import Foundation

/// One full-restart report, reduced by the helper to the words that matter.
struct Panic: Identifiable, Equatable {
    let id: String, time: String, kind: String, process: String?, missing: [String], system: String?
    init(_ j: JSON, _ n: Int) {
        time = j["time"]?.string ?? ""; id = "\(n)-\(time)"; kind = j["kind"]?.string ?? "other"; process = j["process"]?.string
        missing = (j["missing"]?.array ?? []).compactMap(\.string); system = j["os"]?.string
    }
    var date: Date? { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd-HHmmss"; return f.date(from: time) }

    static let guide = URL(string: "https://www.ifixit.com/Wiki/iPhone_Kernel_Panics")!
    /// Which part a silent sensor usually sits on. From iFixit's community guide and forum, not from Apple.
    static func place(_ sensor: String) -> (part: String, component: String)? {
        switch sensor.lowercased() {
        case "prs0": ("the charging port cable, which carries the barometer", "usbc")
        case "mic1": ("the charging port cable, which carries the bottom microphones", "usbc")
        case "mic2": ("the power button and flash cable, which carries the rear microphone", "camera")
        case "tg0b", "tg0v": ("the battery or its connector", "battery")
        default: nil }
    }
    var title: String {
        switch kind {
        case "missing-sensor": "A sensor stopped answering: \(missing.joined(separator: ", "))"
        case "watchdog": "\(process ?? "A system service") stopped answering"
        case "assertion": "A chip reported a fault"
        default: "The system stopped unexpectedly" }
    }
    var meaning: String {
        switch kind {
        case "missing-sensor":
            let places = missing.compactMap { m in Self.place(m).map { "\(m) is usually on \($0.part)" } }
            return (places.isEmpty ? "FlynnTools does not know which part carries \(missing.joined(separator: ", "))." : places.joined(separator: ". ") + ".") + " iOS restarts about every three minutes when it cannot read one. A loose connector, damage or a cheap replacement part can all cause it."
        case "watchdog": return "iOS restarts the phone when a service is silent for about three minutes. Once can be a software fault. If it keeps happening with the same name, update iOS, then restore, then suspect hardware."
        case "assertion": return "Common on iPhone 13 and later when a sensor or cable cannot be read. The code in the full report narrows it down. iFixit keeps a list."
        default: return "The report does not name a sensor or a service. One of these is not a fault. Several in a week are worth a technician's time." }
    }
    /// The same cause three or more times is a pattern, not an accident.
    static func verdict(_ all: [Panic]) -> String {
        guard !all.isEmpty else { return "No full-restart reports are stored on this iPhone." }
        let same = Dictionary(grouping: all) { $0.kind + $0.missing.sorted().joined() + ($0.process ?? "") }.values.max { $0.count < $1.count }!
        if same.count >= 3 { return "\(same.count) of \(all.count) reports say the same thing: \(same[0].title.prefix(1).lowercased() + same[0].title.dropFirst()). That points to one cause." }
        return all.count == 1 ? "One report. A single restart is usually not a fault." : "\(all.count) reports with no clear pattern. Check again in a week."
    }
}
