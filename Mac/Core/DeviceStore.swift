import Foundation
import Observation

enum Provenance: String, Codable { case measured = "Measured", reported = "Reported by iPhone", estimated = "Estimated", observed = "You observed" }

struct Reading: Identifiable {
    let id: String, group: String, label: String
    let value: String?                  // nil means the iPhone did not supply it
    let kind: Provenance
    let source: String
    let time: Date?
    let meaning: String, matters: String, concern: String, action: String
}

struct BatterySample: Codable, Identifiable, Equatable {
    var id: Date { time }
    let time: Date
    let phone: String
    let percent: Double?, volts: Double?, milliamps: Double?, celsius: Double?, watts: Double?
    let cycles: Int?, nominal: Double?, external: Bool?
}

/// Everything known at one moment, with the time each part was read.
struct Snapshot: Codable {
    var phone: String?
    var info: JSON?, infoTime: Date?
    /// Activation Lock, regulatory model, carriers, storage breakdown and the rest of the device page.
    var details: JSON?, detailsTime: Date?
    var battery: JSON?, batteryTime: Date?
    var storage: JSON?, storageTime: Date?
    var management: JSON?, managementTime: Date?
    var crashes: JSON?, crashTime: Date?
    /// What the FlynnTools iPhone app measured about this phone.
    var companion: JSON?, companionTime: Date?
    /// Known jailbreak apps found, and whether the cable gives full file access.
    var signs: JSON?
    var backup: JSON?
    var pings: [Double] = []

    var spec: PhoneSpec? { PhoneSpec.find(info?["ProductType"]?.string) }
    var modelName: String? { let p = info?["ProductType"]?.string; return spec?.name ?? PhoneModel.find(p)?.name ?? p }
    var ratedCycles: Int? { spec?.ratedCycles ?? PhoneModel.find(info?["ProductType"]?.string)?.ratedCycles }
    var cycles: Int? { battery?["CycleCount"]?.int }
    var designCapacity: Double? { battery?["DesignCapacity"]?.double }
    var nominalCapacity: Double? { battery?["NominalChargeCapacity"]?.double }
    /// Estimate: the gauge's nominal capacity against its design capacity.
    var healthEstimate: Double? {
        guard let n = nominalCapacity, let d = designCapacity, d > 500, n > 0, n / d < 1.3 else { return nil }
        return n / d * 100
    }
    var celsius: Double? { battery?["Temperature"]?.double.map { $0 / 100 }.flatMap { (-30...90).contains($0) ? $0 : nil } }
    var volts: Double? { battery?["Voltage"]?.double.map { $0 / 1000 } }
    var milliamps: Double? { battery?["Amperage"]?.double }
    var percent: Double? { battery?["CurrentCapacity"]?.double }
    var charging: Bool? { battery?["IsCharging"]?.bool }
    var external: Bool? { battery?["ExternalConnected"]?.bool }
}

@MainActor @Observable final class DeviceStore {
    enum Link: Equatable { case searching, connected(String), away(String), helperMissing }
    private(set) var link: Link = .searching
    private(set) var snap = Snapshot()
    private(set) var samples: [BatterySample] = []
    private(set) var apps: [JSON] = []
    private(set) var appsTime: Date?
    private(set) var loadingApps = false
    private(set) var problems: [String: String] = [:]
    private(set) var events: [(time: Date, text: String)] = []
    private(set) var identity: JSON?
    /// Polls every second while a guided cable test is running.
    var fast = false
    let bridge = DeviceBridge()
    struct Phone: Identifiable, Equatable { let id: String, transport: String; var model: String?; var name: String { "\(model ?? "iPhone") over \(transport), \(id.prefix(4))" } }
    private(set) var phones: [Phone] = []
    private var wanted: String?
    private var models: [String: String] = [:]
    @ObservationIgnored var onReading: (() -> Void)?
    private var loop: Task<Void, Never>?
    private let sampleFile = FTPaths.support.appendingPathComponent("battery-history.jsonl")
    private var appsPhone: String?

    var isConnected: Bool { if case .connected = link { true } else { false } }
    /// Connected, but the first full reading has not finished. The app shows "Reading" until it has.
    var isReading: Bool {
        guard isConnected else { return false }
        func settled(_ v: JSON?, _ cmd: String) -> Bool { v != nil || problems[cmd] != nil }
        return !(settled(snap.info, "info") && settled(snap.battery, "battery") && settled(snap.storage, "storage") && settled(snap.details, "details"))
    }
    var transport: String? { if case .connected(let t) = link { t } else { nil } }

    init() { loadSamples() }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                await self?.poll(full: tick % 30 == 0)
                tick += 1
                try? await Task.sleep(for: .seconds(self?.fast == true ? 1 : 4))
            }
        }
    }
    func stop() { loop?.cancel(); loop = nil; Task { await bridge.stop() } }

    func refreshAll() async { await poll(full: true) }
    /// Switches to another connected iPhone. Readings from the first one are cleared, never mixed.
    func choose(_ id: String) { wanted = id; Task { await poll(full: true) } }
    private func name(_ found: [JSON]) async {
        var out: [Phone] = []
        for f in found { guard let id = f["id"]?.string else { continue }
            if found.count > 1, models[id] == nil, let p = try? await bridge.send("info", device: id).data["ProductType"]?.string { models[id] = PhoneSpec.find(p)?.name ?? p }
            out.append(Phone(id: id, transport: f["transport"]?.string ?? "", model: models[id])) }
        if out != phones { phones = out }
    }

    private func poll(full: Bool) async {
        defer { onReading?() }
        do {
            let found = try await bridge.send("list", timeout: 20).data["devices"]?.array ?? []
            await name(found)
            guard let pick = found.first(where: { $0["id"]?.string == wanted }) ?? found.first(where: { $0["id"]?.string == snap.phone }) ?? found.first(where: { $0["transport"]?.string == "USB" }) ?? found.first,
                  let id = pick["id"]?.string else {
                setLink(.away("No iPhone is reachable.")); return
            }
            let changed = id != snap.phone
            // Never mix readings from two phones.
            if changed { snap = Snapshot(phone: id); apps = []; appsTime = nil; earlierSizes = nil; identity = nil; problems = [:] }
            setLink(.connected(pick["transport"]?.string ?? "Unknown"))
            var batteryRead = false
            if full || changed || snap.info == nil {
                // The device page waits for these four, so they come first.
                await fetch("info", id) { self.snap.info = $0; self.snap.infoTime = .now }
                await fetch("battery", id) { self.snap.battery = $0; self.snap.batteryTime = .now; self.record() }; batteryRead = true
                await fetch("storage", id) { self.snap.storage = $0; self.snap.storageTime = .now }
                await fetch("details", id) { self.snap.details = $0; self.snap.detailsTime = .now }
                await fetch("management", id) { self.snap.management = $0; self.snap.managementTime = .now }
                await fetch("backup", id) { self.snap.backup = $0 }
                await fetch("jailbreak_signs", id) { self.snap.signs = $0 }
                await fetch("crashes", id) { self.snap.crashes = $0; self.snap.crashTime = .now }
            }
            if full || changed || fast { await fetch("companion", id) { self.snap.companion = $0; self.snap.companionTime = .now } }
            if !batteryRead { await fetch("battery", id) { self.snap.battery = $0; self.snap.batteryTime = .now; self.record() } }
            await fetch("ping", id) { if let v = $0["roundTripMs"]?.double { self.snap.pings = Array((self.snap.pings + [v]).suffix(60)) } }
        } catch let e as BridgeError {
            if e.kind == .helperMissing { setLink(.helperMissing) } else { setLink(.away(e.message)) }
        } catch { setLink(.away(error.localizedDescription)) }
    }

    private func fetch(_ cmd: String, _ id: String, _ apply: (JSON) -> Void) async {
        do {
            let r = try await bridge.send(cmd, device: id)
            guard r.device == id, snap.phone == id else { return }
            problems[cmd] = nil
            apply(r.data)
        } catch { problems[cmd] = error.localizedDescription }
    }

    func loadApps() async {
        guard let id = snap.phone, !loadingApps else { return }
        loadingApps = true; defer { loadingApps = false }
        do {
            let r = try await bridge.send("apps", device: id, timeout: 120)
            guard r.device == id, snap.phone == id else { return }
            apps = r.data["apps"]?.array ?? []; appsTime = .now; problems["apps"] = nil; remember(id)
        } catch { problems["apps"] = error.localizedDescription }
    }
    /// Sizes from an earlier day, to show what grew.
    private(set) var earlierSizes: AppSizes?
    private func remember(_ id: String) {
        let file = FTPaths.support.appendingPathComponent("app-sizes.json")
        var all = (try? Data(contentsOf: file)).flatMap { try? Self.decoder.decode([String: [AppSizes]].self, from: $0) } ?? [:]
        let r = AppSizes.add(.of(apps), to: all[id] ?? []); all[id] = r.kept; earlierSizes = r.previous
        if let d = try? Self.encoder.encode(all) { try? d.write(to: file, options: .atomic) }
    }
    func revealIdentity() async {
        guard let id = snap.phone else { return }
        identity = try? await bridge.send("identity", device: id).data
    }
    func hideIdentity() { identity = nil }

    private func setLink(_ l: Link) {
        guard l != link else { return }
        link = l
        let text = switch l { case .connected(let t): "Connected over \(t)"; case .away(let why): why; case .helperMissing: "Device helper not installed"; case .searching: "Searching" }
        events.insert((.now, text), at: 0)
        if events.count > 200 { events.removeLast() }
    }

    // MARK: Battery history

    private func record() {
        guard let b = snap.battery, let phone = snap.phone else { return }
        // The gauge updates about once a minute. Use its own clock so repeats are not stored as new data.
        let t = b["UpdateTime"]?.double.map { Date(timeIntervalSince1970: $0) } ?? .now
        guard t != samples.last(where: { $0.phone == phone })?.time else { return }
        let s = BatterySample(time: t, phone: phone, percent: snap.percent, volts: snap.volts, milliamps: snap.milliamps, celsius: snap.celsius,
                              watts: snap.volts.flatMap { v in snap.milliamps.map { v * $0 / 1000 } }, cycles: snap.cycles, nominal: snap.nominalCapacity, external: snap.external)
        samples.append(s)
        guard var line = try? Self.encoder.encode(s) else { return }
        line.append(10)
        if let h = try? FileHandle(forWritingTo: sampleFile) { defer { try? h.close() }; _ = try? h.seekToEnd(); try? h.write(contentsOf: line) }
        else { try? line.write(to: sampleFile) }
    }
    private func loadSamples() {
        guard let text = try? String(contentsOf: sampleFile, encoding: .utf8) else { return }
        samples = text.split(separator: "\n").suffix(20_000).compactMap { try? Self.decoder.decode(BatterySample.self, from: Data($0.utf8)) }
    }
    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys]; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }()

    var currentSamples: [BatterySample] { samples.filter { $0.phone == snap.phone } }
}

/// Splits readings wherever nothing was recorded, so a graph never draws a line through time it did not measure.
enum Stretch {
    /// The battery gauge updates about once a minute, so five quiet minutes means the phone or the app was away.
    static let gap: TimeInterval = 300
    static func split(_ points: [(Date, Double)]) -> [[(Date, Double)]] {
        var out: [[(Date, Double)]] = []
        for p in points.sorted(by: { $0.0 < $1.0 }) {
            if let last = out.last?.last, p.0.timeIntervalSince(last.0) <= gap { out[out.count - 1].append(p) } else { out.append([p]) }
        }
        return out
    }
}

// MARK: - Readings with explanations

extension Snapshot {
    static func gb(_ bytes: Double) -> String { String(format: "%.1f GB", bytes / 1e9) }

    var readings: [Reading] {
        var out: [Reading] = []
        func add(_ g: String, _ label: String, _ v: String?, _ src: String, _ t: Date?, kind: Provenance = .reported,
                 _ meaning: String, _ matters: String, _ concern: String, _ action: String) {
            out.append(Reading(id: g + label, group: g, label: label, value: v, kind: kind, source: src, time: t, meaning: meaning, matters: matters, concern: concern, action: action))
        }
        let i = info, b = battery, s = storage, it = infoTime, bt = batteryTime, st = storageTime
        add("Identity", "Product", modelName, "lockdown ProductType", it, "The model Apple assigned to this phone.", "Decides which tests and buttons apply.", "A model that differs from what you bought.", "Compare with Settings, General, About and with the receipt.")
        add("Identity", "Model identifier", i?["ProductType"]?.string, "lockdown ProductType", it, "Apple's internal model code.", "Exact, unlike the marketing name.", "It does not match the product above.", "Check the model number printed in Settings.")
        add("Identity", "Model number", i?["ModelNumber"]?.string.map { $0 + (i?["RegionInfo"]?.string ?? "") }, "lockdown ModelNumber, RegionInfo", it, "The sales part number, including region.", "The first letter shows how it was sold: M retail, F refurbished by Apple, N replacement, P engraved.", "A phone sold as new whose number starts with F or N.", "Ask the seller about it before the return window closes.")
        add("Identity", "Board", i?["HardwareModel"]?.string, "lockdown HardwareModel", it, "The logic board type.", "Confirms the board belongs to this model.", "A board type from another model.", "Have a technician inspect it.")
        add("Software", "iOS version", i?["ProductVersion"]?.string, "lockdown ProductVersion", it, "The installed system version.", "Security fixes and some tests depend on it.", "Much older than the current release.", "Settings, General, Software Update.")
        add("Software", "Build", i?["BuildVersion"]?.string, "lockdown BuildVersion", it, "The exact iOS build.", "Useful when comparing before and after a repair.", "It changes without you updating.", "Check automatic updates.")
        add("Software", "Activation", i?["ActivationState"]?.string, "lockdown ActivationState", it, "Whether Apple has activated the phone.", "An unactivated phone cannot be used.", "Anything other than Activated after setup.", "Finish setup. If it asks for someone else's account, contact the seller.")
        add("Software", "Supervised", management?["supervised"]?.bool.map { $0 ? "Yes" : "No" }, "mobile configuration service", managementTime, "Whether an organisation manages the phone.", "Supervision lets someone else control it.", "Yes, on a phone you own.", "Contact the seller.")
        add("Software", "Installed profiles", management?["profileCount"]?.int.map(String.init), "mobile configuration service", managementTime, "The number of configuration profiles.", "Profiles can change network and security settings.", "One you do not recognise.", "Settings, General, VPN & Device Management.")
        add("Processor", "Chip", spec?.chip, "FlynnTools model catalogue", it, "The main processor.", "Sets performance expectations.", "None. This comes from the model, not a measurement.", "No action.")
        add("Processor", "Architecture", i?["CPUArchitecture"]?.string, "lockdown CPUArchitecture", it, "The processor's instruction set.", "Technical reference.", "None.", "No action.")
        add("Processor", "Platform", i?["HardwarePlatform"]?.string, "lockdown HardwarePlatform", it, "Apple's code for the chip.", "Independent evidence of which chip is fitted.", "It does not match the model.", "Have a technician inspect it.")
        add("Battery", "Charge", percent.map { String(format: "%.0f%%", $0) }, "IORegistry CurrentCapacity", bt, "Charge level as iOS shows it.", "Context for every other battery reading.", "Sudden jumps.", "Record a session in Battery Lab.")
        add("Battery", "Cycle count", cycles.map { $0.formatted() }, "IORegistry CycleCount", bt, "Full charges' worth of use so far.", "Batteries wear with cycles.", "Above the model's rated count\(ratedCycles.map { " of \($0)" } ?? "").", "Compare with Settings, Battery, Battery Health.")
        add("Battery", "Estimated health", healthEstimate.map { String(format: "%.1f%%", $0) }, "NominalChargeCapacity ÷ DesignCapacity", bt, kind: .estimated, "Remaining capacity compared with new.", "Lower capacity means shorter runtime.", "Below 80%.", "Settings shows Apple's own figure, which may differ by a few points.")
        add("Battery", "Nominal capacity", nominalCapacity.map { String(format: "%.0f mAh", $0) }, "IORegistry NominalChargeCapacity", bt, "The gauge's smoothed capacity estimate.", "Basis of the health estimate.", "A drop of several percent in a few weeks.", "Track it in Battery Lab.")
        add("Battery", "Design capacity", designCapacity.map { String(format: "%.0f mAh", $0) }, "IORegistry DesignCapacity", bt, "Capacity when the battery was new.", "The reference for health.", "A value that does not suit the model after a battery replacement.", "Ask the repairer which battery was fitted.")
        add("Battery", "Temperature", celsius.map { String(format: "%.1f °C", $0) }, "IORegistry Temperature", bt, "Battery temperature from its own sensor.", "Heat speeds up wear.", "Rising while idle and unplugged.", "Remove the case, stop charging and let it cool.")
        add("Battery", "Voltage", volts.map { String(format: "%.3f V", $0) }, "IORegistry Voltage", bt, "Voltage across the battery.", "It sags under load when a battery is worn.", "Deep dips under light use.", "Record a session under load.")
        add("Battery", "Current", milliamps.map { String(format: "%+.0f mA", $0) }, "IORegistry Amperage", bt, "Current into (+) or out of (−) the battery.", "Shows real charging, not only the bolt icon.", "Near zero while plugged in below the charge limit.", "Try another cable and clean the port.")
        let a = b?["adapter"]
        let on = external == true
        add("Charging", "Charger", on ? a?["Description"]?.string : (external == false ? "Not connected" : nil), "IORegistry AdapterDetails", bt, "The type of power source detected.", "Confirms the port and charger have negotiated.", "A fast charger seen as a slow one.", "Try another cable.")
        add("Charging", "Negotiated power", on ? a?["Watts"]?.double.map { String(format: "%.0f W", $0) } : nil, "IORegistry AdapterDetails.Watts", bt, "The maximum agreed with the charger.", "A ceiling, not the power being drawn.", "Far below the charger's rating.", "Check the cable rating.")
        add("Charging", "Power drawn", on ? b?["power"]?["SystemPowerIn"]?.double.map { String(format: "%.1f W", $0 / 1000) } : nil, "IORegistry PowerTelemetryData", bt, "Power entering the phone now.", "The best live view of charging.", "It drops out repeatedly.", "Run the charging stability test.")
        add("Storage", "Capacity", s?["TotalDiskCapacity"]?.double.map(Self.gb), "lockdown disk_usage TotalDiskCapacity", st, "The size of the storage chip.", "Should match what you bought.", "Smaller than advertised.", "Contact the seller.")
        add("Storage", "Free now", s?["AmountDataAvailable"]?.double.map(Self.gb), "lockdown disk_usage AmountDataAvailable", st, "Space free at this moment.", "Low space slows updates and backups.", "It disagrees with Settings.", "Use Settings, General, iPhone Storage as the reference.")
        add("Storage", "Available", s?["TotalDataAvailable"]?.double.map(Self.gb), "lockdown disk_usage TotalDataAvailable", st, "A second, larger figure the iPhone reports. It may include space iOS can clear.", "The two figures can differ widely.", "FlynnTools has not confirmed which one Settings uses.", "Use Settings, General, iPhone Storage as the reference.")
        add("Cellular", "SIM", i?["SIMStatus"]?.string.map { $0.replacingOccurrences(of: "kCTSIMSupportSIMStatus", with: "") }, "lockdown SIMStatus", it, "State of the active SIM.", "Needed for calls and mobile data.", "Not Ready with an active plan.", "Reseat the SIM or ask the carrier.")
        add("Cellular", "Modem firmware", i?["BasebandVersion"]?.string, "lockdown BasebandVersion", it, "Software running on the modem.", "A missing value can point to a modem fault.", "Blank on a phone with mobile service.", "Restart, then see Apple.")
        add("System", "Time zone", i?["TimeZone"]?.string, "lockdown TimeZone", it, "The phone's time zone.", "Keeps reports in the right order.", "Wrong for where you are.", "Settings, General, Date & Time.")
        return out
    }
}
