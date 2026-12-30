import Foundation

/// The five zones of the heart rate, for one person. None without an age: a guessed zone would be worse than no zone.
struct HeartZones: Equatable, Sendable {
    /// Where each begins, in beats per minute: what `Run.zones` takes.
    let starts: [Double]

    /// The fastest a heart of this age beats (Tanaka 2001: 208 - 0.7 x age), in steps from half of it upwards. With a resting
    /// heart rate the steps are taken from the room between the two.
    init?(age: Int?, resting: Double? = nil) {
        guard let age, (5...110).contains(age) else { return nil }
        let most = 208 - 0.7 * Double(age), least = resting.map { min(max($0, 30), 100) } ?? 0
        starts = [0.5, 0.6, 0.7, 0.8, 0.9].map { (least + (most - least) * $0).rounded() }
    }
}
