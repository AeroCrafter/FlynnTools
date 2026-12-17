#if os(iOS)
import SwiftUI
import AVFoundation
import CoreMotion
import CoreLocation
import CoreHaptics
import CoreBluetooth
import LocalAuthentication
import Network

/// One line of the automatic check. A pass always comes from a measurement; anything else stays open.
struct AutoLine: Codable, Identifiable {
    enum State: String, Codable { case passed = "Passed", problem = "Problem", unsure = "Not sure", untested = "Not tested" }
    let id: String, title: String
    var state: State
    var detail: String
}
/// Saved after every step, so leaving the app never loses a result. `left` is how many guided steps were not reached.
struct AutoReport: Codable { var version = 1; let model: String, system: String, finished: Date, left: Int; let lines: [AutoLine] }

func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

// MARK: - Cameras

/// Opens one camera at a time and measures the frames it delivers. Frames are never saved.
final class FrameProbe: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureDepthDataOutputDelegate {
    struct Frame { let time: Double, mean: Double, spread: Double, detail: Double }
    private let session = AVCaptureSession(), queue = DispatchQueue(label: "flynn.probe")
    private var frames: [Frame] = [], depthFill: [Double] = []
    private func on<T>(_ f: @escaping () -> T) async -> T { await withCheckedContinuation { c in queue.async { c.resume(returning: f()) } } }

    func open(_ d: AVCaptureDevice, depth: Bool = false) async -> Bool {
        await on { [self] in
            session.beginConfiguration(); session.inputs.forEach(session.removeInput); session.outputs.forEach(session.removeOutput)
            session.sessionPreset = depth ? .photo : .hd1280x720
            guard let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) else { session.commitConfiguration(); return false }
            session.addInput(i)
            if depth {
                let o = AVCaptureDepthDataOutput(); guard session.canAddOutput(o) else { session.commitConfiguration(); return false }
                session.addOutput(o); o.setDelegate(self, callbackQueue: queue)
            } else {
                let o = AVCaptureVideoDataOutput(); o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]; o.alwaysDiscardsLateVideoFrames = true
                guard session.canAddOutput(o) else { session.commitConfiguration(); return false }
                session.addOutput(o); o.setSampleBufferDelegate(self, queue: queue)
            }
            session.commitConfiguration(); frames = []; depthFill = []; session.startRunning(); return session.isRunning
        }
    }
    func close() async { await on { [self] in session.stopRunning() } }
    func collect(_ s: Double) async -> [Frame] { await on { self.frames = [] }; await pause(s); return await on { self.frames } }
    func depth(_ s: Double) async -> [Double] { await on { self.depthFill = [] }; await pause(s); return await on { self.depthFill } }

    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let p = CMSampleBufferGetImageBuffer(b) else { return }
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(p, 0)?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = CVPixelBufferGetWidthOfPlane(p, 0), h = CVPixelBufferGetHeightOfPlane(p, 0), row = CVPixelBufferGetBytesPerRowOfPlane(p, 0)
        var n = 0.0, sum = 0.0, sq = 0.0, edge = 0.0
        for y in stride(from: 4, to: h - 4, by: 6) { for x in stride(from: 4, to: w - 4, by: 6) {
            let i = y * row + x, v = Double(base[i]); n += 1; sum += v; sq += v * v
            edge += abs(4 * v - Double(base[i - 2]) - Double(base[i + 2]) - Double(base[i - 2 * row]) - Double(base[i + 2 * row]))
        } }
        let m = sum / n; frames.append(Frame(time: CMSampleBufferGetPresentationTimeStamp(b).seconds, mean: m, spread: sqrt(max(sq / n - m * m, 0)), detail: edge / n))
    }
    func depthDataOutput(_ o: AVCaptureDepthDataOutput, didOutput d: AVDepthData, timestamp: CMTime, connection: AVCaptureConnection) {
        let m = d.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32).depthDataMap
        CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(m) else { return }
        let w = CVPixelBufferGetWidth(m), h = CVPixelBufferGetHeight(m), row = CVPixelBufferGetBytesPerRow(m); var good = 0, all = 0
        for y in stride(from: h / 4, to: 3 * h / 4, by: 4) { let r = base.advanced(by: y * row).assumingMemoryBound(to: Float.self); for x in stride(from: w / 4, to: 3 * w / 4, by: 4) { all += 1; if r[x].isFinite, r[x] > 0.1, r[x] < 5 { good += 1 } } }
        depthFill.append(Double(good) / Double(max(all, 1)))
    }
}

// MARK: - Sound

/// Plays a soft two-note tone and listens for it with each microphone in turn. Recordings are analysed and deleted at once.
enum ToneProbe {
    static let notes = [1000.0, 2500.0], rate = 44100.0
    static func tone(_ s: Double, level: Double) -> Data {
        let n = Int(s * rate); var pcm = Data(capacity: n * 2)
        for i in 0..<n {
            let t = Double(i) / rate, fade = min(1, min(t, s - t) / 0.03)
            var v = Int16(max(-1, min(1, notes.map { sin(2 * .pi * $0 * t) }.reduce(0, +) / 2 * level * fade)) * 32000); withUnsafeBytes(of: &v) { pcm.append(contentsOf: $0) }
        }
        var d = Data("RIFF".utf8); func u32(_ v: Int) { var x = UInt32(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }; func u16(_ v: Int) { var x = UInt16(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        u32(36 + pcm.count); d += Data("WAVEfmt ".utf8); u32(16); u16(1); u16(1); u32(Int(rate)); u32(Int(rate) * 2); u16(2); u16(16); d += Data("data".utf8); u32(pcm.count); return d + pcm
    }
    /// Strength of one note in a stretch of samples, in decibels.
    static func strength(_ x: ArraySlice<Float>, _ f: Double, _ rate: Double) -> Double {
        let k = 2 * cos(2 * .pi * f / rate); var a = 0.0, b = 0.0
        for v in x { let c = Double(v) + k * a - b; b = a; a = c }
        return 10 * log10(max(a * a + b * b - k * a * b, 1e-12) / pow(Double(max(x.count, 1)) / 2, 2))
    }
    /// How far the tone stands above the room, in decibels, or nil if nothing could be recorded.
    static func listen() async throws -> Double? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf"); defer { try? FileManager.default.removeItem(at: url) }
        let rec = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
        let play = try AVAudioPlayer(data: tone(0.7, level: 0.5)); play.prepareToPlay()
        guard rec.record() else { return nil }
        await pause(0.55); play.play(); await pause(1.0); rec.stop(); play.stop()
        let file = try AVAudioFile(forReading: url); guard file.length > 0, let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        try file.read(into: buf); guard let ch = buf.floatChannelData?[0] else { return nil }
        let x = Array(UnsafeBufferPointer(start: ch, count: Int(buf.frameLength))), r = file.processingFormat.sampleRate, w = Int(r * 0.1)
        // A microphone that is still waking up sends pure zeros. Without real room sound there is nothing to compare with.
        guard x[min(Int(0.1 * r), x.count)..<min(Int(0.5 * r), x.count)].filter({ $0 != 0 }).count > Int(0.2 * r) else { return nil }
        func best(_ from: Double, _ to: Double, _ f: Double, _ pick: ([Double]) -> Double?) -> Double? { pick(stride(from: Int(from * r), to: min(Int(to * r), x.count) - w, by: w / 2).map { strength(x[$0..<($0 + w)], f, r) }) }
        let gains = notes.compactMap { f -> Double? in guard let quiet = best(0.1, 0.5, f, { $0.max() }), let loud = best(0.55, 1.6, f, { $0.max() }) else { return nil }; return loud - quiet }
        return gains.count == notes.count ? gains.min() : nil
    }
}

// MARK: - Place and Bluetooth

final class PlaceProbe: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager(); private(set) var accuracy: Double?; private(set) var heading: Double?; private(set) var refused = false
    @MainActor func run() async {
        m.delegate = self; if m.authorizationStatus == .notDetermined { m.requestWhenInUseAuthorization() }
        for _ in 0..<60 where m.authorizationStatus == .notDetermined { await pause(0.5) }
        guard [.authorizedWhenInUse, .authorizedAlways].contains(m.authorizationStatus) else { refused = true; return }
        m.desiredAccuracy = kCLLocationAccuracyBest; m.startUpdatingLocation(); if CLLocationManager.headingAvailable() { m.startUpdatingHeading() }
        for _ in 0..<24 { await pause(0.5); if (accuracy ?? 999) <= 25, heading != nil { break } }
        m.stopUpdatingLocation(); m.stopUpdatingHeading()
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let a = l.last?.horizontalAccuracy, a >= 0 { accuracy = min(accuracy ?? a, a) } }
    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) { if h.headingAccuracy >= 0 { heading = h.headingAccuracy } }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {}
}
final class BluetoothProbe: NSObject, CBCentralManagerDelegate {
    private var c: CBCentralManager?; private(set) var state = CBManagerState.unknown; private var heard = Set<UUID>()
    /// Counts advertisers only. Nothing about them is kept.
    @MainActor func run() async -> Int {
        c = CBCentralManager(delegate: self, queue: .main); for _ in 0..<60 where state == .unknown || state == .resetting { await pause(0.5) }
        guard state == .poweredOn else { return 0 }
        c?.scanForPeripherals(withServices: nil); for _ in 0..<10 where heard.isEmpty { await pause(0.5) }; c?.stopScan(); return heard.count
    }
    func centralManagerDidUpdateState(_ m: CBCentralManager) { state = m.state }
    func centralManager(_ m: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) { heard.insert(p.identifier) }
}

// MARK: - The run

@MainActor final class AutoRun: ObservableObject {
    enum Step: Int, CaseIterable { case volume, touch, near, face, colours }
    @Published private(set) var lines: [AutoLine] = []
    @Published private(set) var doing: String?
    @Published private(set) var step: Step?
    @Published private(set) var finished: Date?
    @Published private(set) var left = 0
    @Published private(set) var progress = 0.0
    private var task: Task<Void, Never>?
    private let motion = CMMotionManager()
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("flynntools-result.json")
    var running: Bool { doing != nil }

    init() { if let d = try? Data(contentsOf: Self.file), let r = try? Self.decoder.decode(AutoReport.self, from: d) { lines = r.lines; finished = r.finished; left = r.left } }
    private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    var headline: String {
        let bad = lines.filter { $0.state == .problem }.count, open = lines.filter { $0.state == .unsure || $0.state == .untested }.count
        return bad > 0 ? "\(bad) problem\(bad == 1 ? "" : "s") found" : open > 0 ? "No problems found, \(open) not confirmed" : "Everything tested works"
    }
    func set(_ id: String, _ title: String, _ s: AutoLine.State, _ d: String) {
        let l = AutoLine(id: id, title: title, state: s, detail: d); if let i = lines.firstIndex(where: { $0.id == id }) { lines[i] = l } else { lines.append(l) }
    }

    func start() {
        guard task == nil else { return }
        lines = []; finished = nil; step = nil; left = Step.allCases.count; progress = 0; UIApplication.shared.isIdleTimerDisabled = true
        task = Task {
            let parts: [(String, () async -> Void)] = [("Motion sensors", sensors), ("Vibration", haptics), ("Speakers and microphones", sound), ("Cameras", cameras), ("Face ID sensors", trueDepth), ("Wi-Fi and mobile data", network), ("Bluetooth", bluetooth), ("Location and compass", place)]
            for (i, p) in parts.enumerated() { if Task.isCancelled { break }; doing = p.0; progress = Double(i) / Double(parts.count); await p.1() }
            if Task.isCancelled { return }
            doing = nil; progress = 1; task = nil; save(); step = .volume
        }
    }
    /// The automatic part that measures a line, or nil for lines that need the guided steps.
    private func part(_ id: String) -> (String, () async -> Void)? {
        switch id {
        case "motion", "pressure": ("Motion sensors", sensors)
        case "haptic": ("Vibration", haptics)
        case "torch", "camera": ("Cameras", cameras)
        case "depth": ("Face ID sensors", trueDepth)
        case "wifi", "cell": ("Wi-Fi and mobile data", network)
        case "bt": ("Bluetooth", bluetooth)
        case "gps", "compass": ("Location and compass", place)
        case "sound": ("Speakers and microphones", sound)
        default: id.hasPrefix("mic-") ? ("Speakers and microphones", sound) : id.hasPrefix("cam-") ? ("Cameras", cameras) : nil }
    }
    func canRetry(_ l: AutoLine) -> Bool { !running && step == nil && l.state != .passed && part(l.id) != nil }
    /// Repeats one part and keeps every other result. The finish time stays, because the other results are no newer.
    @discardableResult func retry(_ id: String) -> Task<Void, Never>? {
        guard task == nil, step == nil, let p = part(id) else { return nil }
        let time = finished; doing = p.0; progress = 0; UIApplication.shared.isIdleTimerDisabled = true
        task = Task { await p.1(); if Task.isCancelled { return }; doing = nil; task = nil; UIApplication.shared.isIdleTimerDisabled = false; save(time) }
        return task
    }
    /// Picks up the guided steps where they stopped.
    func resume() { if left > 0, !running { step = Step(rawValue: Step.allCases.count - left) } }
    /// Only the automatic part stops when the app is left. Covering the proximity sensor also counts as leaving, so guided steps carry on.
    func leave() { if running { cancel() } }
    func cancel() { task?.cancel(); task = nil; doing = nil; step = nil; if !lines.isEmpty { save() }; motion.stopDeviceMotionUpdates(); motion.stopAccelerometerUpdates(); UIApplication.shared.isIdleTimerDisabled = false }
    func next() {
        guard let s = step else { return }
        left = Step.allCases.count - s.rawValue - 1; step = Step(rawValue: s.rawValue + 1); save()
        if step == nil { UIApplication.shared.isIdleTimerDisabled = false }
    }
    private func save(_ time: Date? = nil) {
            finished = time ?? .now
            var u = utsname(); uname(&u); let model = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
            try? e.encode(AutoReport(model: model, system: UIDevice.current.systemVersion, finished: finished ?? .now, left: left, lines: lines)).write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: Automatic parts

    private func sensors() async {
        guard motion.isDeviceMotionAvailable else { return set("motion", "Motion sensors", .problem, "The phone reports no motion sensors.") }
        motion.deviceMotionUpdateInterval = 0.02; motion.startDeviceMotionUpdates(); motion.accelerometerUpdateInterval = 0.02; motion.startAccelerometerUpdates()
        var mid: Double?, live = false
        // Gravity can only be read while the phone is fairly still, so a moving hand gets up to 3 tries.
        for _ in 0..<3 {
            var g: [Double] = [], spin: [Double] = []
            for _ in 0..<60 { await pause(0.025); if let a = motion.accelerometerData?.acceleration { g.append(sqrt(a.x*a.x + a.y*a.y + a.z*a.z)) }; if let r = motion.deviceMotion?.rotationRate { spin.append(sqrt(r.x*r.x + r.y*r.y + r.z*r.z)) } }
            mid = g.sorted().dropFirst(g.count / 2).first; live = Set(g).count > 3 && Set(spin).count > 3
            if Task.isCancelled || (live && abs((mid ?? 0) - 1) < 0.06) { break }
        }
        motion.stopAccelerometerUpdates(); motion.stopDeviceMotionUpdates()
        if let mid, live { set("motion", "Motion sensors", abs(mid - 1) < 0.06 ? .passed : .unsure, String(format: "Gravity reads %.2f g. It should be about 1.", mid)) } else { set("motion", "Motion sensors", .unsure, "The sensors gave no changing readings.") }
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        let alt = CMAltimeter(); var kpa: Double?; alt.startRelativeAltitudeUpdates(to: .main) { d, _ in kpa = d?.pressure.doubleValue }
        for _ in 0..<16 where kpa == nil { await pause(0.25) }; alt.stopRelativeAltitudeUpdates()
        if let k = kpa { set("pressure", "Barometer", (50...110).contains(k) ? .passed : .problem, String(format: "%.1f kPa.", k)) } else { set("pressure", "Barometer", .untested, CMAltimeter.authorizationStatus() == .denied ? "Motion permission is off." : "No reading arrived.") }
    }

    private static let tapsPerSecond = 16.0
    /// Taps in an exact rhythm, or stays silent, and returns how clearly the motion sensor felt that rhythm.
    private func feel(_ e: CHHapticEngine?, sharpness: Float = 0.5) async throws -> Double? {
        let long = 2.0, f = Self.tapsPerSecond
        if let e {
            let set = [CHHapticEventParameter(parameterID: .hapticIntensity, value: 1), CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)]
            let p = try e.makePlayer(with: CHHapticPattern(events: (0..<Int((long + 0.3) * f)).map { CHHapticEvent(eventType: .hapticTransient, parameters: set, relativeTime: Double($0) / f) }, parameters: []))
            try p.start(atTime: 0); await pause(0.15)
        }
        motion.accelerometerUpdateInterval = 0.01; let q = OperationQueue(); q.maxConcurrentOperationCount = 1; var v: [(time: Double, x: Double, y: Double, z: Double)] = []
        motion.startAccelerometerUpdates(to: q) { d, _ in if let d { v.append((d.timestamp, d.acceleration.x, d.acceleration.y, d.acceleration.z)) } }
        await pause(long); motion.stopAccelerometerUpdates(); await withCheckedContinuation { c in q.addBarrierBlock { c.resume() } }
        if e != nil { await pause(0.3) }
        return Rhythm.strength(v, hertz: f)
    }
    private func haptics() async {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let e = try? CHHapticEngine() else { return set("haptic", "Vibration", .untested, "Haptics are not available.") }
        do {
            try await e.start(); var felt: [Double] = []
            let still = try await feel(nil)
            for _ in 0..<3 where felt.filter({ $0 > Rhythm.clear }).count < 2 { if let d = try await feel(e) { felt.append(d) } }
            try? await e.stop()
            guard let still, felt.count >= 2 else { return set("haptic", "Vibration", .untested, "The motion sensor gave too few readings. Keep the app open and try again.") }
            let ok = Rhythm.passes(still: still, taps: felt)
            set("haptic", "Vibration", ok ? .passed : .unsure, ok ? String(format: "The phone felt its own taps, %.0f dB above other movement.", felt.max()!) : "The motion sensor did not pick out the phone's taps. Hold the phone loosely and try again.")
        } catch { set("haptic", "Vibration", .untested, "The vibration could not be started.") }
    }
    private func sound() async {
        guard await AVAudioApplication.requestRecordPermission() else { return set("sound", "Speakers and microphones", .untested, "Microphone permission is off.") }
        let s = AVAudioSession.sharedInstance(); defer { try? s.setActive(false, options: .notifyOthersOnDeactivation) }
        do {
            try s.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker]); try s.setActive(true)
            guard s.currentRoute.outputs.allSatisfy({ $0.portType == .builtInSpeaker }) else { return set("sound", "Speakers and microphones", .untested, "Disconnect headphones and run it again.") }
            guard s.outputVolume >= 0.25 else { return set("sound", "Speakers and microphones", .untested, "The volume is too low to hear. Turn it up to about half and run it again.") }
            let mic = s.availableInputs?.first { $0.portType == .builtInMic }; if let mic { try s.setPreferredInput(mic) }
            var best = -99.0
            for src in (mic?.dataSources ?? []).map(Optional.some) + (mic?.dataSources?.isEmpty == false ? [] : [nil]) {
                if let src { try? mic?.setPreferredDataSource(src); await pause(0.2) }
                let name = (src?.dataSourceName ?? "Built-in") + " microphone", first = try await ToneProbe.listen()
                // A hand over the opening is the usual cause of a weak reading, so try once more and say so.
                var db = first; if (first ?? 0) <= 10 { doing = "Uncover the edges and the camera area"; await pause(1.5); db = [first, try await ToneProbe.listen()].compactMap { $0 }.max(); doing = "Speakers and microphones" }
                if let db { best = max(best, db); set("mic-" + name, name, db > 10 ? .passed : .unsure, String(format: "Heard the test tone %.0f dB above the room%@.", db, (first ?? 0) <= 10 ? ", best of 2 tries" : "")) } else { set("mic-" + name, name, .unsure, "Nothing was recorded.") }
            }
            set("sound", "Speakers", best > 10 ? .passed : .unsure, best > 10 ? "The tone came through clearly. Rattles and one-sided sound still need your ears." : "No microphone heard the tone clearly. Try a quieter room with the volume at half.")
        } catch { set("sound", "Speakers and microphones", .untested, "Sound could not be started: " + error.localizedDescription) }
    }

    private func cameras() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return set("camera", "Cameras", .untested, "Camera permission is off.") }
        let probe = FrameProbe(), list = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera], mediaType: .video, position: .unspecified).devices
        if list.isEmpty { set("camera", "Cameras", .problem, "The phone reports no cameras.") }
        for d in list {
            let name = d.position == .front ? "Front camera" : d.deviceType == .builtInUltraWideCamera ? "Ultra wide camera" : d.deviceType == .builtInTelephotoCamera ? "Telephoto camera" : "Main camera", id = "cam-" + name
            guard await probe.open(d) else { set(id, name, .unsure, "It could not be opened. Close other camera apps and run it again."); continue }
            await pause(0.9); let f = await probe.collect(0.8); let span = (f.last?.time ?? 0) - (f.first?.time ?? 0), fps = span > 0 ? Double(f.count - 1) / span : 0
            guard f.count > 5 else { set(id, name, .problem, "It opened but sent no picture."); continue }
            let mean = f.map(\.mean).reduce(0, +) / Double(f.count), spread = f.map(\.spread).reduce(0, +) / Double(f.count)
            var text = String(format: "Live picture at %.0f frames a second.", fps), state: AutoLine.State = spread > 6 && mean > 12 ? .passed : .unsure
            if state == .unsure { text += " The view was too dark or plain to judge. Uncover the lens and run it again." }
            else if d.isLockingFocusWithCustomLensPositionSupported, (try? d.lockForConfiguration()) != nil {
                var seen: [(Double, Double)] = []
                for p: Float in [0, 1] { _ = await d.setFocusModeLocked(lensPosition: p); await pause(0.35); let q = await probe.collect(0.2); seen.append((Double(d.lensPosition), q.map(\.detail).reduce(0, +) / Double(max(q.count, 1)))) }
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }; d.unlockForConfiguration()
                let moved = seen[1].0 - seen[0].0 > 0.8, change = abs(seen[0].1 - seen[1].1) / max(seen[0].1, seen[1].1, 0.01)
                if !moved { state = .unsure; text += " Focus did not reach both ends." } else { text += change > 0.08 ? " Focus moves and changes the picture." : " Focus moves, though the scene barely changed." }
            }
            set(id, name, state, text)
            if d.position == .back, d.deviceType == .builtInWideAngleCamera, d.hasTorch, d.isTorchAvailable, (try? d.lockForConfiguration()) != nil {
                if d.isExposureModeSupported(.locked) { d.exposureMode = .locked }; let a = await probe.collect(0.3)
                try? d.setTorchModeOn(level: 0.4); await pause(0.3); let b = await probe.collect(0.3); let lit = d.isTorchActive; d.torchMode = .off; if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }; d.unlockForConfiguration()
                let x = a.map(\.mean).reduce(0, +) / Double(max(a.count, 1)), y = b.map(\.mean).reduce(0, +) / Double(max(b.count, 1))
                set("torch", "Torch", lit && y > x + 3 ? .passed : .unsure, lit && y > x + 3 ? "The camera saw the light come on." : "The camera could not see the light. Point it at something nearby and run it again.")
            }
        }
        await probe.close()
    }
    private func trueDepth() async {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return set("depth", "Face ID sensors", .untested, "Camera permission is off.") }
        let c = LAContext(); _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        if c.biometryType == .touchID { return }      // this model has a fingerprint reader instead
        guard let d = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) else { return set("depth", "Face ID sensors", .unsure, "The depth camera did not answer.") }
        let p = FrameProbe(); guard await p.open(d, depth: true) else { return set("depth", "Face ID sensors", .unsure, "The depth camera could not be opened.") }
        await pause(0.6); let f = await p.depth(1.2); await p.close(); let fill = f.sorted().dropFirst(f.count / 2).first ?? 0
        set("depth", "Face ID sensors", f.isEmpty ? .unsure : fill > 0.4 ? .passed : .unsure, f.isEmpty ? "No depth readings arrived." : fill > 0.4 ? String(format: "Measured depth across %.0f%% of the view.", fill * 100) : "Too little was in range. Hold the phone facing you and run it again.")
    }

    private func reach(_ t: NWInterface.InterfaceType) async -> Bool {
        let p = NWParameters.tcp; p.requiredInterfaceType = t; let c = NWConnection(host: "captive.apple.com", port: 80, using: p); var ok = false
        c.stateUpdateHandler = { if case .ready = $0 { ok = true } }; c.start(queue: .main); for _ in 0..<24 where !ok { await pause(0.25) }; c.cancel(); return ok
    }
    private func network() async {
        let w = await reach(.wifi); set("wifi", "Wi-Fi", w ? .passed : .untested, w ? "Reached Apple over Wi-Fi." : "Could not connect over Wi-Fi. Join a network and run it again.")
        let m = await reach(.cellular); set("cell", "Mobile data", m ? .passed : .untested, m ? "Reached Apple over mobile data." : "Could not connect. Normal without a plan or with mobile data turned off.")
    }
    private func bluetooth() async {
        let b = BluetoothProbe(), n = await b.run()
        set("bt", "Bluetooth", n > 0 ? .passed : b.state == .poweredOn ? .unsure : .untested, n > 0 ? "It can hear nearby devices." : b.state == .poweredOn ? "It is on, but no device was nearby to hear." : "Bluetooth or its permission is off.")
    }
    private func place() async {
        let p = PlaceProbe(); await p.run()
        if p.refused { return set("gps", "Location", .untested, "Location permission is off.") }
        set("gps", "Location", p.accuracy.map { $0 <= 50 ? .passed : .unsure } ?? .unsure, p.accuracy.map { String(format: "Found you to within %.0f m.%@", $0, $0 > 50 ? " Try again near a window." : "") } ?? "No position yet. Try again near a window.")
        set("compass", "Compass", p.heading.map { $0 <= 30 ? .passed : .unsure } ?? .unsure, p.heading.map { String(format: "Accurate to about %.0f degrees.%@", $0, $0 > 30 ? " Move away from magnets and cases." : "") } ?? "No direction reading arrived.")
    }
}

// MARK: - Screens

struct AutoCheckView: View {
    @StateObject private var run = AutoRun()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        NavigationStack {
            List {
                SwiftUI.Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(run.running ? "Testing \(run.doing!.lowercased())" : run.finished != nil ? run.headline : "Check this iPhone").font(.title2.bold())
                        if run.running { ProgressView(value: run.progress); Text("Hold the phone in front of you.").foregroundStyle(.secondary) }
                        else if let f = run.finished { Text(f.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary) }
                        else { Text("The phone tests itself, then asks for a few quick touches. It will play soft tones, vibrate and flash the torch, so point it away from anyone's eyes. Test sounds are deleted straight away, and nothing is uploaded.").foregroundStyle(.secondary) }
                        Button(run.running ? "Stop" : run.finished != nil ? "Run again" : "Start") { run.running ? run.cancel() : run.start() }.buttonStyle(.borderedProminent).controlSize(.large).tint(run.running ? .red : nil)
                        if !run.running, run.finished != nil, run.left > 0 { Button("Finish the last \(run.left) step\(run.left == 1 ? "" : "s")") { run.resume() }.buttonStyle(.bordered).controlSize(.large) }
                    }.padding(.vertical, 6)
                }
                if !run.lines.isEmpty { SwiftUI.Section { ForEach(run.lines) { l in row(l) } } }
                SwiftUI.Section { NavigationLink("Full checklist") { CheckupView() } } footer: { Text("Needs you: buttons other than volume, calls, wireless charging and NFC.") }
            }.navigationTitle("FlynnTools")
        }
        .fullScreenCover(isPresented: Binding(get: { run.step != nil }, set: { _ in })) { AutoSteps(run: run) }
        .onChange(of: phase) { _, p in if p == .background { run.leave() } }
#if DEBUG
        .task { if let i = CommandLine.arguments.firstIndex(of: "-retry"), CommandLine.arguments.count > i + 1 { await run.retry(CommandLine.arguments[i + 1])?.value; for l in run.lines { print("LINE", l.state.rawValue, l.title, l.detail) }; print("LINE end") } }
#endif
    }
    private func row(_ l: AutoLine) -> some View {
        let (icon, colour): (String, Color) = switch l.state { case .passed: ("checkmark.circle.fill", .green); case .problem: ("xmark.octagon.fill", .red); case .unsure: ("questionmark.circle", .orange); case .untested: ("circle.dashed", .secondary) }
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).foregroundStyle(colour).accessibilityLabel(l.state.rawValue)
            VStack(alignment: .leading, spacing: 2) { Text(l.title); Text(l.detail).font(.footnote).foregroundStyle(.secondary) }.accessibilityElement(children: .combine)
            if run.canRetry(l) { Spacer(); Button("Try again") { run.retry(l.id) }.buttonStyle(.bordered).controlSize(.small).accessibilityLabel("Try \(l.title) again") }
        }
    }
}

/// Steps where the owner acts and the phone notices. Only the colour screens ask for an opinion.
private struct AutoSteps: View {
    @ObservedObject var run: AutoRun
    init(run: AutoRun) { self.run = run }
    @State private var base: Float = 0
    @State private var up = false
    @State private var down = false
    @State private var near = false
    @State private var faceNote = ""
    private let touchID: Bool = { let c = LAContext(); _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil); return c.biometryType == .touchID }()
    private var lockName: String { touchID ? "Touch ID" : "Face ID" }
    @State private var colour = 0
    private let colours: [Color] = [.white, .red, .green, .blue, .black]
    var body: some View {
        switch run.step {
        case .volume: prompt("plusminus", "Press volume up, then down", up ? (down ? "Both work" : "Up works. Now press down.") : "Waiting for a press", skip: { run.set("volume", "Volume buttons", .untested, up ? "Only volume up was seen." : "No press was seen."); run.next() })
                .task { let s = AVAudioSession.sharedInstance(); try? s.setCategory(.ambient, options: .mixWithOthers); try? s.setActive(true); base = s.outputVolume
                    while !Task.isCancelled, !(up && down) { await pause(0.05); let v = s.outputVolume; if v > base { up = true } else if v < base { down = true }; base = v }
                    if up && down { run.set("volume", "Volume buttons", .passed, "Both presses changed the volume."); await pause(0.5); run.next() } }
        case .touch: TouchPaint { missed, fingers in
            run.set("touch", "Touchscreen", missed == 0 ? .passed : .problem, missed == 0 ? "Every part of the screen responded." : "\(missed) area\(missed == 1 ? "" : "s") did not respond.")
            if fingers > 1 { run.set("multi", "Multi-touch", .passed, "Felt \(fingers) fingers at once.") }; run.next() }
        case .near: prompt("hand.raised", "Cover the top of the screen", "The screen should go dark. Then take your hand away.", skip: { run.set("near", "Proximity sensor", .untested, "It did not notice a hand."); run.next() })
                .task { UIDevice.current.isProximityMonitoringEnabled = true; defer { UIDevice.current.isProximityMonitoringEnabled = false }
                    while !Task.isCancelled { await pause(0.1); if UIDevice.current.proximityState { near = true } else if near { run.set("near", "Proximity sensor", .passed, "It noticed your hand."); run.next(); return } } }
        case .face: prompt(touchID ? "touchid" : "faceid", touchID ? "Use your fingerprint" : "Look at the phone", faceNote.isEmpty ? "Checking \(lockName)" : faceNote, skip: { run.set("face", lockName, .untested, faceNote.isEmpty ? "Skipped." : faceNote); run.next() })
                .task { let c = LAContext(); var e: NSError?; c.localizedFallbackTitle = ""
                    guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e), c.biometryType == .faceID || c.biometryType == .touchID else { faceNote = e?.localizedDescription ?? "\(lockName) is not set up."; return }
                    do { if try await c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Check that \(lockName) recognises you") { run.set("face", lockName, .passed, "It recognised you."); run.next() } } catch { faceNote = error.localizedDescription } }
        case .colours:
            if colour < colours.count { colours[colour].ignoresSafeArea().statusBarHidden().persistentSystemOverlays(.hidden).onTapGesture { colour += 1 }.overlay { if colour == 0 { Text("Look for spots or lines.\nTap to change colour.").multilineTextAlignment(.center).foregroundStyle(.black) } }.accessibilityLabel("Colour \(colour + 1) of \(colours.count). Tap for the next.").accessibilityAddTraits(.isButton) }
            else { VStack(spacing: 18) { Text("Did you see any spots or lines?").font(.title2.bold()).multilineTextAlignment(.center)
                Button("No, all clean") { run.set("pixels", "Screen colours", .passed, "You saw no spots or lines."); run.next() }.buttonStyle(.borderedProminent)
                Button("Yes") { run.set("pixels", "Screen colours", .problem, "You saw a spot or line."); run.next() }.buttonStyle(.bordered); Button("Look again") { colour = 0 } }.controlSize(.large).padding() }
        case nil: Color.clear
        }
    }
    private func prompt(_ icon: String, _ title: String, _ note: String, skip: @escaping () -> Void) -> some View {
        VStack(spacing: 16) { Spacer(); Image(systemName: icon).font(.system(size: 58)).foregroundStyle(.tint).accessibilityHidden(true); Text(title).font(.title.bold()).multilineTextAlignment(.center); Text(note).foregroundStyle(.secondary).multilineTextAlignment(.center); Spacer(); Button("Skip", action: skip).controlSize(.large).padding(.bottom, 24) }.padding()
    }
}

/// Fills the screen with squares that vanish when touched. It finishes by itself once all are gone.
private struct TouchPaint: View {
    let done: (Int, Int) -> Void
    @State private var hit = Set<Int>()
    @State private var fingers = 0
    private let cols = 7, rows = 15
    var body: some View {
        GeometryReader { g in
            let w = g.size.width / CGFloat(cols), h = g.size.height / CGFloat(rows)
            ZStack {
                Canvas { c, _ in for i in 0..<(cols * rows) where !hit.contains(i) { c.fill(Path(CGRect(x: CGFloat(i % cols) * w + 1, y: CGFloat(i / cols) * h + 1, width: w - 2, height: h - 2)), with: .color(.accentColor)) } }
                TouchPad { pts in fingers = max(fingers, pts.count); for p in pts { let x = min(max(Int(p.x / w), 0), cols - 1), y = min(max(Int(p.y / h), 0), rows - 1); hit.insert(y * cols + x) }; if hit.count == cols * rows { done(0, fingers) } }
                VStack { Text("Wipe away every square, using two fingers at some point").font(.headline).multilineTextAlignment(.center).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)).allowsHitTesting(false)
                    if hit.count > cols * rows / 2 { Button("Some squares will not go") { done(cols * rows - hit.count, fingers) }.buttonStyle(.bordered) } }
            }
        }.ignoresSafeArea().background(Color(.systemBackground)).statusBarHidden().persistentSystemOverlays(.hidden).defersSystemGestures(on: .all)
    }
}
private struct TouchPad: UIViewRepresentable {
    let moved: ([CGPoint]) -> Void
    final class Pad: UIView {
        var moved: (([CGPoint]) -> Void)?
        private func send(_ e: UIEvent?) { let t = (e?.allTouches ?? []).filter { $0.phase != .ended && $0.phase != .cancelled }; if !t.isEmpty { moved?(t.map { $0.location(in: self) }) } }
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { send(e) }
        override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { send(e) }
    }
    func makeUIView(context: Context) -> Pad { let p = Pad(); p.isMultipleTouchEnabled = true; p.backgroundColor = .clear; p.moved = moved; return p }
    func updateUIView(_ p: Pad, context: Context) { p.moved = moved }
}
#endif
