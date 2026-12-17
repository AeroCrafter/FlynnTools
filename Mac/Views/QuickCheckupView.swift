import SwiftUI

struct QuickCheckupView: View {
    @Environment(\.ft) private var t
    @Environment(AppModel.self) private var app
    let full: () -> Void
    private var phone: String? { app.device.snap.phone }
    private var check: QuickCheck? { phone.flatMap { app.quick.checks[$0] } }
    private var spec: PhoneSpec? { app.device.snap.spec }

    var body: some View {
        Page("Phone Checkup", "Plug the iPhone into this Mac. FlynnTools reads what it can, then asks for a few quick actions.") {
            if let c = check {
                Picker("This iPhone is", selection: Binding(get: { c.isUsed }, set: { u in if let p = phone { app.quick.change(p) { $0.used = u; $0.saved = false }; read() } })) { Text("New").tag(false); Text("Used").tag(true) }.pickerStyle(.segmented).fixedSize().help("A used phone may have an older battery, but must not be locked to someone else.")
                verdict(c)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) { hands(c).frame(minWidth: 380); VStack(spacing: 16) { automatic(c); phoneApp(c) }.frame(minWidth: 320) }
                    VStack(spacing: 16) { hands(c); automatic(c); phoneApp(c) }
                }
            } else { Away() }
            HStack { Button("Full checklist", action: full).buttonStyle(FTButton()).help("The longer list, including calls, wireless charging, NFC and each lens on its own")
                if let p = phone, check?.answers.isEmpty == false { Button("Start again") { app.quick.restart(p, app.device.snap); read() }.buttonStyle(FTButton()) } }
        }
        .onAppear { app.device.fast = true; read() }.onDisappear { app.device.fast = false }
        .onChange(of: app.device.snap.batteryTime) { read() }.onChange(of: app.device.snap.crashTime) { read() }.onChange(of: app.device.snap.companionTime) { read() }.onChange(of: app.device.transport) { read() }
    }
    private func read() {
        guard app.device.isConnected, let p = phone else { return }
        app.quick.begin(app.device.snap)
        app.quick.change(p) { $0.read(app.device.snap, transport: app.device.transport) }
    }
    private func answer(_ a: QuickCheck.Action, _ ok: Bool) {
        guard let p = phone else { return }
        app.quick.change(p) { $0.answer(a.id, ok) }
        guard let c = check, !c.saved, [.keep, .sendBack].contains(c.verdict(spec).advice), app.device.isConnected else { return }
        app.quick.change(p) { $0.saved = true }
        Task { if await app.scan(.standard, title: "Phone Checkup: \(c.verdict(spec).advice.title(used: c.isUsed))", extra: c.results(spec)) == nil { app.quick.change(p) { $0.saved = false } } }
    }

    private func verdict(_ c: QuickCheck) -> some View {
        let v = c.verdict(spec)
        let (icon, color): (String, Color) = switch v.advice { case .keep: ("checkmark.circle.fill", t.cGood); case .sendBack: ("arrow.uturn.backward.circle.fill", t.cBad); case .recheck: ("exclamationmark.circle", t.cWarn); default: ("circle.dashed", t.cDim) }
        return Panel {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon).font(.system(size: 30)).foregroundStyle(color).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(v.advice.title(used: c.isUsed)).font(t.font(21, .semibold)).foregroundStyle(t.cText)
                    ForEach(v.reasons, id: \.self) { Text($0).font(t.font(13)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                Text([c.model, app.device.snap.storage?["TotalDiskCapacity"]?.double.map { String(format: "%.0f GB", $0 / 1e9) }].compactMap { $0 }.joined(separator: ", ")).font(t.font(12)).foregroundStyle(t.cDim).help("Compare this with your receipt")
            }
        }
    }

    private func hands(_ c: QuickCheck) -> some View {
        let acts = c.todo(spec), now = acts.first { c.answers[$0.id]?.last != true && !(($0.safety && c.answers[$0.id]?.last == false) || c.answers[$0.id]?.suffix(2) == [false, false]) }
        return Panel("Your turn") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(acts.enumerated()), id: \.1.id) { i, a in
                    let last = c.answers[a.id]?.last, open = a.id == now?.id
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: last == true ? "checkmark.circle.fill" : last == false ? "exclamationmark.circle.fill" : "\(i + 1).circle").foregroundStyle(last == true ? t.cGood : last == false ? t.cWarn : open ? t.cAccent : t.cDim)
                                .accessibilityLabel(last == true ? "Done" : last == false ? "Problem reported" : "To do")
                            Text(a.title).font(t.font(open ? 16 : 13, open ? .semibold : .regular)).foregroundStyle(open ? t.cText : t.cDim)
                            Spacer()
                            if last != nil { Button("Redo") { if let p = phone { app.quick.change(p) { $0.undo(a.id) } } }.buttonStyle(.plain).font(t.font(11.5)).foregroundStyle(t.cAccent) }
                        }
                        if open {
                            Text(a.how).font(t.font(13.5)).foregroundStyle(t.cText).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                            HStack { Button("All good") { answer(a, true) }.buttonStyle(FTButton(prominent: true)).keyboardShortcut(.defaultAction); Button(a.problem) { answer(a, false) }.buttonStyle(FTButton()) }
                        }
                    }
                }
            }
        }
    }

    private func phoneApp(_ c: QuickCheck) -> some View {
        Panel("Tested on the iPhone") {
            if c.phoneOrdered.isEmpty {
                Text(app.device.snap.companion?["installed"]?.bool == true ? "Open FlynnTools on the iPhone and tap Start. It tests the screen, cameras, sound and Face ID, and your list here gets shorter." : "Optional: with the FlynnTools iPhone app installed, the phone can test its own screen, cameras, sound and Face ID.").font(t.font(12.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            } else { rows(c.phoneOrdered); if let d = c.phoneTime { Text("Finished \(d.formatted(date: .abbreviated, time: .shortened))").font(t.font(11)).foregroundStyle(t.cDim) } }
        }
    }
    private func automatic(_ c: QuickCheck) -> some View { Panel("Checked for you") { rows(c.ordered) } }
    private func rows(_ lines: [QuickCheck.Line]) -> some View {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines) { l in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: l.mark == .good ? "checkmark" : l.mark == .bad ? "xmark" : l.mark == .attention ? "exclamationmark" : "ellipsis").font(t.font(12, .semibold)).frame(width: 14)
                            .foregroundStyle(l.mark == .good ? t.cGood : l.mark == .bad ? t.cBad : l.mark == .attention ? t.cWarn : t.cDim).accessibilityLabel(l.mark == .good ? "Passed" : l.mark == .bad ? "Problem" : l.mark == .attention ? "Needs attention" : "Waiting")
                        VStack(alignment: .leading, spacing: 1) { Text(l.title).font(t.font(13)).foregroundStyle(t.cText); Text(l.detail).font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true) }
                    }
                }
            }
    }
}
