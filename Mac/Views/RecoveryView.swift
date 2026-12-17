import SwiftUI

/// Opens by itself when an iPhone in recovery mode is connected.
struct RecoveryWindow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @Environment(\.dismissWindow) private var dismiss
    @State private var confirm = false
    var body: some View {
        let r = app.recovery.tracker, name = r.phone?.model ?? "This device"
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon(r)).font(.system(size: 30)).foregroundStyle(r.phase == .out ? t.cGood : r.phase == .none ? t.cDim : t.cWarn).frame(width: 38).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title(r, name)).font(t.font(19, .semibold)).foregroundStyle(t.cText)
                    Text(detail(r)).font(t.font(13)).foregroundStyle(t.cDim)
                }.fixedSize(horizontal: false, vertical: true)
            }
            if r.phase == .restarting { ProgressView().controlSize(.small).accessibilityLabel("Waiting for the iPhone") }
            if let p = app.recovery.problem { Text(p).font(t.font(12.5)).foregroundStyle(t.cBad).fixedSize(horizontal: false, vertical: true) }
            if r.phase == .found || r.phase == .returned, r.suggestReinstall { reinstall }
            HStack {
                if r.failures > 0, r.phase != .out { Text("\(r.failures) of \(RecoveryTracker.limit) attempts failed").font(t.font(12)).foregroundStyle(t.cDim) }
                Spacer()
                Button(r.phase == .out || r.phase == .none ? "Done" : "Close") { app.recovery.close(); dismiss(id: "recovery") }.buttonStyle(FTButton())
                if r.canExit { Button(r.failures == 0 ? "Exit recovery mode…" : "Try again…") { confirm = true }.buttonStyle(FTButton(prominent: !r.suggestReinstall)).disabled(app.recovery.sending) }
                if r.suggestReinstall, r.phase == .found || r.phase == .returned { Button("Open Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")) }.buttonStyle(FTButton(prominent: true)) }
            }
        }
        .padding(22).frame(width: 520, alignment: .leading).background(t.cBackground).tint(t.cAccent).preferredColorScheme(t.dark ? .dark : .light)
        .confirmationDialog("Restart \(r.phone?.model ?? "this device")?", isPresented: $confirm) {
            Button("Exit recovery mode") { Task { await app.recovery.exit(app.device.bridge) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It will try to start iOS normally. This does not erase anything.\n\nDo not do this while Finder is updating or restoring it.") }
    }
    private func icon(_ r: RecoveryTracker) -> String { switch r.phase { case .out: "checkmark.circle.fill"; case .none: "iphone.gen3"; case .restarting: "arrow.clockwise.circle"; case .lost: "questionmark.circle"; default: "exclamationmark.triangle.fill" } }
    private func title(_ r: RecoveryTracker, _ name: String) -> String {
        switch r.phase {
        case .none: "Nothing is in recovery mode"
        case .found: r.phone?.isDFU == true ? "\(name) is in DFU mode" : r.suggestReinstall ? "\(name) probably needs iOS reinstalled" : "\(name) is in recovery mode"
        case .restarting: "Restarting \(name)"
        case .returned: r.suggestReinstall ? "\(name) probably needs iOS reinstalled" : "\(name) went back into recovery mode"
        case .out: "\(name) started normally"
        case .lost: "\(name) has not reappeared" }
    }
    private func detail(_ r: RecoveryTracker) -> String {
        if r.phone?.isDFU == true, r.phase == .found || r.phase == .returned { return "Its screen stays black, and a Mac cannot restart it from here. Press Volume up, then Volume down, then hold the Side button until the Apple logo appears. If that does not work, reinstall iOS." }
        switch r.phase {
        case .none: return "FlynnTools tells you here if you connect an iPhone that is stuck in recovery mode."
        case .found, .returned:
            if r.suggestReinstall { return "It has gone back to recovery mode \(r.failures) times, so restarting is unlikely to fix it." }
            return r.phase == .found ? "It cannot start iOS until it leaves this mode. You can try to exit, which does not erase anything. If it keeps coming back, iOS needs to be reinstalled.\n\nIf Finder is updating or restoring it, leave it alone until that finishes." : "It did not start iOS. Try again. After \(RecoveryTracker.suggestAfter) failed attempts, reinstalling iOS is the better option."
        case .restarting: return "Keep the cable connected. This can take up to 3 minutes."
        case .out: return "Leave it connected for 10 minutes. If it falls back into recovery mode, this window opens again and counts it as a failed attempt."
        case .lost: return "Look at its screen. If you see the Lock Screen, it worked. If you see a cable and computer, reconnect the cable. If it is black, hold the Side button until the Apple logo appears." }
    }
    private var reinstall: some View {
        Panel("Reinstall iOS with Finder") {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(["Open Finder and select the iPhone in the sidebar.",
                               "Choose Update first. It reinstalls iOS and tries to keep your data.",
                               "If Update fails, choose Restore. This erases everything on the iPhone, and you need its Apple Account password afterwards.",
                               "If Restore fails too, it may have a hardware fault and need a repair."].enumerated()), id: \.0) { i, s in
                    HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(i + 1).").foregroundStyle(t.cDim); Text(s).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true) }.font(t.font(12.5))
                }
                Link("Apple's instructions", destination: URL(string: "https://support.apple.com/118106")!).font(t.font(12.5))
            }
        }
    }
}

/// The menu bar icon. It is always there, so it can open the warning even when the main window is closed.
struct MenuIcon: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var open
    var body: some View {
        Image(systemName: app.recovery.isActive ? "exclamationmark.triangle" : app.device.isConnected ? "iphone.gen3.radiowaves.left.and.right" : "iphone.gen3.slash")
            .accessibilityLabel(app.recovery.isActive ? "FlynnTools, iPhone in recovery mode" : app.device.isConnected ? "FlynnTools, iPhone connected" : "FlynnTools, no iPhone")
            .onAppear { app.recovery.start(app.device.bridge) }
            .onChange(of: app.recovery.tracker.phase) { _, new in if new == .returned || new == .found { open(id: "recovery"); NSApp.activate() } }
    }
}
