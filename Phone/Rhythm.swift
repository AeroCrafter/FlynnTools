import Foundation

/// Finds a known tapping rhythm in motion readings. Hand movement is uneven, so it spreads over every rhythm, while the phone's own taps land on one.
enum Rhythm {
    /// On an iPhone 15 the taps read 7 to 12 dB in six tries of seven, and a phone at rest never read above 4.
    static let clear = 6.0
    /// Two clear readings are needed, and none while the phone was silent, so one lucky movement cannot pass.
    static func passes(still: Double, taps: [Double]) -> Bool { still < clear && taps.filter { $0 > clear }.count >= 2 }
    /// How far the rhythm stands above nearby rhythms, in decibels. Nil when there are too few readings.
    static func strength(_ v: [(time: Double, x: Double, y: Double, z: Double)], hertz: Double) -> Double? {
        guard let first = v.first?.time, let last = v.last?.time, last - first > 1, v.count > 100 else { return nil }
        // Differences between neighbouring readings remove gravity and slow movement.
        let d = zip(v.dropFirst(), v).map { a, b in (t: a.time - first, a: [a.x - b.x, a.y - b.y, a.z - b.z]) }, n = Double(d.count)
        func power(_ f: Double) -> Double {
            (0..<3).reduce(0) { sum, i in
                var c = 0.0, s = 0.0
                for (k, p) in d.enumerated() { let w = 0.5 - 0.5 * cos(2 * .pi * (Double(k) + 0.5) / n); c += w * p.a[i] * cos(2 * .pi * f * p.t); s += w * p.a[i] * sin(2 * .pi * f * p.t) }
                return sum + c * c + s * s
            }
        }
        let on = [hertz, 2 * hertz], step = 1 / (last - first)
        let near = on.flatMap { f in [-6.0, -5, -4, -3, 3, 4, 5, 6].map { power(f + $0 * step) } }.sorted()
        let floor = near[near.count / 2]
        return floor > 0 ? 10 * log10(on.map(power).reduce(0, +) / 2 / floor) : nil
    }
}
