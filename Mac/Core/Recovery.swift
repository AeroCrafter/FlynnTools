import Foundation
import Observation

struct RecoveryPhone: Equatable {
    let id: String, mode: String          // "recovery" or "dfu"
    let model: String?
    /// True when this ID is the same one the phone has when it runs iOS.
    let matches: Bool
    var isDFU: Bool { mode == "dfu" }
}

/// Follows one iPhone in and out of recovery. It holds no timers, so every path can be tested.
struct RecoveryTracker {
    enum Phase: Equatable { case none, found, restarting, returned, out, lost }
    struct Record: Codable, Equatable { var failures: Int; var time: Date }
    static let suggestAfter = 3, limit = 5
    /// A phone that falls back into recovery this soon after starting did not really recover.
    static let settle: TimeInterval = 600

    private(set) var phase = Phase.none
    private(set) var phone: RecoveryPhone?
    var records: [String: Record] = [:]
    private var since = Date.distantPast, left = false, before: Set<String> = []

    var failures: Int { phone.flatMap { records[$0.id]?.failures } ?? 0 }
    var suggestReinstall: Bool { phone?.isDFU == true || failures >= Self.suggestAfter }
    var canExit: Bool { (phase == .found || phase == .returned) && phone?.isDFU == false && failures < Self.limit }

    mutating func began(running: Set<String>, now: Date) { phase = .restarting; since = now; left = false; before = running }
    /// Closing the window after a success keeps watching, in case the phone falls back.
    mutating func close() { if phase == .lost { phase = .none; phone = nil } }

    mutating func see(_ phones: [RecoveryPhone], running: Set<String>, now: Date) {
        records = records.filter { now.timeIntervalSince($0.value.time) < 86400 }
        let here = phones.first { $0.id == phone?.id }
        switch phase {
        case .restarting:
            guard let p = phone else { phase = .none; return }
            let waited = now.timeIntervalSince(since)
            if running.contains(p.id) || (!p.matches && !running.subtracting(before).isEmpty) { phase = .out; since = now }
            else if let here { if (left && waited > 6) || waited > 45 { phone = here; failed(here.id, now) } }
            else if waited > 180 { phase = .lost } else { left = true }
        case .out where here != nil && now.timeIntervalSince(since) < Self.settle:
            phone = here; failed(here!.id, now)
        case .out:
            let settled = now.timeIntervalSince(since) >= Self.settle
            if settled, let p = phone { records[p.id] = nil }
            if let new = phones.first { phone = new; phase = .found } else if settled { phase = .none; phone = nil }
        case .none, .found, .returned, .lost:
            if let here { phone = here; if phase == .none || phase == .lost { phase = .found } }
            else if let new = phones.first { phone = new; phase = .found }
            else if phase != .lost { phase = .none; phone = nil }
        }
    }
    private mutating func failed(_ id: String, _ now: Date) { records[id] = Record(failures: (records[id]?.failures ?? 0) + 1, time: now); phase = .returned }
}

@MainActor @Observable final class RecoveryStore {
    private(set) var tracker = RecoveryTracker()
    private(set) var problem: String?
    private(set) var sending = false
    private var running: Set<String> = []
    private var loop: Task<Void, Never>?
    private static let key = "recoveryAttempts"

    var isActive: Bool { tracker.phase != .none && tracker.phase != .out }

    init() { if let d = UserDefaults.standard.data(forKey: Self.key), let r = try? JSONDecoder().decode([String: RecoveryTracker.Record].self, from: d) { tracker.records = r } }

    func start(_ bridge: DeviceBridge) {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.look(bridge)
                try? await Task.sleep(for: .seconds(self?.tracker.phase == .restarting ? 2 : 4))
            }
        }
    }
    func look(_ bridge: DeviceBridge) async {
        // A failed scan is not evidence that the phone left recovery, so it changes nothing.
        guard !sending, let d = try? await bridge.send("recovery", timeout: 15).data, let list = d["phones"]?.array, !sending else { return }
        running = Set((d["running"]?.array ?? []).compactMap(\.string))
        take(list.compactMap { p in p["id"]?.string.map { RecoveryPhone(id: $0, mode: p["mode"]?.string ?? "recovery", model: p["model"]?.string, matches: p["matches"]?.bool ?? false) } }, running, .now)
    }
    func take(_ phones: [RecoveryPhone], _ running: Set<String>, _ now: Date) {
        let old = tracker.records
        tracker.see(phones, running: running, now: now)
        if tracker.records != old, let d = try? JSONEncoder().encode(tracker.records) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
    /// Called only after the confirmation dialog.
    func exit(_ bridge: DeviceBridge) async {
        guard tracker.canExit, !sending, let p = tracker.phone else { return }
        sending = true; problem = nil; defer { sending = false }
        do {
            _ = try await bridge.send("exit_recovery", device: p.id, args: ["confirmed": .string("USER-CONFIRMED-exit_recovery")])
            tracker.began(running: running, now: .now)
        } catch { problem = "The restart was not sent: \(error.localizedDescription)" }      // not counted as an attempt
    }
    func close() { tracker.close(); problem = nil }
}
