import Foundation

/// How a medal comes to be, every moment from its time alone: the way is drawn on paper, the coin forms round it, the way
/// is cut into the metal, and the coin turns once and shows its back.
enum MedalMotion {
    struct Moment: Equatable {
        /// How much of the line is drawn on the paper, and how much of it the graver has taken.
        var drawn = 1.0, carved = 1.0
        /// How much of the coin is there; its size as a part of its resting size; its turn in radians.
        var coin = 1.0, size = 1.0, spin = 0.0, tip = 0.0
        /// The words under it.
        var words = 1.0
    }
    static let line = 0.15...1.15, forms = 1.0...1.7, cuts = 1.75...3.75, shrinks = 3.9...4.7, over = 4.15...5.05, back = 5.75...6.75
    static let length = 6.95
    /// While the way is drawn and cut, the coin is larger than at rest.
    static let near = 1.26

    static func at(_ t: Double) -> Moment {
        guard t < length else { return Moment() }
        func part(_ r: ClosedRange<Double>) -> Double { min(1, max(0, (t - r.lowerBound) / (r.upperBound - r.lowerBound))) }
        func ease(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
        func out(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
        let forming = out(part(forms)), small = ease(part(shrinks))
        // A graver starts and stops gently and works evenly between.
        let c = part(cuts), cut = c < 0.12 ? c * c / 0.24 : c > 0.88 ? 0.88 - (1 - c) * (1 - c) / 0.24 : c - 0.06
        return Moment(drawn: ease(part(line)), carved: min(1, max(0, cut / 0.88)), coin: forming,
                      size: (near + 0.10 * (1 - forming)) * (1 - small) + small,
                      spin: .pi * (ease(part(over)) + ease(part(back))),
                      tip: 0.16 * sin(.pi * part(over.lowerBound...back.upperBound)),
                      words: out(part(back.lowerBound + 0.35...length)))
    }
}

/// A coin turned by a finger and let go: it goes on turning and comes to rest with one of its faces to the front.
struct MedalSpin: Equatable {
    var from = 0.0, speed = 0.0, rest = 0.0, start = Date.distantPast
    static let pull = 5.5
    init(rest: Double = 0) { from = rest; self.rest = rest }
    init(from: Double, speed: Double, at start: Date) {
        self.from = from; self.start = start
        // No more than three turns, however hard the throw.
        self.speed = min(34, max(-34, speed))
        rest = ((from + self.speed * 0.42) / .pi).rounded() * .pi
    }
    init(from: Double, to rest: Double, at start: Date) { self.from = from; self.rest = rest; self.start = start }
    func angle(_ now: Date) -> Double {
        let t = max(0, now.timeIntervalSince(start)), a = from - rest
        return rest + (a + (speed + Self.pull * a) * t) * exp(-Self.pull * t)
    }
    func moves(_ now: Date) -> Bool { now.timeIntervalSince(start) < 2.2 }
}
