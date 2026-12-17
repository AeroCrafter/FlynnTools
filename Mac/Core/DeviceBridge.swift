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
        case .helperMissing: "Install the device helper with: uv tool install pymobiledevice3"
        case .noDevice: "Connect the iPhone with a data cable, unlock it and tap Trust if asked. Wi-Fi works once Finder has \u{201C}Show this iPhone when on Wi-Fi\u{201D} turned on."
        case .refused: "Nothing was sent to the iPhone."
        case .timeout: "Unlock the iPhone and try again. A cable is more reliable than Wi-Fi."
        case .stopped: "FlynnTools restarts the helper on the next request."
        case .other: "Unlock the iPhone, check the connection and try again."
        }
    }
}

/// What a new user still has to install.
enum HelperSetup {
    static func missingTools(_ found: (String) -> Bool) -> [String] {
        if found("uv") { return ["uv tool install pymobiledevice3"] }
        return [found("brew") ? "brew install uv" : "curl -LsSf https://astral.sh/uv/install.sh | sh", "uv tool install pymobiledevice3"]
    }
    private static func installed(_ tool: String) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin", home + "/.cargo/bin"].contains { FileManager.default.isExecutableFile(atPath: $0 + "/" + tool) }
    }
    static var hasUV: Bool { installed("uv") }
    static var steps: [String] { missingTools(installed) }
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

    static func interpreter() -> URL? {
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
        p.arguments = ["-u", "-B", script.path]
        p.standardInput = stdin; p.standardOutput = stdout; p.standardError = FileHandle.nullDevice
        stdout.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { Task { await self.receive(d, g) } }
        }
        p.terminationHandler = { _ in Task { await self.ended(g) } }
        // A write to a dead helper must come back as an error, not kill the app.
        signal(SIGPIPE, SIG_IGN)
        buffer.removeAll()
        try p.run()
        process = p; input = stdin.fileHandleForWriting
    }

    private func receive(_ d: Data, _ g: Int) {
        guard g == generation else { return }
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 10) {
            let line = Data(buffer[buffer.startIndex..<nl])
            buffer.removeSubrange(buffer.startIndex...nl)
            guard let w = try? JSONDecoder().decode(Wire.self, from: line), let id = w.id, let c = waiting.removeValue(forKey: id) else { continue }
            if w.ok { c.resume(returning: Reply(data: w.data ?? .null, device: w.device, ms: w.ms ?? 0)) }
            else {
                let kind: BridgeError.Kind = switch w.kind { case "no_device": .noDevice; case "refused": .refused; case "TimeoutError": .timeout; default: .other }
                c.resume(throwing: BridgeError(kind: kind, message: w.error ?? "The iPhone did not answer."))
            }
        }
    }
    private func ended(_ g: Int) {
        guard g == generation else { return }
        process = nil; input = nil
        let w = waiting; waiting.removeAll()
        w.values.forEach { $0.resume(throwing: BridgeError(kind: .stopped, message: "The device helper stopped.")) }
    }
    private func expire(_ id: Int) {
        waiting.removeValue(forKey: id)?.resume(throwing: BridgeError(kind: .timeout, message: "The iPhone did not answer in time."))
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
