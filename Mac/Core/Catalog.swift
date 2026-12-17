import Foundation

/// Published facts per model. Only values with a source are listed; unknown models still work.
struct PhoneSpec: Identifiable {
    var id: String { name }
    let name: String
    let identifiers: [String]
    let chip: String
    let display: String
    let sizeMM: String?
    let rearCameras: [String]
    let front: String
    let buttons: [String]
    /// Apple's published battery design goal: share of capacity kept after this many cycles.
    let ratedCycles: Int?
    let sources: [String]
    /// False for models FlynnTools only knows by name and buttons.
    var detailed = true
    var touchID = false

    static let all: [PhoneSpec] = [
        .init(name: "iPhone 15", identifiers: ["iPhone15,4"], chip: "A16 Bionic", display: "6.1-inch OLED, 2556 × 1179, 60 Hz", sizeMM: "147.6 × 71.6 × 7.80",
              rearCameras: ["48 MP Main, 26 mm, ƒ/1.6", "12 MP Ultra Wide, 13 mm, ƒ/2.4", "2× crop from the Main sensor (not a separate camera)"], front: "12 MP TrueDepth, ƒ/1.9",
              buttons: ["Ring/Silent switch", "Volume up", "Volume down", "Side button"], ratedCycles: 1000, sources: ["support.apple.com/111831", "apple.com/batteries/service-and-recycling"]),
        .init(name: "iPhone 17", identifiers: ["iPhone18,3"], chip: "A19", display: "6.3-inch OLED, up to 120 Hz", sizeMM: nil,
              rearCameras: ["48 MP Main, 26 mm, ƒ/1.6", "48 MP Ultra Wide, 13 mm", "2× crop from the Main sensor (not a separate camera)"], front: "18 MP Center Stage, ƒ/1.9",
              buttons: ["Action button", "Volume up", "Volume down", "Side button", "Camera Control"], ratedCycles: 1000, sources: ["apple.com/iphone-17/specs"]),
        .init(name: "iPhone 18 Pro", identifiers: ["iPhone19,2"], chip: "A20 Pro", display: "6.3-inch OLED", sizeMM: nil,
              rearCameras: ["48 MP Main, 24 mm, variable aperture ƒ/1.48 to ƒ/4.0", "48 MP Ultra Wide", "48 MP Telephoto, 4×"], front: "18 MP",
              buttons: ["Action button", "Volume up", "Volume down", "Side button", "Camera Control"], ratedCycles: 1000, sources: ["gsmarena.com (third party)", "Reports of iFixit's September 2026 teardown"]),
    ]
    static func find(_ productType: String?) -> PhoneSpec? {
        guard let p = productType else { return nil }
        if let s = all.first(where: { $0.identifiers.contains(p) }) { return s }
        guard let m = PhoneModel.find(p), let b = buttons(m.name) else { return nil }
        return PhoneSpec(name: m.name, identifiers: [p], chip: "Not listed", display: "Not listed", sizeMM: nil, rearCameras: [], front: "Not listed", buttons: b, ratedCycles: m.ratedCycles, sources: [], detailed: false, touchID: b.contains("Home button") || m.name == "iPhone Duo")
    }
    /// Where the fingerprint reader is, on models that have one.
    var fingerprintButton: String { buttons.contains("Home button") ? "Home button" : "side button" }
    /// From support.apple.com/en-us/105103. Nil when they are not known, so nobody is asked to press one that does not exist.
    static func buttons(_ name: String) -> [String]? {
        let top = ["Volume up", "Volume down", "Side button"]
        if name.hasPrefix("iPhone 8") || name.hasPrefix("iPhone SE") { return ["Ring/Silent switch"] + top + ["Home button"] }
        if ["iPhone 15 Pro", "iPhone 15 Pro Max", "iPhone 16e", "iPhone 17e"].contains(name) { return ["Action button"] + top }
        if ["iPhone X", "iPhone 11", "iPhone 12", "iPhone 13", "iPhone 14", "iPhone 15"].contains(where: name.hasPrefix) { return ["Ring/Silent switch"] + top }
        if name == "iPhone Air" || ["iPhone 16", "iPhone 17", "iPhone 18"].contains(where: name.hasPrefix) { return ["Action button"] + top + ["Camera Control"] }
        if name == "iPhone Duo" { return top + ["Camera Control"] }
        return nil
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
