import Foundation

/// What the saved battery readings say over weeks. Says "not enough yet" instead of guessing.
enum Trends {
    struct Wear: Equatable { let perYear: Double, months: Double?, days: Int; let health: Double }
    enum WearAnswer: Equatable { case wait(String), steady(days: Int), falling(Wear) }

    /// Straight line through one capacity reading a day. Needs 30 days, because the gauge's figure wanders by a percent or two.
    static func wear(_ s: [BatterySample], design: Double?, now: Date = .now) -> WearAnswer {
        guard let design, design > 500 else { return .wait("The iPhone has not supplied its design capacity.") }
        struct Day { let day: Double, pct: Double }
        var groups: [Date: [Double]] = [:]
        for x in s { if let n = x.nominal, n > 0 { groups[Calendar.current.startOfDay(for: x.time), default: []].append(n / design * 100) } }
        let daily = groups.map { Day(day: $0.key.timeIntervalSince1970 / 86400, pct: $0.value.reduce(0, +) / Double($0.value.count)) }.sorted { $0.day < $1.day }
        let span = Int(((daily.last?.day ?? 0) - (daily.first?.day ?? 0)).rounded()), n = Double(daily.count)
        guard daily.count >= 8, span >= 30 else { return .wait("Needs readings on at least 8 different days across 30. So far: \(daily.count) day\(daily.count == 1 ? "" : "s") across \(span).") }
        var mx = 0.0, my = 0.0; for d in daily { mx += d.day / n; my += d.pct / n }
        var sxx = 0.0, sxy = 0.0; for d in daily { let x = d.day - mx; sxx += x * x; sxy += x * (d.pct - my) }
        let slope = sxy / sxx
        var left = 0.0; for d in daily { let e = d.pct - my - slope * (d.day - mx); left += e * e }
        let error = (left / (n - 2) / sxx).squareRoot()
        // A drop smaller than twice its own uncertainty is noise.
        guard slope < 0, -slope > 2 * error else { return .steady(days: span) }
        let today = my + slope * (now.timeIntervalSince1970 / 86400 - mx)
        return .falling(Wear(perYear: -slope * 365, months: today > 80 ? (today - 80) / -slope / 30.4 : nil, days: span, health: today))
    }

    struct Drain: Equatable { let perHour: Double, hours: Double }
    /// Charge lost per hour while unplugged, counting only stretches FlynnTools really watched.
    static func drain(_ s: [BatterySample], since: Date) -> Drain? {
        var lost = 0.0, time = 0.0
        let t = s.filter { $0.time >= since }.sorted { $0.time < $1.time }
        for (a, b) in zip(t, t.dropFirst()) {
            guard a.external == false, b.external == false, let x = a.percent, let y = b.percent, b.time.timeIntervalSince(a.time) <= Stretch.gap, y <= x else { continue }
            lost += x - y; time += b.time.timeIntervalSince(a.time)
        }
        return time >= 3600 ? Drain(perHour: lost / time * 3600, hours: time / 3600) : nil
    }
    static func heat(_ s: [BatterySample]) -> (hot: Double, total: Double) {
        var hot = 0.0, all = 0.0; let t = s.sorted { $0.time < $1.time }
        for (a, b) in zip(t, t.dropFirst()) { let d = b.time.timeIntervalSince(a.time); guard d > 0, d <= Stretch.gap, let c = a.celsius else { continue }; all += d; if c > 35 { hot += d } }
        return (hot / 3600, all / 3600)
    }
}

/// One measured charger and cable, so two can be compared fairly.
struct ChargerRun: Codable, Identifiable, Equatable {
    var id: Date { date }
    let date: Date, name: String, phone: String
    let kind: String?, agreed: Double?, average: Double, peak: Double, startPercent: Double, celsius: Double?, seconds: Int, drops: Int
    /// Charging slows as the battery fills or warms up, so only similar runs are compared.
    func comparable(to o: ChargerRun) -> Bool { phone == o.phone && abs(startPercent - o.startPercent) <= 15 && abs((celsius ?? 25) - (o.celsius ?? 25)) <= 6 }
    static func make(name: String, phone: String, start: Date, watts: [Double], agreed: Double?, kind: String?, percent: Double, celsius: Double?, drops: Int, now: Date = .now) -> ChargerRun? {
        guard watts.count >= 5 else { return nil }
        return .init(date: now, name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Unnamed charger" : name, phone: phone, kind: kind, agreed: agreed, average: watts.reduce(0, +) / Double(watts.count), peak: watts.max()!, startPercent: percent, celsius: celsius, seconds: Int(now.timeIntervalSince(start)), drops: drops)
    }
}

/// When to tell you something while you are doing something else.
struct AlertRules: Codable, Equatable {
    var on = false, full = 80, low = 20, hot = 40.0, unplugged = false
    struct State: Equatable { let percent: Double?, celsius: Double?, external: Bool?, usb: Bool }
    struct Alert: Equatable { let id: String, title: String, body: String }
    /// Fires only on the change across a line, so nothing repeats while a value sits there.
    func alerts(from a: State, to b: State) -> [Alert] {
        guard on else { return [] }
        var out: [Alert] = []
        if let x = a.percent, let y = b.percent {
            if b.external == true, x < Double(full), y >= Double(full) { out.append(.init(id: "full", title: "Charged to \(Int(y))%", body: full < 100 ? "Unplug now to go easy on the battery." : "You can unplug it.")) }
            if b.external == false, x > Double(low), y <= Double(low) { out.append(.init(id: "low", title: "\(Int(y))% left", body: "Plug the iPhone in soon.")) }
        }
        if let x = a.celsius, let y = b.celsius, x < hot, y >= hot { out.append(.init(id: "hot", title: String(format: "The battery is %.0f °C", y), body: "Take off the case, stop charging and keep it out of the sun.")) }
        if unplugged, a.usb, !b.usb { out.append(.init(id: "cable", title: "The iPhone was unplugged", body: "The cable connection ended.")) }
        return out
    }
}

/// Copying photos and videos off a phone. Reads only. Nothing on the phone is changed or deleted.
struct MediaFile: Equatable {
    let path: String, size: Int
    /// When the phone last changed it, which the copy keeps.
    var time: Double?
    /// "/DCIM/104APPLE/IMG_4012.HEIC" keeps its folder, because numbering restarts and names repeat.
    var relative: String { path.split(separator: "/").dropFirst().joined(separator: "/") }
    static func list(_ j: JSON) -> [MediaFile] { (j["files"]?.array ?? []).compactMap { f in f["path"]?.string.flatMap { p in f["size"]?.int.map { MediaFile(path: p, size: $0, time: f["time"]?.double) } } }.filter { $0.path.hasPrefix("/DCIM/") && !$0.path.contains("..") } }
    /// Where to save it, or nil when this very photo is already there. Two iPhones reuse the same names, so a different photo gets "(2)" and nothing is ever replaced.
    func target(in folder: URL) -> URL? {
        let base = folder.appendingPathComponent(relative), ext = base.pathExtension, stem = base.deletingPathExtension().path
        for n in 1...999 {
            let u = n == 1 ? base : URL(fileURLWithPath: "\(stem) (\(n))" + (ext.isEmpty ? "" : "." + ext))
            guard let there = try? FileManager.default.attributesOfItem(atPath: u.path) else { return u }
            let same = (there[.size] as? NSNumber)?.intValue == size, when = (there[.modificationDate] as? Date)?.timeIntervalSince1970
            if same, time.flatMap({ t in when.map { abs($0 - t) <= 2 } }) ?? true { return nil }
        }
        return nil
    }
    /// Files not yet copied, so an interrupted copy carries on where it stopped.
    static func remaining(_ all: [MediaFile], in folder: URL) -> [MediaFile] { all.filter { $0.target(in: folder) != nil } }
}

enum AppList {
    static func csv(_ apps: [JSON]) -> String {
        // A leading = + - or @ would be run as a formula by a spreadsheet.
        func cell(_ s: String) -> String { let t = s.first.map { "=+-@\t".contains($0) } == true ? "'" + s : s; return "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let rows = apps.sorted { ($0["name"]?.string ?? "").localizedCaseInsensitiveCompare($1["name"]?.string ?? "") == .orderedAscending }.map { a in
            [a["name"]?.string ?? "", a["version"]?.string ?? "", a["bundle"]?.string ?? "", a["minOS"]?.string ?? ""].map(cell).joined(separator: ",") + "," + ["appBytes", "dataBytes"].map { a[$0]?.double.map { String(format: "%.1f", $0 / 1e6) } ?? "" }.joined(separator: ",") }
        return (["Name,Version,Identifier,Needs iOS,App MB,Data MB"] + rows).joined(separator: "\n") + "\n"
    }
}
