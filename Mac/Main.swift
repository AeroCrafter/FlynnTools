import SwiftUI

@main struct FlynnToolsApp: App {
    @State private var app = AppModel()
    var body: some Scene {
        Window("FlynnTools", id: "main") {
            Shell().environment(app).environment(\.ft, app.themes.current)
                .frame(minWidth: 920, minHeight: 600)
                .onAppear { app.device.onReading = { [weak app] in app?.reading() }; app.device.start(); app.updates.start() }
        }
        .defaultSize(width: 1280, height: 820)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) { Button("Check for Updates") { app.go(.settings); Task { await app.updates.check() } } }
            CommandMenu("iPhone") {
                Button("Command Palette") { app.palette = true }.keyboardShortcut("k")
                Button("Refresh Readings") { Task { await app.device.refreshAll() } }.keyboardShortcut("r")
                Button("Run Standard Scan") { app.go(.automated); Task { await app.scan(.standard) } }.keyboardShortcut("d")
                Divider()
                Button("Phone Checkup") { app.go(.checkup) }.keyboardShortcut("n")
                Button("Teardown") { app.go(.teardown) }.keyboardShortcut("t")
            }
            CommandMenu("Go") {
                ForEach(Array([Section.home, .apps, .backup, .firmware, .automated, .battery, .repair, .models, .guides].enumerated()), id: \.1) { i, s in
                    Button(s.title) { app.go(s) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
            }
        }
        Window("Recovery mode", id: "recovery") {
            RecoveryWindow().environment(app).environment(\.ft, app.themes.current)
        }
        .windowResizability(.contentSize)
        MenuBarExtra {
            MenuStatus().environment(app)
        } label: {
            MenuIcon().environment(app)
        }
    }
}

struct MenuStatus: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var open
    var body: some View {
        let s = app.device.snap
        if app.device.isConnected {
            Text("\(s.modelName ?? "iPhone") over \(app.device.transport ?? "unknown link")")
            if let p = s.percent { Text("Charge \(Int(p))%\(s.charging == true ? ", charging" : "")") }
            if let c = s.celsius { Text(String(format: "Battery %.1f °C", c)) }
        } else if app.recovery.isActive { Text("\(app.recovery.tracker.phone?.model ?? "Device") in recovery mode"); Button("Show recovery options") { open(id: "recovery"); NSApp.activate() } }
        else { Text("No iPhone connected") }
        Divider()
        Button("Open FlynnTools") { open(id: "main"); NSApp.activate() }
        Button("Quit") { NSApp.terminate(nil) }
    }
}
