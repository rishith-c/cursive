import Foundation

/// Two outings are on the same route when their recorded tracks run within `tolerance` of each other, in the same
/// order, from start to end. The plan's route is never used: only what the phone recorded.
enum SameWay {
    /// Two phones in the open are each up to about 15 m off, and a trail is a few metres wide.
    static let tolerance = 40.0
    /// Positions further apart than this were not recorded in between.
    static let gap = 150.0
    private static let step = 20.0

    /// How much longer or shorter one of them may be: 60 m, or 5% on a long route, for the drift of the distance.
    static func slack(_ metres: Double) -> Double { max(60, metres * 0.05) }

    static func same(_ a: Run, _ b: Run) -> Bool {
        guard a.mode == b.mode, a.metres >= 100, b.metres >= 100, abs(a.metres - b.metres) <= slack(min(a.metres, b.metres)) else { return false }
        let p = marks(a), q = marks(b)
        // Most of both has to be known.
        guard p.count > 1, q.count > 1, 5 * p.filter({ $0 != nil }).count >= 4 * p.count, 5 * q.filter({ $0 != nil }).count >= 4 * q.count else { return false }
        return follows(p, q) && follows(q, p)
    }

    /// Every known place of `p`, in order, has one of `q` beside it at about the same distance from the start.
    private static func follows(_ p: [Point?], _ q: [Point?]) -> Bool {
        var j = 0
        for (i, a) in p.enumerated() {
            // One may end a little before the other: what lies past its end has nothing beside it.
            guard let a, i < q.count - 1 else { continue }
            let drift = Int(slack(Double(i) * step) / step), near = max(j, i - drift)...max(j, i + drift)
            let window = near.clamped(to: 0...(q.count - 1)), beside = window.compactMap { k in q[k].map { (k, $0.distance(to: a)) } }
            guard let best = beside.min(by: { $0.1 < $1.1 }), best.1 <= tolerance else {
                if beside.count < window.count { continue }   // not recorded there on the other one
                return false
            }
            // The first place that is near enough, so the order is kept on a way that comes back along itself.
            j = beside.first { $0.1 <= max(tolerance / 2, best.1) }?.0 ?? best.0
        }
        return true
    }

    /// The position every 20 m of distance. Nil where a gap in the recording hides it.
    private static func marks(_ r: Run) -> [Point?] {
        let s = r.samples.compactMap { x in x.point.map { (d: x.d, p: $0) } }
        guard s.count > 1 else { return [] }
        var out: [Point?] = [], i = 0
        for d in stride(from: 0.0, through: r.metres, by: step) {
            while i < s.count - 2, s[i + 1].d < d { i += 1 }
            let a = s[i], b = s[i + 1]
            guard a.p.distance(to: b.p) <= gap else { out.append(nil); continue }
            let k = b.d > a.d ? min(1, max(0, (d - a.d) / (b.d - a.d))) : 0
            out.append(Point(lat: a.p.lat + (b.p.lat - a.p.lat) * k, lon: a.p.lon + (b.p.lon - a.p.lon) * k))
        }
        return out
    }

    /// The recordings with a way, gathered by route and activity; each group keeps the order given, the largest group
    /// first, and of two as large the one with the earliest in the list.
    static func groups(_ runs: [Run]) -> [[Run]] {
        var out: [[Run]] = []
        for r in runs where r.route.count > 1 {
            if let i = out.firstIndex(where: { same($0[0], r) }) { out[i].append(r) } else { out.append([r]) }
        }
        return out.enumerated().sorted { ($0.element.count, -$0.offset) > ($1.element.count, -$1.offset) }.map(\.element)
    }

    /// A stretch of the route on two visits: moving seconds on each. `recorded` is false where a gap in either hides it.
    struct Stretch: Equatable, Sendable {
        var metres: Double, first: Int, second: Int, recorded: Bool
        /// Seconds the first was quicker by; less than zero when it was slower.
        var gained: Int { second - first }
    }
    /// The same stretches of both: whole miles or kilometres, then what is left. Together they are the two totals.
    static func stretches(_ a: Run, _ b: Run, unit: Double) -> [Stretch] {
        let x = a.splits(unit), y = b.splits(unit), n = min(x.count, y.count)
        guard n > 0 else { return [] }
        return (0..<n).map { k in
            let end = k == n - 1, p = end ? Array(x[k...]) : [x[k]], q = end ? Array(y[k...]) : [y[k]], from = Double(k) * unit
            return Stretch(metres: p.reduce(0) { $0 + $1.metres }, first: p.reduce(0) { $0 + $1.seconds }, second: q.reduce(0) { $0 + $1.seconds },
                           recorded: whole(a, from, end ? a.metres : from + unit) && whole(b, from, end ? b.metres : from + unit))
        }
    }
    private static func whole(_ r: Run, _ from: Double, _ to: Double) -> Bool {
        let s = r.samples.filter { $0.point != nil && $0.d >= from - gap && $0.d <= to + gap }
        return s.count > 1 && !zip(s, s.dropFirst()).contains { $1.d > from && $0.d < to && $0.point!.distance(to: $1.point!) > gap }
    }
}

extension Run {
    /// Climb in each split, in the unit shown, so that they add up to the climb shown. Nil without heights.
    func climbs(_ unit: Double, _ units: Units) -> [Int]? {
        guard climb != nil else { return nil }
        var from = 0.0, before = 0
        let all = splits(unit)
        return all.indices.map { i in
            from += all[i].metres
            let c = units.height((i == all.count - 1 ? climb : samples.last { $0.d <= from + 0.01 && $0.climb != nil }?.climb) ?? 0)
            defer { before = c }
            return c - before
        }
    }
    /// The samples of one split.
    func range(ofSplit i: Int, _ unit: Double) -> ClosedRange<Int> {
        let n = splits(unit).count, from = Double(i) * unit, to = i >= n - 1 ? metres : from + unit
        let a = samples.lastIndex { $0.d <= from + 0.01 } ?? 0, b = i >= n - 1 ? samples.count - 1 : samples.firstIndex { $0.d >= to - 0.01 } ?? samples.count - 1
        return min(a, b)...max(a, b)
    }
}

/// Visits on one route, and what may be said about them. The best is the shortest moving time, in the whole seconds shown.
struct Ranking: Sendable {
    let runs: [Run]
    private let times: [Int]
    /// The one all others are measured against. With a tie for the best it is the earliest in the list, and nobody won.
    let best: Int
    let tied: Bool
    init?(_ runs: [Run]) {
        guard runs.count > 1 else { return nil }
        self.runs = runs; times = runs.map { Int($0.seconds.rounded()) }
        let least = times.min()!
        best = times.firstIndex(of: least)!; tied = times.count { $0 == least } > 1
    }
    /// What stands beside a visit.
    func note(_ i: Int) -> String {
        let behind = times[i] - times[best]
        return behind > 0 ? tr("\(Self.words(behind)) slower") : tied ? tr("Tied for fastest") : tr("Personal best")
    }
    /// The visit the best is set against when `i` is chosen: that one, or for the best itself the one before, or the first other.
    func partner(_ i: Int, before: Int?) -> Int { i != best ? i : before.flatMap { $0 != best ? $0 : nil } ?? (best == 0 ? 1 : 0) }

    /// "1 min 7 sec", "38 sec", "1 hr 2 min 5 sec".
    static func words(_ s: Int) -> String {
        let h = s / 3600, m = s / 60 % 60, sec = s % 60
        return [h > 0 ? tr("\(h) hr") : nil, m > 0 ? tr("\(m) min") : nil, sec > 0 ? tr("\(sec) sec") : nil].compactMap { $0 }.joined(separator: " ")
    }
    /// One sentence about the largest change. Nil when there is no single largest, or only one stretch.
    /// No screen shows it, so it is in English only: glued like this it cannot be translated.
    static func sentence(_ s: [SameWay.Stretch], unit: Double, called name: String) -> String? {
        guard s.count > 1 else { return nil }
        if s.allSatisfy({ $0.recorded && $0.gained == 0 }) { return "Both took the same time all the way." }
        let known = s.indices.filter { s[$0].recorded }, most = known.map { abs(s[$0].gained) }.max() ?? 0
        let top = known.filter { abs(s[$0].gained) == most }
        guard most > 0, top.count == 1, known.count > 1 else { return nil }
        let i = top[0], part = i == s.count - 1 && s[i].metres < unit - 0.01 ? "after \(name) \(i)" : "in \(name) \(i + 1)"
        return "You \(s[i].gained > 0 ? "gained" : "lost") \(known.count == 2 ? "more" : "the most") time \(part)."
    }
}
