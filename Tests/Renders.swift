import SceneKit
import AppKit

/// Draws every model, in every colour, from four angles, into one folder. Tools/renders.sh runs it; build.sh bundles the result.
/// Usage: Renders <output folder> [model name ...]. Pictures that already exist are kept, so a run can be resumed.
@main @MainActor enum Renders {
    static func main() {
        guard CommandLine.arguments.count > 1 else { print("Pass an output folder."); exit(64) }
        let out = URL(fileURLWithPath: CommandLine.arguments[1]), only = Set(CommandLine.arguments.dropFirst(2))
        var made = 0, kept = 0, failed = 0, bytes = 0
        for spec in PhoneSpec.all where only.isEmpty || only.contains(spec.name) {
            for finish in PhoneAssembly.finishes(spec) {
                for angle in PhoneRender.Angle.allCases {
                    let u = out.appendingPathComponent(PhoneRender.file(spec.name, finish.name, angle))
                    if FileManager.default.fileExists(atPath: u.path) { kept += 1; continue }
                    autoreleasepool {
                        guard let cg = PhoneRender.render(spec, colour: finish.name, angle: angle, pixels: CGSize(width: 900, height: 1200)),
                              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { print("FAIL \(spec.name) \(finish.name) \(angle.rawValue)"); failed += 1; return }
                        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try? png.write(to: u, options: .atomic); made += 1; bytes += png.count
                    }
                }
            }
            print("\(spec.name): \(PhoneAssembly.finishes(spec).count) colours")
        }
        print("Made \(made), kept \(kept), failed \(failed), \(bytes / 1_000_000) MB new")
        exit(failed == 0 ? 0 : 1)
    }
}
