import SwiftUI
import Charts

struct Panel<Content: View, Trailing: View>: View {
    @Environment(\.ft) private var t
    @Environment(AppModel.self) private var app
    let title: String?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    init(_ title: String? = nil, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) { self.title = title; self.trailing = trailing(); self.content = content() }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        VStack(alignment: .leading, spacing: app.compact ? 8 : 12) {
            if let title { HStack(alignment: .firstTextBaseline) { Text(title).font(t.font(13, .semibold)).foregroundStyle(t.cText); Spacer(minLength: 8); trailing } }
            content
        }
        .padding(app.compact ? 10 : 15).frame(maxWidth: .infinity, alignment: .topLeading)
        .background { if t.glass { shape.fill(.ultraThinMaterial) }; shape.fill(t.cPanel) }
        .overlay(shape.strokeBorder(t.cLine, lineWidth: 1))
    }
}
extension Panel where Trailing == EmptyView {
    init(_ title: String? = nil, @ViewBuilder content: () -> Content) { self.init(title, trailing: { EmptyView() }, content: content) }
}

extension CheckState {
    func color(_ t: FTTheme) -> Color {
        switch self { case .passed: t.cGood; case .minor, .manual, .experimental: t.cWarn; case .investigate: t.cWarn; case .failed: t.cBad; default: t.cDim }
    }
}
struct StateMark: View {
    @Environment(\.ft) private var t
    let state: CheckState
    var short = false
    var body: some View {
        HStack(spacing: 5) { Image(systemName: state.symbol); if !short { Text(state.rawValue) } }
            .font(t.font(11.5, .medium)).foregroundStyle(state.color(t)).fixedSize()
            .accessibilityElement(children: .ignore).accessibilityLabel(state.rawValue)
    }
}

/// Set by the page drawing tool, because a scroll view cannot be drawn without a visible window.
private struct UnrolledKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var unrolled: Bool { get { self[UnrolledKey.self] } set { self[UnrolledKey.self] = newValue } } }
/// A scroll view, or the bare content when pages are being drawn to a file.
struct Scroller<C: View>: View {
    @Environment(\.unrolled) private var flat
    @ViewBuilder var content: C
    var body: some View { if flat { content } else { ScrollView { content } } }
}

struct Page<Content: View>: View {
    @Environment(\.ft) private var t
    @Environment(AppModel.self) private var app
    let title: String, lead: String
    @ViewBuilder var content: Content
    init(_ title: String, _ lead: String, @ViewBuilder content: () -> Content) { self.title = title; self.lead = lead; self.content = content() }
    var body: some View {
        Scroller {
            VStack(alignment: .leading, spacing: app.compact ? 10 : 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(t.font(25, .semibold)).foregroundStyle(t.cText).accessibilityAddTraits(.isHeader)
                    Text(lead).font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 720, alignment: .leading)
                }
                content
            }
            .padding(app.compact ? 16 : 24).frame(maxWidth: 1240, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .top)
        }
    }
}

struct FTButton: ButtonStyle {
    @Environment(\.ft) private var t
    @Environment(\.isEnabled) private var on
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(t.radius, 9), style: .continuous)
        let ink = FTTheme.contrast(0xFFFFFF, t.accent) >= 4.5 ? Color.white : Color.black
        configuration.label.font(t.font(12.5, .medium)).padding(.horizontal, 12).padding(.vertical, 6.5)
            .foregroundStyle(prominent ? ink : t.cText)
            .background(shape.fill(prominent ? t.cAccent : t.cLine.opacity(configuration.isPressed ? 0.9 : 0.45)))
            .overlay(shape.strokeBorder(prominent ? .clear : t.cLine)).opacity(on ? (configuration.isPressed ? 0.8 : 1) : 0.45).contentShape(shape)
    }
}

struct Series: View {
    @Environment(\.ft) private var t
    let points: [(Date, Double)]
    let unit: String
    var color: Color? = nil
    var height: CGFloat = 150
    @State private var hover: Date?
    var body: some View {
        if points.count < 2 {
            Text(points.isEmpty ? "No readings yet." : "One reading so far. The graph starts at two.").font(t.font(12)).foregroundStyle(t.cDim).frame(maxWidth: .infinity, minHeight: 60)
        } else {
            let c = color ?? t.cAccent
            let lo = points.map(\.1).min()!, hi = points.map(\.1).max()!, pad = max((hi - lo) * 0.15, abs(hi) * 0.004 + 0.01)
            let near = hover.flatMap { h in points.min { abs($0.0.timeIntervalSince(h)) < abs($1.0.timeIntervalSince(h)) } }
            Chart {
                ForEach(Array(Stretch.split(points).enumerated()), id: \.offset) { n, run in ForEach(run, id: \.0) { p in
                    if t.graph == .area { AreaMark(x: .value("Time", p.0), yStart: .value("Base", lo - pad), yEnd: .value(unit, p.1), series: .value("Stretch", n)).foregroundStyle(LinearGradient(colors: [c.opacity(0.28), c.opacity(0.02)], startPoint: .top, endPoint: .bottom)) }
                    LineMark(x: .value("Time", p.0), y: .value(unit, p.1), series: .value("Stretch", n)).foregroundStyle(c).lineStyle(StrokeStyle(lineWidth: 1.8)).interpolationMethod(t.graph == .step ? .stepEnd : .linear)
                    if run.count == 1 { PointMark(x: .value("Time", p.0), y: .value(unit, p.1)).foregroundStyle(c).symbolSize(14) }
                } }
                if let n = near {
                    RuleMark(x: .value("Time", n.0)).foregroundStyle(t.cDim.opacity(0.5))
                    PointMark(x: .value("Time", n.0), y: .value(unit, n.1)).foregroundStyle(c)
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            Text("\(n.1.formatted(.number.precision(.fractionLength(0...2)))) \(unit)  \(n.0.formatted(date: .omitted, time: .shortened))").font(t.digits(11)).foregroundStyle(t.cText).padding(5).background(t.cPanel, in: RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(t.cLine))
                        }
                }
            }
            .chartYScale(domain: (lo - pad)...(hi + pad)).chartXSelection(value: $hover)
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(t.cLine); AxisValueLabel().font(t.digits(10)).foregroundStyle(t.cDim) } }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel().font(t.digits(10)).foregroundStyle(t.cDim) } }
            .frame(height: height).accessibilityLabel("Graph of \(unit), from \(lo.formatted()) to \(hi.formatted())")
        }
    }
}

struct Fact: View {
    @Environment(\.ft) private var t
    let label: String, value: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(t.font(11)).foregroundStyle(t.cDim)
            Text(value ?? "Not supplied").font(t.digits(15, .medium)).foregroundStyle(value == nil ? t.cDim : t.cText).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// One button that fetches the device helper.
struct HelperPanel: View {
    @Environment(\.ft) private var t
    @Environment(AppModel.self) private var app
    @State private var step: String?
    @State private var problem: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FlynnTools talks to the iPhone through a free program called pymobiledevice3. It goes in FlynnTools' own folder, needs no password, and comes from pypi.org, the usual source for Python programs.").font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            if HelperSetup.base() == nil {
                Text("Your Mac first needs Apple's free Command Line Tools. Press the button, agree in Apple's window, and come back when it finishes.").font(t.font(13)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
                Button("Get Apple's tools") { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select"); p.arguments = ["--install"]; try? p.run() }.buttonStyle(FTButton(prominent: true))
            } else if let step { HStack(spacing: 10) { ProgressView().controlSize(.small); Text(step).font(t.font(13)).foregroundStyle(t.cText) } }
            else { Button("Install the device helper") { install() }.buttonStyle(FTButton(prominent: true)) }
            if let problem { Text(problem).font(t.font(12.5)).foregroundStyle(t.cBad).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
        }
    }
    private func install() {
        problem = nil; step = "Starting"
        Task {
            do { try await Task.detached { try HelperSetup.install { s in Task { @MainActor in if step != nil { step = s } } } }.value; step = nil; await app.device.refreshAll() }
            catch { step = nil; problem = "It could not be installed. Check the internet connection and try again. \(error.localizedDescription)" }
        }
    }
}

struct Away: View {
    @Environment(\.ft) private var t
    @Environment(AppModel.self) private var app
    var body: some View {
        let missing = app.device.link == .helperMissing
        Panel(missing ? "Device helper not installed" : app.device.link == .searching ? "Looking for your iPhone" : "No iPhone connected") {
            if missing {
                HelperPanel()
            } else { Text(BridgeError(kind: .noDevice, message: "").recovery).font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
            Text("Live readings appear here once it connects. History, reports, the teardown and manual checks work without it.").font(t.font(13)).foregroundStyle(t.cDim)
            Button("Try again") { Task { await app.device.refreshAll() } }.buttonStyle(FTButton())
        }
    }
}

struct Bullets: View {
    @Environment(\.ft) private var t
    let title: String, items: [String]
    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                if !title.isEmpty { Text(title).font(t.font(11.5, .semibold)).foregroundStyle(t.cDim) }
                ForEach(items, id: \.self) { Text($0).font(t.font(12.5)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            }
        }
    }
}
