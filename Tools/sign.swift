import Foundation
import CryptoKit

/// Signs a release so the app's updater will accept it. Usage: sign <version> <dmg>, or sign key to show the public key.
/// The private key lives outside the project and must never be uploaded. Keep a backup: without it, existing copies cannot update themselves.
@main enum Sign {
    static func main() throws {
        let a = Array(CommandLine.arguments.dropFirst()), fm = FileManager.default
        let folder = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/FlynnTools Signing"), file = folder.appendingPathComponent("release.key")
        if a == ["new"] {
            guard !fm.fileExists(atPath: file.path) else { print("A release key already exists."); exit(1) }
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard fm.createFile(atPath: file.path, contents: Data(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString().utf8), attributes: [.posixPermissions: 0o600]) else { print("The key could not be saved."); exit(1) }
        }
        guard let text = try? String(contentsOf: file, encoding: .utf8), let raw = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { print("No release key. Run: build/sign new"); exit(1) }
        if a == ["new"] || a == ["key"] { print(key.publicKey.rawRepresentation.base64EncodedString()); return }
        guard a.count == 2 else { print("Usage: sign <version> <dmg>"); exit(64) }
        let dmg = URL(fileURLWithPath: a[1]), hash = try UpdateCheck.hash(dmg), sig = try key.signature(for: UpdateCheck.message(version: a[0], sha256: hash)).base64EncodedString()
        guard UpdateCheck.problem(version: a[0], sha256: hash, checksumFile: hash, signature: sig) == nil else { print("This key does not match the one built into the app."); exit(1) }
        try Data((sig + "\n").utf8).write(to: URL(fileURLWithPath: a[1] + ".sig")); print("Signed \(dmg.lastPathComponent)")
    }
}
