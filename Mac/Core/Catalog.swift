import Foundation

/// Published facts per model, from Apple's own specification pages. The list itself is in Specs.swift.
struct PhoneSpec: Identifiable, Hashable {
    var id: String { name }
    let name: String, year: Int, chip: String
    let display: String
    /// Lit area in mm, width then height. The outer screen on a folding phone.
    let screen: [Double]
    let inches: Double, oled: Bool
    /// Size in mm, closed if it folds.
    let w: Double, h: Double, d: Double
    let grams: Int
    let rear: [String], front: String
    let buttons: [String], colours: [String], storage: [String]
    let water: String?, port: String, sim: String, wireless: String?
    /// Minutes to 50% with a fast charger, and hours of video, as Apple states them.
    let fast: Int?, video: Int?
    let lidar: Bool, jack: Bool, touchID: Bool, folds: Bool
    let source: String

    var rearCameras: [String] { rear }
    var sources: [String] { [source, "apple.com/batteries/service-and-recycling"] }
    var identifiers: [String] { var seen = Set<String>(); return PhoneModel.all.filter { $0.name == name && seen.insert($0.productType).inserted }.map(\.productType) }
    /// Apple's published battery design goal: 80% of capacity kept after this many cycles.
    var ratedCycles: Int { PhoneModel.all.first { $0.name == name }?.ratedCycles ?? 500 }
    var size: String { String(format: "%g × %g × %g mm", h, w, d) }
    var hasFaceID: Bool { !touchID }
    var magsafe: Bool { wireless?.hasPrefix("MagSafe") == true }

    static func find(_ productType: String?) -> PhoneSpec? { PhoneModel.find(productType).flatMap { m in named(m.name) } }
    static func named(_ name: String?) -> PhoneSpec? { all.first { $0.name == name } }
    /// Where the fingerprint reader is, on models that have one.
    var fingerprintButton: String { buttons.contains("Home button") ? "Home button" : "side button" }

    /// Which zoom buttons to try, so every real lens gets used.
    var lensPrompt: String {
        guard rear.contains(where: { !$0.contains("Main") }) else { return "the screen to focus" }
        let tele = rear.first { $0.contains("Telephoto") }, zoom = tele?.split(separator: "(").last?.split(separator: "×").first.flatMap { Int($0) }.map { "\($0)×" }
        let all = [rear.contains { $0.contains("Ultra Wide") } ? "0.5×" : nil, "1×", tele == nil ? nil : zoom ?? "the zoom lens"].compactMap { $0 }
        return all.dropLast().joined(separator: ", ") + " and " + all.last!
    }

    /// One fact per row, in the same order for every model, so two models can be compared side by side.
    var facts: [(String, String)] {
        [("Released", String(year)), ("Chip", chip), ("Screen", display), ("Size", size), ("Weight", "\(grams) g"), ("Rear cameras", rear.joined(separator: "\n")), ("Front camera", front),
         ("Unlock", touchID ? "Touch ID, \(fingerprintButton)" : "Face ID"), ("Buttons", buttons.joined(separator: ", ")), ("Port", port + (jack ? ", headphone jack" : "")), ("SIM", sim), ("Wireless charging", wireless ?? "No"),
         ("Fast charging", fast.map { "50% in about \($0) minutes" } ?? "Not stated"), ("Video playback", video.map { "Up to \($0) hours" } ?? "Not stated"), ("Water resistance", water ?? "None"), ("LiDAR", lidar ? "Yes" : "No"),
         ("Storage", storage.joined(separator: ", ")), ("Colours", colours.joined(separator: ", ")), ("Battery design goal", "80% after \(ratedCycles.formatted()) cycles")]
    }
}

/// Codes and sizes read from a real phone. Add a model only from a `flynn report` made on one.
struct DeviceReference {
    let productType: String, board: String, platform: String
    /// Design capacity the battery gauge reports, in mAh.
    let designCapacity: Double?
    let source: String
    static let all: [DeviceReference] = [
        .init(productType: "iPhone15,4", board: "D37AP", platform: "t8120", designCapacity: 3329, source: "iPhone 15, 128 GB, iOS 27.2.1, December 2026"),
    ]
    static func find(_ p: String?) -> DeviceReference? { p.flatMap { p in all.first { $0.productType == p } } }
}
