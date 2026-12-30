import Foundation

// Personal records: the best stretches of one recording, and what is best among all outings. No UI, so it runs on a Mac.

/// A stretch that is timed: a distance on the way, or a height climbed. Its place in this list is its place on disk: a new one
/// goes to the end, and `Bests.version` goes up.
enum Stretch: Int, CaseIterable, Codable, Sendable {
    case km, mile, km5, km10, mile10, km20
    case ft500, ft1000, ft2000, ft3000, m150, m300, m600, m1000

    var climbs: Bool { rawValue >= Self.ft500.rawValue }
    /// Metres on the way, or up.
    var length: Double {
        switch self {
        case .mile: Units.miles.metres
        case .km: 1_000
        case .km5: 5_000
        case .km10: 10_000
        case .mile10: 10 * Units.miles.metres
        case .km20: 20_000
        case .ft500: 500 * 0.3048
        case .ft1000: 1_000 * 0.3048
        case .ft2000: 2_000 * 0.3048
        case .ft3000: 3_000 * 0.3048
        case .m150: 150
        case .m300: 300
        case .m600: 600
        case .m1000: 1_000
        }
    }
    /// An outing that its own summary calls 5.00 km is long enough, though a few metres are missing: half of the last digit shown.
    fileprivate var slack: Double {
        switch self {
        case .mile, .mile10: Units.miles.metres / 200
        case .km, .km5, .km10, .km20: 5
        case .ft500, .ft1000, .ft2000, .ft3000: 0.3048 / 2
        case .m150, .m300, .m600, .m1000: 0.5
        }
    }
    /// Which sports are timed over it. Every one of them climbs.
    func suits(_ kind: OutingKind) -> Bool {
        switch self {
        case .mile, .km: kind != .ride
        case .km5, .km10: kind == .run
        case .mile10, .km20: kind == .ride
        default: true
        }
    }
    /// The ones somebody is shown, in their own units: a race is five or ten kilometres everywhere.
    static func shown(_ kind: OutingKind, _ units: Units, feet: Bool) -> [Stretch] {
        let way: [Stretch] = switch kind {
        case .run: [.km, .mile, .km5, .km10]
        case .walk, .hike: [units == .miles ? .mile : .km]
        case .ride: [units == .miles ? .mile10 : .km20]
        }
        return way + (feet ? [.ft500, .ft1000, .ft2000, .ft3000] : [.m150, .m300, .m600, .m1000])
    }
}

/// The best stretches of one recording, in moving seconds. They are worked out once, when an outing is saved, and kept with it:
/// a recording is thousands of samples, and a list of records asks all outings at once.
struct Bests: Equatable, Sendable {
    /// How long it took, and at which moving second of the outing it was done.
    struct Best: Equatable, Sendable { var seconds: Double, end: Double }
    /// From Start until its place was near: moving seconds and metres.
    struct Way: Equatable, Sendable { var seconds: Double, metres: Double }
    private var all: [Best?] = Array(repeating: nil, count: Stretch.allCases.count)
    var way: Way?

    init() {}
    subscript(_ s: Stretch) -> Best? { get { all[s.rawValue] } set { all[s.rawValue] = newValue } }
    var isEmpty: Bool { way == nil && all.allSatisfy { $0 == nil } }
}

// MARK: Finding them

extension Bests {
    /// Nothing is found where nothing was measured: a workout that came without its way has no best mile.
    init(_ run: Run, to place: Point? = nil) {
        let kind = OutingKind(rawValue: run.mode) ?? .hike, along = Grown(way: run.samples), up = Grown(climb: run.samples)
        let wrong = Self.impossible(along, up, kind)
        for s in Stretch.allCases where s.suits(kind) { self[s] = Self.best(s, in: s.climbs ? up : along, not: wrong) }
        if let place { way = Self.way(to: place, run, along, not: wrong) }
    }

    /// So much of a stretch has to be known from the GPS, not only from steps or from the app it came from.
    private static let sure = 0.9
    /// Metres on the way for each metre up, at the most. A flat run also gains 500 feet in the end, in a hundred small rises, and
    /// that is no climb.
    private static let gentle = 50.0

    private static func best(_ s: Stretch, in line: Grown, not wrong: [ClosedRange<Double>]) -> Best? {
        var best: Best?
        // Where a quarter of it came in one step nobody knows how fast the parts of it were.
        for part in line.parts(steps: s.length / 4) {
            let whole = line.knots[part.upperBound].x - line.knots[part.lowerBound].x, length = min(s.length, whole)
            guard whole >= s.length - s.slack else { continue }
            line.windows(length, part) { from, to, other in
                let seconds = (to - from) * s.length / length
                guard seconds < best?.seconds ?? .infinity, s.climbs ? other <= length * gentle : other >= length * sure, !touches(wrong, from, to) else { return }
                best = Best(seconds: seconds, end: to)
            }
        }
        return best
    }

    /// From Start to the first moment near the place. Somebody who starts beside it has no way there.
    private static func way(to place: Point, _ run: Run, _ line: Grown, not wrong: [ClosedRange<Double>]) -> Way? {
        guard let first = run.samples.first(where: { $0.point != nil })?.point, first.distance(to: place) > Run.near,
              let s = run.samples.first(where: { $0.point.map { $0.distance(to: place) <= Run.near } ?? false }), s.d > 0, s.t > 0, !touches(wrong, 0, s.t) else { return nil }
        let known = line.knots.last { $0.from <= s.t + 0.001 }?.a ?? 0
        return known >= s.d * sure ? Way(seconds: s.t, metres: s.d) : nil
    }

    // MARK: What nobody can do

    /// Metres, and the seconds below which nobody has covered them, the shortest first. For a run these are the world's records,
    /// for a walk or a hike those of race walkers: somebody who left the recording on in the car, or whose GPS jumped, was not
    /// that fast. A ride ends at 80 km/h.
    private static func least(_ kind: OutingKind) -> [(metres: Double, seconds: Double)] {
        switch kind {
        case .run: [(100, 9.5), (200, 19), (400, 43), (1_000, 132), (Units.miles.metres, 223), (5_000, 750), (10_000, 1_560)]
        case .walk, .hike: [(100, 9.5), (200, 19), (400, 80), (1_000, 200), (Units.miles.metres, 331)]
        case .ride: [(1_000, 45), (5_000, 225)]
        }
    }
    /// Up, for everybody: 300 metres in six minutes. A lift, and a car on a mountain road, are faster.
    private static let steepest = [(metres: 30.0, seconds: 20.0), (metres: 100.0, seconds: 120.0)]

    /// The moving seconds in which somebody was faster than anybody can be, in order and apart from each other. Whatever touches
    /// them does not count.
    private static func impossible(_ way: Grown, _ climb: Grown, _ kind: OutingKind) -> [ClosedRange<Double>] {
        var wrong: [ClosedRange<Double>] = []
        for (line, limits) in [(way, least(kind)), (climb, steepest)] where line.knots.count > 1 {
            for l in limits {
                var more: [ClosedRange<Double>] = []
                line.windows(l.metres, 0...(line.knots.count - 1)) { from, to, _ in
                    // A shorter stretch has found it already, and closer: a long one would take the way before the car with it.
                    guard to >= from, to - from < l.seconds - 0.05, !touches(wrong, from, to) else { return }
                    if let last = more.last, last.contains(from) { more[more.count - 1] = last.lowerBound...max(last.upperBound, to) } else { more.append(from...to) }
                }
                guard !more.isEmpty else { continue }
                wrong = (wrong + more).sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { out, r in
                    if let last = out.last, r.lowerBound <= last.upperBound { out[out.count - 1] = last.lowerBound...max(last.upperBound, r.upperBound) } else { out.append(r) }
                }
            }
        }
        return wrong
    }
    private static func touches(_ wrong: [ClosedRange<Double>], _ from: Double, _ to: Double) -> Bool {
        // The first that ends after `from` tells for all.
        var a = 0, b = wrong.count
        while a < b { let mid = (a + b) / 2; if wrong[mid].upperBound > from { b = mid } else { a = mid + 1 } }
        return a < wrong.count && wrong[a].lowerBound < to
    }
}

/// Something that only grows while an outing goes on, its way or its climb, as a line through the moments it was measured at.
private struct Grown {
    /// `x` was reached at `from` and left at `to`: in between it stayed the same. `a` and `b` are a second measure at those two
    /// moments: of a way how much of it is known from the GPS, of a climb how far the way went.
    struct Knot { var x: Double, from: Double, to: Double, a: Double, b: Double }
    private(set) var knots: [Knot] = []

    /// So many seconds without a step are standing, and not the wait for the next reading, when the step that ends them is small.
    private static let standing = 15.0, small = 15.0

    /// The way. What was covered without GPS arrives all at once when it is back, and is spread over the time that took.
    init(way samples: [Sample]) {
        var seen: (at: Point, x: Double)?, tick: Double?
        for s in samples {
            if let k = knots.last, s.d <= k.x {
                // A reading where one was already ends a pause, or a gap that the steps have filled. Without one the record only went on.
                if s.point != nil { knots[knots.count - 1].to = s.t; tick = nil } else { tick = s.t }
            } else {
                if let k = knots.last, let t = tick, t - k.to >= Self.standing, s.d - k.x <= Self.small { knots[knots.count - 1].to = t }
                let known = knots.last?.b ?? 0
                knots.append(Knot(x: s.d, from: s.t, to: s.t, a: known, b: known)); tick = nil
            }
            // The GPS vouches for as much of the way as lies between two readings.
            guard let p = s.point else { continue }
            if let seen { let sure = min(s.d - seen.x, p.distance(to: seen.at)); knots[knots.count - 1].a += sure; knots[knots.count - 1].b += sure }
            seen = (p, s.d)
        }
    }

    /// The climb. Hills count whole: the first metres of one arrive at once when it is sure to be a hill, and are spread from its
    /// foot on.
    init(climb samples: [Sample]) {
        // The foot: the last moment at its lowest height, give or take a metre.
        var foot: (height: Double, t: Double, d: Double)?
        for s in samples {
            guard let c = s.climb else { continue }
            if let k = knots.last, c <= k.x { knots[knots.count - 1].to = s.t; knots[knots.count - 1].b = s.d } else {
                if knots.last != nil, let foot { knots[knots.count - 1].to = foot.t; knots[knots.count - 1].b = foot.d }
                knots.append(Knot(x: c, from: s.t, to: s.t, a: s.d, b: s.d)); foot = nil
            }
            if let h = s.height, h <= (foot?.height ?? .infinity) + 1 { foot = (min(h, foot?.height ?? h), s.t, s.d) }
        }
    }

    /// The parts of it without a step longer than this.
    func parts(steps most: Double) -> [ClosedRange<Int>] {
        guard !knots.isEmpty else { return [] }
        var out: [ClosedRange<Int>] = [], from = 0
        for i in knots.indices.dropFirst() where knots[i].x - knots[i - 1].x > most { out.append(from...(i - 1)); from = i }
        return out + [from...(knots.count - 1)]
    }

    /// Every stretch of this length that begins or ends at a knot: when it began and ended, and what the second measure grew by.
    /// Time runs evenly between two knots, so the shortest stretch of all is one of these.
    func windows(_ length: Double, _ part: ClosedRange<Int>, _ each: (_ from: Double, _ to: Double, _ other: Double) -> Void) {
        let tiny = 1e-6, first = part.lowerBound, last = part.upperBound
        guard length > tiny else { return }
        var j = first
        for i in part {
            let p = knots[i], x = p.x + length
            guard knots[last].x >= x - tiny else { break }
            while knots[j].x < x - tiny { j += 1 }
            let q = knots[j]
            if q.x - x < tiny { each(p.to, q.from, q.a - p.b); continue }
            let o = knots[j - 1], k = (x - o.x) / (q.x - o.x)
            each(p.to, o.to + (q.from - o.to) * k, o.b + (q.a - o.b) * k - p.b)
        }
        var i = first
        for j in part {
            let q = knots[j], x = q.x - length
            guard x >= knots[first].x - tiny else { continue }
            while knots[i + 1].x <= x + tiny { i += 1 }
            let p = knots[i]
            if x - p.x < tiny { each(p.to, q.from, q.a - p.b); continue }
            let n = knots[i + 1], k = (x - p.x) / (n.x - p.x)
            each(p.to + (n.from - p.to) * k, q.from, q.a - (p.b + (n.a - p.b) * k))
        }
    }
}

// MARK: On disk

extension Bests {
    /// Goes up when the rules or the list of stretches change: then every outing is looked at once more.
    static let version: UInt8 = 1
    /// How it is kept with the outing: the version, then four bytes a number, nought for none. Hundreds of them are read at once.
    var data: Data {
        var out = Data([Self.version])
        func put(_ v: Double) { withUnsafeBytes(of: Float(v).bitPattern.littleEndian) { out.append(contentsOf: $0) } }
        for b in all { put(b?.seconds ?? 0); put(b?.end ?? 0) }
        put(way?.seconds ?? 0); put(way?.metres ?? 0)
        return out
    }
    /// Whether an outing has its bests, by today's rules.
    static func kept(_ data: Data?) -> Bool { data?.first == version }
    /// Nil when it was made by other rules than today's, or is not whole.
    init?(data: Data) {
        guard Self.kept(data), data.count == 1 + 8 * (Stretch.allCases.count + 1) else { return nil }
        let bytes = [UInt8](data)
        func get(_ i: Int) -> Double {
            let at = 1 + 4 * i, v = Float(bitPattern: UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24)
            return v.isFinite ? Double(v) : 0
        }
        for i in all.indices where get(2 * i) > 0 { all[i] = Best(seconds: get(2 * i), end: get(2 * i + 1)) }
        let n = 2 * all.count
        if get(n) > 0 { way = Way(seconds: get(n), metres: get(n + 1)) }
    }
}

// MARK: Among all outings

/// The best there is of one thing in one sport: whose it is, and which one it beat. The first of its kind beat nothing. It is the
/// one to beat, and is never announced. One that was better by less than a phone can tell apart is not said to have beaten
/// anything either.
struct Record: Equatable, Sendable, Identifiable {
    enum What: Hashable, Sendable {
        case stretch(Stretch)
        /// The furthest, the highest and the longest of one outing.
        case far, high, long
        /// The quickest way to a place, among those of about the same length: `leg` keeps ways of other lengths apart.
        case way(place: String, leg: Int)
        /// Less is better: a time for a stretch.
        var timed: Bool { switch self { case .stretch, .way: true; case .far, .high, .long: false } }
    }
    /// One thing in one sport.
    struct Key: Hashable, Sendable { var what: What, kind: OutingKind }
    struct Mark: Equatable, Sendable {
        var outing: UUID, date: Date
        /// The clock where it was, for its day. Nil: the phone's.
        var zone: TimeZone?
        /// Seconds, or metres.
        var value: Double
    }
    var id: Key
    var best: Mark
    var beaten: Mark?
    var what: What { id.what }
    var kind: OutingKind { id.kind }

    /// How much better than the one before, in the digits shown: seconds or metres. Nil when it beat nothing.
    func gain(_ units: Units, feet: Bool) -> Double? { beaten.map { what.apart(best.value, $0.value, units, feet) } }
}

extension Record.What {
    /// As fine as anybody is told: seconds, hundredths of a mile, feet. What reads the same is not better.
    fileprivate func read(_ v: Double, _ units: Units, _ feet: Bool) -> Double {
        switch self {
        case .stretch, .way, .long: v.rounded()
        case .far: (v / units.metres * 100).rounded() / 100 * units.metres
        case .high: feet ? (v / 0.3048).rounded() * 0.3048 : v.rounded()
        }
    }
    /// What lies between two of them as they stand on a page of records: there a distance is in tenths and a time outside in minutes.
    fileprivate func apart(_ a: Double, _ b: Double, _ units: Units, _ feet: Bool) -> Double {
        switch self {
        case .stretch, .way, .high: abs(read(a, units, feet) - read(b, units, feet))
        case .far: abs((a / units.metres * 10).rounded() - (b / units.metres * 10).rounded()) / 10 * units.metres
        case .long: abs((a / 60).rounded() - (b / 60).rounded()) * 60
        }
    }
    /// Enough to be said: any second of a time that was raced, but a tenth of a mile or kilometre, ten feet or three metres up, or
    /// a minute outside. A phone measures the same way a little differently every time.
    fileprivate func told(_ a: Double, _ b: Double, _ units: Units, _ feet: Bool) -> Bool {
        let least: Double = switch self { case .stretch, .way: 1; case .far: units.metres / 10; case .high: feet ? 3.048 : 3; case .long: 60 }
        return apart(a, b, units, feet) >= least - 0.001 && abs(a - b) >= least / 2 - 0.001
    }
    /// Metres up from which on it is a climb: everybody gains a few on the way to the park. As much as the smallest that is timed.
    fileprivate static let climb = Stretch.m150.length

    /// The order of a list: a time over a distance, the shorter first, then up, then to a place, then the most of something.
    fileprivate var place: (Int, String) {
        switch self {
        case .stretch(let s): (s.rawValue, "")
        case .way(let place, let leg): (100 + leg, place)
        case .far: (900, "")
        case .high: (901, "")
        case .long: (902, "")
        }
    }
}
extension Record {
    /// How much it says, for the one that is said first: the longest stretch, and on a hike the highest climb, the way to a place,
    /// then the most of something.
    fileprivate var weight: Int {
        switch what { case .stretch(let s): (s.climbs == (kind == .hike) ? 300 : 200) + s.rawValue; case .way: 100; case .far: 3; case .high: 2; case .long: 1 }
    }
}

extension Record {
    /// Everything somebody holds, sport by sport as the app lists them.
    static func all(_ all: some Collection<Effort>, now: Date, calendar: Calendar, units: Units, feet: Bool) -> [Record] {
        let today = calendar.startOfDay(for: now)
        var held: [Key: Record] = [:], ways: [Key: [(metres: Double, times: Int)]] = [:]
        for e in all.filter({ $0.counts && calendar.startOfDay(for: $0.start) <= today }).sorted(by: { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }) {
            var made: [(What, Double)] = [(.far, e.metres), (.high, e.climb >= What.climb ? e.climb : 0), (.long, e.moving)].filter { $0.0.read($0.1, units, feet) > 0 }
            for s in Stretch.shown(e.kind, units, feet: feet) { if let b = e.bests?[s] { made.append((.stretch(s), b.seconds)) } }
            if let way = e.bests?.way, e.reached, !e.placeID.isEmpty {
                // Its first leg stands for the place itself.
                let place = Key(what: .way(place: e.placeID, leg: 0), kind: e.kind), leg = ways[place]?.firstIndex { alike($0.metres, way.metres) } ?? ways[place]?.count ?? 0
                if leg < ways[place]?.count ?? 0 { ways[place]![leg].times += 1 } else { ways[place, default: []].append((way.metres, 1)) }
                made.append((.way(place: e.placeID, leg: leg), way.seconds))
            }
            for (what, value) in made {
                let key = Key(what: what, kind: e.kind), mark = Mark(outing: e.id, date: e.start, zone: e.zone, value: value)
                guard let old = held[key]?.best else { held[key] = Record(id: key, best: mark); continue }
                let a = what.read(value, units, feet), b = what.read(old.value, units, feet)
                if what.timed ? a < b : a > b { held[key] = Record(id: key, best: mark, beaten: what.told(value, old.value, units, feet) ? old : nil) }
            }
        }
        // A way to a place has a record once somebody took it twice.
        let shown = held.values.filter { r in
            guard case .way(let place, let leg) = r.what else { return true }
            return ways[Key(what: .way(place: place, leg: 0), kind: r.kind)].map { $0[leg].times > 1 } ?? false
        }
        let sports = Dictionary(uniqueKeysWithValues: OutingKind.allCases.enumerated().map { ($1, $0) })
        return shown.sorted { (sports[$0.kind]!, $0.what.place.0, $0.what.place.1) < (sports[$1.kind]!, $1.what.place.0, $1.what.place.1) }
    }
    /// A place counts from 200 m around it, so two ways from the same start can differ by that, and a long one by a little more.
    private static func alike(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= max(Run.near, 0.1 * min(a, b)) }

    /// What this outing beat, the one that says most first. Empty when it only was the first of its kind.
    static func beaten(by outing: UUID, _ all: [Record]) -> [Record] {
        all.filter { $0.best.outing == outing && $0.beaten != nil }.sorted { $0.weight > $1.weight }
    }
    /// The two that say most about one sport, where they beat something: the time over its hardest stretch, and how far.
    static func telling(_ all: [Record], _ kind: OutingKind) -> [Record] {
        let mine = all.filter { $0.kind == kind && $0.beaten != nil }
        return [mine.filter(\.what.timed).max { $0.weight < $1.weight }, mine.first { $0.what == .far }].compactMap { $0 }
    }
    /// A few for a page that shows other things too: the latest that beat something, one of each outing before a second one of the
    /// same, and only then what is the first of its kind.
    static func glance(_ all: [Record], _ count: Int = 3) -> [Record] {
        let latest = latest(all)
        var some = Set<Key>()
        for beat in [true, false] {
            let mine = latest.filter { ($0.beaten != nil) == beat }
            var seen = Set<UUID>()
            for r in mine.filter({ seen.insert($0.best.outing).inserted }) + mine where some.count < count { some.insert(r.id) }
        }
        return latest.filter { some.contains($0.id) }
    }
    /// The latest first, those that beat something before those that are only the first of their kind.
    static func latest(_ all: [Record]) -> [Record] {
        all.enumerated().sorted { a, b in
            let x = a.element, y = b.element
            if (x.beaten == nil) != (y.beaten == nil) { return x.beaten != nil }
            if x.best.outing != y.best.outing { return x.best.date > y.best.date }
            return (y.weight, a.offset) < (x.weight, b.offset)
        }.map(\.element)
    }
}
