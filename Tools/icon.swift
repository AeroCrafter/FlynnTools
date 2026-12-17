// Draws the FlynnTools icon: a phone opened into three layers. Usage: icon <output folder>
import AppKit

func slab(_ c: CGContext, y: CGFloat, w: CGFloat, h: CGFloat, r: CGFloat, thick: CGFloat, top: [CGColor], side: CGColor, edge: CGColor, draw: (CGContext) -> Void) {
    // A flat rounded rectangle seen from above at an angle.
    func place(_ dy: CGFloat) -> CGAffineTransform { CGAffineTransform(translationX: 512, y: y + dy).scaledBy(x: 1, y: 0.56).rotated(by: -.pi / 4) }
    let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h), space = CGColorSpaceCreateDeviceRGB()
    func path(_ t: CGAffineTransform) -> CGPath { var t = t; return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: &t) }
    c.setFillColor(side); for i in stride(from: CGFloat(0), through: thick, by: 1) { c.addPath(path(place(-i))); c.fillPath() }
    c.saveGState(); c.addPath(path(place(0))); c.clip(); c.concatenate(place(0))
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: top as CFArray, locations: nil)!, start: CGPoint(x: -w / 2, y: h / 2), end: CGPoint(x: w / 2, y: -h / 2), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    draw(c); c.restoreGState()
    c.addPath(path(place(0))); c.setStrokeColor(edge); c.setLineWidth(4); c.strokePath()
}
func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> CGColor { CGColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a) }
func box(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ f: CGColor) { c.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)); c.setFillColor(f); c.fillPath() }

func icon(_ px: Int, mac: Bool) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext; c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024); c.interpolationQuality = .high
    // macOS icons sit inside a margin. iOS fills the square and rounds it itself.
    if mac { c.translateBy(x: 100, y: 100); c.scaleBy(x: 824 / 1024, y: 824 / 1024); c.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerWidth: 230, cornerHeight: 230, transform: nil)); c.clip() }
    c.drawLinearGradient(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(30, 42, 74), rgb(7, 10, 20)] as CFArray, locations: nil)!, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])
    let w: CGFloat = 372, h: CGFloat = 700, r: CGFloat = 74
    slab(c, y: 292, w: w, h: h, r: r, thick: 26, top: [rgb(92, 102, 126), rgb(50, 58, 78)], side: rgb(28, 33, 48), edge: rgb(140, 152, 180)) { c in
        box(c, -w / 2 + 34, h / 2 - 200, 166, 166, 46, rgb(22, 27, 40)); for p in [(-w / 2 + 92, h / 2 - 92), (-w / 2 + 142, h / 2 - 142)] { c.setFillColor(rgb(78, 140, 255)); c.fillEllipse(in: CGRect(x: p.0 - 25, y: p.1 - 25, width: 50, height: 50)) } }
    slab(c, y: 500, w: w, h: h, r: r, thick: 12, top: [rgb(40, 66, 130), rgb(26, 42, 88)], side: rgb(16, 26, 56), edge: rgb(96, 142, 240)) { c in
        box(c, -150, -270, 178, 400, 22, rgb(16, 22, 40)); box(c, 46, -120, 104, 380, 18, rgb(54, 190, 160)); box(c, 62, 120, 72, 72, 10, rgb(14, 40, 44)); box(c, 62, 10, 72, 84, 10, rgb(14, 40, 44)); box(c, -150, 160, 178, 110, 18, rgb(230, 168, 74)) }
    slab(c, y: 722, w: w, h: h, r: r, thick: 14, top: [rgb(124, 178, 255), rgb(42, 98, 236)], side: rgb(18, 44, 120), edge: rgb(214, 230, 255)) { c in
        c.setStrokeColor(rgb(255, 255, 255)); c.setLineWidth(58); c.setLineCap(.round); c.setLineJoin(.round)
        // Turned back so the tick reads upright.
        c.rotate(by: .pi / 4); c.move(to: CGPoint(x: -120, y: 4)); c.addLine(to: CGPoint(x: -34, y: -104)); c.addLine(to: CGPoint(x: 136, y: 118)); c.strokePath() }
    return rep.representation(using: .png, properties: [:])!
}
let out = URL(fileURLWithPath: CommandLine.arguments[1]), set = out.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] { try icon(s, mac: true).write(to: set.appendingPathComponent("icon_\(s)x\(s).png")); try icon(s * 2, mac: true).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png")) }
// The App Store format does not allow transparency, so the iPhone icon is written without an alpha channel.
let img = NSBitmapImageRep(data: icon(1024, mac: false))!.cgImage!
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.draw(img, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("phone.png"))
