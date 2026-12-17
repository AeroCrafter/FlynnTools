import Foundation

/// An SHSH blob file found on the Mac. SHSH blobs are Apple's signed approval for one iOS version on
/// one specific device; people save them in case they ever want to reinstall that version.
struct SavedBlob: Identifiable {
    let id: String              // the file's path
    let url: URL
    let ecid: String?           // from the file name
    let model: String?          // product type, e.g. iPhone15,4
    let modelName: String?      // friendly name
    let version: String?
    let build: String?
    let hasTicket: Bool         // the file really contains a signing ticket
    let bytes: Int

    var title: String { [modelName ?? model, version].compactMap { $0 }.joined(separator: " · ") }
}

enum BlobFile {
    /// blobsaver / tsschecker name their files like
    /// `<ecid>_<model>_<board>_<version>-<build>[_<apnonce>].shsh2`.
    private static let named = try! NSRegularExpression(pattern:
        #"^([0-9a-fA-F]+)_(iPhone[0-9]+,[0-9]+)_[A-Za-z0-9]+_([0-9.]+)-([0-9A-Za-z]+)"#)

    static func parse(_ url: URL) -> SavedBlob? {
        let ext = url.pathExtension.lowercased()
        guard ["shsh", "shsh2", "shsh3"].contains(ext) else { return nil }
        guard let data = try? Data(contentsOf: url), data.count < 2_000_000 else { return nil }
        let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        let hasTicket = plist?["ApImg4Ticket"] != nil || plist?["APTicket"] != nil
        // The file must at least look like a blob: a ticket inside, or a matching name.
        let name = url.deletingPathExtension().lastPathComponent
        let m = named.firstMatch(in: name, range: NSRange(name.startIndex..., in: name))
        func group(_ i: Int) -> String? { m.flatMap { Range($0.range(at: i), in: name).map { String(name[$0]) } } }
        guard hasTicket || m != nil else { return nil }
        let model = group(2)
        return SavedBlob(id: url.path, url: url, ecid: group(1).map { "0x" + $0.lowercased() }, model: model,
                         modelName: model.flatMap { PhoneModel.find($0)?.name }, version: group(3), build: group(4),
                         hasTicket: hasTicket, bytes: data.count)
    }

    /// Folders worth looking in: the ones the user picks, plus blobsaver's usual home.
    static var defaultFolders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [home.appendingPathComponent("Library/Application Support/blobsaver"),
                home.appendingPathComponent("Downloads")].filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func scan(_ folders: [URL], limit: Int = 4000) -> [SavedBlob] {
        var out: [SavedBlob] = [], seen = Set<String>(), looked = 0
        let fm = FileManager.default
        for folder in folders {
            guard let walk = fm.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in walk {
                looked += 1; if looked > limit { break }
                guard seen.insert(url.path).inserted, let b = parse(url) else { continue }
                out.append(b)
            }
        }
        return out.sorted { ($0.modelName ?? "", $0.version ?? "") > ($1.modelName ?? "", $1.version ?? "") }
    }
}

/// An honest answer to "can I downgrade this iPhone?". For almost every phone in use today the
/// answer is no, and FlynnTools says so plainly instead of offering a button that cannot work.
enum Downgrade {
    struct Verdict {
        let canUseBlobs: Bool
        let headline: String
        let reasons: [String]
        let possible: [String]
    }

    /// The generation number from a chip name like "A16" or "A17 Pro".
    static func generation(_ chip: String) -> Int? {
        guard let r = chip.range(of: #"A(\d+)"#, options: .regularExpression) else { return nil }
        return Int(chip[r].dropFirst())
    }

    static func assess(_ spec: PhoneSpec?, signed: [Online.Signed], current: String?) -> Verdict {
        let signedList = signed.filter(\.signed).map(\.version)
        let canUpdate = signedList.contains { v in current.map { Version(v) > Version($0) } ?? false }
        var possible = [String]()
        if !signedList.isEmpty {
            possible.append("Reinstall or move to any version Apple still signs: \(signedList.joined(separator: ", ")).")
        }
        if canUpdate { possible.append("Update to the newest signed version without losing data.") }
        possible.append("Save SHSH blobs now, in case a future tool can ever use them for this model.")

        guard let gen = spec.flatMap({ generation($0.chip) }) else {
            return Verdict(canUseBlobs: false,
                headline: "FlynnTools can't tell this model's chip, so it can't judge a downgrade. Assume it is not possible.",
                reasons: ["Only a few old chips ever allowed a blob downgrade."], possible: possible)
        }
        if gen >= 12 {
            return Verdict(canUseBlobs: false,
                headline: "\(spec!.name) cannot be downgraded. Its chip (\(spec!.chip)) blocks it.",
                reasons: [
                    "From the A12 chip onward, the Secure Enclave and a per-restore check (the nonce) stop old, saved approvals from being reused.",
                    "No public tool can downgrade this model, with or without SHSH blobs.",
                    "Anything claiming to \"trick iOS into thinking it's an upgrade\" is defeating that protection. FlynnTools will not do that, and it would not work here anyway."],
                possible: possible)
        }
        return Verdict(canUseBlobs: true,
            headline: "\(spec!.name) is from the era (\(spec!.chip)) where a downgrade was sometimes possible — but it is specialist, risky work.",
            reasons: [
                "It needs matching SHSH blobs you saved while that version was signed, and specialist tools.",
                "It is often tethered (the phone needs a computer to boot) and can lose data.",
                "FlynnTools does not perform downgrades. It can save blobs and check what Apple signs."],
            possible: possible)
    }
}
