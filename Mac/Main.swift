import SwiftUI

@main struct FlynnToolsApp: App {
    @State private var app = AppModel()
    var body: some Scene {
        Window("FlynnTools", id: "main") {
            Shell().environment(app).environment(\.ft, app.themes.current)
                .frame(minWidth: 920, minHeight: 600)
                .onAppear { app.device.start() }
        }
        .defaultSize(width: 1280, height: 820)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("iPhone") {
                Button("Command Palette") { app.palette = true }.keyboardShortcut("k")
                Button("Refresh Readings") { Task { await app.device.refreshAll() } }.keyboardShortcut("r")
                Button("Run Standard Scan") { app.go(.automated); Task { await app.scan(.standard) } }.keyboardShortcut("d")
                Divider()
                Button("New Phone Checkup") { app.go(.checkup) }.keyboardShortcut("n")
                Button("Teardown") { app.go(.teardown) }.keyboardShortcut("t")
            }
            CommandMenu("Go") {
                ForEach(Array([Section.overview, .information, .battery, .repair, .reports, .history].enumerated()), id: \.1) { i, s in
                    Button(s.title) { app.go(s) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
            }
        }
        MenuBarExtra {
            MenuStatus().environment(app)
        } label: {
            Image(systemName: app.device.isConnected ? "iphone.gen3.radiowaves.left.and.right" : "iphone.gen3.slash")
                .accessibilityLabel(app.device.isConnected ? "FlynnTools, iPhone connected" : "FlynnTools, no iPhone")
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
        } else { Text("No iPhone connected") }
        Divider()
        Button("Open FlynnTools") { open(id: "main"); NSApp.activate() }
        Button("Quit") { NSApp.terminate(nil) }
    }
}
