import Foundation

/// Offline iPhone and iOS history from AppleDB (MIT licence), built by Tools/appledb.py.
/// AppleDB is community-maintained, so the app always names it as the source and never presents it as Apple's own figure.
enum AppleDB {
    struct Colour: Decodable, Hashable { let name: String; let hex: String? }
    struct Device: Decodable {
        let name: String?, soc: String?, board: String?, cpid: String?, bdid: String?
        let models: [String]?, announced: String?, released: String?, discontinued: String?
        let colours: [Colour]?
        let info: [[String: JSON]]?
        /// One block of facts, such as "Cores" or "Connectivity", without its type label.
        func block(_ type: String) -> [String: JSON]? { info?.first { $0["type"]?.string == type }?.filter { $0.key != "type" } }
    }
    struct Release: Decodable, Identifiable, Hashable {
        let version: String, build: String
        let released: String?
        let beta: Bool?, rsr: Bool?
        let devices: [String]
        let baseband: [String: String]?
        let notes: String?, security: String?
        var id: String { build }
        var isBeta: Bool { beta == true }
        var date: Date? { released.flatMap(AppleDB.day) }
        static func == (a: Release, b: Release) -> Bool { a.build == b.build }
        func hash(into h: inout Hasher) { h.combine(build) }
    }
    struct File: Decodable { let source: String; let commit: String?; let devices: [String: Device]; let releases: [Release] }

    static let data: File? = {
        let places = [Bundle.main.url(forResource: "appledb-iphone", withExtension: "json", subdirectory: "Data"),
                      Bundle.main.url(forResource: "appledb-iphone", withExtension: "json"),
                      URL(fileURLWithPath: "Mac/Resources/Data/appledb-iphone.json")].compactMap { $0 }
        for u in places { if let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(File.self, from: d) { return f } }
        return nil
    }()

    static func device(_ productType: String?) -> Device? { productType.flatMap { data?.devices[$0] } }
    /// Every release for this model, newest first. Betas only when asked for.
    static func releases(_ productType: String?, betas: Bool = false) -> [Release] {
        guard let p = productType, let all = data?.releases else { return [] }
        return all.filter { $0.devices.contains(p) && (betas || !$0.isBeta) }.sorted { Version($0.version) == Version($1.version) ? $0.build > $1.build : Version($0.version) > Version($1.version) }
    }
    /// The newest public release this model can run.
    static func latest(_ productType: String?) -> Release? { releases(productType).first }
    /// The first and last iOS versions this model was offered.
    static func range(_ productType: String?) -> (first: String, last: String)? {
        let r = releases(productType); guard let f = r.last, let l = r.first else { return nil }
        return (f.version, l.version)
    }
    /// The modem firmware this model's iOS build normally carries.
    static func baseband(_ productType: String?, build: String?) -> String? {
        guard let p = productType, let b = build else { return nil }
        return data?.releases.first { $0.build == b }?.baseband?[p]
    }
    static let dayFormat: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); return f }()
    static func day(_ s: String) -> Date? { dayFormat.date(from: String(s.prefix(10))) }
}
