import Foundation

/// A finished outing as something to move through. A place on it is a number from 0 to `last`, along the points drawn;
/// between two points everything is in between, so nothing steps.
struct Replay: Sendable {
    let points: [Point], start: Date
    /// At each point: metres walked, and seconds since Start by the clock on the wall.
    let metres: [Double], wall: [Double], moving: [Double]
    /// Points where a split ends, and where a photo was taken.
    let splits: [Int]
    var photos: [Int] = []
    var last: Double { Double(max(0, points.count - 1)) }

    /// `way` is the run's drawn samples (`Run.way`).
    init(_ run: Run, way: [Int], unit: Double) {
        let s = way.map { run.samples[$0] }
        points = s.compactMap(\.point); start = run.start
        metres = s.map(\.d); moving = s.map(\.t); wall = s.map { $0.at ?? $0.t }
        let d = metres
        splits = stride(from: unit, to: max(unit, run.metres - 10), by: unit).compactMap { m in d.firstIndex { $0 >= m } }
    }

    func value(_ all: [Double], at s: Double) -> Double {
        guard let end = all.last else { return 0 }
        let s = min(max(s, 0), Double(all.count - 1)), i = Int(s)
        return i + 1 < all.count ? all[i] + (all[i + 1] - all[i]) * (s - Double(i)) : end
    }
    func date(_ seconds: Double) -> Date { start + seconds }

    /// Is a split's end or a photo between two places? The one it left does not count, so none is felt twice.
    func passes(from a: Int, to b: Int) -> Bool {
        (splits + photos).contains { a < b ? $0 > a && $0 <= b : $0 >= b && $0 < a }
    }
}

/// The whole outing in twelve seconds, however long it was: as fast as the person went, pauses left out, with a short rest
/// at each photo.
struct Reel: Sendable {
    static let seconds = 12.0
    private let replay: Replay, stops: [(clock: Double, s: Double)], rest: Double, travel: Double
    init(_ r: Replay, seconds: Double = Reel.seconds) {
        replay = r
        // Photos taken almost at one place share a rest.
        var at: [Double] = []
        for p in Set(r.photos).sorted().map(Double.init) where p > 0 && p < r.last && p - (at.last ?? -.infinity) > r.last * 0.03 { at.append(p) }
        rest = at.isEmpty ? 0 : min(0.9, 3.6 / Double(at.count))
        travel = seconds - rest * Double(at.count)
        var all: [(Double, Double)] = []
        for (k, s) in at.enumerated() { all.append((r.gone(s) * travel + rest * Double(k), s)) }
        stops = all
    }
    /// Where the marker is after so many seconds.
    func place(_ clock: Double) -> Double {
        let before = stops.filter { $0.clock <= clock }
        if let now = before.last, clock < now.clock + rest { return now.s }
        return replay.place((clock - rest * Double(before.count)) / travel)
    }
    /// The second at which it goes on from a place.
    func clock(_ s: Double) -> Double { replay.gone(s) * travel + rest * Double(stops.count { $0.s <= s + 0.01 }) }
}

extension Replay {
    /// The part of the moving time behind a place, 0 to 1, and the place where a part of it is over. Counted from the first
    /// place: in a film with its ends left out that is minutes after Start.
    func gone(_ s: Double) -> Double { let from = moving.first ?? 0, all = (moving.last ?? 0) - from; return all > 0 ? (value(moving, at: s) - from) / all : s / max(1, last) }
    func place(_ part: Double) -> Double {
        guard let from = moving.first, let end = moving.last, end > from else { return min(max(part, 0), 1) * last }
        let t = from + part * (end - from)
        guard let j = moving.firstIndex(where: { $0 > t }) else { return last }
        guard j > 0 else { return 0 }
        return Double(j - 1) + (t - moving[j - 1]) / (moving[j] - moving[j - 1])
    }
}

/// A value that goes to where it is wanted without a jump, from wherever it is and however fast it moves: a critically
/// damped spring, worked out exactly, so it is the same at 60 and at 120 pictures a second.
struct Glide: Equatable, Sendable {
    var x: Double, v = 0.0
    init(_ x: Double) { self.x = x }
    mutating func go(to goal: Double, in response: Double, _ dt: Double) {
        let w = 2 * .pi / response, d = x - goal, k = (v + w * d) * dt, e = exp(-w * dt)
        x = goal + (d + k) * e; v = (v - w * k) * e
    }
    mutating func set(_ goal: Double) { x = goal; v = 0 }
    /// Arrived: nearer than `gap`, and too slow to leave it.
    func rests(at goal: Double, within gap: Double) -> Bool { abs(x - goal) < gap && abs(v) < gap * 4 }
}
