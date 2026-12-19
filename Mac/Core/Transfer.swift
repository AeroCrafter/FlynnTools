import Foundation
import AppKit
import ImageIO
import Observation

/// Browses the phone's media area and copies files to the Mac. Nothing on the phone is changed.
@MainActor @Observable final class FilesStore {
    struct Entry: Identifiable, Hashable { var id: String { name }; let name: String, folder: Bool, size: Int, time: Date? }
    private(set) var path = "/"
    private(set) var entries: [Entry] = []
    private(set) var loading = false
    private(set) var note: String?
    private(set) var copying: String?
    @ObservationIgnored private let bridge = DeviceBridge()

    func open(_ p: String, device: String?) async {
        guard let device, !loading else { return }
        loading = true; note = nil; defer { loading = false }
        do {
            let r = try await bridge.send("files_list", device: device, args: ["path": .string(p)], timeout: 60)
            path = r.data["path"]?.string ?? p
            entries = (r.data["entries"]?.array ?? []).compactMap { e in
                guard let n = e["name"]?.string else { return nil }
                return Entry(name: n, folder: e["folder"]?.bool ?? false, size: e["size"]?.int ?? 0, time: e["time"]?.double.map { Date(timeIntervalSince1970: $0) })
            }.sorted { $0.folder != $1.folder ? $0.folder : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if r.data["truncated"]?.bool == true { note = "This folder holds more than 3,000 items. The first 3,000 are shown." }
        } catch { note = error.localizedDescription }
    }
    var parent: String? { path == "/" ? nil : "/" + path.split(separator: "/").dropLast().joined(separator: "/") }
    func child(_ e: Entry) -> String { (path == "/" ? "" : path) + "/" + e.name }

    func copy(_ e: Entry, to folder: URL, device: String?) async {
        guard let device, copying == nil else { return }
        copying = e.name; defer { copying = nil }
        do {
            let r = try await bridge.send("files_copy", device: device, args: ["path": .string(child(e)), "to": .string(folder.appendingPathComponent(e.name).path)], timeout: 1800)
            note = "Copied \(e.name), \(Snapshot.gb(r.data["bytes"]?.double ?? 0))."
        } catch { note = error.localizedDescription }
    }
}

/// Makes local backups and lists the ones already on this Mac.
@MainActor @Observable final class BackupStore {
    struct Saved: Identifiable, Hashable {
        let id: URL
        let name: String?, model: String?, ios: String?, date: Date?, encrypted: Bool?, bytes: Int?
    }
    private(set) var running = false
    private(set) var percent = 0.0
    private(set) var seconds: Double?
    private(set) var note: String?
    private(set) var saved: [Saved] = []
    private(set) var finderNote: String?
    @ObservationIgnored private let bridge = DeviceBridge()

    /// FlynnTools' own folder, used unless another is chosen.
    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("FlynnTools Backups", isDirectory: true)
    }
    /// Where Finder keeps backups. macOS protects it, so reading it needs Full Disk Access.
    static let finder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true)

    func start(device: String?, into folder: URL) async {
        guard let device, !running else { return }
        note = nil; percent = 0; seconds = nil
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            _ = try await bridge.send("backup_start", device: device, args: ["to": .string(folder.path)], timeout: 60)
            running = true
            while running {
                try? await Task.sleep(for: .seconds(1))
                guard let r = try? await bridge.send("backup_progress", timeout: 20) else { continue }
                percent = r.data["percent"]?.double ?? percent; seconds = r.data["seconds"]?.double
                if r.data["running"]?.bool != true {
                    running = false
                    note = r.data["error"]?.string.map { "The backup stopped: \($0)" } ?? (r.data["done"]?.bool == true ? "Backup finished." : "The backup stopped.")
                }
            }
            scan()
        } catch { running = false; note = error.localizedDescription }
    }
    func cancel() async { _ = try? await bridge.send("backup_cancel", timeout: 20) }

    /// Reads each backup's Info.plist. Only the fields shown here are read.
    func scan() {
        var out: [Saved] = []
        for root in [Self.folder, Self.finder] {
            guard let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
                if root == Self.finder, FileManager.default.fileExists(atPath: root.path) { finderNote = "Finder's backups are protected by macOS. To list them here, allow FlynnTools in System Settings, Privacy & Security, Full Disk Access." }
                continue
            }
            if root == Self.finder { finderNote = nil }
            for u in items { if let s = Self.read(u) { out.append(s) } }
        }
        saved = out.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
    nonisolated static func read(_ u: URL) -> Saved? {
        guard let d = try? Data(contentsOf: u.appendingPathComponent("Info.plist")),
              let p = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] else { return nil }
        let m = (try? Data(contentsOf: u.appendingPathComponent("Manifest.plist"))).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
        let size = (try? FileManager.default.subpathsOfDirectory(atPath: u.path))?.count
        return Saved(id: u, name: p["Device Name"] as? String, model: (p["Product Type"] as? String).flatMap { PhoneSpec.find($0)?.name } ?? p["Product Name"] as? String,
                     ios: p["Product Version"] as? String, date: p["Last Backup Date"] as? Date, encrypted: m?["IsEncrypted"] as? Bool, bytes: size)
    }
}

/// The Home Screen as the owner arranged it, with app icons. Read-only. Icons are kept on this Mac so they load once.
@MainActor @Observable final class HomeScreenStore {
    enum Item: Hashable {
        case app(String, String?), folder(String, [Item]), widget([String], String?), clip(String)
        var bundles: [String] { switch self { case .app(let b, _): [b]; case .folder(_, let a): a.flatMap(\.bundles); case .widget(let w, _): w; case .clip: [] } }
        static func from(_ j: JSON) -> Item? {
            if let b = j["app"]?.string { return .app(b, j["name"]?.string) }
            if let f = j["folder"]?.string { return .folder(f, (j["apps"]?.array ?? []).compactMap(from)) }
            if let w = j["widget"]?.array { return .widget(w.compactMap(\.string), j["size"]?.string) }
            if let c = j["clip"]?.string { return .clip(c) }
            return nil
        }
    }
    private(set) var dock: [Item] = []
    private(set) var pages: [[Item]] = []
    private(set) var columns = 4
    private(set) var phone: String?
    private(set) var loading = false
    private(set) var note: String?
    private(set) var icons: [String: NSImage] = [:]
    @ObservationIgnored private let bridge = DeviceBridge()
    static var folder: URL { FTPaths.support.appendingPathComponent("icons", isDirectory: true) }

    func load(device: String?) async {
        guard let device, !loading else { return }
        loading = true; note = nil; defer { loading = false }
        do {
            let r = try await bridge.send("home_screen", device: device, timeout: 60)
            dock = (r.data["dock"]?.array ?? []).compactMap(Item.from)
            pages = (r.data["pages"]?.array ?? []).map { ($0.array ?? []).compactMap(Item.from) }.filter { !$0.isEmpty }
            columns = r.data["columns"]?.int ?? 4; phone = device
            await fetchIcons(Array(Set((dock + pages.flatMap { $0 }).flatMap(\.bundles))), device: device)
        } catch { note = error.localizedDescription }
    }
    /// Icons from this Mac's cache, and the rest from the phone, 20 at a time.
    func fetchIcons(_ bundles: [String], device: String?) async {
        guard let device else { return }
        var missing: [String] = []
        for b in bundles where icons[b] == nil {
            let u = Self.folder.appendingPathComponent(Self.file(b))
            if let d = try? Data(contentsOf: u), Self.whole(d), let i = NSImage(data: d) { icons[b] = i } else { try? FileManager.default.removeItem(at: u); missing.append(b) }
        }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        for start in stride(from: 0, to: missing.count, by: 20) {
            let part = Array(missing[start..<min(start + 20, missing.count)])
            // A failed batch means the phone has gone or stopped answering: stop rather than wait out every batch.
            guard let r = try? await bridge.send("app_icons", device: device, args: ["bundles": .array(part.map { .string($0) })], timeout: 60) else { return }
            guard case .object(let got)? = r.data["icons"] else { continue }
            for (b, v) in got {
                guard let s = v.string, let d = Data(base64Encoded: s), Self.whole(d), let i = NSImage(data: d) else { continue }
                icons[b] = i; try? d.write(to: Self.folder.appendingPathComponent(Self.file(b)), options: .atomic)
            }
        }
    }
    private nonisolated static let crc: [UInt32] = (0..<256).map { (0..<8).reduce(UInt32($0)) { c, _ in c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 } }
    /// True only for an undamaged PNG that decodes in full. ImageIO alone accepts some damaged ones and draws noise, so each block's own checksum is tested first.
    nonisolated static func whole(_ data: Data) -> Bool {
        let d = [UInt8](data), word = { (i: Int) in d[i..<i + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }
        guard d.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { return false }
        var i = 8, ended = false
        while !ended {
            guard i + 12 <= d.count else { return false }
            let n = Int(word(i)); guard n <= d.count - i - 12 else { return false }
            guard d[(i + 4)..<(i + 8 + n)].reduce(UInt32.max, { crc[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }) ^ .max == word(i + 8 + n) else { return false }
            ended = d[(i + 4)..<(i + 8)].elementsEqual("IEND".utf8); i += n + 12
        }
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0, CGImageSourceGetStatusAtIndex(src, 0) == .statusComplete,
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil), img.width > 0 else { return false }
        // Decoding forces ImageIO to read every row, which is where a truncated file fails.
        guard let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        return CGImageSourceGetStatus(src) == .statusComplete
    }
    /// Bundle IDs are reverse-DNS names, but a file name must never climb out of the folder.
    nonisolated static func file(_ bundle: String) -> String { bundle.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" ? String($0) : "_" }.joined().replacingOccurrences(of: "..", with: "_") + ".png" }
}
