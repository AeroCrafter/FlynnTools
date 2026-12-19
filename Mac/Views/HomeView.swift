import SwiftUI

/// The Device hub's first page: a home screen with no iPhone, "Reading" while the first reading runs, then everything on one page.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        if app.device.isReading { ReadingView() }
        else if app.device.isConnected { DashboardView() }
        else { WelcomeView() }
    }
}

// MARK: - Reading

/// Three dots that sweep back and forth. Still when Reduce Motion is on.
struct ReadingDots: View {
    @Environment(\.ft) private var t
    @Environment(\.accessibilityReduceMotion) private var reduce
    var size: CGFloat = 12
    var body: some View {
        TimelineView(.animation(paused: reduce || t.motion == 0)) { tl in
            // A highlight travels 0 → 2 → 0, and each dot lights up as it passes.
            let x = reduce || t.motion == 0 ? 1 : pingPong(tl.date.timeIntervalSinceReferenceDate * 1.6 * max(t.motion, 0.4))
            HStack(spacing: size * 0.7) {
                ForEach(0..<3, id: \.self) { i in
                    let near = max(0, 1 - abs(x - Double(i)))
                    Circle().fill(t.cAccent.opacity(0.28 + 0.72 * near)).frame(width: size, height: size).scaleEffect(0.75 + 0.45 * near).offset(y: -size * 0.45 * near)
                }
            }
        }
        .frame(height: size * 2.2).accessibilityHidden(true)
    }
    private func pingPong(_ v: Double) -> Double { let p = v.truncatingRemainder(dividingBy: 4); return p < 2 ? p : 4 - p }
}

struct ReadingView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let s = app.device.snap
        VStack(spacing: 18) {
            Spacer()
            if let spec = s.spec { PhonePicture(spec: spec, colour: app.colour(for: s), angle: .frontSide).frame(width: 190, height: 250) }
            else { Image(systemName: "iphone.gen3").font(.system(size: 92, weight: .thin)).foregroundStyle(t.cAccent.opacity(0.7)) }
            HStack(alignment: .lastTextBaseline, spacing: 10) { Text("Reading").font(t.font(30, .semibold)).foregroundStyle(t.cText); ReadingDots(size: 10) }
            Text(steps).font(t.font(13)).foregroundStyle(t.cDim).multilineTextAlignment(.center).frame(maxWidth: 420)
            Text(app.device.transport == "Wi-Fi" ? "Over Wi-Fi this takes a little longer. A cable is quicker." : "Keep the iPhone unlocked.").font(t.font(12)).foregroundStyle(t.cDim.opacity(0.8))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine).accessibilityLabel("Reading the iPhone. \(steps)")
    }
    private var steps: String {
        let s = app.device.snap
        if s.info == nil { return "Asking the iPhone who it is" }
        if s.battery == nil { return "\(s.modelName ?? "iPhone"): reading the battery" }
        if s.storage == nil { return "\(s.modelName ?? "iPhone"): reading storage" }
        return "\(s.modelName ?? "iPhone"): reading activation, network and settings"
    }
}

// MARK: - Picture of the phone

/// A FlynnTools render of the model in its colour, drawn the first time it is needed.
struct PhonePicture: View {
    let spec: PhoneSpec, colour: String, angle: PhoneRender.Angle
    @Environment(\.ft) private var t
    @State private var image: NSImage?
    @State private var key = ""
    var body: some View {
        let want = spec.name + colour + angle.rawValue
        ZStack {
            if let image, key == want { Image(nsImage: image).resizable().interpolation(.high).scaledToFit().transition(.opacity) }
            else { Image(systemName: spec.hasFaceID ? "iphone.gen3" : "iphone.gen1").resizable().scaledToFit().fontWeight(.ultraLight).foregroundStyle(t.cDim.opacity(0.35)).padding(30) }
        }
        .task(id: want) {
            if let s = PhoneRender.stored(spec, colour: colour, angle: angle) { image = s; key = want; return }
            // Let the page appear first, then draw.
            try? await Task.sleep(for: .milliseconds(60))
            image = PhoneRender.draw(spec, colour: colour, angle: angle); key = want
        }
        .accessibilityLabel("\(spec.name) in \(colour)")
    }
}

// MARK: - Home screen

struct WelcomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        Scroller {
            VStack(alignment: .leading, spacing: 22) {
                hero
                if !recent.isEmpty { recentPanel }
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text("Guides").font(t.font(17, .semibold)).foregroundStyle(t.cText); Spacer(); Button("All guides") { app.go(.guides) }.buttonStyle(.plain).font(t.font(12.5)).foregroundStyle(t.cAccent) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                        ForEach(Guide.all.prefix(8)) { g in GuideCard(guide: g) }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("What FlynnTools does").font(t.font(17, .semibold)).foregroundStyle(t.cText)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                        ForEach(Hub.allCases.filter { $0 != .home }) { h in
                            Button { app.open(h) } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: h.icon).font(.system(size: 18)).foregroundStyle(t.cAccent).frame(width: 26)
                                    VStack(alignment: .leading, spacing: 3) { Text(h.title).font(t.font(13.5, .semibold)).foregroundStyle(t.cText); Text(h.blurb).font(t.font(12)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
                                    Spacer(minLength: 0)
                                }.padding(14).frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading).card(t).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Text("FlynnTools is independent and is not made, sponsored or endorsed by Apple. iPhone, iOS, Finder and Face ID are trademarks of Apple Inc.").font(t.font(11)).foregroundStyle(t.cDim.opacity(0.85))
            }
            .padding(28).frame(maxWidth: 1180, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private var hero: some View {
        let missing = app.device.link == .helperMissing
        return HStack(alignment: .center, spacing: 30) {
            VStack(alignment: .leading, spacing: 14) {
                Text(missing ? "One step before you start" : "Connect an iPhone").font(t.font(32, .bold)).foregroundStyle(t.cText)
                Text(missing ? "FlynnTools needs its device helper to talk to an iPhone." : "Everything about it appears on one page: model, iOS, battery, storage, activation, network and more. Nothing leaves this Mac.").font(t.font(14)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 520, alignment: .leading)
                if missing { HelperPanel() } else {
                    VStack(alignment: .leading, spacing: 10) {
                        step(1, "cable.connector", "Plug it in with a data cable", "Or use Wi-Fi once it has been set up over a cable.")
                        step(2, "lock.open", "Unlock it", "Enter the passcode if it asks.")
                        step(3, "checkmark.shield", "Tap Trust on the iPhone", "Only the first time on this Mac.")
                    }
                    HStack(spacing: 10) {
                        if app.device.link == .searching { ReadingDots(size: 7); Text("Looking for an iPhone").font(t.font(12.5)).foregroundStyle(t.cDim) }
                        else if case .away(let why) = app.device.link { Image(systemName: "info.circle").foregroundStyle(t.cDim); Text(why).font(t.font(12.5)).foregroundStyle(t.cDim).lineLimit(2) }
                        Spacer(minLength: 0)
                        Button("Try again") { Task { await app.device.refreshAll() } }.buttonStyle(FTButton())
                        Button("It doesn't appear") { app.openGuide("notfound") }.buttonStyle(FTButton())
                    }.frame(maxWidth: 520)
                }
            }
            Spacer(minLength: 0)
            ConnectArt().frame(width: 250, height: 250)
        }
        .padding(28).frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(LinearGradient(colors: [t.cAccent.opacity(t.dark ? 0.18 : 0.12), t.cAccent2.opacity(t.dark ? 0.10 : 0.06), t.cPanel], startPoint: .topLeading, endPoint: .bottomTrailing)) }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(t.cLine))
    }
    private func step(_ n: Int, _ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Text("\(n)").font(t.digits(13, .bold)).foregroundStyle(t.cAccent).frame(width: 26, height: 26).background(Circle().fill(t.cAccent.opacity(0.15)))
            VStack(alignment: .leading, spacing: 1) { Label(title, systemImage: icon).font(t.font(13.5, .semibold)).foregroundStyle(t.cText); Text(detail).font(t.font(12)).foregroundStyle(t.cDim) }
        }
    }

    /// One row per phone, newest first, from saved inspections.
    private var recent: [Session] {
        var seen = Set<String>()
        return app.history.sessions.sorted { $0.date > $1.date }.filter { seen.insert($0.snapshot.phone ?? $0.id.uuidString).inserted }.prefix(4).map { $0 }
    }
    private var recentPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Seen before").font(t.font(17, .semibold)).foregroundStyle(t.cText); Spacer(); Button("History") { app.go(.history) }.buttonStyle(.plain).font(t.font(12.5)).foregroundStyle(t.cAccent) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(recent) { s in
                    HStack(spacing: 12) {
                        Image(systemName: "iphone.gen3").font(.system(size: 22)).foregroundStyle(t.cAccent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.model).font(t.font(13.5, .semibold)).foregroundStyle(t.cText)
                            Text([s.snapshot.info?["ProductVersion"]?.string.map { "iOS " + $0 }, s.date.formatted(date: .abbreviated, time: .omitted)].compactMap { $0 }.joined(separator: " · ")).font(t.font(12)).foregroundStyle(t.cDim)
                        }
                        Spacer(minLength: 0)
                    }.padding(14).card(t)
                }
            }
        }
    }
}

/// A phone and a cable, drawn with symbols. Moves gently unless motion is off.
struct ConnectArt: View {
    @Environment(\.ft) private var t
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        TimelineView(.animation(paused: reduce || t.motion == 0)) { tl in
            let p = reduce || t.motion == 0 ? 0.5 : (sin(tl.date.timeIntervalSinceReferenceDate * 1.3) + 1) / 2
            ZStack {
                Circle().fill(RadialGradient(colors: [t.cAccent.opacity(0.30), .clear], center: .center, startRadius: 10, endRadius: 125))
                Image(systemName: "iphone.gen3").font(.system(size: 120, weight: .ultraLight)).foregroundStyle(t.cText.opacity(0.9))
                Image(systemName: "cable.connector").font(.system(size: 30, weight: .regular)).foregroundStyle(t.cAccent).rotationEffect(.degrees(180)).offset(y: 92 + 8 * p)
                Circle().strokeBorder(t.cAccent.opacity(0.35 * (1 - p)), lineWidth: 2).frame(width: 170 + 50 * p, height: 170 + 50 * p)
            }
        }.accessibilityHidden(true)
    }
}

struct GuideCard: View {
    let guide: Guide
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        Button { app.openGuide(guide.id) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Image(systemName: guide.icon).font(.system(size: 17)).foregroundStyle(t.cAccent); Spacer(); Text("\(guide.minutes) min").font(t.font(11)).foregroundStyle(t.cDim) }
                Text(guide.title).font(t.font(13.5, .semibold)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
                Text(guide.summary).font(t.font(12)).foregroundStyle(t.cDim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }.padding(14).frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading).card(t).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

extension View {
    /// The standard card: panel colour, hairline border, the theme's corner radius.
    func card(_ t: FTTheme, radius: Double? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? max(t.radius, 10), style: .continuous)
        return background { if t.glass { shape.fill(.ultraThinMaterial) }; shape.fill(t.cPanel) }.overlay(shape.strokeBorder(t.cLine))
    }
}
