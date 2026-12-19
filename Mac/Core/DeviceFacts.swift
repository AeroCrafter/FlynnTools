import Foundation

/// Facts worked out from what the iPhone reports. Each one says how it was worked out, so nothing looks more certain than it is.
enum DeviceFacts {
    // MARK: Sales region

    /// The suffix of the part number (MTP03ZP/A has ZP/A) shows the market the phone was made for.
    /// Only suffixes FlynnTools is confident about are listed. Anything else is shown as the raw code.
    static let regions: [String: String] = [
        "LL/A": "United States", "C/A": "Canada", "CL/A": "Canada", "B/A": "United Kingdom and Ireland", "X/A": "Australia and New Zealand",
        "ZP/A": "Hong Kong and Macau", "CH/A": "Mainland China", "J/A": "Japan", "KH/A": "South Korea", "TA/A": "Taiwan", "ZA/A": "Singapore",
        "HN/A": "India", "E/A": "Mexico", "BZ/A": "Brazil", "LZ/A": "Latin America", "ZD/A": "Europe (several countries)",
        "RU/A": "Russia", "AE/A": "Middle East", "TH/A": "Thailand", "MY/A": "Malaysia", "VN/A": "Vietnam",
        "QN/A": "Nordic countries", "TU/A": "Turkey", ]
    static func region(_ code: String?) -> String? { code.flatMap { regions[$0.uppercased()] } }

    // MARK: Part number

    /// The first letter of the part number says how the phone was first sold.
    static func partOrigin(_ part: String?) -> String? {
        guard let first = part?.uppercased().first else { return nil }
        return switch first {
        case "M": "Sold new in a shop"
        case "F": "Refurbished by Apple"
        case "N": "Replacement from Apple"
        case "P": "Personalised (engraved) order"
        default: nil
        }
    }

    // MARK: Network

    /// Mobile country codes, from the ITU list. Only the country, never the subscriber.
    static let countries: [Int: String] = [
        310: "United States", 311: "United States", 312: "United States", 313: "United States", 314: "United States", 315: "United States", 316: "United States",
        302: "Canada", 234: "United Kingdom", 235: "United Kingdom", 272: "Ireland", 505: "Australia", 530: "New Zealand", 454: "Hong Kong", 455: "Macau",
        460: "China", 440: "Japan", 441: "Japan", 450: "South Korea", 466: "Taiwan", 525: "Singapore", 404: "India", 405: "India", 262: "Germany",
        208: "France", 222: "Italy", 214: "Spain", 204: "Netherlands", 206: "Belgium", 228: "Switzerland", 232: "Austria", 268: "Portugal",
        240: "Sweden", 242: "Norway", 238: "Denmark", 244: "Finland", 260: "Poland", 286: "Turkey", 250: "Russia", 334: "Mexico", 724: "Brazil",
        722: "Argentina", 730: "Chile", 502: "Malaysia", 520: "Thailand", 510: "Indonesia", 515: "Philippines", 452: "Vietnam", 424: "United Arab Emirates",
        420: "Saudi Arabia", 655: "South Africa", 425: "Israel", 202: "Greece", 226: "Romania", 230: "Czechia", 216: "Hungary",
    ]
    static func country(mcc: String?) -> String? { mcc.flatMap(Int.init).flatMap { countries[$0] } }

    /// "Optus_au" becomes "Optus (AU)". Carrier settings bundles are named this way by Apple.
    static func carrier(_ bundle: String) -> String {
        let parts = bundle.split(separator: "_")
        guard parts.count >= 2, let last = parts.last, last.count == 2 else { return bundle.replacingOccurrences(of: "_", with: " ") }
        return parts.dropLast().joined(separator: " ") + " (\(last.uppercased()))"
    }

    // MARK: Production week

    /// Serial numbers made from 2010 to the end of 2020 were 12 characters long and encode where and when the phone was made.
    /// The 4th character is the half-year, the 5th is the week within it. Newer serial numbers are random, so they say nothing.
    /// The decade is not in the serial, so the model's launch year picks it.
    static func madeIn(serial: String, launched: Int?) -> (year: Int, week: Int)? {
        let s = Array(serial.uppercased())
        guard s.count == 12 else { return nil }
        let halves = Array("CDFGHJKLMNPQRSTVWXYZ")
        let weeks = Array("123456789CDFGHJKLMNPQRTVWXY")
        guard let h = halves.firstIndex(of: s[3]), let w = weeks.firstIndex(of: s[4]) else { return nil }
        var year = 2010 + h / 2
        let week = w + 1 + (h % 2 == 1 ? 26 : 0)
        guard week <= 53 else { return nil }
        // C and D also stood for 2020. A phone launched after 2012 cannot have been made in 2010 or 2011.
        if let l = launched, year < l - 1 { year += 10 }
        return (year, week)
    }

    // MARK: Storage

    struct Storage: Equatable {
        let capacity: Double          // the chip, as sold (decimal GB)
        let system: Double            // the iOS partition
        let free: Double              // free at this moment
        let clearable: Double         // extra space iOS says it can free on its own
        let photos: Double?
        var used: Double { max(capacity - system - free - clearable, 0) }
        var other: Double { max(used - (photos ?? 0), 0) }
    }
    /// From the disk_usage domain: AmountDataAvailable is free now, TotalDataAvailable adds what iOS can purge.
    static func storage(_ s: JSON?, _ extra: JSON?) -> Storage? {
        guard let cap = s?["TotalDiskCapacity"]?.double, cap > 0, let free = s?["AmountDataAvailable"]?.double else { return nil }
        // Everything outside the data partition is iOS and its system volumes.
        let sys = s?["TotalDataCapacity"]?.double.map { max(cap - $0, 0) } ?? s?["TotalSystemCapacity"]?.double ?? 0, total = s?["TotalDataAvailable"]?.double ?? free
        return Storage(capacity: cap, system: sys, free: free, clearable: max(total - free, 0), photos: extra?["disk"]?["PhotoUsage"]?.double)
    }

    /// Marketing capacity: 128000000000 bytes is sold as 128 GB.
    static func capacityName(_ bytes: Double) -> String {
        let gb = bytes / 1e9
        if gb >= 1000 { return String(format: "%g TB", (gb / 1000).rounded()) }
        let sizes: [Double] = [8, 16, 32, 64, 128, 256, 512]
        return "\(Int(sizes.min { abs($0 - gb) < abs($1 - gb) } ?? gb.rounded())) GB"
    }

    /// "Toshiba TLC storage chip, 4 dies, firmware 591.40.3, status Ready".
    static func chipLine(_ c: JSON) -> String? {
        let first = [c["vendor"]?.string, c["cellType"]?.string].compactMap { $0 }.joined(separator: " ")
        guard !first.isEmpty || c["model"]?.string != nil else { return nil }
        return ([(first.isEmpty ? "Storage chip" : first + " storage chip") + (c["model"]?.string.map { " (\($0))" } ?? "")]
                + [c["dies"]?.int.map { "\($0) dies" }, c["firmware"]?.string.map { "firmware " + $0 }, c["encryption"]?.string.map { $0 + " encryption" }, c["status"]?.string.map { "status " + $0 }].compactMap { $0 }).joined(separator: ", ")
    }
}
