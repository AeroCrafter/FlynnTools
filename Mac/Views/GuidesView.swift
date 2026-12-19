import SwiftUI

/// Every guide, with a list on the left and the steps on the right.
struct GuidesView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var picked = Guide.all[0].id
    @State private var q = ""
    @State private var done: Set<Int> = []
    var body: some View {
        let shown = Guide.all.filter { q.isEmpty || ($0.title + " " + $0.summary + " " + $0.steps.joined(separator: " ")).localizedCaseInsensitiveContains(q) }
        let g = Guide.all.first { $0.id == picked } ?? Guide.all[0]
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField("Search guides", text: $q).textFieldStyle(.roundedBorder).padding(12)
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(shown) { x in
                            Button { picked = x.id; done = [] } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: x.icon).frame(width: 20).foregroundStyle(x.id == picked ? t.cAccent : t.cDim)
                                    VStack(alignment: .leading, spacing: 1) { Text(x.title).font(t.font(12.5, x.id == picked ? .semibold : .regular)).foregroundStyle(t.cText).lineLimit(2); Text(x.level.rawValue + " · \(x.minutes) min").font(t.font(10.5)).foregroundStyle(t.cDim) }
                                    Spacer(minLength: 0)
                                }.padding(.horizontal, 10).padding(.vertical, 7).background(RoundedRectangle(cornerRadius: 8).fill(x.id == picked ? t.cAccent.opacity(0.12) : .clear)).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        if shown.isEmpty { Text("No guide matches.").font(t.font(12)).foregroundStyle(t.cDim).padding() }
                    }.padding(.horizontal, 8)
                }
            }.frame(width: 270).background(t.cPanel.opacity(0.5))
            Rectangle().fill(t.cLine).frame(width: 1)
            Scroller {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: g.icon).font(.system(size: 26)).foregroundStyle(t.cAccent).frame(width: 52, height: 52).background(RoundedRectangle(cornerRadius: 13).fill(t.cAccent.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(g.title).font(t.font(24, .bold)).foregroundStyle(t.cText).accessibilityAddTraits(.isHeader)
                            Text(g.summary).font(t.font(13.5)).foregroundStyle(t.cDim)
                            HStack(spacing: 8) { badge(g.level.rawValue, g.level == .everyone ? t.cGood : g.level == .careful ? t.cWarn : t.cBad); badge("About \(g.minutes) min", t.cDim) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(g.steps.enumerated()), id: \.offset) { n, step in
                            Button { if done.contains(n) { done.remove(n) } else { done.insert(n) } } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    ZStack {
                                        Circle().fill(done.contains(n) ? t.cGood : t.cAccent.opacity(0.15)).frame(width: 28, height: 28)
                                        if done.contains(n) { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white) } else { Text("\(n + 1)").font(t.digits(13, .bold)).foregroundStyle(t.cAccent) }
                                    }
                                    Text(step).font(t.font(14)).foregroundStyle(done.contains(n) ? t.cDim : t.cText).strikethrough(done.contains(n), color: t.cDim).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                                }.padding(12).card(t).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("Step \(n + 1): \(step)").accessibilityAddTraits(done.contains(n) ? .isSelected : [])
                        }
                    }
                    if !g.notes.isEmpty { ForEach(g.notes, id: \.self) { n in Label { Text(n).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "lightbulb").foregroundStyle(t.cWarn) }.font(t.font(13)).foregroundStyle(t.cText) } }
                    HStack {
                        if let s = g.opens { Button("Open \(s.title)") { app.go(s) }.buttonStyle(FTButton(prominent: true)) }
                        Spacer()
                        if let src = g.source { Text("Based on " + src).font(t.font(11.5)).foregroundStyle(t.cDim) }
                    }
                    Text("Click a step to tick it off.").font(t.font(11.5)).foregroundStyle(t.cDim)
                }.padding(28).frame(maxWidth: 780, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
            }.frame(maxHeight: .infinity, alignment: .top)
        }
        .onChange(of: app.wantedGuide, initial: true) { if let w = app.wantedGuide { picked = w; q = ""; done = []; app.wantedGuide = nil } }
    }
    private func badge(_ s: String, _ c: Color) -> some View { Text(s).font(t.font(11, .medium)).foregroundStyle(c).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(c.opacity(0.13))) }
}
