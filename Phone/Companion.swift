#if os(iOS)
import SwiftUI
import UIKit
import CoreMotion
import AVFoundation
import LocalAuthentication
import CoreLocation
import MapKit

@main struct Companion: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                AutoCheckView().tabItem { Label("Check",systemImage:"checkmark.shield") }
                Measurements().tabItem { Label("Live",systemImage:"waveform.path.ecg") }
                CameraLab().tabItem { Label("Camera",systemImage:"camera") }
                ScreenLab().tabItem { Label("Screen",systemImage:"hand.draw") }
                SoundCheck().tabItem { Label("Sound",systemImage:"mic") }
            }
        }
    }
}
final class Locator:NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var result = "Request a single reading. It stays on this iPhone."
    private var pending = false
    override init() { super.init(); manager.delegate = self }
    func request() {
        pending = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways,.authorizedWhenInUse: pending = false; result = "Locating…"; manager.requestLocation()
        default: pending = false; result = "Location unavailable. Check permissions."
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { if pending {request()} }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){result = error.localizedDescription}
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard let fix = locations.last, fix.horizontalAccuracy >= 0 else { result = "No valid reading"; return }
        result = String(format:"%.5f, %.5f • ±%.0f m",fix.coordinate.latitude,fix.coordinate.longitude,fix.horizontalAccuracy)+" • "+fix.timestamp.formatted()
    }
}
struct Measurements: View {
    @StateObject private var locator = Locator()
    @State private var motion = CMMotionManager()
    @State private var pressure = CMAltimeter()
    @State private var readings = "Waiting for motion data"
    @State private var barometer = "Unavailable"
    @State private var auth = "Untested"
    @State private var power = "Waiting"
    @State private var volume = "Waiting"
    @State private var events = [String]()
    @State private var visible = false
    func refresh() {
        guard visible else {return}
        let d = UIDevice.current
        let state:String
        switch d.batteryState {
        case .charging: state = "Charging"
        case .unplugged: state = "Unplugged"
        case .full: state = "Full"
        default: state = "Unknown"
        }
        let p = d.batteryLevel < 0 ? state : state+" • "+String(Int((d.batteryLevel*100).rounded()))+"%"
        let v = String(format:"%.1f%%",AVAudioSession.sharedInstance().outputVolume*100)
        if power != p || volume != v {
            events.insert(Date().formatted(date:.omitted,time:.standard)+"   "+p+"   "+v,at:0)
            events = Array(events.prefix(12))
        }
        power = p; volume = v
    }
    var body:some View {
        NavigationStack {
            List {
                Section("Connect power, then unplug") { Text(power); Text("A full battery can mask a charging change.").font(.caption) }
                Section("Press volume up, then down") {
                    Text("Output level • "+volume)
                    Text("A level change cannot identify which control caused it.").font(.caption)
                    ForEach(events.indices,id:\.self) {i in Text(events[i]).font(.caption.monospacedDigit())}
                }
                Section("Motion • rotate slowly") { Text(readings).monospacedDigit(); Text(barometer) }
                Section("Biometrics") {
                    Button("Request Face ID") {
                        let c = LAContext()
                        var error:NSError?
                        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:&error), c.biometryType == .faceID else {auth = error?.localizedDescription ?? "Face ID unavailable";return}
                        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,localizedReason:"Check Face ID response") { ok,e in
                            DispatchQueue.main.async { auth = ok ? "Authenticated at "+Date().formatted() : e?.localizedDescription ?? "No result" }
                        }
                    }
                    Text(auth)
                }
                Section("Location") { Button("Request position"){locator.request()}; Text(locator.result) }
            }.navigationTitle("Live readings")
        }.onAppear {
            visible = true
            UIDevice.current.isBatteryMonitoringEnabled = true
            do {try AVAudioSession.sharedInstance().setCategory(.ambient, options:.mixWithOthers);try AVAudioSession.sharedInstance().setActive(true)} catch { events = [error.localizedDescription] }
            refresh()
            if motion.isDeviceMotionAvailable {
                motion.deviceMotionUpdateInterval = 0.12
                motion.startDeviceMotionUpdates(to:.main) { data,error in
                    guard let m = data else { readings = error?.localizedDescription ?? "No data";return }
                    readings = String(format:"Pitch %.1f°   Roll %.1f°\nGravity %.2f  %.2f  %.2f g\nGyro %.2f  %.2f  %.2f rad/s",m.attitude.pitch*180 / .pi,m.attitude.roll*180 / .pi,m.gravity.x,m.gravity.y,m.gravity.z,m.rotationRate.x,m.rotationRate.y,m.rotationRate.z)
                }
            } else { readings = "Motion unavailable" }
            if CMAltimeter.isRelativeAltitudeAvailable() {
                pressure.startRelativeAltitudeUpdates(to:.main) { d,e in
                    barometer = d.map{String(format:"%.2f kPa • Δ %.1f m",$0.pressure.doubleValue,$0.relativeAltitude.doubleValue)} ?? e?.localizedDescription ?? "No data"
                }
            }
        }.onReceive(Timer.publish(every:0.4,on:.main,in:.common).autoconnect()){ _ in refresh() }
        .onDisappear {
            visible = false; motion.stopDeviceMotionUpdates();pressure.stopRelativeAltitudeUpdates()
            UIDevice.current.isBatteryMonitoringEnabled = false
            try? AVAudioSession.sharedInstance().setActive(false)
        }
    }
}
struct ScreenLab:View {
    @State private var colour = 0
    @State private var trace = false
    @State private var full = false
    @State private var path = Path()
    let fields:[Color] = [.black,.white,.red,.green,.blue,.gray]
    var body:some View {
        VStack(spacing:22) {
            Label("Display inspection",systemImage:"display").font(.title2.bold())
            Text("Tap to advance through black, white, red, green, blue and grey. Use Done to exit touch tracing. Inspect any gaps yourself.")
            Button("Inspect pixels"){trace = false; colour = 0; full = true}
            Button("Trace touch paths"){trace = true; path = Path(); full = true}
        }.padding().buttonStyle(.borderedProminent).fullScreenCover(isPresented:$full) {
            Group {
                if trace {
                    ZStack { Color.black; path.stroke(.cyan,lineWidth:4) }
                        .gesture(DragGesture(minimumDistance:0).onChanged { v in
                            if v.translation == .zero {path.move(to:v.location)} else {path.addLine(to:v.location)}
                        }).overlay(alignment:.topTrailing) { Button("Done"){full = false}.buttonStyle(.borderedProminent).padding(.top,65).padding(.trailing,18) }
                } else {
                    fields[colour].onTapGesture { if colour == fields.count-1 {full = false} else {colour += 1} }
                }
            }.ignoresSafeArea().statusBarHidden().persistentSystemOverlays(.hidden)
        }
    }
}
#endif
