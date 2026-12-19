import Foundation
import CryptoKit

/// The only code that contacts the internet. Every call starts from a button, or from the daily update check if you turn that on.
enum Online {
    static let repo = "YourGranpa849/FlynnTools"
    static func get(_ url: URL, limit: Int = 5_000_000) async throws -> Data {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20); r.setValue("FlynnTools", forHTTPHeaderField: "User-Agent")
        let (d, resp) = try await session.data(for: r)
        guard let h = resp as? HTTPURLResponse, h.statusCode == 200 else { throw OnlineError(message: (resp as? HTTPURLResponse)?.statusCode == 403 ? "GitHub is limiting requests from this network. Try again in an hour." : "The server did not answer properly. Try again later.") }
        guard d.count <= limit else { throw OnlineError(message: "The answer was larger than expected, so it was ignored.") }
        return d
    }
    static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.httpCookieStorage = nil; c.urlCache = nil; return URLSession(configuration: c) }()

    struct Signed: Identifiable, Equatable { let version: String, build: String, signed: Bool; var url: String? = nil; var sha1: String? = nil; var sha256: String? = nil; var bytes: Int? = nil; var id: String { build } }
    /// Which iOS versions Apple still lets this model install. Sends only the model code.
    static func firmware(_ productType: String) async throws -> [Signed] {
        guard productType.range(of: #"^iPhone\d{1,2},\d{1,2}$"#, options: .regularExpression) != nil, let u = URL(string: "https://api.ipsw.me/v4/device/\(productType)?type=ipsw") else { throw OnlineError(message: "That is not an iPhone model code.") }
        return try parseFirmware(await get(u))
    }
    static func parseFirmware(_ d: Data) throws -> [Signed] {
        guard let list = try JSONDecoder().decode(JSON.self, from: d)["firmwares"]?.array else { throw OnlineError(message: "The list of iOS versions could not be read.") }
        return list.compactMap { f in guard let v = f["version"]?.string, let b = f["buildid"]?.string else { return nil }; return Signed(version: v, build: b, signed: f["signed"]?.bool ?? false, url: f["url"]?.string, sha1: f["sha1sum"]?.string, sha256: f["sha256sum"]?.string, bytes: f["filesize"]?.int) }.sorted { Version($0.version) > Version($1.version) }
    }
}
struct OnlineError: LocalizedError { let message: String; var errorDescription: String? { message } }

/// A published version of FlynnTools.
struct AppRelease: Equatable {
    let version: String, notes: String, page: URL, image: URL, checksum: URL, signature: URL?
    let size: Int

    static func parse(_ d: Data) throws -> AppRelease {
        let j = try JSONDecoder().decode(JSON.self, from: d)
        guard let tag = j["tag_name"]?.string, tag.range(of: #"^v\d+(\.\d+){1,3}$"#, options: .regularExpression) != nil, let page = j["html_url"]?.string.flatMap(safe) else { throw OnlineError(message: "The newest release could not be read.") }
        let v = String(tag.dropFirst()), name = "FlynnTools-\(v).dmg", files = j["assets"]?.array ?? []
        func file(_ n: String) -> (URL, Int)? { files.first { $0["name"]?.string == n }.flatMap { f in f["browser_download_url"]?.string.flatMap(safe).map { ($0, f["size"]?.int ?? 0) } } }
        guard let image = file(name), let sum = file(name + ".sha256") else { throw OnlineError(message: "The newest release has no download yet. Try again in a few minutes.") }
        return .init(version: v, notes: j["body"]?.string ?? "", page: page, image: image.0, checksum: sum.0, signature: file(name + ".sig")?.0, size: image.1)
    }
    /// Only this project's own pages on GitHub.
    static func safe(_ s: String) -> URL? { s.hasPrefix("https://github.com/\(Online.repo)/") ? URL(string: s) : nil }
    /// A download is stopped once it passes the size GitHub lists for it, and never goes over 4 GB.
    var mostBytes: Int64 { min(Int64(max(size, 1)) + 1_000_000, 4_000_000_000) }
    func isNewer(than v: String) -> Bool { Version(version) > Version(v) }
}

/// Decides whether a download may replace the app.
enum UpdateCheck {
    /// The public half of the release key. The private half is kept off GitHub, so a stolen GitHub account cannot push an update.
    static let publicKey = "5Y86U8kZjR8Q7cS80YJlhhl3M8ZLiF+bsnSn1cPIzrY="
    /// The version is part of what is signed, so an old release cannot be passed off as a new one.
    static func message(version: String, sha256: String) -> Data { Data("FlynnTools \(version) \(sha256)".utf8) }
    static func hash(_ file: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: file); defer { try? h.close() }
        var s = SHA256(); while let d = try h.read(upToCount: 1 << 20), !d.isEmpty { s.update(data: d) }
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }
    /// Nil when everything agrees, otherwise the reason to refuse.
    static func problem(version: String, sha256: String, checksumFile: String, signature: String?, key: String = publicKey) -> String? {
        guard let listed = checksumFile.split(whereSeparator: \.isWhitespace).first, listed.lowercased() == sha256 else { return "The download does not match its checksum. It may be damaged. Nothing was changed." }
        guard let signature else { return "This release is not signed, so FlynnTools will not install it by itself. You can download it from GitHub instead." }
        guard let k = Data(base64Encoded: key).flatMap({ try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }), let s = Data(base64Encoded: signature.trimmingCharacters(in: .whitespacesAndNewlines)),
              k.isValidSignature(s, for: message(version: version, sha256: sha256)) else { return "The signature on this download is wrong. Do not open it. Nothing was changed." }
        return nil
    }
}
