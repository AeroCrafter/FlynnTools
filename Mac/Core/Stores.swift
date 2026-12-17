import Foundation
import Observation

/// Looks for a newer FlynnTools and installs it when asked.
@MainActor @Observable final class UpdateStore {
    enum Phase: Equatable { case idle, checking, current, available(AppRelease), downloading(Double), installing, ready, failed(String) }
    private(set) var phase: Phase = .idle
    private(set) var release: AppRelease?
    private(set) var checked = UserDefaults.standard.object(forKey: "updateChecked") as? Date
    var daily = UserDefaults.standard.bool(forKey: "updateDaily") { didSet { UserDefaults.standard.set(daily, forKey: "updateDaily") } }
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    var busy: Bool { switch phase { case .checking, .downloading, .installing: true; default: false } }

    private var loop: Task<Void, Never>?
    /// Looks every hour whether a day has passed, because the app can stay open for weeks. Asks GitHub only if you turned the daily check on.
    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if self.daily, self.checked.map({ Date.now.timeIntervalSince($0) > 86400 }) ?? true, [.idle, .current].contains(self.phase) || self.failed { await self.check() }
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }
    private var failed: Bool { if case .failed = phase { true } else { false } }

    func check() async {
        guard !busy else { return }
        phase = .checking
        do {
            let r = try AppRelease.parse(await Online.get(URL(string: "https://api.github.com/repos/\(Online.repo)/releases/latest")!))
            checked = .now; UserDefaults.standard.set(checked, forKey: "updateChecked")
            release = r; phase = r.isNewer(than: Self.version) ? .available(r) : .current
        } catch { phase = .failed(error.localizedDescription) }
    }
    /// Downloads, checks and swaps. Called only from the Install button.
    func install(over app: URL) async {
        guard !busy, let r = release, r.isNewer(than: Self.version) else { return }
        if let why = Installer.blocked(app) { phase = .failed(why); return }
        phase = .downloading(0)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("FlynnTools-" + UUID().uuidString); defer { try? FileManager.default.removeItem(at: folder) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let sum = String(decoding: try await Online.get(r.checksum, limit: 10_000), as: UTF8.self)
            var sig: String?; if let s = r.signature { sig = String(decoding: try await Online.get(s, limit: 10_000), as: UTF8.self) }
            let dmg = folder.appendingPathComponent("update.dmg")
            let watch = TaskWatch(), total = Double(max(r.size, 1))
            let ticker = Task { while !Task.isCancelled { if let t = watch.task { phase = .downloading(min(1, Double(t.countOfBytesReceived) / total)); if t.countOfBytesReceived > 300_000_000 { t.cancel() } }; try? await Task.sleep(for: .milliseconds(200)) } }
            defer { ticker.cancel() }
            let (file, resp) = try await Online.session.download(from: r.image, delegate: watch); ticker.cancel()
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw OnlineError(message: "The download did not start. Try again later.") }
            try FileManager.default.moveItem(at: file, to: dmg)
            phase = .installing
            let version = r.version
            try await Task.detached {
                if let why = UpdateCheck.problem(version: version, sha256: try UpdateCheck.hash(dmg), checksumFile: sum, signature: sig) { throw OnlineError(message: why) }
                try Installer.install(dmg, version: version, over: app)
            }.value
            phase = .ready
        } catch { phase = .failed(error.localizedDescription) }
    }
}

/// Holds on to a running download so its progress can be shown.
private final class TaskWatch: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock(); private var held: URLSessionTask?
    var task: URLSessionTask? { lock.withLock { held } }
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { lock.withLock { held = task } }
}

/// Copies photos and videos to a folder. Uses its own helper, so live readings carry on during a long copy.
@MainActor @Observable final class MediaStore {
    private(set) var files: [MediaFile] = []
    private(set) var phone: String?
    private(set) var state = ""
    private(set) var working = false
    private(set) var done = 0
    private(set) var doneBytes = 0
    private(set) var total = 0
    private(set) var totalBytes = 0
    private(set) var failed: [String] = []
    private var stop = false
    @ObservationIgnored private let bridge = DeviceBridge()
    var bytes: Int { files.map(\.size).reduce(0, +) }

    func find(_ device: String?) async {
        guard !working, let device else { return }
        working = true; state = "Counting photos and videos. A full phone takes a few minutes."; files = []; failed = []; done = 0; total = 0; defer { working = false }
        do { let r = try await bridge.send("media_list", device: device, timeout: 900); guard r.device == device else { return }
            files = MediaFile.list(r.data); phone = device; state = files.isEmpty ? "No photos or videos are stored on this iPhone." : "" }
        catch { state = error.localizedDescription }
    }
    func copy(to folder: URL) async {
        guard !working, let phone else { return }
        let todo = MediaFile.remaining(files, in: folder); total = todo.count; totalBytes = todo.map(\.size).reduce(0, +); done = 0; doneBytes = 0; failed = []; stop = false
        guard !todo.isEmpty else { state = "Everything is already in that folder."; return }
        let room = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage).map(Int.init) ?? .max
        guard room > totalBytes + 500_000_000 else { state = "That disk has \(Snapshot.gb(Double(room))) free. The photos need \(Snapshot.gb(Double(totalBytes)))."; return }
        working = true; state = "Copying. Keep the iPhone unlocked and connected."
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Copying photos from an iPhone")
        defer { working = false; ProcessInfo.processInfo.endActivity(awake) }
        var misses = 0
        for f in todo {
            if stop { state = "Stopped. Copy to the same folder again to carry on."; return }
            guard let to = f.target(in: folder) else { done += 1; doneBytes += f.size; continue }
            do { _ = try await bridge.send("media_copy", device: phone, args: ["path": .string(f.path), "to": .string(to.path)], timeout: max(120, Double(f.size) / 400_000)); done += 1; doneBytes += f.size; misses = 0 }
            catch { if stop { state = "Stopped. Copy to the same folder again to carry on."; return }
                failed.append(f.relative); misses += 1
                if misses == 3 { state = "The iPhone stopped answering. Reconnect it and copy to the same folder to carry on."; return } }
        }
        state = failed.isEmpty ? "Finished. Every file arrived at its full size." : "\(failed.count) file\(failed.count == 1 ? "" : "s") could not be copied. Copy to the same folder again to retry only those."
    }
    func cancel() { stop = true; state = "Stopping after this file." }
}

struct LogLine: Identifiable, Equatable { let id: Int, time: String, process: String, level: String, text: String; var isError: Bool { level == "ERROR" || level == "FAULT" } }
/// Live system log. Kept in memory only.
@MainActor @Observable final class LogStore {
    private(set) var lines: [LogLine] = []
    private(set) var running = false
    private(set) var problem: String?
    private(set) var dropped = 0
    private var loop: Task<Void, Never>?
    private var ending: Task<Void, Never>?
    private var turn = 0
    private var count = 0
    @ObservationIgnored private let bridge = DeviceBridge()
    static let keep = 20_000
    func start(_ device: String?, debug: Bool = false) {
        guard !running, let device else { return }
        running = true; problem = nil; turn += 1; let mine = turn, before = ending
        loop = Task { [weak self] in
            // The last session has to be gone first, or its ending would stop this one.
            await before?.value
            while !Task.isCancelled, let self {
                do { self.add(try await self.bridge.send("log", device: device, args: ["debug": .bool(debug)], timeout: 20).data) } catch { if !Task.isCancelled { self.problem = error.localizedDescription }; break }
                try? await Task.sleep(for: .milliseconds(500))
            }
            if self?.turn == mine { self?.running = false }
        }
    }
    func add(_ j: JSON) {
        let new = (j["lines"]?.array ?? []).map { l in count += 1; return LogLine(id: count, time: l["time"]?.string ?? "", process: l["process"]?.string ?? "", level: l["level"]?.string ?? "", text: l["text"]?.string ?? "") }
        lines.append(contentsOf: new); if lines.count > Self.keep { dropped += lines.count - Self.keep; lines.removeFirst(lines.count - Self.keep) }
    }
    func stop() { loop?.cancel(); loop = nil; running = false; turn += 1; let b = bridge; ending = Task { await b.stop() } }
    func clear() { lines = []; dropped = 0 }
    func matching(_ q: String, errors: Bool) -> [LogLine] { lines.filter { (!errors || $0.isError) && (q.isEmpty || $0.process.localizedCaseInsensitiveContains(q) || $0.text.localizedCaseInsensitiveContains(q)) } }
}

/// Measured chargers, saved on this Mac.
@MainActor @Observable final class ChargerStore {
    private(set) var runs: [ChargerRun] = []
    private(set) var left: Int?
    private(set) var note: String?
    private let file = FTPaths.support.appendingPathComponent("chargers.json")
    init() { if let d = try? Data(contentsOf: file) { runs = (try? DeviceStore.decoder.decode([ChargerRun].self, from: d)) ?? [] } }
    private func save() { if let d = try? DeviceStore.encoder.encode(runs) { try? d.write(to: file, options: .atomic) } }
    func measure(_ name: String, _ device: DeviceStore) async {
        guard left == nil else { return }
        guard device.snap.external == true, let phone = device.snap.phone else { note = "Plug the charger in first. Measure over Wi-Fi, because the cable is busy with the charger."; return }
        let start = Date(), percent = device.snap.percent ?? 0; var watts: [Double] = [], last: Date?, drops = 0
        note = nil; device.fast = true; defer { left = nil; device.fast = false }
        for s in stride(from: 90, to: 0, by: -1) {
            left = s; try? await Task.sleep(for: .seconds(1))
            guard device.snap.phone == phone else { note = "The iPhone changed, so nothing was saved."; return }
            if device.snap.external == false { drops += 1; if drops > 10 { note = "The charger was unplugged, so nothing was saved."; return }; continue }
            guard let t = device.snap.batteryTime, t != last, t > start, let w = device.snap.battery?["power"]?["SystemPowerIn"]?.double, w > 0 else { continue }
            last = t; watts.append(w / 1000)
        }
        let a = device.snap.battery?["adapter"]
        guard let r = ChargerRun.make(name: name, phone: phone, start: start, watts: watts, agreed: a?["Watts"]?.double, kind: a?["Description"]?.string, percent: percent, celsius: device.snap.celsius, drops: drops) else { note = "The iPhone gave too few power readings to save a result."; return }
        runs.insert(r, at: 0); save()
    }
    func remove(_ r: ChargerRun) { runs.removeAll { $0 == r }; save() }
}

/// What was asked for on the Restart Reports, Jailbreak and Software pages. Cleared when another phone connects.
@MainActor @Observable final class LookupStore {
    private(set) var phone: String?
    private(set) var panics: [Panic]?
    private(set) var signs: JailbreakSigns?
    private(set) var firmware: (model: String, rows: [Online.Signed])?
    private(set) var busy: Set<String> = []
    private(set) var problem: [String: String] = [:]
    private func run(_ key: String, _ work: () async throws -> Void) async {
        guard !busy.contains(key) else { return }
        busy.insert(key); problem[key] = nil; defer { busy.remove(key) }
        do { try await work() } catch { problem[key] = error.localizedDescription }
    }
    func see(_ p: String?) { if p != nil, p != phone { phone = p; panics = nil; signs = nil } }
    func readPanics(_ d: DeviceStore) async { await run("panics") { let r = try await d.bridge.send("panics", device: d.snap.phone, timeout: 90); see(r.device); panics = (r.data["panics"]?.array ?? []).enumerated().map { Panic($1, $0) } } }
    func lookForJailbreak(_ d: DeviceStore) async { await run("signs") { let r = try await d.bridge.send("jailbreak_signs", device: d.snap.phone, timeout: 60); see(r.device); signs = JailbreakSigns(r.data) } }
    func askApple(_ productType: String) async { await run("firmware") { firmware = (productType, try await Online.firmware(productType)) } }
}
