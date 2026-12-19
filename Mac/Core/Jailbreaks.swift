import Foundation

/// One public iOS release and the iPhones it was made for.
struct IOSRelease: Identifiable {
    let version: String, date: String?, phones: String
    var id: String { version }
    func runs(on productType: String) -> Bool { phones.split(separator: " ").contains { "iPhone" + $0 == productType } }
    /// Newest first.
    static func list(for productTypes: [String]) -> [IOSRelease] { all.filter { r in productTypes.contains { r.runs(on: $0) } } }
    static func newest(for productTypes: [String]) -> IOSRelease? { list(for: productTypes).max { Version($0.version) < Version($1.version) } }
}

/// Compares "18.7.10" and "18.7.9" as numbers, not as text.
struct Version: Comparable {
    let parts: [Int]
    init(_ s: String) { var p = s.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }; while p.last == 0 { p.removeLast() }; parts = p }
    static func == (a: Version, b: Version) -> Bool { a.parts == b.parts }
    static func < (a: Version, b: Version) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// A public jailbreak tool. FlynnTools describes these and links to their own sites. It does not contain, download or run any of them.
struct Jailbreak: Identifiable {
    struct Fit { let phones: String, systems: String }
    let name: String, version: String?, kind: String, site: String, notes: String
    let fits: [Fit]
    var id: String { name }
    func supports(_ productType: String, _ system: String) -> Bool {
        fits.contains { f in f.phones.split(separator: " ").contains { "iPhone" + $0 == productType } && f.systems.split(separator: " ").contains(Substring(system)) }
    }
    static func tools(_ productType: String, _ system: String) -> [Jailbreak] { all.filter { $0.supports(productType, system) } }
    static func versions(for productType: String) -> [String] {
        Set(all.flatMap { t in t.fits.filter { $0.phones.split(separator: " ").contains { "iPhone" + $0 == productType } }.flatMap { $0.systems.split(separator: " ").map(String.init) } }).sorted { Version($0) > Version($1) }
    }
    /// What the kind means day to day.
    static func explain(_ kind: String) -> String {
        switch kind.lowercased() {
        case "untethered": "Stays jailbroken after every restart."
        case "semi-untethered": "A restart turns it off. You turn it back on from an app on the phone."
        case "semi-tethered": "A restart turns it off. You need a computer and a cable to turn it back on. The phone still works without it."
        case "tethered": "The phone will not start at all without a computer."
        default: "AppleDB does not say how it behaves after a restart." }
    }

    enum Answer { case possible([Jailbreak]), none(newestWithTool: String?) }
    static func answer(_ productType: String, _ system: String) -> Answer {
        let t = tools(productType, system); if !t.isEmpty { return .possible(t) }
        return .none(newestWithTool: versions(for: productType).first)
    }
    /// What is lost or at risk on this particular phone.
    static func costs(_ spec: PhoneSpec, _ tools: [Jailbreak]) -> [String] {
        var out: [String] = []
        if spec.chip.contains("A11"), tools.contains(where: { $0.name == "palera1n" || $0.name == "checkra1n" }) { out.append("With palera1n, and with checkra1n on iOS 14, a phone with the A11 chip loses its passcode, \(spec.hasFaceID ? "Face ID" : "Touch ID") and Apple Pay while jailbroken. On iOS 16 and later, palera1n also needs a phone that has had no passcode since it was last restored.") }
        return out + ["Many banking, payment and game apps refuse to open on a jailbroken phone.",
                      "It removes protections that stop one app from reading another's data. A bad tweak or source can read everything on the phone.",
                      "Apple can refuse service while the phone is jailbroken.",
                      "Updating iOS removes the jailbreak, and often you cannot go back to the older version.",
                      "A failed attempt can leave the phone needing a restore, which erases it. Back up first."]
    }
}

/// Signs that a phone is or was jailbroken, for anyone buying one used.
struct JailbreakSigns: Equatable {
    var apps: [String], extraFileAccess: Bool
    init(_ j: JSON) { apps = (j["apps"]?.array ?? []).compactMap(\.string); extraFileAccess = j["afc2"]?.bool ?? false }
    var found: Bool { !apps.isEmpty || extraFileAccess }
    /// How many signs the helper reported, or nil when it has not answered yet.
    static func count(_ j: JSON?) -> Int? { j.flatMap { $0["apps"]?.array != nil ? JailbreakSigns($0) : nil }.map { $0.apps.count + ($0.extraFileAccess ? 1 : 0) } }
    var summary: String {
        found ? "Found " + ((apps.isEmpty ? [] : [apps.joined(separator: ", ")]) + (extraFileAccess ? ["full file access over the cable, which normal iPhones never allow"] : [])).joined(separator: ", and ") + "."
              : "No jailbreak apps or file access found. A careful seller can hide these, so this is not proof. Restoring the phone in Finder removes any jailbreak."
    }
}
