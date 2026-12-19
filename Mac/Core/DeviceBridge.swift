import Foundation

/// JSON value from the helper. Missing keys stay missing.
enum JSON: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), array([JSON]), object([String: JSON]), null
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSON].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSON].self)) }
    }
    func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    subscript(_ k: String) -> JSON? { if case .object(let o) = self { return o[k] == .null ? nil : o[k] }; return nil }
    var string: String? { if case .string(let v) = self { v } else { nil } }
    var double: Double? { if case .number(let v) = self { v } else { nil } }
    var int: Int? { double.flatMap { $0.isFinite && abs($0) < 9e15 ? Int($0) : nil } }
    var bool: Bool? { if case .bool(let v) = self { v } else { nil } }
    var array: [JSON]? { if case .array(let v) = self { v } else { nil } }
}

struct BridgeError: LocalizedError, Sendable {
    enum Kind: Sendable { case helperMissing, noDevice, refused, timeout, stopped, other }
    let kind: Kind
    let message: String
    var errorDescription: String? { message }
    var recovery: String {
        switch kind {
        case .helperMissing: "Open FlynnTools and press Install, or run: flynn setup"
        case .noDevice: "Connect the iPhone with a data cable, unlock it and tap Trust if asked. Wi-Fi works once Finder has \u{201C}Show this iPhone when on Wi-Fi\u{201D} turned on."
        case .refused: "Nothing was sent to the iPhone."
        case .timeout: "Unlock the iPhone and try again. A cable is more reliable than Wi-Fi."
        case .stopped: "FlynnTools restarts the helper on the next request."
        case .other: "Unlock the iPhone, check the connection and try again."
        }
    }
}

/// Installs the device helper into FlynnTools' own folder. Nothing else on the Mac is changed, and no password is needed.
enum HelperSetup {
    /// The version FlynnTools was tested with. A newer one could change what the phone's readings mean.
    static let version = "11.69.1"
    static let package = "pymobiledevice3==" + version
    static var folder: URL { FTPaths.support.appendingPathComponent("helper", isDirectory: true) }
    static var python: URL { folder.appendingPathComponent("bin/python") }
    /// Written last, so a half finished install is never used.
    private static var marker: URL { folder.appendingPathComponent("ready") }
    static var installed: Bool { FileManager.default.fileExists(atPath: marker.path) && FileManager.default.isExecutableFile(atPath: python.path) }

    /// Python 3.9 or later. Apple's copy is used only when its tools are present, because the stand-in opens a dialog instead.
    static func base(_ exists: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> String? {
        let own = ["/opt/homebrew/bin/python3.13", "/opt/homebrew/bin/python3.12", "/opt/homebrew/bin/python3.11", "/usr/local/bin/python3.13", "/usr/local/bin/python3.12", "/usr/local/bin/python3.11"].first(where: exists)
        let apple = ["/Library/Developer/CommandLineTools/usr/bin/python3", "/Applications/Xcode.app/Contents/Developer/usr/bin/python3"].contains(where: exists)
        return apple ? "/usr/bin/python3" : own
    }
    static func install(_ say: @Sendable (String) -> Void) throws {
        guard let base = base() else { throw BridgeError(kind: .other, message: "Install Apple's free Command Line Tools first.") }
        let fm = FileManager.default; try? fm.removeItem(at: folder)
        do {
            say("Making a private folder for it")
            try Installer.run(base, ["-m", "venv", folder.path])
            say("Downloading pymobiledevice3, about 120 MB on disk")
            try Installer.run(python.path, ["-I", "-m", "pip", "install", "--quiet", "--disable-pip-version-check", "--no-input", "--only-binary", ":all:", package])
            say("Checking that it starts")
            try Installer.run(python.path, ["-I", "-c", "import pymobiledevice3.lockdown"])
            try Data(version.utf8).write(to: marker)
        } catch { try? fm.removeItem(at: folder); throw error }
    }
}

/// Runs the Python helper as a child process and matches replies to requests.
actor DeviceBridge {
    struct Reply: Sendable { let data: JSON; let device: String?; let ms: Double }
    private struct Wire: Decodable { let id: Int?; let ok: Bool; let data: JSON?; let error: String?; let kind: String?; let device: String?; let ms: Double? }

    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var next = 1
    private var waiting: [Int: CheckedContinuation<Reply, Error>] = [:]
    private var generation = 0
    /// Whether the running helper is the bundled Python, and whether it has answered yet.
    private var runningBundled = false, answered = false, startedAt = Date()

    /// The Python that ships inside the app, for this Mac's processor. Nothing needs installing when it is there.
    static func bundled() -> URL? {
        var info = utsname(); uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let arch = machine.hasPrefix("arm64") ? "arm64" : "x86_64"
        // Beside the helper script, which is found from the app and from `flynn` alike. Bundle.main is not the app when `flynn` runs.
        guard let res = script()?.deletingLastPathComponent() else { return nil }
        let u = res.appendingPathComponent("python/\(arch)/bin/python3")
        return FileManager.default.isExecutableFile(atPath: u.path) && !bundledFailed ? u : nil
    }
    /// Set when the bundled Python would not start, so the installed helper is tried instead.
    nonisolated(unsafe) static var bundledFailed = false
    /// How long the bundled Python may take over its first answer. macOS scans it the first time, which can be slow, but a blocked one never answers.
    nonisolated(unsafe) static var patience = 60.0
    /// What the status bar shows.
    static var helperKind: String? {
        if bundled() != nil { return "Built-in device helper, pymobiledevice3 \(HelperSetup.version)" }
        if HelperSetup.installed { return "Device helper, pymobiledevice3 \(HelperSetup.version)" }
        return interpreter() == nil ? nil : "pymobiledevice3 found on this Mac"
    }

    static func interpreter() -> URL? {
        if let b = bundled() { return b }
        if HelperSetup.installed { return HelperSetup.python }
        let home = FileManager.default.homeDirectoryForCurrentUser
        // The launcher's first line names the interpreter that has the library installed.
        for path in [home.appendingPathComponent(".local/bin/pymobiledevice3"), URL(fileURLWithPath: "/opt/homebrew/bin/pymobiledevice3"), URL(fileURLWithPath: "/usr/local/bin/pymobiledevice3")] {
            guard let text = try? String(contentsOf: path, encoding: .utf8), let first = text.split(separator: "\n").first, first.hasPrefix("#!/") else { continue }
            let exe = String(first.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if FileManager.default.isExecutableFile(atPath: exe) { return URL(fileURLWithPath: exe) }
        }
        return nil
    }

    /// Inside the app, or beside the app's copy of `flynn` when it was started through a link.
    static func script() -> URL? {
        if let u = Bundle.main.url(forResource: "ft_device", withExtension: "py") { return u }
        guard let exe = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
        let u = exe.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/ft_device.py")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    private func start() throws {
        if let p = process, p.isRunning { return }
        guard let python = Self.interpreter() else { throw BridgeError(kind: .helperMissing, message: "The device helper is not installed.") }
        guard let script = Self.script() else { throw BridgeError(kind: .helperMissing, message: "The helper script is missing from the app.") }
        generation += 1
        let g = generation
        let p = Process(), stdin = Pipe(), stdout = Pipe()
        p.executableURL = python
        runningBundled = python == Self.bundled(); answered = false; startedAt = Date()
        // -I keeps the bundled Python away from anything else on the Mac, such as PYTHONPATH.
        p.arguments = (python == Self.bundled() ? ["-I"] : []) + ["-u", "-B", script.path]
        p.standardInput = stdin; p.standardOutput = stdout; p.standardError = FileHandle.nullDevice
        // One stream with one reader keeps the pieces of a long reply in order. A task for each piece does not: they overtake each other.
        let (pieces, feed) = AsyncStream<Data>.makeStream()
        stdout.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; feed.finish() } else { feed.yield(d) }
        }
        Task { for await d in pieces { self.receive(d, g) } }
        p.terminationHandler = { _ in Task { await self.ended(g) } }
        // A write to a dead helper must come back as an error, not kill the app.
        signal(SIGPIPE, SIG_IGN)
        buffer.removeAll()
        try p.run()
        process = p; input = stdin.fileHandleForWriting
    }

    private func receive(_ d: Data, _ g: Int) {
        guard g == generation else { return }
        answered = true
        // Only the new piece can hold a line end: whatever was waiting has been searched already.
        var rest = d[...]
        while let nl = rest.firstIndex(of: 10) {
            buffer.append(rest[rest.startIndex..<nl]); rest = rest[rest.index(after: nl)...]
            let line = buffer; buffer = Data()
            guard let w = try? JSONDecoder().decode(Wire.self, from: line), let id = w.id, let c = waiting.removeValue(forKey: id) else { continue }
            if w.ok { c.resume(returning: Reply(data: w.data ?? .null, device: w.device, ms: w.ms ?? 0)) }
            else {
                let kind: BridgeError.Kind = switch w.kind { case "no_device": .noDevice; case "refused": .refused; case "TimeoutError": .timeout; default: .other }
                c.resume(throwing: BridgeError(kind: kind, message: w.error ?? "The iPhone did not answer."))
            }
        }
        buffer.append(rest)
    }
    private func ended(_ g: Int) {
        guard g == generation else { return }
        // A bundled Python that dies without a word (blocked or damaged) is not tried again this session.
        if runningBundled, !answered { Self.bundledFailed = true }
        process = nil; input = nil
        let w = waiting; waiting.removeAll()
        w.values.forEach { $0.resume(throwing: BridgeError(kind: .stopped, message: "The device helper stopped.")) }
    }
    private func expire(_ id: Int) {
        guard let c = waiting.removeValue(forKey: id) else { return }
        // When macOS blocks the bundled Python it can hang instead of stopping. That is not the iPhone's fault, so do not say it is.
        if runningBundled, !answered, process != nil, Date().timeIntervalSince(startedAt) >= Self.patience {
            Self.bundledFailed = true; stop()
            c.resume(throwing: BridgeError(kind: .stopped, message: "The built-in device helper did not start.")); return
        }
        c.resume(throwing: BridgeError(kind: .timeout, message: "The iPhone did not answer in time."))
    }

    func send(_ cmd: String, device: String? = nil, args: [String: JSON] = [:], timeout: Double = 30) async throws -> Reply {
        try start()
        let id = next; next += 1
        var a = args
        if let device { a["device"] = .string(device) }
        a["timeout"] = .number(timeout)
        var line = try JSONEncoder().encode(JSON.object(["id": .number(Double(id)), "cmd": .string(cmd), "args": .object(a)]))
        line.append(10)
        return try await withCheckedThrowingContinuation { c in
            waiting[id] = c
            do { try input?.write(contentsOf: line) }
            catch { waiting.removeValue(forKey: id)?.resume(throwing: BridgeError(kind: .stopped, message: "The device helper stopped.")); return }
            Task { try? await Task.sleep(for: .seconds(timeout + 5)); self.expire(id) }
        }
    }
    func stop() { generation += 1; process?.terminate(); process = nil; input = nil
        let w = waiting; waiting.removeAll(); w.values.forEach { $0.resume(throwing: BridgeError(kind: .stopped, message: "The helper was stopped.")) } }
}
