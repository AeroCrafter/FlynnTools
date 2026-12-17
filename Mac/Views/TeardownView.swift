import SwiftUI
import SceneKit

/// Owns the scene, the orbit camera and the exploded-view timeline. Everything runs on the main thread,
/// and the display link stops as soon as nothing is moving.
@MainActor @Observable final class TeardownStage {
    enum Preset: String, CaseIterable { case hero = "Three-quarter", front = "Front", back = "Back", left = "Left side", right = "Right side", top = "Top edge", bottom = "Bottom edge"
        var angles: (Double, Double) { switch self { case .hero: (0.6, 0.28); case .front: (0.0001, 0); case .back: (.pi, 0); case .left: (-.pi/2, 0); case .right: (.pi/2, 0); case .top: (0.0001, 1.45); case .bottom: (0.0001, -1.45) } }
    }
    var shape = PhoneShape.fifteen
    @ObservationIgnored var picked = false          // you chose a model, so it is not swapped for the connected one
    var finish = PhoneAssembly.finishes(PhoneShape.fifteen.spec)[0]
    private(set) var parts: [TeardownPart] = []
    @ObservationIgnored private var pending: [TeardownPart] = []
    private(set) var ready = false
    private(set) var loaded = 0.0
    var selected: String? { didSet { if oldValue != selected { refocus() } } }
    var isolate = true { didSet { refocus() } }
    var labels = true { didSet { wake() } }
    var xray = false { didSet { wake() } }
    var spin = false { didSet { wake() } }
    var expandedGoal = false
    var expansion = 0.0
    private(set) var sweeping = false

    @ObservationIgnored let scene = Studio.scene()
    @ObservationIgnored let camera = Studio.camera()
    @ObservationIgnored weak var view: SCNView?
    @ObservationIgnored private var nodes: [String: SCNNode] = [:]
    @ObservationIgnored private var boxes: [String: (min: SCNVector3, max: SCNVector3)] = [:]
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var yaw = 0.6
    @ObservationIgnored private var pitch = 0.28
    @ObservationIgnored private var zoom = 1.0
    @ObservationIgnored private var gYaw = 0.6
    @ObservationIgnored private var gPitch = 0.28
    @ObservationIgnored private var gZoom = 1.0
    @ObservationIgnored private var focus = SIMD3<Double>(0, 0, 0)
    @ObservationIgnored private var pan = SIMD3<Double>(0, 0, 0)
    @ObservationIgnored private var sweep: (start: Double, length: Double, from: Double, to: Double, yaw: Double, turn: Double)?
    @ObservationIgnored private var reach = 0.0
    @ObservationIgnored private var key: SCNNode?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored let callouts = CalloutView()
    @ObservationIgnored private var heights: [String: (side: CGFloat, y: CGFloat)] = [:]
    @ObservationIgnored var ink = NSColor.white
    @ObservationIgnored var dim = NSColor.gray
    @ObservationIgnored var accent = NSColor.systemBlue
    @ObservationIgnored var badge: (TeardownPart) -> String? = { _ in nil }
    @ObservationIgnored private var built = ""
    @ObservationIgnored private var builtModel = ""

    init() { scene.rootNode.addChildNode(camera); key = scene.rootNode.childNode(withName: "Key light", recursively: false) }

    private var wanted: String?
    /// Opens the phone on one part, as soon as the model is ready.
    func show(_ part: String) {
        guard ready, parts.contains(where: { $0.id == part }) else { wanted = ready ? nil : part; return }
        wanted = nil; setExpansion(1); selected = part
    }
    func load() {
        let want = shape.name + finish.name
        guard built != want else { wake(); return }
        built = want; generation += 1; let mine = generation
        let s = PhoneShape(shape.spec, finish: finish), list = PhoneAssembly.parts(s), sameModel = builtModel == s.name && !parts.isEmpty
        builtModel = s.name; pending = list
        let todo = sameModel ? list.filter { ["frame", "back", "display"].contains($0.id) } : list
        if !sameModel { ready = false; selected = nil; nodes.values.forEach { $0.removeFromParentNode() }; nodes = [:]; parts = []; heights = [:]; callouts.items = [] }
        loaded = 0
        Task.detached(priority: .userInitiated) {
            for (i, part) in todo.enumerated() {
                let raw = part.build(s), box = raw.boundingBox   // measured before the pieces are merged
                let holder = SCNNode(); let flat = Batch.merge(raw); flat.name = nil; holder.addChildNode(flat); holder.name = "part:" + part.id
                let ok = await MainActor.run { () -> Bool in
                    guard mine == self.generation else { return false }
                    self.nodes[part.id]?.removeFromParentNode(); self.nodes[part.id] = holder; self.boxes[part.id] = box; self.scene.rootNode.addChildNode(holder); self.loaded = Double(i + 1) / Double(todo.count)
                    self.place(); self.wake(); return true
                }
                guard ok else { return }
            }
            await MainActor.run { guard mine == self.generation else { return }; self.parts = list; self.ready = true; if let p = self.wanted { self.show(p) }; self.wake() }
        }
    }

    // MARK: Controls

    /// The Expand button: every part travels out while the camera makes one full turn around the phone.
    func toggleExpand(motion: Double) {
        expandedGoal.toggle(); selected = nil; spin = false; pan = .zero; gZoom = 1
        let goal = expandedGoal ? 1.0 : 0.0
        guard motion > 0 else { expansion = goal; place(); wake(); return }
        gPitch = 0.3
        sweep = (clock, (expandedGoal ? 8.5 : 4.5) / motion, expansion, goal, yaw, expandedGoal ? 2 * .pi : -.pi * 2)
        sweeping = true; wake()
    }
    func setExpansion(_ v: Double) { cancelSweep(); expansion = v; expandedGoal = v > 0.5; place(); wake() }
    func cancelSweep() { if sweep != nil { sweep = nil; sweeping = false; gYaw = yaw } }
    func look(_ p: Preset) { cancelSweep(); spin = false; let a = p.angles; gYaw = a.0 + ((yaw - a.0) / (2 * .pi)).rounded() * 2 * .pi; gPitch = a.1; pan = .zero; gZoom = 1; wake() }
    func orbit(_ dx: Double, _ dy: Double) { cancelSweep(); gYaw -= dx * 0.008; gPitch = min(max(gPitch + dy * 0.008, -1.5), 1.5); wake() }
    func slide(_ dx: Double, _ dy: Double) { let k = distance * 0.0007; pan += SIMD3(-dx * cos(yaw), dy, dx * sin(yaw)) * k; wake() }
    func magnify(_ f: Double) { gZoom = min(max(gZoom * f, 0.14), 2.4); wake() }
    func pick(_ node: SCNNode?) { var n = node; while let c = n { if let s = c.name, s.hasPrefix("part:") { selected = String(s.dropFirst(5)); return }; n = c.parent }; selected = nil }
    private func refocus() { pan = .zero; gZoom = 1; wake() }

    // MARK: Frame

    func wake() {
        guard link == nil, let view, view.window != nil else { return }
        last = CACurrentMediaTime(); let l = view.displayLink(target: Ticker { [weak self] in self?.tick() }, selector: #selector(Ticker.fire)); l.add(to: .main, forMode: .common); link = l
    }
    func sleep() { link?.invalidate(); link = nil }
    private final class Ticker: NSObject { let f: @MainActor () -> Void; init(_ f: @escaping @MainActor () -> Void) { self.f = f }; @objc @MainActor func fire() { f() } }

    private static func ease(_ t: Double) -> Double { let x = min(max(t, 0), 1); return x * x * x * (x * (x * 6 - 15) + 10) }
    private func offset(_ p: TeardownPart) -> SIMD3<Double> {
        // Outer parts leave first; each has its own stretch of the timeline.
        let t = Self.ease((expansion - p.order * 0.45) / 0.55)
        return SIMD3(p.home.x + p.away.x * t, p.home.y + p.away.y * t, p.home.z + p.away.z * t)
    }
    private func place() { for p in (parts.isEmpty ? pending : parts) { let o = offset(p); nodes[p.id]?.position = SCNVector3(o.x, o.y, o.z) } }
    private func centre(_ id: String) -> (SIMD3<Double>, Double)? {
        guard let n = nodes[id], let (a, b) = boxes[id] else { return nil }
        return (SIMD3(n.position.x + (a.x + b.x)/2, n.position.y + (a.y + b.y)/2, n.position.z + (a.z + b.z)/2), hypot(hypot(b.x - a.x, b.y - a.y), b.z - a.z))
    }
    private var distance: Double {
        let aspect = Double(view.map { $0.bounds.width / max($0.bounds.height, 1) } ?? 1.4), fit = max(1, 1.12 / max(aspect, 0.3))
        return (400 + 190 * reach) * fit * zoom
    }

    private func tick() {
        let now = CACurrentMediaTime(); let dt = min(now - last, 0.05); last = now
        if !step(dt) { sleep() }
    }
    /// Moves the scene forward by `dt` seconds. Returns false once everything has settled. Tests call this directly.
    @discardableResult func step(_ dt: Double) -> Bool {
        clock += dt; let now = clock
        var moving = false
        if let s = sweep {
            let t = (now - s.start) / s.length
            expansion = s.from + (s.to - s.from) * min(max((t - 0.02) / 0.8, 0), 1)
            yaw = s.yaw + s.turn * Self.ease(t); gYaw = yaw; place(); moving = true
            if t >= 1 { sweep = nil; sweeping = false; expansion = s.to; gYaw = yaw; place() }
        } else if spin { gYaw += dt * 0.5; moving = true }
        let k = 1 - exp(-dt * 11)
        func close(_ v: inout Double, _ g: Double, _ e: Double) { if abs(g - v) > e { v += (g - v) * k; moving = true } else { v = g } }
        if sweep == nil { close(&yaw, gYaw, 0.0004) }; close(&pitch, gPitch, 0.0004); close(&zoom, zoomGoal, 0.0006); close(&reach, Self.ease(expansion), 0.0006)
        var goal = pan; if let s = selected, let c = centre(s) { goal += c.0 }
        for i in 0..<3 { close(&focus[i], goal[i], 0.02) }
        for (id, n) in nodes {
            let others = selected != nil && id != selected
            var o = others ? (isolate || ["display", "back", "outer"].contains(id) ? 0 : 0.12) : 1.0   // the covers would sit in front of the part
            if xray, selected == nil, ["display", "back", "frame", "outer"].contains(id) { o = 0.16 }
            var v = Double(n.opacity); close(&v, o, 0.004); n.opacity = v; n.isHidden = v < 0.01; n.castsShadow(v > 0.6)
        }
        let d = distance, cp = cos(pitch)
        camera.position = SCNVector3(focus.x + d * sin(yaw) * cp, focus.y + d * sin(pitch), focus.z + d * cos(yaw) * cp)
        camera.look(at: SCNVector3(focus.x, focus.y, focus.z), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        key?.position = SCNVector3(camera.position.x - d * 0.4 * cos(yaw), camera.position.y + d * 0.6, camera.position.z + d * 0.4 * sin(yaw)); key?.look(at: SCNVector3(focus.x, focus.y, focus.z))
        if layoutLabels(k) { moving = true }
        view?.needsDisplay = true
        return moving
    }
    private var zoomGoal: Double { if let s = selected, let c = centre(s) { return min(1, max(c.1 * 2.7 / (400 + 190 * reach), 0.12)) * gZoom }; return gZoom }

    // MARK: Callouts

    /// Uses this frame's camera directly. SceneKit's own projection lags one drawn frame behind.
    private func project(_ p: SIMD3<Double>, _ size: CGSize) -> CGPoint {
        let m = camera.simdWorldTransform, d = SIMD3(Double(m.columns.3.x), Double(m.columns.3.y), Double(m.columns.3.z))
        func dot(_ c: SIMD4<Float>) -> Double { (p.x - d.x) * Double(c.x) + (p.y - d.y) * Double(c.y) + (p.z - d.z) * Double(c.z) }
        let depth = max(-dot(m.columns.2), 1), k = size.height / 2 / tan(13 * .pi / 180) / depth      // the studio camera has a 26 degree field of view
        return CGPoint(x: size.width / 2 + dot(m.columns.0) * k, y: size.height / 2 + dot(m.columns.1) * k)
    }
    /// Labels sit in two columns with leader lines, spread so they never overlap.
    private func layoutLabels(_ k: Double) -> Bool {
        guard let view, ready else { return false }
        let size = view.bounds.size
        let show = labels && (expansion > 0.35 || selected != nil) && size.width > 420
        guard show else { if !callouts.items.isEmpty { callouts.items = []; heights = [:] }; return false }
        var left: [(String, CGPoint)] = [], right: [(String, CGPoint)] = [], moving = false, items: [CalloutView.Item] = []
        for p in parts where selected == nil || selected == p.id {
            guard let c = centre(p.id) else { continue }
            let pt = project(c.0, size)
            if pt.x < size.width / 2 { left.append((p.id, pt)) } else { right.append((p.id, pt)) }
        }
        // Keep the columns balanced so one side cannot fill up.
        while left.count > right.count + 2, let i = left.indices.max(by: { left[$0].1.x < left[$1].1.x }) { right.append(left.remove(at: i)) }
        while right.count > left.count + 2, let i = right.indices.min(by: { right[$0].1.x < right[$1].1.x }) { left.append(right.remove(at: i)) }
        for (side, list) in [(CGFloat(-1), left), (1, right)] {
            let sorted = list.sorted { $0.1.y < $1.1.y }, gap: CGFloat = 38, n = CGFloat(sorted.count), low: CGFloat = 92, high = size.height - 56
            var ys = sorted.map { min(max($0.1.y, low), high) }
            for i in ys.indices.dropFirst() { ys[i] = max(ys[i], ys[i-1] + gap) }
            if let t = ys.last, t > high { for i in ys.indices.reversed() { ys[i] = min(ys[i], high - CGFloat(ys.count - 1 - i) * min(gap, (high - low) / max(n - 1, 1))) } }
            for (i, e) in sorted.enumerated() {
                guard let part = parts.first(where: { $0.id == e.0 }) else { continue }
                let was = heights[e.0], jump = was == nil || was!.side != side, y = jump ? ys[i] : was!.y + (ys[i] - was!.y) * k
                if abs(y - ys[i]) > 0.4 { moving = true }
                heights[e.0] = (side, y)
                items.append(.init(name: part.name, badge: badge(part), side: side, y: y, target: e.1))
            }
        }
        callouts.ink = ink; callouts.dim = dim; callouts.accent = accent; callouts.items = items
        return moving
    }
}

/// Draws part names and leader lines above the 3D view. An ordinary view on the main thread, because a SpriteKit
/// overlay is drawn on SceneKit's render thread and crashed when labels changed mid-frame.
final class CalloutView: NSView {
    struct Item { let name: String, badge: String?, side: CGFloat, y: CGFloat, target: CGPoint }
    var items: [Item] = [] { didSet { needsDisplay = true } }
    var ink = NSColor.white, dim = NSColor.gray, accent = NSColor.systemBlue
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    override func draw(_ dirty: NSRect) {
        for i in items {
            let name = NSAttributedString(string: i.name, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: ink])
            let note = i.badge.map { NSAttributedString(string: $0, attributes: [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: dim]) }
            let a = name.size(), b = note?.size() ?? .zero, w = max(a.width, b.width), h = a.height + b.height, edge: CGFloat = i.side < 0 ? 18 : bounds.width - 18
            let inner = edge - i.side * (w + 8), line = NSBezierPath()
            line.move(to: NSPoint(x: inner, y: i.y)); line.line(to: NSPoint(x: inner - i.side * 14, y: i.y)); line.line(to: i.target)
            dim.withAlphaComponent(0.6).setStroke(); line.lineWidth = 1; line.stroke()
            accent.setFill(); NSBezierPath(ovalIn: NSRect(x: i.target.x - 2.6, y: i.target.y - 2.6, width: 5.2, height: 5.2)).fill()
            func x(_ s: NSSize) -> CGFloat { i.side < 0 ? edge : edge - s.width }
            name.draw(at: NSPoint(x: x(a), y: i.y + h / 2 - a.height)); note?.draw(at: NSPoint(x: x(b), y: i.y - h / 2))
        }
    }
}

private extension SCNNode { func castsShadow(_ on: Bool) { if castsShadow != on { enumerateHierarchy { n, _ in n.castsShadow = on } } } }

/// SceneKit surface with Mac gestures: drag to orbit, Shift-drag or right-drag to slide, scroll or pinch to zoom, click to select.
struct StageView: NSViewRepresentable {
    let stage: TeardownStage
    final class Surface: SCNView {
        weak var stage: TeardownStage?
        private var travelled: CGFloat = 0
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window == nil { stage?.sleep() } else { stage?.wake() } }
        override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); stage?.wake() }
        override func mouseDown(with e: NSEvent) { travelled = 0; window?.makeFirstResponder(self) }
        override func mouseDragged(with e: NSEvent) { travelled += abs(e.deltaX) + abs(e.deltaY); if e.modifierFlags.contains(.shift) { stage?.slide(e.deltaX, e.deltaY) } else { stage?.orbit(e.deltaX, e.deltaY) } }
        override func rightMouseDragged(with e: NSEvent) { stage?.slide(e.deltaX, e.deltaY) }
        override func mouseUp(with e: NSEvent) {
            guard travelled < 4, let stage else { return }
            let p = convert(e.locationInWindow, from: nil)
            let hits = hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .ignoreHiddenNodes: true])
            stage.pick(hits.first { h in var n: SCNNode? = h.node; while let c = n { if c.opacity < 0.3 { return false }; n = c.parent }; return true }?.node)
        }
        override func scrollWheel(with e: NSEvent) { stage?.magnify(exp(-e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.004 : 0.05))) }
        override func magnify(with e: NSEvent) { stage?.magnify(1 / (1 + e.magnification)) }
        override func keyDown(with e: NSEvent) {
            switch e.specialKey { case .leftArrow: stage?.orbit(-24, 0); case .rightArrow: stage?.orbit(24, 0); case .upArrow: stage?.orbit(0, 18); case .downArrow: stage?.orbit(0, -18)
            default: if e.characters == "+" || e.characters == "=" { stage?.magnify(0.88) } else if e.characters == "-" { stage?.magnify(1.14) } else if e.keyCode == 53 { stage?.selected = nil } else { super.keyDown(with: e) } }
        }
    }
    func makeNSView(context: Context) -> Surface {
        let v = Surface(frame: .zero); v.stage = stage; stage.view = v
        v.scene = stage.scene; v.pointOfView = stage.camera; v.antialiasingMode = .multisampling4X; v.backgroundColor = .clear; v.rendersContinuously = false
        stage.callouts.frame = v.bounds; stage.callouts.autoresizingMask = [.width, .height]; v.addSubview(stage.callouts)
        v.setAccessibilityElement(true); v.setAccessibilityRole(.image); v.setAccessibilityLabel("3D teardown. Use the parts list to select a part, the arrow keys to turn the model, and plus or minus to zoom.")
        return v
    }
    func updateNSView(_ v: Surface, context: Context) { stage.view = v; stage.wake() }
    static func dismantleNSView(_ v: Surface, coordinator: ()) { v.stage?.sleep() }
}

struct TeardownView: View {
    @Environment(\.ft) private var t
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var stage = TeardownStage()
    private var motion: Double { still ? 0 : t.motion }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                StageView(stage: stage)
                if !stage.ready { VStack(spacing: 8) { ProgressView(value: stage.loaded).frame(width: 180); Text("Building the model").font(t.font(12)).foregroundStyle(t.cDim) } }
            }
            .overlay(alignment: .topLeading) { heading.padding(20) }
            .overlay(alignment: .bottom) { controls.padding(16) }
            Rectangle().fill(t.cLine).frame(width: 1)
            side.frame(width: 288)
        }
        .background { t.cBackground }      // the closure form stays out of the title bar area
        .onAppear { if let w = app.wantedModel, let s = PhoneShape.all.first(where: { $0.name == w }) { app.wantedModel = nil; stage.picked = true; choose(s) } else if let s = PhoneShape.all.first(where: { $0.name == app.device.snap.spec?.name }) { if stage.shape.name != s.name, !stage.picked { choose(s) } }; paint(); stage.load(); if let p = app.wantedPart { app.wantedPart = nil; stage.show(p) } }
        .onChange(of: t) { paint(); stage.wake() }
        .onChange(of: app.results.count) { stage.wake() }
    }

    private func choose(_ s: PhoneShape) { stage.shape = s; stage.finish = PhoneAssembly.finishes(s.spec)[0]; stage.load() }
    private func paint() {
        stage.scene.background.contents = Mat.color(t.background); stage.ink = Mat.color(t.text); stage.dim = Mat.color(t.dim); stage.accent = Mat.color(t.accent)
        stage.badge = { part in worst(part).map(\.rawValue) }
    }
    /// The most serious result from this session's checks for a part, or nil when it has not been tested.
    private func worst(_ p: TeardownPart) -> CheckState? {
        guard stage.shape.name == app.device.snap.spec?.name else { return nil }
        let found = app.currentResults.filter { p.checks.contains($0.checkID) }.map(\.outcome.state)
        return [CheckState.failed, .investigate, .minor, .inconclusive, .manual, .passed].first { found.contains($0) }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Teardown").font(t.font(25, .semibold)).foregroundStyle(t.cText).accessibilityAddTraits(.isHeader)
            Text("\(stage.shape.name), \(stage.finish.name.lowercased())").font(t.font(13)).foregroundStyle(t.cDim)
        }.allowsHitTesting(false)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button { stage.toggleExpand(motion: motion) } label: { Label(stage.expandedGoal ? "Assemble" : "Expand", systemImage: stage.expandedGoal ? "square.stack.3d.down.right.fill" : "square.3.layers.3d.down.right") }
                .buttonStyle(FTButton(prominent: true)).keyboardShortcut("e").disabled(!stage.ready).help("Separate every part while the camera circles the phone (⌘E)")
            Slider(value: Binding(get: { stage.expansion }, set: { stage.setExpansion($0) }), in: 0...1).frame(width: 130).disabled(!stage.ready).help("Set how far the parts are separated").accessibilityLabel("Separation")
            Menu { ForEach(TeardownStage.Preset.allCases, id: \.self) { p in Button(p.rawValue) { stage.look(p) } } } label: { Label("View", systemImage: "view.3d") }.menuStyle(.borderlessButton).fixedSize()
            Menu {
                Picker("Model", selection: Binding(get: { stage.shape.name }, set: { n in if let s = PhoneShape.all.first(where: { $0.name == n }) { stage.picked = true; choose(s) } })) {
                    ForEach(Array(Set(PhoneShape.all.map(\.spec.year))).sorted(by: >), id: \.self) { y in SwiftUI.Section(String(y)) { ForEach(PhoneShape.all.filter { $0.spec.year == y }, id: \.name) { Text($0.name).tag($0.name) } } }
                }
                Picker("Colour", selection: Binding(get: { stage.finish.name }, set: { n in if let f = PhoneAssembly.finishes(stage.shape.spec).first(where: { $0.name == n }) { stage.finish = f; stage.load() } })) { ForEach(PhoneAssembly.finishes(stage.shape.spec)) { Text($0.name).tag($0.name) } }
            } label: { Label("Phone", systemImage: "iphone.gen3") }.menuStyle(.borderlessButton).fixedSize()
            toggle("Labels", "tag", $stage.labels); toggle("See-through", "circle.lefthalf.filled", $stage.xray); toggle("Turntable", "arrow.triangle.2.circlepath", $stage.spin)
        }
        .font(t.font(12.5)).foregroundStyle(t.cText).padding(10)
        .background(RoundedRectangle(cornerRadius: t.radius + 4, style: .continuous).fill(.regularMaterial)).overlay(RoundedRectangle(cornerRadius: t.radius + 4, style: .continuous).strokeBorder(t.cLine))
    }
    private func toggle(_ name: String, _ icon: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { Image(systemName: icon) }.toggleStyle(.button).help(name).accessibilityLabel(name)
    }

    private var side: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let p = stage.parts.first(where: { $0.id == stage.selected }) { detail(p) } else { list }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }.background { t.cPanel }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Parts").font(t.font(13, .semibold)).foregroundStyle(t.cText).padding(.bottom, 6)
            ForEach(stage.parts) { p in
                Button { stage.selected = p.id } label: {
                    HStack { Text(p.name).font(t.font(13)).foregroundStyle(t.cText); Spacer(); if let s = worst(p) { StateMark(state: s, short: true).help(s.rawValue) } }.padding(.vertical, 6).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Rectangle().fill(t.cLine).frame(height: 1)
            }
            Text("This is a hand-built reconstruction. The outside and the screen follow Apple's published sizes, and the parts listed are ones this model has. Where they sit inside, their shapes and their markings are illustrative" + (stage.shape.name == "iPhone 15" ? "." : ", and simpler than on our iPhone 15 model."))
                .font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            Text("Drag to turn, Shift-drag to slide, scroll to zoom, click a part to open it.").font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
    }

    @ViewBuilder private func detail(_ p: TeardownPart) -> some View {
        Button { stage.selected = nil } label: { Label("All parts", systemImage: "chevron.left").font(t.font(12)) }.buttonStyle(.plain).foregroundStyle(t.cAccent)
        Text(p.name).font(t.font(20, .semibold)).foregroundStyle(t.cText)
        if let s = worst(p) { StateMark(state: s) } else { StateMark(state: .notTested) }
        Text(p.role).font(t.font(13)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
        let facts = live(p)
        if !facts.isEmpty { VStack(alignment: .leading, spacing: 9) { Text("From your iPhone now").font(t.font(11.5, .semibold)).foregroundStyle(t.cDim); ForEach(facts, id: \.0) { Fact(label: $0.0, value: $0.1) } } }
        Bullets(title: "What goes wrong", items: [p.faults])
        if let c = p.caution { Label(c, systemImage: "exclamationmark.triangle").font(t.font(12.5)).foregroundStyle(t.cWarn).fixedSize(horizontal: false, vertical: true) }
        Toggle("Show the parts around it", isOn: Binding(get: { !stage.isolate }, set: { stage.isolate = !$0 })).font(t.font(12.5)).toggleStyle(.switch).controlSize(.small)
        Button("Open \(p.section.title)") { app.go(p.section) }.buttonStyle(FTButton(prominent: true))
    }
    private func live(_ p: TeardownPart) -> [(String, String?)] {
        let s = app.device.snap
        guard app.device.isConnected, s.spec?.name == stage.shape.name else { return [] }
        switch p.id {
        case "battery": return [("Charge cycles", s.cycles.map(String.init)), ("Estimated health", s.healthEstimate.map { String(format: "%.1f%%", $0) }), ("Temperature", s.celsius.map { String(format: "%.1f °C", $0) })]
        case "usbc", "magsafe": return [("Charge", s.percent.map { "\(Int($0))%" }), ("Charging", s.charging.map { $0 ? "Yes" : "No" })]
        case "board": return [("Chip", s.spec?.chip)]
        case "camera": return (s.spec?.rearCameras ?? []).prefix(2).enumerated().map { ("Published camera \($0.offset + 1)", $0.element) }
        case "truedepth": return [("Published front camera", s.spec?.front)]
        case "display": return [("Published display", s.spec?.display)]
        default: return []
        }
    }
}
