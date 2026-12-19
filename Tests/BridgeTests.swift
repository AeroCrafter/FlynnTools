import Foundation
import CryptoKit

/// Sends long replies through the real DeviceBridge, from a stand-in helper (Tests/fake_helper.py), and checks that each arrives whole and in order.
/// Replies over 64 KB reach the app in many pieces. Before 0.5 the pieces could overtake each other and scramble the reply.
@main enum BridgeTests {
    nonisolated(unsafe) static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { print(ok ? "  ok   " : "FAIL   ", what); if !ok { failures += 1 } }
    static func main() async throws {
        guard let own = DeviceBridge.bundled(), own.path.contains("/Bridge.app/Contents/Resources/python/") else { print("FAIL    the app does not find the helper inside it: \(DeviceBridge.bundled()?.path ?? "none")"); exit(1) }
        if CommandLine.arguments.contains("find") { print("  ok    flynn finds the helper inside the app"); return }
        let b = DeviceBridge(); var bad = 0
        for _ in 0..<40 {
            guard let r = try? await b.send("long", args: ["bytes": .number(1_500_000)], timeout: 20), let s = r.data["body"]?.string else { bad += 1; continue }
            if SHA256.hash(data: Data(s.utf8)).map({ String(format: "%02x", $0) }).joined() != r.data["sha256"]?.string { bad += 1 }
        }
        // Several at once, as the app does while it reads a phone.
        await withTaskGroup(of: Bool.self) { g in
            for n in 1...20 { g.addTask { (try? await b.send("long", args: ["bytes": .number(Double(n * 10_000))], timeout: 20))?.data["body"]?.string?.count == (n * 10_000 + 2) / 3 * 4 } }
            for await ok in g where !ok { bad += 1 }
        }
        let blobs = await BlobStore(), empty = FileManager.default.temporaryDirectory.appendingPathComponent("ft-noblobs")
        await blobs.save(["1", "2", "3"].map { .init(version: $0, build: "B", signed: true, url: "https://example.com") }, to: empty, device: "x")
        let note = await blobs.saveNote ?? ""
        expect(note.contains("iOS 1: saved") && note.contains("iOS 2: refused") && note.contains("iOS 3: saved"), "every signed version is saved to the chosen folder, and one refusal does not stop the rest")
        await b.stop()
        // A built-in helper that never answers, or stops without a word, is given up so that the app offers the installer instead.
        expect(DeviceBridge.bundled() != nil && !DeviceBridge.bundledFailed, "the built-in helper is used while it works")
        _ = try? await DeviceBridge().send("hang", timeout: 0.1)
        expect(!DeviceBridge.bundledFailed, "a slow first answer is not mistaken for a blocked helper")
        DeviceBridge.patience = 3
        _ = try? await DeviceBridge().send("hang", timeout: 0.1)
        expect(DeviceBridge.bundledFailed && DeviceBridge.bundled() == nil, "a helper that hangs is given up")
        DeviceBridge.bundledFailed = false
        _ = try? await DeviceBridge().send("die", timeout: 5)
        expect(DeviceBridge.bundledFailed, "a helper that stops without a word is given up")
        bad += failures
        print(bad == 0 ? "  ok    60 long replies arrive whole and in order\nBRIDGE PASSED" : "FAIL    \(bad) bridge problems"); exit(bad == 0 ? 0 : 1)
    }
}
