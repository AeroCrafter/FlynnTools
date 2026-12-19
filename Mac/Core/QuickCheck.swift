import Foundation
import Observation

/// The short Phone Checkup. The Mac reads everything it can; the owner is asked only for what no reading can answer.
struct QuickCheck: Codable {
    enum Mark: String, Codable { case good, attention, bad, waiting }
    struct Line: Codable, Identifiable { let id: String, title: String; var detail: String; var mark: Mark }
    struct Action: Identifiable { let id: String, title: String, how: String, problem: String, covers: [String]; var safety = false }
    enum Advice: String { case reading = "Connect the new iPhone", running = "Not finished yet", recheck = "Check this first", sendBack = "Return it", keep = "Keep it"
        func title(used: Bool) -> String { guard used else { return rawValue }; return switch self { case .reading: "Connect the iPhone"; case .sendBack: "Do not buy it"; case .keep: "Good to buy"; default: rawValue } }
    }
    struct Verdict { let advice: Advice; let reasons: [String] }

    var phone: String
    var model: String
    var started = Date()
    var lines: [String: Line] = [:]
    /// Every answer is kept in order, so one slip can be retried but a repeated problem counts.
    var answers: [String: [Bool]] = [:]
    var saved = false
    /// Nil or false for a new phone. A used phone is allowed an older battery, but must not be locked to someone else.
    var used: Bool?
    var isUsed: Bool { used == true }
    /// Results from the iPhone app, and when it finished.
    var phoneLines: [String: Line]?
    var phoneTime: Date?

    // MARK: Automatic

    static let order = ["NEW-BAT", "DEV-002", "SW-001", "SEC-001", "SW-002", "SW-003", "SW-006", "SW-009", "DEV-007", "CHG-001", "USB", "STO-001", "CEL-001", "SW-004", "DEV-001"]
    static let required: Set<String> = ["NEW-BAT", "SW-001", "SW-002"]
    private static let titles = ["DEV-002": "Sold as new", "SW-001": "Activated", "SW-002": "Not controlled by an organisation", "SW-003": "No hidden profiles", "SW-006": "Not jailbroken", "CHG-001": "Charges from the cable",
                                 "STO-001": "Storage size", "CEL-001": "Mobile modem responds", "SW-004": "No crash history", "DEV-001": "Hardware codes match",
                                 "SEC-001": "Activation Lock off", "SW-009": "A normal iOS release", "DEV-007": "Starts up normally"]

    /// FlynnTools' own limits. Apple publishes none for an unused phone, so a miss asks a question before it blames the battery.
    static func newBattery(_ s: Snapshot, used: Bool = false) -> Line {
        let title = used ? "Battery wear" : "Battery is new"
        guard let c = s.cycles else { return Line(id: "NEW-BAT", title: title, detail: "Waiting for the battery reading.", mark: .waiting) }
        let h = s.healthEstimate, text = "\(c) charge cycle\(c == 1 ? "" : "s")" + (h.map { String(format: ", about %.0f%% of design capacity", $0) } ?? "")
        if used {
            guard let h else { return Line(id: "NEW-BAT", title: title, detail: text + ". The capacity is not known yet.", mark: .waiting) }
            return Line(id: "NEW-BAT", title: title, detail: text + (h < 80 ? ". Below 80%, so take the price of a new battery off the offer." : "."), mark: h < 80 ? .attention : .good)
        }
        let mark: Mark = c > 50 || (h ?? 100) < 90 ? .bad : c > 10 || (h ?? 100) < 96 ? .attention : .good
        return Line(id: "NEW-BAT", title: title, detail: text + (mark == .good ? "." : mark == .bad ? ". That is a used battery, not a new one." : ". Higher wear than expected for an unused phone."), mark: mark)
    }

    @MainActor mutating func read(_ s: Snapshot, transport: String?) {
        guard s.phone == phone else { return }
        var fresh = [Self.newBattery(s, used: isUsed)]
        for (id, title) in Self.titles {
            guard let c = Registry.check(id) else { continue }
            let o = c.run(s), serious = (isUsed ? ["SW-002"] : ["DEV-002", "SW-002", "SW-006"]).contains(id)
            let mark: Mark = switch o.state { case .passed: .good; case .failed: .bad; case .investigate: serious ? .bad : .attention; case .minor, .manual: .attention; default: .waiting }
            let detail = id == "CHG-001" && mark == .waiting && s.external != true ? "Plug the phone into this Mac with its cable."
                : id == "SEC-001" && mark == .attention ? o.detected + " Fine on your own phone. Buying it? The seller must sign out of their Apple Account in Settings before you pay." : o.detected
            fresh.append(Line(id: id, title: isUsed && id == "DEV-002" ? "How Apple sold it" : title, detail: detail, mark: mark))
        }
        readPhone(s.companion)
        let usb = transport == "USB"
        fresh.append(Line(id: "USB", title: "Cable carries data", detail: usb ? "This Mac is talking to the phone over USB." : "Plug the phone into this Mac with its cable.", mark: usb ? .good : .waiting))
        for l in fresh {
            // Charging and USB only need to be seen working once; unplugging later does not undo that.
            if ["CHG-001", "USB"].contains(l.id), lines[l.id]?.mark == .good, l.mark == .waiting { continue }
            lines[l.id] = l
        }
    }
    private mutating func readPhone(_ c: JSON?) {
        // Results from long before this checkup say nothing about the phone today.
        guard let rows = c?["lines"]?.array, let at = (c?["finished"]?.string).flatMap({ ISO8601DateFormatter().date(from: $0) }), at > started.addingTimeInterval(-86400) else { return }
        phoneTime = at
        phoneLines = Dictionary(rows.compactMap { r -> (String, Line)? in
            guard let id = r["id"]?.string, let t = r["title"]?.string else { return nil }
            let mark: Mark = switch r["state"]?.string { case "Passed": .good; case "Problem": .attention; default: .waiting }
            return (id, Line(id: id, title: t, detail: r["detail"]?.string ?? "", mark: mark))
        }, uniquingKeysWith: { _, b in b })
    }
    var phoneOrdered: [Line] { (phoneLines ?? [:]).values.sorted { $0.title < $1.title } }
    /// True when the iPhone app measured everything an action would have asked about.
    func measured(_ id: String) -> Bool {
        guard let p = phoneLines else { return false }
        func good(_ ids: [String]) -> Bool { ids.allSatisfy { p[$0]?.mark == .good } }
        switch id {
        case "screen": return good(["touch", "pixels"])
        case "video": let cams = p.filter { $0.key.hasPrefix("cam-") }; return cams.count >= 2 && cams.values.allSatisfy { $0.mark == .good } && good(["sound"]) && p.contains { $0.key.hasPrefix("mic-") && $0.value.mark == .good }
        case "face": return good(["face"])
        default: return false }
    }
    func todo(_ spec: PhoneSpec?) -> [Action] { Self.actions(spec, used: isUsed).filter { !measured($0.id) } }
    var ordered: [Line] { Self.order.compactMap { lines[$0] } }

    // MARK: By hand

    static func actions(_ spec: PhoneSpec?, used: Bool = false) -> [Action] {
        let lenses = spec?.lensPrompt ?? "each zoom button"
        let buttons = (spec?.buttons ?? ["Volume up", "Volume down", "Side button"]).map { $0 == "Ring/Silent switch" ? "the Ring/Silent switch" : $0 }
        return (used ? [.init(id: "lock", title: "See it erased", how: "Ask the seller to erase it in front of you: Settings, General, Transfer or Reset iPhone, Erase All Content and Settings. Set it up as far as your own account, then reconnect it here.", problem: "It asks for someone else's account", covers: ["Activation Lock"], safety: true)] : []) + [
            .init(id: "look", title: "Look it over", how: "Tilt it under a light. Check the screen, back, camera glass and edges.", problem: "A crack, deep scratch, gap or bulge", covers: ["Screen glass", "Back glass", "Frame", "Swelling"], safety: true),
            .init(id: "buttons", title: "Press every button once", how: buttons.joined(separator: ", ") + ". Each one should click and do something.", problem: "A button is stuck, loose or does nothing", covers: ["Buttons"]),
            .init(id: "screen", title: "Drag an app around the screen", how: "Hold an app until it lifts, then drag it slowly over the whole screen without letting go. Watch for spots or lines.", problem: "It dropped the app, or I saw a spot or line", covers: ["Touch", "Pixels", "Haptics"]),
            .init(id: "video", title: "Film one short video, then play it", how: "Talk while you tap \(lenses). Take a selfie too. Play the video with the sound on.", problem: "Blur, spots, shaking, or bad sound", covers: ["Rear lenses", "Front camera", "Microphone", "Speakers"]),
            spec?.touchID == true ? .init(id: "face", title: "Lock it, then use your fingerprint", how: "Press the side button to lock it, then rest your finger on the \(spec?.fingerprintButton ?? "Home button"). It should unlock without the passcode.", problem: "Touch ID did not unlock it", covers: ["Touch ID"]) :
            .init(id: "face", title: "Lock it and look at it", how: "Press the side button, then look at the phone. It should unlock without the passcode.", problem: "Face ID did not unlock it", covers: ["Face ID"])]
    }
    static let notCovered = ["wireless charging", "phone calls", "Bluetooth", "NFC", "GPS", "compass"]

    mutating func answer(_ id: String, _ ok: Bool) { answers[id, default: []].append(ok); saved = false }
    mutating func undo(_ id: String) { answers[id] = nil; saved = false }

    // MARK: Advice

    func verdict(_ spec: PhoneSpec?) -> Verdict {
        let acts = todo(spec)
        func said(_ a: Action) -> [Bool] { answers[a.id] ?? [] }
        if let a = acts.first(where: { $0.safety && said($0).last == false }) { return Verdict(advice: .sendBack, reasons: [a.id == "lock" ? "\(a.problem). Only that person can unlock it, so it is useless to you." : "\(a.problem). If it is bulging, stop charging and using it."]) }
        var why = ordered.filter { $0.mark == .bad }.map { "\($0.title): \($0.detail)" }
        why += acts.filter { said($0).suffix(2) == [false, false] }.map { "\($0.problem), twice" }
        if !why.isEmpty { return Verdict(advice: .sendBack, reasons: why) }
        let again = acts.filter { said($0).last == false }.map { "\($0.title): try it once more. If it happens again, \(isUsed ? "do not buy it" : "return the phone")." }
        let ask = (ordered + phoneOrdered).filter { $0.mark == .attention }.map { "\($0.title): \($0.detail)" }
        let left = acts.filter { said($0).isEmpty }.count, unread = Self.required.filter { (lines[$0]?.mark ?? .waiting) == .waiting }.count
        if !again.isEmpty { return Verdict(advice: .recheck, reasons: again + ask) }
        if left + unread > 0 { return Verdict(advice: .running, reasons: [[left > 0 ? "\(left) quick action\(left == 1 ? "" : "s") left" : nil, unread > 0 ? "\(unread) reading\(unread == 1 ? "" : "s") still to come" : nil].compactMap { $0 }.joined(separator: ", ") + "."] + ask) }
        if !ask.isEmpty { return Verdict(advice: .recheck, reasons: ask) }
        let seen = ["bt": "Bluetooth", "gps": "GPS", "compass": "compass"].filter { phoneLines?[$0.key]?.mark == .good }.values
        let missed = (ordered + phoneOrdered).filter { $0.mark == .waiting }.map { $0.title.lowercased() } + Self.notCovered.filter { !seen.contains($0) }
        return Verdict(advice: .keep, reasons: ["Nothing wrong was found in what was checked.", "Not checked: " + missed.joined(separator: ", ") + "."])
    }

    /// Hand results in the same form as automatic ones, so they appear in History and Reports.
    func results(_ spec: PhoneSpec?) -> [CheckResult] {
        phoneOrdered.map { l in
            CheckResult(checkID: "PHONE-" + l.id, name: l.title, category: "Measured by the iPhone app", time: phoneTime ?? .now, outcome: Outcome(state: l.mark == .good ? .passed : l.mark == .attention ? .investigate : .notTested, detected: l.detail, evidence: ["Measured on the iPhone"], confidence: .moderate, next: l.mark == .good ? "No action needed." : "Run the check on the iPhone again."))
        } + todo(spec).map { a in
            let l = answers[a.id] ?? [], state: CheckState = l.isEmpty ? .notTested : l.last == false ? (a.safety || l.suffix(2) == [false, false] ? .failed : .investigate) : .passed
            return CheckResult(checkID: "NEW-" + a.id, name: a.title, category: isUsed ? "Used phone" : "New phone", time: .now, outcome: Outcome(state: state, detected: l.isEmpty ? "Not done." : l.last == true ? "You saw no problem." : a.problem + ".", evidence: ["Your own observation", "Covers: " + a.covers.joined(separator: ", ")], confidence: .moderate, next: l.last == false ? "Try it once more, then contact the seller." : "No action needed."))
        }
    }
}

@MainActor @Observable final class QuickCheckStore {
    private(set) var checks: [String: QuickCheck] = [:]
    private let file = FTPaths.support.appendingPathComponent("new-phone-checks.json")
    init() { if let d = try? Data(contentsOf: file), let v = try? JSONDecoder().decode([String: QuickCheck].self, from: d) { checks = v } }
    func begin(_ s: Snapshot) { guard let p = s.phone, checks[p] == nil else { return }; checks[p] = QuickCheck(phone: p, model: s.modelName ?? "iPhone") }
    func change(_ phone: String, _ f: (inout QuickCheck) -> Void) { guard var c = checks[phone] else { return }; f(&c); checks[phone] = c; save() }
    func restart(_ phone: String, _ s: Snapshot) { let u = checks[phone]?.used; checks[phone] = nil; begin(s); checks[phone]?.used = u; save() }
    private func save() { if let d = try? JSONEncoder().encode(checks) { try? d.write(to: file, options: [.atomic, .completeFileProtection]) } }
}
