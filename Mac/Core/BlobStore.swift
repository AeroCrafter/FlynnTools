import Foundation
import Observation

/// Saves and finds SHSH blobs, checks what Apple signs, and shows the device's signing identifiers.
/// Never changes the iPhone: saving a blob only reads the phone and writes a file to the Mac.
@MainActor @Observable final class BlobStore {
    private(set) var found: [SavedBlob] = []
    private(set) var scanning = false
    private(set) var scanNote: String?
    private(set) var identifiers: JSON?
    private(set) var revealing = false
    private(set) var signed: [Online.Signed]?
    private(set) var signedModel: String?
    private(set) var checking = false
    private(set) var saving: String?
    private(set) var saveNote: String?
    private(set) var problem: String?
    @ObservationIgnored private let bridge = DeviceBridge()

    func scan(_ extra: [URL] = []) {
        guard !scanning else { return }
        scanning = true; scanNote = "Looking for blob files…"
        let folders = extra + BlobFile.defaultFolders
        Task.detached(priority: .utility) {
            let blobs = BlobFile.scan(folders)
            await MainActor.run {
                self.found = blobs; self.scanning = false
                self.scanNote = blobs.isEmpty ? "No SHSH blobs found in \(folders.isEmpty ? "the usual places" : "those folders")." : "Found \(blobs.count) blob\(blobs.count == 1 ? "" : "s")."
            }
        }
    }

    func reveal(_ device: String?) async {
        guard let device, !revealing else { return }
        revealing = true; defer { revealing = false }
        do { identifiers = try await bridge.send("signing", device: device).data; problem = nil }
        catch { problem = error.localizedDescription }
    }
    func hideIdentifiers() { identifiers = nil }

    func checkSigned(_ productType: String?) async {
        guard let productType, !checking else { return }
        checking = true; defer { checking = false }
        do { signed = try await Online.firmware(productType); signedModel = productType; problem = nil }
        catch { problem = error.localizedDescription }
    }

    /// Fetches a real signing ticket from Apple for a version Apple still signs, and saves it to `folder`.
    func save(_ release: Online.Signed, url: URL, to folder: URL, device: String?) async {
        guard let device, saving == nil else { return }
        saving = release.version; saveNote = nil; defer { saving = nil }
        do {
            let r = try await bridge.send("blob_save", device: device, args: [
                "url": .string(url.absoluteString), "version": .string(release.version), "build": .string(release.build)], timeout: 120)
            let live = r.data["liveNonce"]?.bool == true
            saveNote = "Saved iOS \(r.data["version"]?.string ?? release.version)." + (live ? " It uses the phone's current nonce, so it is tied to this boot." : "")
            scan([folder])
        } catch { saveNote = error.localizedDescription }
    }
}
