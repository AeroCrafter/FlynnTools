import Foundation
import ImageIO
import UniformTypeIdentifiers
import AVFoundation

/// Small conversions done entirely on this Mac. Nothing is uploaded and the originals are never changed.
enum MediaTools {
    enum Failure: LocalizedError {
        case unreadable(String), unwritable(String), protected(String), tooShort
        var errorDescription: String? {
            switch self {
            case .unreadable(let n): "\(n) could not be read as a picture or sound."
            case .unwritable(let n): "\(n) could not be written."
            case .protected(let n): "\(n) is copy-protected or not a sound file FlynnTools can read."
            case .tooShort: "Choose a part at least one second long." }
        }
    }

    /// A name in `folder` that does not exist yet: "IMG_1.jpg", then "IMG_1 2.jpg" and so on. Nothing is ever replaced.
    static func free(_ base: String, _ ext: String, in folder: URL) -> URL {
        var u = folder.appendingPathComponent(base).appendingPathExtension(ext), n = 2
        while FileManager.default.fileExists(atPath: u.path) { u = folder.appendingPathComponent("\(base) \(n)").appendingPathExtension(ext); n += 1 }
        return u
    }

    // MARK: Pictures

    /// HEIC, PNG, TIFF or any picture ImageIO reads, written as a JPEG. The picture's own metadata is kept,
    /// except the location when `removeLocation` is set. Orientation is kept so the copy is the right way up.
    static func jpeg(_ source: URL, into folder: URL, quality: Double = 0.9, removeLocation: Bool = true) throws -> URL {
        let name = source.lastPathComponent
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(src) > 0, let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw Failure.unreadable(name) }
        var props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]) ?? [:]
        if removeLocation { props.removeValue(forKey: kCGImagePropertyGPSDictionary) }
        props[kCGImageDestinationLossyCompressionQuality] = max(0.1, min(1, quality))
        let out = free(source.deletingPathExtension().lastPathComponent, "jpg", in: folder), part = out.appendingPathExtension("part")
        guard let dst = CGImageDestinationCreateWithURL(part as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw Failure.unwritable(out.lastPathComponent) }
        CGImageDestinationAddImage(dst, img, props as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { try? FileManager.default.removeItem(at: part); throw Failure.unwritable(out.lastPathComponent) }
        try FileManager.default.moveItem(at: part, to: out)
        return out
    }

    /// Whether a picture carries a location. Used to tell the person before they share it.
    static func hasLocation(_ url: URL) -> Bool {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return false }
        return (p[kCGImagePropertyGPSDictionary] as? [CFString: Any])?.isEmpty == false
    }

    // MARK: Ringtones

    /// iOS plays ringtones of up to 40 seconds and text tones of up to 30, so 30 suits both.
    static let longestTone: Double = 30

    static func duration(_ url: URL) async -> Double? {
        guard let d = try? await AVURLAsset(url: url).load(.duration), d.isNumeric else { return nil }
        return d.seconds
    }

    /// Cuts `length` seconds from `start` and writes an AAC .m4r, the ringtone format iOS uses.
    static func ringtone(_ source: URL, start: Double, length: Double, into folder: URL) async throws -> URL {
        let name = source.lastPathComponent, asset = AVURLAsset(url: source)
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio), !tracks.isEmpty, let total = try? await asset.load(.duration).seconds, total > 0 else { throw Failure.protected(name) }
        let from = max(0, min(start, total - 1)), span = min(length, longestTone, total - from)
        guard span >= 1 else { throw Failure.tooShort }
        guard let job = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { throw Failure.protected(name) }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("ft-tone-\(UUID().uuidString).m4a")
        job.outputURL = temp; job.outputFileType = .m4a
        job.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 600), duration: CMTime(seconds: span, preferredTimescale: 600))
        await job.export()
        guard job.status == .completed else { try? FileManager.default.removeItem(at: temp); throw Failure.protected(name) }
        let out = free(source.deletingPathExtension().lastPathComponent + " ringtone", "m4r", in: folder)
        do { try FileManager.default.moveItem(at: temp, to: out) } catch { try? FileManager.default.removeItem(at: temp); throw Failure.unwritable(out.lastPathComponent) }
        return out
    }
}
