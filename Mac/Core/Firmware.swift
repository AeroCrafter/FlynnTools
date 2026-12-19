import Foundation
import CryptoKit
import Observation

/// Downloads iOS firmware (IPSW files) straight from Apple's servers and checks each one against the published checksum.
/// FlynnTools never hosts firmware, and only accepts download addresses on apple.com.
@MainActor @Observable final class FirmwareStore {
    struct Job: Identifiable {
        enum State: Equatable { case downloading, checking, done(URL), failed(String), cancelled }
        let id: String            // the build
        let version: String, file: String
        var received: Int64 = 0, total: Int64
        var state: State = .downloading
        var fraction: Double { total > 0 ? Double(received) / Double(total) : 0 }
    }
    private(set) var jobs: [String: Job] = [:]
    @ObservationIgnored private var tasks: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private lazy var session: URLSession = URLSession(configuration: .default, delegate: Relay(store: self), delegateQueue: nil)

    /// Only Apple's own download hosts. IPSW files come from updates.cdn-apple.com, older ones from appldnld.apple.com.
    static func allowed(_ s: String?) -> URL? {
        guard let s, let u = URL(string: s), u.scheme == "https", let h = u.host?.lowercased(), ["apple.com", "cdn-apple.com"].contains(where: { h == $0 || h.hasSuffix("." + $0) }), u.pathExtension.lowercased() == "ipsw" else { return nil }
        return u
    }

    func start(_ r: Online.Signed, into folder: URL) {
        guard jobs[r.build]?.state != .downloading, let u = Self.allowed(r.url) else { return }
        jobs[r.build] = Job(id: r.build, version: r.version, file: u.lastPathComponent, total: Int64(r.bytes ?? 0))
        let task = session.downloadTask(with: u)
        task.taskDescription = [r.build, folder.path, r.sha1 ?? "", r.sha256 ?? ""].joined(separator: "\n")
        tasks[r.build] = task; task.resume()
    }
    func cancel(_ build: String) { tasks[build]?.cancel(); tasks[build] = nil; jobs[build]?.state = .cancelled }

    fileprivate func progress(_ build: String, _ got: Int64, _ total: Int64) { jobs[build]?.received = got; if total > 0 { jobs[build]?.total = total } }
    fileprivate func failed(_ build: String, _ why: String) { if jobs[build]?.state != .cancelled { jobs[build]?.state = .failed(why) }; tasks[build] = nil }
    fileprivate func checking(_ build: String) { jobs[build]?.state = .checking }
    fileprivate func finished(_ build: String, _ result: Result<URL, Error>) {
        tasks[build] = nil
        switch result { case .success(let u): jobs[build]?.state = .done(u); case .failure(let e): jobs[build]?.state = .failed(e.localizedDescription) }
    }

    /// SHA-1 or SHA-256 of a file, read a megabyte at a time so a 7 GB file never sits in memory.
    nonisolated static func digest(_ url: URL, sha256: Bool) throws -> String {
        let h = try FileHandle(forReadingFrom: url); defer { try? h.close() }
        var a = Insecure.SHA1(), b = SHA256()
        while let d = try h.read(upToCount: 1 << 20), !d.isEmpty { if sha256 { b.update(data: d) } else { a.update(data: d) } }
        return (sha256 ? Array(b.finalize()) : Array(a.finalize())).map { String(format: "%02x", $0) }.joined()
    }

    /// URLSession calls back on its own queue. This hands everything to the store on the main actor.
    private final class Relay: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        weak var store: FirmwareStore?
        init(store: FirmwareStore) { self.store = store }
        func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten got: Int64, totalBytesExpectedToWrite total: Int64) {
            let b = t.taskDescription?.components(separatedBy: "\n").first ?? ""
            Task { @MainActor in self.store?.progress(b, got, total) }
        }
        func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo tmp: URL) {
            let parts = t.taskDescription?.components(separatedBy: "\n") ?? [], b = parts.first ?? ""
            guard parts.count == 4, let name = t.originalRequest?.url?.lastPathComponent else { return }
            if let h = t.response as? HTTPURLResponse, h.statusCode != 200 { Task { @MainActor in self.store?.failed(b, "Apple's server answered \(h.statusCode).") }; return }
            // The temporary file is deleted when this returns, so move it first.
            let hold = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipsw")
            do { try FileManager.default.moveItem(at: tmp, to: hold) } catch { Task { @MainActor in self.store?.failed(b, error.localizedDescription) }; return }
            let folder = URL(fileURLWithPath: parts[1]), sha1 = parts[2].lowercased(), sha256 = parts[3].lowercased()
            Task { @MainActor in self.store?.checking(b) }
            Task.detached {
                let r: Result<URL, Error> = Result {
                    if !sha256.isEmpty { guard try FirmwareStore.digest(hold, sha256: true) == sha256 else { throw OnlineError(message: "The file does not match Apple's checksum, so it was deleted.") } }
                    else if !sha1.isEmpty { guard try FirmwareStore.digest(hold, sha256: false) == sha1 else { throw OnlineError(message: "The file does not match Apple's checksum, so it was deleted.") } }
                    else { throw OnlineError(message: "No checksum was published for this file, so it could not be checked and was deleted.") }
                    var target = folder.appendingPathComponent(name), n = 2
                    while FileManager.default.fileExists(atPath: target.path) { target = folder.appendingPathComponent(name.replacingOccurrences(of: ".ipsw", with: " \(n).ipsw")); n += 1 }
                    try FileManager.default.moveItem(at: hold, to: target)
                    return target
                }
                if case .failure = r { try? FileManager.default.removeItem(at: hold) }
                await MainActor.run { self.store?.finished(b, r) }
            }
        }
        func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
            guard let e else { return }
            let b = t.taskDescription?.components(separatedBy: "\n").first ?? ""
            Task { @MainActor in self.store?.failed(b, (e as NSError).code == NSURLErrorCancelled ? "Cancelled." : e.localizedDescription) }
        }
    }
}
