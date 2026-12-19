import Foundation

enum CheckState: String, Codable, CaseIterable {
    case passed = "Passed", minor = "Minor concern", investigate = "Investigation required", failed = "Failed", inconclusive = "Inconclusive"
    case manual = "Manual verification required", permission = "Permission required", unsupported = "Unsupported", notTested = "Not tested", experimental = "Experimental"
    /// Shape differs per state, so status never depends on colour.
    var symbol: String {
        switch self {
        case .passed: "checkmark.circle.fill"; case .minor: "exclamationmark.circle"; case .investigate: "magnifyingglass.circle.fill"; case .failed: "xmark.octagon.fill"
        case .inconclusive: "questionmark.diamond"; case .manual: "hand.point.up.left.fill"; case .permission: "lock.circle"; case .unsupported: "minus.circle"
        case .notTested: "circle.dashed"; case .experimental: "testtube.2" }
    }
    var counts: Bool { [.passed, .minor, .investigate, .failed].contains(self) }
}
enum Confidence: String, Codable { case high = "High", moderate = "Moderate", low = "Low", none = "Not established" }

struct Outcome: Codable {
    var state: CheckState
    var detected: String
    var evidence: [String] = []
    var crossChecks: [String] = []
    var causes: [String] = []
    var alternatives: [String] = []
    var confidence: Confidence = .none
    var technician = false
    var next = ""
}

struct DiagnosticCheck: Identifiable {
    enum Maturity: String { case validated = "Checked on a real iPhone 15", implemented = "Implemented", experimental = "Experimental" }
    let id: String, name: String, category: String, component: String
    let purpose: String, plain: String
    let needs: String, units: String
    let pass: String, warn: String, fail: String
    /// Where the limits come from. "No validated limit" checks never pass or fail on a number.
    let basis: String
    let related: [String]
    var retest = "Press Retest. Keep the iPhone unlocked and connected."
    let maturity: Maturity
    let run: @MainActor (Snapshot) -> Outcome
}

struct CheckResult: Codable, Identifiable {
    var id: String { checkID }
    let checkID: String, name: String, category: String
    let time: Date
    let outcome: Outcome
}

enum Registry {
    static func missing(_ what: String) -> Outcome {
        Outcome(state: .inconclusive, detected: "The iPhone did not supply \(what).", alternatives: ["The phone is locked or disconnected", "This iOS version does not report it"], next: "Unlock and reconnect, then retest.")
    }

    /// Automatic checks. Each one reads real data from the connected phone.
    static let onMac: [DiagnosticCheck] = [
        .init(id: "BAT-001", name: "Cycle count against rating", category: "Battery", component: "battery", purpose: "Compares use so far with Apple's design goal.", plain: "How much of the battery's expected life has been used.",
              needs: "Connection", units: "cycles", pass: "At or below the rated count", warn: "Above the rated count", fail: "Never fails on this alone", basis: "Apple: under ideal conditions, batteries keep 80% of capacity at 1,000 cycles on iPhone 15 and later, and at 500 on iPhone 14 and earlier.", related: ["BAT-002"], maturity: .validated) { s in
            guard let c = s.cycles else { return missing("a cycle count") }
            guard let r = s.ratedCycles else { return Outcome(state: .inconclusive, detected: "\(c) cycles. There is no published rating for this model in FlynnTools.", evidence: ["CycleCount = \(c)"]) }
            let health = s.healthEstimate.map { String(format: "Estimated health is %.1f%%", $0) }
            return Outcome(state: c <= r ? .passed : .minor, detected: "\(c.formatted()) cycles against a rating of \(r.formatted()).", evidence: ["CycleCount = \(c)", "Rated cycles = \(r)"], crossChecks: health.map { [$0] } ?? [],
                           causes: c > r ? ["Normal wear from regular use"] : [], alternatives: c > r ? ["A battery can work acceptably past its rating. Capacity matters more."] : [], confidence: .high, next: c > r ? "Read this together with the health estimate." : "No action needed.")
        },
        .init(id: "BAT-002", name: "Estimated battery health", category: "Battery", component: "battery", purpose: "Compares present capacity with the capacity when new.", plain: "How much charge the battery can still hold.",
              needs: "Connection", units: "%", pass: "80% or more", warn: "Below 80%", fail: "Never fails on an estimate", basis: "Apple uses 80% of original capacity as its design point. The percentage here is an estimate from the battery gauge.", related: ["BAT-001", "BAT-003"], maturity: .validated) { s in
            guard let h = s.healthEstimate, let n = s.nominalCapacity, let d = s.designCapacity else { return missing("battery capacity") }
            let over = s.cycles.flatMap { c in s.ratedCycles.map { c > $0 } }
            return Outcome(state: h >= 80 ? .passed : .investigate, detected: String(format: "About %.1f%% of original capacity.", h),
                           evidence: [String(format: "Nominal capacity = %.0f mAh", n), String(format: "Design capacity = %.0f mAh", d)],
                           crossChecks: over.map { [$0 ? "Cycle count is also above its rating, which supports wear" : "Cycle count is within its rating, so wear alone may not explain a low figure"] } ?? [],
                           causes: h < 80 ? ["Normal ageing", "Heat exposure"] : [], alternatives: h < 80 ? ["The gauge needs a full charge and discharge to settle", "Apple's figure in Settings is calculated differently"] : [],
                           confidence: .moderate, technician: h < 80, next: h < 80 ? "Compare with Settings, Battery, Battery Health. If that is also below 80%, consider a battery replacement." : "No action needed.")
        },
        .init(id: "BAT-003", name: "Gauge power consistency", category: "Battery", component: "battery", purpose: "Checks that voltage × current agrees with the power the gauge reports.", plain: "Whether the battery's own sensors agree with each other.",
              needs: "Connection, current flowing", units: "W", pass: "Within 10%", warn: "More than 10% apart", fail: "Never fails on one reading", basis: "Physics: power = voltage × current. The 10% allowance is a FlynnTools engineering choice for readings taken at slightly different moments.", related: ["BAT-004"], maturity: .validated) { s in
            guard let v = s.volts, let i = s.milliamps, let p = s.battery?["BatteryPower"]?.double else { return missing("voltage, current and power together") }
            let calc = v * i / 1000, rep = p / 1000
            guard abs(calc) > 0.5 else { return Outcome(state: .inconclusive, detected: "Too little current is flowing to compare.", next: "Retest while charging.") }
            let diff = abs(abs(calc) - abs(rep)) / abs(calc) * 100
            return Outcome(state: diff <= 10 ? .passed : .inconclusive, detected: String(format: "Calculated %.2f W, reported %.2f W, %.1f%% apart.", calc, rep, diff), evidence: [String(format: "%.3f V × %.0f mA", v, i), String(format: "BatteryPower = %.2f W", rep)],
                           alternatives: diff > 10 ? ["Load changed between the two readings"] : [], confidence: .moderate, next: diff > 10 ? "Retest twice with the phone idle." : "No action needed.")
        },
        .init(id: "BAT-004", name: "Charge level against gauge", category: "Battery", component: "battery", purpose: "Compares the percentage iOS shows with the gauge's raw charge.", plain: "Whether the battery percentage can be trusted.",
              needs: "Connection", units: "percentage points", pass: "Within 6 points", warn: "More than 6 points apart", fail: "Never fails", basis: "FlynnTools engineering choice. iOS deliberately reserves some charge at both ends, so small gaps are normal. Not an Apple limit.", related: ["BAT-002"], maturity: .experimental) { s in
            guard let p = s.percent, let r = s.battery?["AppleRawCurrentCapacity"]?.double, let m = s.battery?["AppleRawMaxCapacity"]?.double, m > 0 else { return missing("raw charge figures") }
            let raw = r / m * 100, d = abs(raw - p)
            return Outcome(state: d <= 6 ? .passed : .minor, detected: String(format: "iOS shows %.0f%%. The gauge works out at %.0f%%.", p, raw), evidence: [String(format: "%.0f of %.0f mAh", r, m)], alternatives: d > 6 ? ["The gauge is settling after a fast charge"] : [], confidence: .low, next: d > 6 ? "Charge to full, then retest at about half." : "No action needed.")
        },
        .init(id: "BAT-005", name: "Battery temperature", category: "Battery", component: "battery", purpose: "Reports battery temperature with its context.", plain: "How warm the battery is and whether charging explains it.",
              needs: "Connection", units: "°C", pass: "Not scored", warn: "Not scored", fail: "Not scored", basis: "No validated limit. Apple publishes air temperature guidance (0 to 35 °C), not a limit for this sensor.", related: ["CHG-002"], maturity: .validated) { s in
            guard let c = s.celsius else { return missing("a temperature") }
            return Outcome(state: .manual, detected: String(format: "%.1f °C%@.", c, s.charging == true ? " while charging" : ""), evidence: [String(format: "Temperature = %.2f °C", c)], crossChecks: s.charging.map { [$0 ? "The phone is charging, which normally warms the battery" : "The phone is not charging"] } ?? [],
                           alternatives: ["Warm room, sunlight, a case or recent heavy use"], confidence: .none, next: "If the phone feels hot while idle and unplugged, let it cool and watch the graph in Battery Lab.")
        },
        .init(id: "CHG-001", name: "Charging current is flowing", category: "Charging", component: "usbc", purpose: "Confirms real current reaches the battery, not only that a charger is detected.", plain: "Whether plugging in actually charges the phone.",
              needs: "Charger connected", units: "mA", pass: "More than 50 mA into the battery", warn: "Charger present, no useful current", fail: "Never fails on one reading", basis: "FlynnTools engineering choice: 50 mA separates charging from sensor noise.", related: ["CHG-002", "CHG-003"], maturity: .validated) { s in
            guard let e = s.external else { return missing("charger state") }
            guard e else { return Outcome(state: .notTested, detected: "No charger is connected.", next: "Plug in a charger and retest.") }
            guard let i = s.milliamps else { return missing("battery current") }
            if i > 50 { return Outcome(state: .passed, detected: String(format: "%.0f mA is flowing into the battery.", i), evidence: [String(format: "Amperage = %+.0f mA", i), "IsCharging = \(s.charging.map(String.init) ?? "not reported")"], confidence: .high, next: "Run the charging stability test to check the port over time.") }
            return Outcome(state: (s.percent ?? 0) >= 80 ? .inconclusive : .investigate, detected: String(format: "A charger is detected but current is %+.0f mA.", i), evidence: [String(format: "Amperage = %+.0f mA", i), "Charge = \(s.percent.map { "\(Int($0))%" } ?? "unknown")"], crossChecks: ["Charging can pause at the limit you set or when the phone is warm"],
                           causes: ["Dirty or worn port", "Weak cable or charger"], alternatives: ["Charge limit reached", "Optimised charging is holding"], confidence: .low, next: "Try a known good cable, then retest below 80%.")
        },
        .init(id: "CHG-002", name: "Thermal limit on charging", category: "Charging", component: "battery", purpose: "Checks whether the phone is slowing charging because of heat.", plain: "Whether the phone is too hot to charge at full speed.",
              needs: "Charger connected", units: "reported flag", pass: "No thermal limiting reported", warn: "Limiting reported", fail: "Never fails", basis: "The phone's own charger status. FlynnTools applies no limit of its own.", related: ["BAT-005"], maturity: .implemented) { s in
            guard s.external == true else { return Outcome(state: .notTested, detected: "No charger is connected.", next: "Plug in a charger and retest.") }
            guard let t = s.battery?["charger"]?["TimeChargingThermallyLimited"]?.double else { return missing("charger status") }
            return Outcome(state: t == 0 ? .passed : .minor, detected: t == 0 ? "The phone reports no thermal limiting." : "The phone reports that heat has limited charging.", evidence: ["TimeChargingThermallyLimited = \(Int(t))"], crossChecks: s.celsius.map { [String(format: "Battery is at %.1f °C", $0)] } ?? [], causes: t == 0 ? [] : ["Warm surroundings", "Heavy use while charging"], confidence: .moderate, next: t == 0 ? "No action needed." : "Remove the case, stop demanding apps and retest when cool.")
        },
        .init(id: "CHG-003", name: "Power in against charger rating", category: "Charging", component: "usbc", purpose: "Compares power entering the phone with what the charger agreed to supply.", plain: "Whether the reading is physically possible.",
              needs: "Charger connected", units: "W", pass: "At or below the agreed power, plus 10%", warn: "Above it", fail: "Never fails", basis: "A charger cannot deliver more than it agreed. The 10% covers measurement error and is a FlynnTools choice.", related: ["CHG-001"], maturity: .validated) { s in
            guard s.external == true else { return Outcome(state: .notTested, detected: "No charger is connected.", next: "Plug in a charger and retest.") }
            guard let p = s.battery?["power"]?["SystemPowerIn"]?.double.map({ $0 / 1000 }), let w = s.battery?["adapter"]?["Watts"]?.double, w > 0 else { return missing("charger power figures") }
            return Outcome(state: p <= w * 1.1 ? .passed : .inconclusive, detected: String(format: "Drawing %.1f W of an agreed %.0f W.", p, w), evidence: [String(format: "SystemPowerIn = %.2f W", p), String(format: "Adapter = %.0f W", w)], crossChecks: ["Power tapers off as the battery fills, so a low figure near full is normal"], confidence: .moderate, next: "For speed, test below 50% charge with a cool phone.")
        },
        .init(id: "DEV-001", name: "Model and board agree", category: "Device identity", component: "board", purpose: "Checks that three separate hardware codes describe the same model.", plain: "Whether the phone really is the model it claims to be.",
              needs: "Connection", units: "codes", pass: "Codes match the catalogue", warn: "Not scored", fail: "Codes contradict each other", basis: "The hardware list in pymobiledevice3. FlynnTools has confirmed the iPhone 15 entry on a real phone; the others are not yet confirmed.", related: ["DEV-002"], maturity: .validated) { s in
            guard let p = s.info?["ProductType"]?.string, let b = s.info?["HardwareModel"]?.string, let c = s.info?["HardwarePlatform"]?.string else { return missing("hardware codes") }
            guard let k = PhoneModel.find(p) else { return Outcome(state: .inconclusive, detected: "\(p), \(b), \(c). No verified reference for this model yet.", evidence: [p, b, c], next: "Compare the model with Settings, General, About. You can add your model: see CONTRIBUTING.md.") }
            // Some older models came with one of two boards. The letter before a chip number varies between lists, so only the number counts.
            let ok = PhoneModel.all.contains { $0.productType == p && $0.board.uppercased() == b.uppercased() && $0.platform.dropFirst() == c.dropFirst() }
            let seen = DeviceReference.find(p) != nil      // the list itself is confirmed only for models read from a real phone
            return Outcome(state: ok ? .passed : seen ? .failed : .investigate, detected: ok ? "\(k.name). Model, board and chip codes all agree." : "The hardware codes do not match an \(k.name).", evidence: ["ProductType = \(p)", "HardwareModel = \(b)", "HardwarePlatform = \(c)"], alternatives: ok || seen ? [] : ["The list may be wrong for this model, which FlynnTools has not tried on a real phone"], confidence: seen ? .high : .moderate, technician: !ok, next: ok ? "No action needed." : "Have a technician inspect the phone.")
        },
        .init(id: "DEV-002", name: "Sold as new, refurbished or replacement", category: "Device identity", component: "frame", purpose: "Reads how Apple first sold this phone.", plain: "Whether a \u{201C}new\u{201D} phone was really sold as new.",
              needs: "Connection", units: "letter", pass: "M (retail) or P (engraved)", warn: "F or N", fail: "Never fails", basis: "Widely documented meaning of the first letter of the part number. Apple does not publish a formal list.", related: ["DEV-001"], maturity: .validated) { s in
            guard let m = s.info?["ModelNumber"]?.string, let f = m.first else { return missing("a model number") }
            let meaning: [Character: String] = ["M": "a standard retail unit", "P": "a personalised (engraved) unit", "F": "a unit refurbished by Apple", "N": "a replacement unit supplied by Apple"]
            guard let w = meaning[f] else { return Outcome(state: .inconclusive, detected: "The part number starts with \(f), which FlynnTools does not recognise.", evidence: ["ModelNumber starts with \(f)"]) }
            return Outcome(state: f == "M" || f == "P" ? .passed : .investigate, detected: "Sold as \(w).", evidence: ["ModelNumber starts with \(f)"], alternatives: f == "M" ? ["This does not show whether it was repaired later"] : [], confidence: .moderate, next: f == "M" || f == "P" ? "No action needed." : "Fine if you bought it that way. If it was sold as new, ask the seller.")
        },
        .init(id: "SW-001", name: "Activation", category: "Software", component: "board", purpose: "Confirms the phone is activated.", plain: "Whether the phone is usable and not locked to setup.",
              needs: "Connection", units: "state", pass: "Activated", warn: "Not scored", fail: "Any other state after setup", basis: "The phone's own activation state.", related: ["SW-002"], maturity: .validated) { s in
            guard let a = s.info?["ActivationState"]?.string else { return missing("an activation state") }
            return Outcome(state: a == "Activated" ? .passed : .investigate, detected: "State: \(a).", evidence: ["ActivationState = \(a)"], alternatives: a == "Activated" ? ["This does not prove the phone is free of a previous owner's account"] : ["Setup has not finished"], confidence: .high, next: a == "Activated" ? "Also confirm your own Apple Account is signed in." : "Finish setup. If it asks for someone else's account, contact the seller.")
        },
        .init(id: "SW-002", name: "Organisation management", category: "Software", component: "board", purpose: "Looks for supervision by a company or school.", plain: "Whether someone else can control this phone.",
              needs: "Connection", units: "state", pass: "Not supervised", warn: "Not scored", fail: "Supervised", basis: "The phone's own configuration record.", related: ["SW-003"], maturity: .validated) { s in
            guard let v = s.management?["supervised"]?.bool else { return missing("management status") }
            return Outcome(state: v ? .investigate : .passed, detected: v ? "This phone is supervised by an organisation." : "Not supervised.", evidence: ["IsSupervised = \(v)"], alternatives: v ? ["You or your school or employer set it up this way"] : [], confidence: .high, next: v ? "If you did not expect this, contact the seller before using it." : "No action needed.")
        },
        .init(id: "SW-003", name: "Configuration profiles", category: "Software", component: "board", purpose: "Counts installed profiles.", plain: "Whether anything has been installed that can change network or security settings.",
              needs: "Connection", units: "profiles", pass: "None", warn: "Not scored", fail: "Never fails", basis: "A count cannot show whether a profile is wanted, so one or more needs your judgement.", related: ["SW-002"], maturity: .validated) { s in
            guard let n = s.management?["profileCount"]?.int else { return missing("a profile list") }
            return Outcome(state: n == 0 ? .passed : .manual, detected: n == 0 ? "No profiles installed." : "\(n) profile\(n == 1 ? "" : "s") installed.", evidence: ["Profile count = \(n)"], alternatives: n == 0 ? [] : ["Carrier, VPN, school or developer profiles are common"], confidence: .high, next: n == 0 ? "No action needed." : "Open Settings, General, VPN & Device Management and confirm you recognise \(n == 1 ? "it" : "each one").")
        },
        .init(id: "SW-006", name: "Signs of a jailbreak", category: "Software", component: "board", purpose: "Looks for known jailbreak apps and for full file access over the cable.", plain: "Whether someone has removed the phone's built-in protections.",
              needs: "Connection", units: "signs", pass: "None found", warn: "Not scored", fail: "Never fails", basis: "A list of known app identifiers kept by FlynnTools. A normal iPhone always refuses full file access.", related: ["SW-003"], maturity: .experimental) { s in
            guard let j = s.signs, j["apps"]?.array != nil else { return missing("its app list") }
            let f = JailbreakSigns(j)
            return Outcome(state: f.found ? .investigate : .passed, detected: f.summary, evidence: f.apps + ["Full file access: \(f.extraFileAccess ? "open" : "refused")"], alternatives: f.found ? ["Some tools, such as TrollStore, can be installed without a full jailbreak"] : [], confidence: f.found ? .high : .low, next: f.found ? "If you did not do this yourself, back up and restore the iPhone in Finder before using it." : "No action needed.")
        },
        .init(id: "SW-008", name: "iOS is current", category: "Software", component: "board", purpose: "Compares iOS with the newest version FlynnTools knows for this model.", plain: "Updates fix security holes that are already being used.",
              needs: "Connection", units: "version", pass: "Newest, or the newest is under 60 days old", warn: "Behind for more than 60 days", fail: "Never fails", basis: "Release dates from AppleDB, collected \(IOSRelease.collected). Waiting 60 days is a FlynnTools choice.", related: ["SW-001"], maturity: .validated) { s in
            guard let p = s.info?["ProductType"]?.string, let v = s.info?["ProductVersion"]?.string else { return missing("its iOS version") }
            guard let n = IOSRelease.newest(for: [p]) else { return Outcome(state: .inconclusive, detected: "iOS \(v). FlynnTools has no version list for this model.", evidence: [v]) }
            let behind = IOSRelease.list(for: [p]).filter { Version($0.version) > Version(v) }, first = behind.compactMap(\.date).min()
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            let days = first.flatMap(f.date(from:)).map { Int(Date.now.timeIntervalSince($0) / 86400) } ?? 0
            return Outcome(state: behind.isEmpty || days <= 60 ? .passed : .minor, detected: behind.isEmpty ? "iOS \(v) is the newest FlynnTools knows of." : "iOS \(v) is installed. iOS \(n.version) is out\(days > 0 ? ", and this phone has been behind for \(days) days" : "").", evidence: ["Installed \(v)", "Newest known \(n.version)"], confidence: .high, next: behind.isEmpty ? "No action needed." : "Back up, then use Settings, General, Software Update.")
        },
        .init(id: "SW-004", name: "Kernel panic reports", category: "Stability", component: "board", purpose: "Looks for records of whole-phone crashes.", plain: "Whether the phone has been restarting by itself.",
              needs: "Connection", units: "reports", pass: "None stored", warn: "One stored", fail: "Never fails on a count", basis: "Panics are written when iOS stops unexpectedly. Any repeat is worth investigating; there is no published limit.", related: ["SW-005"], maturity: .validated) { s in
            guard let r = s.crashes?["reports"]?.array else { return missing("the report list") }
            let p = r.filter { ($0["process"]?.string ?? "").lowercased().hasPrefix("panic") }
            return Outcome(state: p.isEmpty ? .passed : (p.count == 1 ? .minor : .investigate), detected: p.isEmpty ? "No panic reports are stored." : "\(p.count) panic report\(p.count == 1 ? " is" : "s are") stored.", evidence: p.prefix(5).compactMap { $0["time"]?.string } + ["\(r.count) reports of all kinds"], causes: p.count > 1 ? ["Failing sensor or cable", "Board fault", "iOS bug"] : [],
                           alternatives: p.isEmpty ? ["Old reports are removed over time, so this covers recent history only"] : [], confidence: .moderate, technician: p.count > 1, next: p.isEmpty ? "No action needed." : "Note when they happened. If they continue after an iOS update, have it inspected.")
        },
        .init(id: "SW-005", name: "Low memory events", category: "Stability", component: "board", purpose: "Counts times iOS closed apps to free memory.", plain: "How often the phone ran short of memory.",
              needs: "Connection", units: "events", pass: "Not scored", warn: "Not scored", fail: "Not scored", basis: "No validated limit. These events happen on healthy phones.", related: ["SW-004"], maturity: .validated) { s in
            guard let r = s.crashes?["reports"]?.array else { return missing("the report list") }
            let n = r.filter { $0["process"]?.string == "JetsamEvent" }.count
            return Outcome(state: .manual, detected: "\(n) low memory event\(n == 1 ? "" : "s") stored.", evidence: ["JetsamEvent count = \(n)"], alternatives: ["Large games, cameras and many open tabs cause these normally"], confidence: .none, next: "Only a concern if apps often reload or close while you use them.")
        },
        .init(id: "STO-001", name: "Storage size is a real capacity", category: "Storage", component: "board", purpose: "Checks that the storage size matches one Apple sells.", plain: "Whether you got the storage you paid for.",
              needs: "Connection", units: "GB", pass: "A standard size", warn: "Not a standard size", fail: "Never fails", basis: "Apple's published capacities, 64 GB to 2 TB.", related: ["STO-002"], maturity: .validated) { s in
            guard let t = s.storage?["TotalDiskCapacity"]?.double else { return missing("storage capacity") }
            let g = t / 1e9, hit = [64.0, 128, 256, 512, 1000, 1024, 2000, 2048].first { abs($0 - g) / $0 < 0.03 }
            return Outcome(state: hit != nil ? .passed : .investigate, detected: String(format: "%.0f GB.", g), evidence: ["TotalDiskCapacity = \(Int(t)) bytes"], confidence: .high, next: "Check it against your receipt.")
        },
        .init(id: "STO-002", name: "Free space figures agree", category: "Storage", component: "board", purpose: "Compares the two free space figures the iPhone reports.", plain: "Whether the free space reading can be trusted.",
              needs: "Connection", units: "GB", pass: "Within 10% of capacity", warn: "Not scored", fail: "Never fails", basis: "The meaning of each field is not documented by Apple. When they disagree, FlynnTools will not guess.", related: ["STO-001"], maturity: .validated) { s in
            guard let a = s.storage?["AmountDataAvailable"]?.double, let b = s.storage?["TotalDataAvailable"]?.double, let t = s.storage?["TotalDataCapacity"]?.double, t > 0 else { return missing("free space figures") }
            let agree = abs(a - b) / t < 0.1
            return Outcome(state: agree ? .passed : .manual, detected: agree ? "About \(Snapshot.gb(a)) free." : "One figure says \(Snapshot.gb(a)), the other \(Snapshot.gb(b)).", evidence: ["AmountDataAvailable = \(Snapshot.gb(a))", "TotalDataAvailable = \(Snapshot.gb(b))"], alternatives: agree ? [] : ["The larger figure may include photos and caches iOS can clear"], confidence: agree ? .moderate : .none, next: agree ? "No action needed." : "Open Settings, General, iPhone Storage and use the figure there.")
        },
        .init(id: "CEL-001", name: "Modem responds", category: "Cellular", component: "board", purpose: "Confirms the modem reports its firmware and status.", plain: "Whether the part that handles mobile signal is alive.",
              needs: "Connection", units: "state", pass: "Firmware and status present", warn: "Not scored", fail: "Never fails on one reading", basis: "A missing modem firmware value is a widely reported sign of a modem fault. Not an Apple limit.", related: ["CEL-002"], maturity: .validated) { s in
            guard s.info != nil else { return missing("device information") }
            let v = s.info?["BasebandVersion"]?.string, st = s.info?["BasebandStatus"]?.string
            let ok = !(v ?? "").isEmpty
            return Outcome(state: ok ? .passed : .investigate, detected: ok ? "The modem reports firmware \(v!)." : "The modem did not report its firmware.", evidence: ["BasebandStatus = \(st ?? "not reported")"], alternatives: ok ? ["This does not test signal strength"] : ["The phone is still starting up"], confidence: .moderate, technician: !ok, next: ok ? "Make a test call to check signal." : "Restart the phone and retest.")
        },
        .init(id: "CEL-002", name: "SIM ready", category: "Cellular", component: "board", purpose: "Checks that the phone can read its SIM.", plain: "Whether your SIM or eSIM is working.",
              needs: "Connection, active SIM", units: "state", pass: "Ready", warn: "Any other state", fail: "Never fails", basis: "The phone's own SIM state.", related: ["CEL-001"], maturity: .validated) { s in
            guard let v = s.info?["SIMStatus"]?.string else { return missing("a SIM status") }
            let plain = v.replacingOccurrences(of: "kCTSIMSupportSIMStatus", with: "")
            let ok = plain == "Ready"      // exact: "NotReady" also ends in "Ready"
            return Outcome(state: ok ? .passed : .manual, detected: ok ? "The SIM is ready." : "SIM state: \(plain).", evidence: ["SIMStatus = \(v)"], alternatives: ok ? [] : ["No SIM is installed", "The SIM is locked with a PIN"], confidence: .high, next: ok ? "No action needed." : "Expected if no SIM is fitted. Otherwise reseat it.")
        },
        .init(id: "CON-001", name: "Connection response time", category: "Connectivity", component: "usbc", purpose: "Measures how quickly the phone answers this Mac.", plain: "How steady the connection is.",
              needs: "Connection, 10 samples", units: "ms", pass: "Not scored", warn: "Not scored", fail: "Not scored", basis: "No validated limit. It is measured so you can compare cables, ports and repairs.", related: ["CHG-001"], maturity: .validated) { s in
            guard s.pings.count >= 10 else { return Outcome(state: .notTested, detected: "\(s.pings.count) of 10 samples so far.", next: "Leave the phone connected for a minute.") }
            let x = s.pings.sorted(), med = x[x.count/2], p95 = x[min(x.count - 1, Int(Double(x.count) * 0.95))]
            return Outcome(state: .manual, detected: String(format: "Typically %.0f ms, slowest %.0f ms.", med, p95), evidence: ["\(x.count) samples", String(format: "Median %.1f ms, 95th percentile %.1f ms", med, p95)], alternatives: ["A busy Mac also slows this down"], confidence: .none, next: "Compare the same cable before and after a repair.")
        },
        .init(id: "SYS-001", name: "Clock against this Mac", category: "Software", component: "board", purpose: "Compares the phone's clock with the Mac's.", plain: "Whether the phone keeps the right time.",
              needs: "Connection", units: "s", pass: "Within 5 seconds", warn: "More than 5 seconds apart", fail: "Never fails", basis: "FlynnTools engineering choice. Both devices normally sync to the internet.", related: [], maturity: .validated) { s in
            guard let t = s.info?["TimeIntervalSince1970"]?.double, let at = s.infoTime else { return missing("the phone's clock") }
            let d = abs(t - at.timeIntervalSince1970)
            return Outcome(state: d <= 5 ? .passed : .minor, detected: String(format: "%.1f seconds apart.", d), evidence: [String(format: "Difference = %.2f s, including connection delay", d)], alternatives: d > 5 ? ["Automatic time is turned off", "The Mac's clock is wrong"] : [], confidence: .moderate, next: d > 5 ? "Turn on Set Automatically in Settings, General, Date & Time." : "No action needed.")
        },
        .init(id: "BAT-006", name: "Battery is detected", category: "Battery", component: "battery", purpose: "Reads the phone's own battery present flag.", plain: "Whether the phone recognises that a battery is fitted.",
              needs: "Connection", units: "state", pass: "Present", warn: "Not present while running", fail: "Never fails on one reading", basis: "The battery gauge's own flag.", related: ["BAT-002"], maturity: .validated) { s in
            guard let v = s.battery?["BatteryInstalled"]?.bool ?? s.battery?["BatteryInstalled"]?.double.map({ $0 != 0 }) else { return missing("a battery flag") }
            return Outcome(state: v ? .passed : .investigate, detected: v ? "A battery is detected." : "The phone does not detect its battery.", evidence: ["BatteryInstalled = \(v)"], causes: v ? [] : ["Loose battery connector", "Faulty battery"], confidence: .high, technician: !v, next: v ? "No action needed." : "Have the battery connection inspected.")
        },
        .init(id: "BAT-007", name: "Voltage readings agree", category: "Battery", component: "battery", purpose: "Compares two voltage readings from the battery system.", plain: "Whether two separate readings of the same battery match.",
              needs: "Connection", units: "V", pass: "Within 0.10 V", warn: "More than 0.10 V apart", fail: "Never fails", basis: "FlynnTools engineering choice. The readings can be taken a moment apart.", related: ["BAT-003"], maturity: .validated) { s in
            guard let a = s.volts, let b = s.battery?["AppleRawBatteryVoltage"]?.double.map({ $0 / 1000 }) else { return missing("two voltage readings") }
            let d = abs(a - b), ok = d <= 0.1
            return Outcome(state: ok ? .passed : .inconclusive, detected: String(format: "%.3f V and %.3f V.", a, b), evidence: [String(format: "Difference = %.3f V", d)], alternatives: ok ? [] : ["Load changed between the two readings"], confidence: .moderate, next: ok ? "No action needed." : "Leave the phone idle for a minute and retest.")
        },
        .init(id: "BAT-008", name: "Cell voltage is in its working range", category: "Battery", component: "battery", purpose: "Checks the voltage against what a lithium-ion phone cell can normally hold.", plain: "Whether the battery is dangerously empty or overfull.",
              needs: "Connection", units: "V", pass: "3.0 to 4.55 V", warn: "Outside that range", fail: "Never fails on one reading", basis: "General lithium-ion chemistry, with room for high-voltage cells. Not an Apple limit.", related: ["BAT-007"], maturity: .validated) { s in
            guard let v = s.volts else { return missing("a voltage") }
            let ok = (3.0...4.55).contains(v)
            return Outcome(state: ok ? .passed : .investigate, detected: String(format: "%.3f V.", v), evidence: [String(format: "Voltage = %.3f V", v)], causes: ok ? [] : ["Worn or damaged cell"], alternatives: ok ? [] : ["A single wrong reading"], confidence: .moderate, technician: !ok, next: ok ? "No action needed." : "Retest. If it repeats, stop charging the phone and have the battery inspected.")
        },
        .init(id: "BAT-009", name: "Capacity estimates agree", category: "Battery", component: "battery", purpose: "Compares the gauge's smoothed capacity with its raw one.", plain: "How settled the battery health estimate is.",
              needs: "Connection", units: "%", pass: "Within 8%", warn: "More than 8% apart", fail: "Never fails", basis: "FlynnTools engineering choice. The raw figure moves with temperature and recent charging.", related: ["BAT-002"], maturity: .validated) { s in
            guard let n = s.nominalCapacity, let r = s.battery?["AppleRawMaxCapacity"]?.double, n > 0, r > 0 else { return missing("two capacity figures") }
            let d = abs(n - r) / n * 100, ok = d <= 8
            return Outcome(state: ok ? .passed : .inconclusive, detected: String(format: "%.0f mAh and %.0f mAh, %.1f%% apart.", n, r, d), evidence: [String(format: "Nominal = %.0f mAh", n), String(format: "Raw maximum = %.0f mAh", r)], alternatives: ok ? [] : ["The gauge is settling", "The battery is cold"], confidence: .moderate, next: ok ? "The health estimate is steady." : "Treat the health estimate with care until these agree.")
        },
        .init(id: "BAT-010", name: "Battery size suits the model", category: "Battery", component: "battery", purpose: "Compares the battery's stated design capacity with a phone FlynnTools has measured.", plain: "Whether the battery fitted is the size this model uses.",
              needs: "Connection", units: "mAh", pass: "Within 5% of the reference", warn: "More than 5% away", fail: "Never fails", basis: "One iPhone 15 measured by FlynnTools. A different size does not prove a part is or is not genuine.", related: ["BAT-002", "DEV-001"], maturity: .experimental) { s in
            guard let d = s.designCapacity else { return missing("a design capacity") }
            guard let k = DeviceReference.find(s.info?["ProductType"]?.string)?.designCapacity else { return Outcome(state: .inconclusive, detected: String(format: "%.0f mAh. No measured reference for this model yet.", d), evidence: [String(format: "DesignCapacity = %.0f mAh", d)], next: "You can add your model: see CONTRIBUTING.md.") }
            let off = abs(d - k) / k * 100, ok = off <= 5
            return Outcome(state: ok ? .passed : .manual, detected: String(format: "%.0f mAh against %.0f mAh expected.", d, k), evidence: [String(format: "%.1f%% apart", off)], alternatives: ok ? ["A matching size does not prove the battery is original"] : ["A replacement battery of another size", "A model made for another region"], confidence: .low, next: ok ? "No action needed." : "Check Settings, General, About, Parts and Service History.")
        },
        .init(id: "CHG-004", name: "Charger figures agree", category: "Charging", component: "usbc", purpose: "Checks that agreed voltage × current matches the agreed power.", plain: "Whether the charger is describing itself consistently.",
              needs: "Charger connected", units: "W", pass: "Within 15%", warn: "More than 15% apart", fail: "Never fails", basis: "Physics: power = voltage × current. The allowance covers rounding to whole watts.", related: ["CHG-003"], maturity: .implemented) { s in
            guard s.external == true else { return Outcome(state: .notTested, detected: "No charger is connected.", next: "Plug in a charger and retest.") }
            guard let v = s.battery?["adapter"]?["AdapterVoltage"]?.double, let i = s.battery?["adapter"]?["Current"]?.double, let w = s.battery?["adapter"]?["Watts"]?.double, v > 0, i > 0, w > 0 else { return missing("the charger's voltage, current and power") }
            let p = v * i / 1e6, ok = abs(p - w) <= max(1, w * 0.15)
            return Outcome(state: ok ? .passed : .inconclusive, detected: String(format: "%.1f V × %.2f A = %.1f W, stated %.0f W.", v / 1000, i / 1000, p, w), evidence: [String(format: "AdapterVoltage = %.0f mV", v), String(format: "Current = %.0f mA", i)], alternatives: ok ? [] : ["The charger changed level between readings"], confidence: .moderate, next: ok ? "No action needed." : "Retest, then try another charger.")
        },
        .init(id: "CHG-005", name: "Reason charging is paused", category: "Charging", component: "battery", purpose: "Reads the code iOS gives when it is connected but not charging.", plain: "Whether the phone is holding charging back on purpose.",
              needs: "Charger connected", units: "code", pass: "No reason reported", warn: "Not scored", fail: "Never fails", basis: "Apple does not publish what the codes mean, so FlynnTools shows the number and does not guess.", related: ["CHG-001", "CHG-002"], maturity: .implemented) { s in
            guard s.external == true else { return Outcome(state: .notTested, detected: "No charger is connected.", next: "Plug in a charger and retest.") }
            guard let r = s.battery?["charger"]?["NotChargingReason"]?.int else { return missing("a charging reason") }
            return Outcome(state: r == 0 ? .passed : .manual, detected: r == 0 ? "The phone reports no reason to hold charging back." : "The phone reports code \(r).", evidence: ["NotChargingReason = \(r)"], alternatives: r == 0 ? [] : ["A charge limit is set", "The battery is full or warm", "Optimised charging is waiting"], confidence: r == 0 ? .moderate : .none, next: r == 0 ? "No action needed." : "Check Settings, Battery, Charging for a limit.")
        },
        .init(id: "STO-003", name: "Room to work", category: "Storage", component: "board", purpose: "Checks the larger free space figure against what an iOS update needs.", plain: "Whether the phone is too full to update or run well.",
              needs: "Connection", units: "GB", pass: "10 GB or more", warn: "Under 10 GB", fail: "Never fails", basis: "FlynnTools engineering choice. Update sizes vary and Apple does not publish a minimum.", related: ["STO-002"], maturity: .validated) { s in
            guard let f = s.storage?["TotalDataAvailable"]?.double else { return missing("a free space figure") }
            let ok = f >= 10e9
            return Outcome(state: ok ? .passed : .minor, detected: "\(Snapshot.gb(f)) can be made available.", evidence: ["TotalDataAvailable = \(Snapshot.gb(f))"], confidence: .moderate, next: ok ? "No action needed." : "Open Settings, General, iPhone Storage and clear some space.")
        },
        .init(id: "DEV-003", name: "Production hardware", category: "Device identity", component: "board", purpose: "Checks that the chip is a normal production part.", plain: "Whether this is a phone made for sale, not a test unit.",
              needs: "Connection", units: "state", pass: "Production", warn: "Not production", fail: "Never fails", basis: "The phone's own production flag.", related: ["DEV-001"], maturity: .validated) { s in
            guard let v = s.info?["ProductionSOC"]?.bool else { return missing("a production flag") }
            return Outcome(state: v ? .passed : .investigate, detected: v ? "The chip is a production part." : "The chip is marked as a test part.", evidence: ["ProductionSOC = \(v)"], confidence: .high, next: v ? "No action needed." : "Ask the seller where the phone came from.")
        },
    ] + identity + security

    /// Identity checks that compare what the phone reports with Apple's and AppleDB's records for its model.
    static let identity: [DiagnosticCheck] = [
        .init(id: "DEV-004", name: "Chip suits the model", category: "Device identity", component: "board", purpose: "Compares the chip the phone reports with the chips this model was made with.", plain: "Whether the main board belongs to this model.",
              needs: "Connection", units: "code", pass: "A chip this model uses", warn: "Any other chip", fail: "Never fails", basis: "FlynnTools' model list, cross-checked against AppleDB in its tests.", related: ["DEV-001"], maturity: .validated) { s in
            guard let p = s.info?["ProductType"]?.string, let chip = s.info?["HardwarePlatform"]?.string?.lowercased() else { return missing("its model code and chip") }
            let known = PhoneModel.all.filter { $0.productType == p }.map { $0.platform.lowercased() }
            guard !known.isEmpty else { return Outcome(state: .inconclusive, detected: "FlynnTools has no record of \(p).", evidence: ["HardwarePlatform = \(chip)"]) }
            let ok = known.contains(chip)
            return Outcome(state: ok ? .passed : .investigate, detected: ok ? "\(chip) is the chip this model uses." : "\(chip) is not a chip \(p) was made with (\(known.joined(separator: ", "))).", evidence: ["ProductType = \(p)", "HardwarePlatform = \(chip)"], causes: ok ? [] : ["The main board came from another model"], alternatives: ok ? [] : ["A model FlynnTools has wrong: please report it"], confidence: .high, technician: !ok, next: ok ? "No action needed." : "Have the main board inspected.")
        },
        .init(id: "DEV-005", name: "Regulatory model suits the model", category: "Device identity", component: "board", purpose: "Checks that the A-number the phone reports is one Apple used for this model.", plain: "Whether the model number on the box and in Settings fits this phone.",
              needs: "Connection", units: "code", pass: "One of this model's A-numbers", warn: "Any other", fail: "Never fails", basis: "AppleDB's list of A-numbers for each model. AppleDB is community-maintained.", related: ["DEV-001", "DEV-004"], maturity: .validated) { s in
            guard let p = s.info?["ProductType"]?.string, let a = s.details?["RegulatoryModelNumber"]?.string else { return missing("its regulatory model number") }
            guard let list = AppleDB.device(p)?.models, !list.isEmpty else { return Outcome(state: .inconclusive, detected: "\(a). AppleDB has no A-numbers for \(p).", evidence: ["RegulatoryModelNumber = \(a)"]) }
            let ok = list.contains(a)
            return Outcome(state: ok ? .passed : .manual, detected: ok ? "\(a) is one of this model's A-numbers." : "\(a) is not in AppleDB's list for \(p): \(list.joined(separator: ", ")).", evidence: ["RegulatoryModelNumber = \(a)"], alternatives: ok ? [] : ["AppleDB is missing a regional variant"], confidence: ok ? .high : .low, next: ok ? "No action needed." : "Compare with Settings, General, About and the box.")
        },
        .init(id: "DEV-006", name: "Screen size suits the model", category: "Device identity", component: "display", purpose: "Compares the screen resolution the phone reports with Apple's specification.", plain: "Whether the phone describes the screen this model should have.",
              needs: "Connection", units: "pixels", pass: "Matches the specification", warn: "Different", fail: "Never fails", basis: "Apple's published resolution for each model.", related: ["DEV-001"], maturity: .validated) { s in
            guard let w = s.details?["screen"]?["ScreenWidth"]?.int, let h = s.details?["screen"]?["ScreenHeight"]?.int, let spec = s.spec else { return missing("its screen size") }
            let want = "\(max(w, h)) × \(min(w, h))", ok = spec.display.contains(want)
            return Outcome(state: ok ? .passed : .manual, detected: ok ? "\(w) × \(h) pixels, as specified." : "\(w) × \(h) pixels, but the \(spec.name) is specified as \(spec.display).", evidence: ["ScreenWidth = \(w)", "ScreenHeight = \(h)"], alternatives: ok ? [] : ["iOS reports a scaled size on this model"], confidence: .moderate, next: ok ? "This reads the phone's description, not the panel itself. Use the Display Lab to test the screen." : "Compare with Settings, General, About.")
        },
        .init(id: "STO-004", name: "Storage size was sold for this model", category: "Storage", component: "board", purpose: "Checks the capacity against the sizes Apple sold this model in.", plain: "Whether the storage chip is one Apple fitted to this model.",
              needs: "Connection", units: "GB", pass: "A size Apple sold", warn: "Any other size", fail: "Never fails", basis: "Apple's published storage options for each model.", related: ["STO-001"], maturity: .validated) { s in
            guard let t = s.storage?["TotalDiskCapacity"]?.double, let spec = s.spec else { return missing("its capacity") }
            let name = DeviceFacts.capacityName(t), ok = spec.storage.contains(name)
            return Outcome(state: ok ? .passed : .investigate, detected: ok ? "\(name), one of the sizes the \(spec.name) was sold in." : "\(name), but the \(spec.name) was sold in \(spec.storage.joined(separator: ", ")).", evidence: ["TotalDiskCapacity = \(Int(t)) bytes"], causes: ok ? [] : ["The storage chip was replaced or upgraded"], confidence: .high, technician: !ok, next: ok ? "No action needed." : "An upgraded storage chip is a board-level modification. Ask the seller about it.")
        },
        .init(id: "STO-005", name: "Storage chip is ready", category: "Storage", component: "board", purpose: "Reads the storage controller's own status.", plain: "Whether the chip that holds everything says it is healthy.",
              needs: "Connection", units: "status", pass: "Ready", warn: "Any other status", fail: "Never fails", basis: "The AppleNANDStatus the storage controller reports.", related: ["STO-006"], maturity: .validated) { s in
            guard let st = s.storage?["chip"]?["status"]?.string else { return missing("the storage chip's status") }
            return Outcome(state: st == "Ready" ? .passed : .investigate, detected: "The storage chip reports \u{201C}\(st)\u{201D}.", evidence: ["AppleNANDStatus = \(st)"], causes: st == "Ready" ? [] : ["A failing storage chip", "A board fault"], confidence: .moderate, technician: st != "Ready", next: st == "Ready" ? "No action needed." : "Back up now, while the phone still reads its storage.")
        },
        .init(id: "STO-006", name: "Storage chip agrees with iOS", category: "Storage", component: "board", purpose: "Compares the chip's own capacity with the capacity iOS reports.", plain: "Whether the storage chip is the one iOS was set up on.",
              needs: "Connection", units: "bytes", pass: "The same", warn: "Different", fail: "Never fails", basis: "The storage controller's capacity against iOS's TotalDiskCapacity.", related: ["STO-004", "STO-001"], maturity: .validated) { s in
            guard let chip = s.storage?["chip"]?["capacity"]?.double, let os = s.storage?["TotalDiskCapacity"]?.double, chip > 0, os > 0 else { return missing("both capacities") }
            let same = abs(chip - os) / os < 0.01
            return Outcome(state: same ? .passed : .investigate, detected: same ? "The chip and iOS both report \(DeviceFacts.capacityName(os))." : "The chip reports \(DeviceFacts.capacityName(chip)), but iOS reports \(DeviceFacts.capacityName(os)).", evidence: ["chip capacity = \(Int(chip))", "TotalDiskCapacity = \(Int(os))"], causes: same ? [] : ["A storage upgrade or a swapped board"], confidence: .high, technician: !same, next: same ? "No action needed." : "Ask the seller or repair shop what was changed.")
        },
        .init(id: "CHG-006", name: "Port short-circuit detections", category: "Charging", component: "usbc", purpose: "Reads how many times the port controller has detected a short since the phone started.", plain: "Whether something in the charging port may be bridging contacts, such as moisture or lint.",
              needs: "Connection", units: "count", pass: "None", warn: "One or more", fail: "Never fails", basis: "A counter kept by the port controller. Apple does not document it, so FlynnTools treats any count as worth a look, not as a fault.", related: ["CHG-001", "CHG-007"], maturity: .experimental) { s in
            guard let n = s.battery?["port"]?["PortControllerShortDetectCount"]?.int else { return missing("the port controller's counters") }
            return Outcome(state: n == 0 ? .passed : .minor, detected: n == 0 ? "No short circuits detected since the phone started." : "\(n) short-circuit detection\(n == 1 ? "" : "s") since the phone started.", evidence: ["PortControllerShortDetectCount = \(n)"], causes: n == 0 ? [] : ["Moisture, lint or metal in the port", "A damaged cable or charger"], confidence: .low, next: n == 0 ? "No action needed." : "Let the port dry, look inside with a light, and try another Apple cable.")
        },
        .init(id: "CHG-007", name: "Port controller errors", category: "Charging", component: "usbc", purpose: "Reads the port controller's error counters since the phone started.", plain: "Whether the chip that manages the charging port is having trouble.",
              needs: "Connection", units: "count", pass: "None", warn: "One or more", fail: "Never fails", basis: "Counters kept by the port controller for bus errors, high-voltage recoveries and power switch failures. Apple does not document them.", related: ["CHG-006"], maturity: .experimental) { s in
            guard let p = s.battery?["port"], p["PortControllerI2cErrCount"]?.int != nil else { return missing("the port controller's counters") }
            let parts = [("bus errors", "PortControllerI2cErrCount"), ("high-voltage recoveries", "PortControllerHvEnRecoveryCount"), ("power switch failures", "PortControllerInpFetEnFailCount"), ("hard resets", "PortControllerHardResetCount")]
            let seen = parts.compactMap { name, key in p[key]?.int.flatMap { $0 > 0 ? "\($0) \(name)" : nil } }
            return Outcome(state: seen.isEmpty ? .passed : .minor, detected: seen.isEmpty ? "No port controller errors since the phone started." : seen.joined(separator: ", ") + " since the phone started.", evidence: parts.compactMap { _, k in p[k]?.int.map { "\(k) = \($0)" } }, causes: seen.isEmpty ? [] : ["A worn or damaged cable or charger", "A fault in the port or its flex"], confidence: .low, next: seen.isEmpty ? "No action needed." : "Restart the phone, which clears these counters, then charge with an Apple cable and check again.")
        },
        .init(id: "CEL-004", name: "Modem firmware suits the installed iOS", category: "Cellular", component: "board", purpose: "Compares the modem firmware with the one this iOS build ships for this model.", plain: "Whether the modem was updated with the rest of iOS.",
              needs: "Connection", units: "version", pass: "Matches", warn: "Different", fail: "Never fails", basis: "AppleDB's record of the modem firmware in each iOS build.", related: ["CEL-001"], maturity: .validated) { s in
            guard let p = s.info?["ProductType"]?.string, let b = s.info?["BuildVersion"]?.string, let got = s.info?["BasebandVersion"]?.string, !got.isEmpty else { return missing("its modem firmware") }
            guard let want = AppleDB.baseband(p, build: b) else { return Outcome(state: .inconclusive, detected: "Modem \(got). AppleDB has no record for build \(b) on \(p).", evidence: ["BasebandVersion = \(got)"]) }
            let ok = want == got
            return Outcome(state: ok ? .passed : .investigate, detected: ok ? "Modem \(got), as iOS \(b) ships." : "Modem \(got), but iOS \(b) ships \(want).", evidence: ["BasebandVersion = \(got)", "Expected = \(want)"], causes: ok ? [] : ["The modem did not update", "The modem board is from another phone"], alternatives: ok ? [] : ["AppleDB's record is wrong"], confidence: .moderate, technician: !ok, next: ok ? "No action needed." : "Update iOS through Finder. If it stays different, have the modem checked.")
        },
    ]

    /// Security settings the phone reports. None of them is a fault: each says what the setting means.
    static let security: [DiagnosticCheck] = [
        .init(id: "SEC-001", name: "Activation Lock", category: "Security", component: "board", purpose: "Reads whether Find My's Activation Lock is on.", plain: "Whether the owner's Apple Account is needed to erase and reuse the phone.",
              needs: "Connection", units: "state", pass: "Off", warn: "On", fail: "Never fails", basis: "The phone's own Find My flag.", related: ["SW-001"], maturity: .validated) { s in
            guard let on = s.details?["activationLock"]?.bool else { return missing("its Activation Lock flag") }
            return Outcome(state: on ? .manual : .passed, detected: on ? "Activation Lock is on." : "Activation Lock is off.", evidence: ["fm-activation-locked = \(on ? "yes" : "no")"], alternatives: on ? ["Normal on your own phone, and it protects you if it is stolen"] : [], confidence: .high, next: on ? "Buying or selling? The seller must sign out of their Apple Account in Settings before the phone changes hands. Keeping it? No action needed." : "No action needed.")
        },
        // PasswordProtected means "locked with a passcode right now". An unlocked phone says false even when it has one, so false proves nothing.
        .init(id: "SEC-002", name: "Passcode", category: "Security", component: "board", purpose: "Reads whether the phone is locked with a passcode.", plain: "Whether someone who picks the phone up can open it.",
              needs: "Connection", units: "state", pass: "Locked with a passcode", warn: "Never warns", fail: "Never fails", basis: "The phone's own lock flag. It only shows a passcode while the phone is locked.", related: ["SEC-001"], maturity: .implemented) { s in
            guard let locked = s.info?["PasswordProtected"]?.bool else { return missing("its lock state") }
            return Outcome(state: locked ? .passed : .inconclusive, detected: locked ? "A passcode is set." : "The phone is not locked, so it does not say whether it has a passcode.", evidence: ["PasswordProtected = \(locked)"], alternatives: locked ? [] : ["Normal while the phone is unlocked, with or without a passcode"], confidence: locked ? .moderate : .low, next: locked ? "No action needed." : "Look in Settings, Face ID & Passcode on the phone.")
        },
        .init(id: "SEC-003", name: "Developer Mode", category: "Security", component: "board", purpose: "Reads whether Developer Mode is on.", plain: "Whether the phone allows apps that are still being developed.",
              needs: "Connection", units: "state", pass: "Off", warn: "On", fail: "Never fails", basis: "The phone's own setting.", related: [], maturity: .validated) { s in
            guard let on = s.details?["developerMode"]?.bool else { return missing("its Developer Mode state") }
            return Outcome(state: on ? .manual : .passed, detected: on ? "Developer Mode is on." : "Developer Mode is off.", evidence: ["DeveloperModeStatus = \(on)"], alternatives: on ? ["Needed to run FlynnTools' iPhone app from Xcode, or other apps you build"] : [], confidence: .high, next: on ? "Turn it off in Settings, Privacy & Security when you no longer need it." : "No action needed.")
        },
        .init(id: "SEC-004", name: "Computer backups are encrypted", category: "Security", component: "board", purpose: "Reads whether backups to a computer are encrypted.", plain: "Whether backups on a Mac are protected and complete.",
              needs: "Connection", units: "state", pass: "Encrypted", warn: "Not encrypted", fail: "Never fails", basis: "Apple: unencrypted backups leave out saved passwords, Health and other sensitive data.", related: [], maturity: .validated) { s in
            guard let on = s.backup?["encrypted"]?.bool ?? s.details?["backup"]?["WillEncrypt"]?.bool else { return missing("its backup setting") }
            return Outcome(state: on ? .passed : .minor, detected: on ? "Backups to a computer are encrypted." : "Backups to a computer are not encrypted.", evidence: ["WillEncrypt = \(on)"], confidence: .high, next: on ? "No action needed." : "Connect the phone to Finder and turn on \u{201C}Encrypt local backup\u{201D}.")
        },
        .init(id: "SW-009", name: "Installed iOS is a release Apple shipped", category: "Software", component: "board", purpose: "Looks up the installed build in the list of every iOS release for this model.", plain: "Whether the iPhone runs a normal, finished iOS.",
              needs: "Connection", units: "build", pass: "A public release for this model", warn: "A beta, or a build FlynnTools does not know", fail: "Never fails", basis: "Every iOS build for every iPhone, from AppleDB (MIT), collected \(IOSRelease.collected).", related: ["SW-008", "CEL-004"], maturity: .validated) { s in
            guard let p = s.info?["ProductType"]?.string, let b = s.info?["BuildVersion"]?.string, let v = s.info?["ProductVersion"]?.string else { return missing("its iOS build") }
            let all = AppleDB.releases(p, betas: true)
            guard !all.isEmpty else { return Outcome(state: .inconclusive, detected: "iOS \(v) (\(b)). FlynnTools has no release list for this model.", evidence: [b]) }
            if let r = all.first(where: { $0.build == b }) {
                let when = r.released.flatMap(AppleDB.day).map { $0.formatted(date: .abbreviated, time: .omitted) }
                return r.isBeta
                    ? Outcome(state: .manual, detected: "iOS \(r.version) (\(b)) is a beta.", evidence: ["BuildVersion = \(b)"], alternatives: ["Normal if the owner joined the Apple Beta Software Program"], confidence: .high, next: "Betas can have bugs that look like hardware faults. Test again on a public release before blaming a part.")
                    : Outcome(state: .passed, detected: "iOS \(r.version) (\(b)) is a public release for this model" + (when.map { ", out since \($0)." } ?? "."), evidence: ["BuildVersion = \(b)"], confidence: .high, next: "No action needed.")
            }
            let newest = all.map(\.version).max { Version($0) < Version($1) } ?? v
            return Version(v) > Version(newest)
                ? Outcome(state: .inconclusive, detected: "iOS \(v) (\(b)) is newer than FlynnTools' list, which ends at \(newest).", evidence: ["BuildVersion = \(b)"], confidence: .moderate, next: "Update FlynnTools for a newer list.")
                : Outcome(state: .manual, detected: "Build \(b) is not in the list of releases for this model.", evidence: ["BuildVersion = \(b)", "ProductVersion = \(v)"], alternatives: ["A build released after the list was collected", "An internal or carrier build"], confidence: .moderate, next: "Check Settings, General, About. If the phone came from a repair shop, ask what was installed.")
        },
        .init(id: "SW-010", name: "Set-up finished", category: "Software", component: "board", purpose: "Reads whether the iPhone has been through Setup Assistant.", plain: "Whether the phone was set up after it was last erased.",
              needs: "Connection", units: "state", pass: "Finished", warn: "Not finished", fail: "Never fails", basis: "The phone's own Setup Assistant record.", related: ["SW-001", "SEC-001"], maturity: .validated) { s in
            guard let done = s.details?["setupDone"]?.bool else { return missing("its set-up record") }
            return Outcome(state: done ? .passed : .manual, detected: done ? "Setup Assistant has finished." : "Setup Assistant has not finished.", evidence: ["SetupDone = \(done)"], alternatives: done ? [] : ["Normal on a phone that has just been erased for sale"], confidence: .high, next: done ? "No action needed." : "Finish setting it up on the phone. If it asks for someone else's Apple Account, the phone is still locked to them.")
        },
        .init(id: "DEV-007", name: "Starts iOS by itself", category: "Device", component: "board", purpose: "Reads the start-up flag that decides whether the phone boots into iOS.", plain: "Whether the iPhone will start normally next time it restarts.",
              needs: "Connection", units: "flag", pass: "On", warn: "Off", fail: "Never fails", basis: "The auto-boot flag in the phone's start-up settings. iOS turns it off while an update or restore is unfinished, so the phone waits in recovery mode.", related: ["SW-009"], maturity: .validated) { s in
            guard let on = s.details?["autoBoot"]?.bool else { return missing("its start-up flag") }
            return Outcome(state: on ? .passed : .investigate, detected: on ? "The phone starts iOS by itself." : "The start-up flag is off. On its next restart the phone will stop in recovery mode.", evidence: ["auto-boot = \(on)"], causes: on ? [] : ["An update or restore that did not finish"], confidence: .high, next: on ? "No action needed." : "Back up now. Then update or restore in Finder. Recovery & DFU in FlynnTools explains each step.")
        },
    ]
    static let checks = onMac + PhoneChecks.all
    static func check(_ id: String) -> DiagnosticCheck? { checks.first { $0.id == id } }
}
