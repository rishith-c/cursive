import Foundation

// Tracking maths. No UI and no Apple sensor types, so Checks/ can run it on a Mac.

enum Units: String, Codable, CaseIterable, Sendable {
    case miles, kilometres
    var metres: Double { self == .miles ? 1609.344 : 1000 }
    var short: String { self == .miles ? "mi" : "km" }
    var long: String { self == .miles ? "miles" : "kilometres" }
    var climb: String { self == .miles ? "ft" : "m" }
    func height(_ m: Double) -> Int { Int((self == .miles ? m / 0.3048 : m).rounded()) }
    func distance(_ m: Double, _ places: Int = 2) -> String { String(format: "%.\(places)f", m / metres) }
    /// Seconds per mile or kilometre, from seconds per metre.
    func pace(_ secondsPerMetre: Double) -> String { clock(secondsPerMetre * metres) }
}

func clock(_ seconds: Double) -> String {
    let s = Int(seconds.rounded()), h = s / 3600
    return h > 0 ? String(format: "%d:%02d:%02d", h, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

struct Point: Codable, Sendable, Equatable {
    var lat: Double, lon: Double
    /// Great-circle distance in metres.
    func distance(to p: Point) -> Double {
        let r = Double.pi / 180
        let a = pow(sin((p.lat - lat) * r / 2), 2) + cos(lat * r) * cos(p.lat * r) * pow(sin((p.lon - lon) * r / 2), 2)
        return 12_742_000 * asin(min(1, sqrt(a)))
    }
    /// The point this many metres east and north.
    func moved(east: Double, north: Double) -> Point {
        Point(lat: lat + north / 111_195, lon: lon + east / (111_195 * cos(lat * .pi / 180)))
    }
    /// Metres east and north of another point. Good for a few kilometres.
    func offset(from p: Point) -> (x: Double, y: Double) {
        ((lon - p.lon) * 111_195 * cos(p.lat * .pi / 180), (lat - p.lat) * 111_195)
    }
}

/// What an outing is.
enum OutingKind: String, Codable, CaseIterable, Sendable {
    case hike, run, ride
    /// Metres per second, faster than anyone goes. A step above it is a GPS jump.
    var topSpeed: Double { self == .ride ? 28 : 12 }
}

/// The state of a run at one moment. Anything the phone did not measure is nil.
struct Sample: Codable, Sendable, Equatable {
    var t: Double            // moving seconds, pauses left out
    var d: Double            // metres
    var climb: Double?       // metres gained so far
    var height: Double?      // metres: while recording from the barometer, 0 where it started; once finished see `Run.aboveSea`
    var heart: Double?
    var cadence: Double?     // steps per minute
    var point: Point?
    var at: Double?          // seconds since Start by the clock on the wall, pauses included
    var altitude: Double?    // metres above the sea, from the GPS; only while recording
}

struct Split: Equatable, Sendable { var metres: Double, seconds: Int }

struct Run: Codable, Identifiable, Sendable {
    var id = UUID()
    var start: Date
    var mode = "run"
    var name: String
    var target: Double?
    var samples: [Sample]
    /// The heights are metres above the sea. False: only their shape is known.
    var aboveSea = false

    /// Moving seconds: pauses are left out.
    var seconds: Double { samples.last?.t ?? 0 }
    /// Seconds from Start to Finish, pauses included.
    var elapsed: Double { samples.last.map { $0.at ?? $0.t } ?? 0 }
    var route: [Point] { samples.compactMap(\.point) }
    var metres: Double { samples.last?.d ?? 0 }
    var climb: Double? { samples.last { $0.climb != nil }?.climb }
    /// Seconds per metre over the whole run.
    var pace: Double? { metres >= 10 ? seconds.rounded() / metres : nil }
    var heart: Double? { average(\.heart) }
    var cadence: Double? { average(\.cadence) }

    /// The pauses, as seconds since Start: where the clock on the wall ran and the moving clock did not.
    var pauses: [ClosedRange<Double>] {
        var out: [ClosedRange<Double>] = []
        for (a, b) in zip(samples, samples.dropFirst()) {
            guard let from = a.at, let to = b.at, to - from - (b.t - a.t) > 1 else { continue }
            let end = to - (b.t - a.t)
            if let last = out.last, from - last.upperBound < 0.01 { out[out.count - 1] = last.lowerBound...end } else { out.append(from...end) }
        }
        return out
    }

    /// Distance covered by this many seconds after Start.
    func metres(at elapsed: Double) -> Double { samples.last { ($0.at ?? $0.t) <= elapsed + 0.01 }?.d ?? 0 }

    /// The recording came to this place. Someone who pressed Start beside it also has to have gone somewhere: starting
    /// and stopping at the pin is not an outing. Measured from the start, not walked, because a GPS standing still wanders.
    func reached(_ place: Point) -> Bool {
        let way = route
        guard let first = way.first, way.contains(where: { $0.distance(to: place) <= Self.near }) else { return false }
        return first.distance(to: place) > Self.near || way.contains { $0.distance(to: first) >= Self.away }
    }
    static let near = 200.0, away = 100.0

    private func average(_ key: KeyPath<Sample, Double?>) -> Double? {
        var sum = 0.0, time = 0.0
        for (a, b) in zip(samples, samples.dropFirst()) {
            if let v = b[keyPath: key] { sum += v * (b.t - a.t); time += b.t - a.t }
        }
        return time > 0 ? sum / time : nil
    }

    /// Moving seconds at which this distance was reached.
    func time(at metres: Double) -> Double {
        guard let i = samples.firstIndex(where: { $0.d >= metres - 0.01 }) else { return seconds }
        guard i > 0 else { return samples[0].t }
        let a = samples[i - 1], b = samples[i]
        return b.d > a.d ? a.t + (b.t - a.t) * min(1, (metres - a.d) / (b.d - a.d)) : b.t
    }

    /// Whole splits, then what is left over; 10 metres or less belong to the split before. They always add up to the
    /// distance and the moving time of the run, time spent standing at the end included.
    func splits(_ unit: Double) -> [Split] {
        var result: [Split] = [], from = 0.0
        while metres - from > 10 {
            let to = metres - from - unit > 10 ? from + unit : metres
            result.append(Split(metres: to - from, seconds: Int((to == metres ? seconds : time(at: to)).rounded()) - Int(time(at: from).rounded())))
            from = to
        }
        return result
    }

    /// Seconds in each zone, for zones that start at these heart rates.
    func zones(_ starts: [Double]) -> [Double] {
        var result = starts.map { _ in 0.0 }
        for (a, b) in zip(samples, samples.dropFirst()) {
            if let h = b.heart, let i = starts.lastIndex(where: { $0 <= h }) { result[i] += b.t - a.t }
        }
        return result
    }

    /// The same run as evenly spaced points, for drawing. Pace is for the stretch that ends there.
    func trace(_ count: Int = 150) -> [TracePoint] {
        guard metres >= 50, count > 1 else { return [] }
        var i = 0, before = 0.0
        return (0...count).map { k in
            let d = metres * Double(k) / Double(count)
            while i < samples.count - 1, samples[i].d < d - 0.01 { i += 1 }
            let t = time(at: d), s = samples[i]
            let pace = k == 0 ? (time(at: metres / Double(count)) / (metres / Double(count))) : (t - before) / (metres / Double(count))
            before = t
            return TracePoint(d: d, t: t, pace: pace, heart: s.heart, climb: s.climb, height: s.height)
        }
    }
}

struct TracePoint: Equatable, Sendable { var d, t, pace: Double, heart, climb, height: Double? }

/// One reading from the GPS.
struct Fix: Codable, Sendable { var time: Date, point: Point, accuracy: Double }

/// Turns raw readings into a run.
struct Recorder: Codable, Sendable {
    /// Where a height comes from. The barometer reads 0 where it started, the GPS reads metres above the sea.
    enum Height { case barometer, gps
        /// The rise that counts as climb.
        var noise: Double { self == .barometer ? 1 : 4 }
    }

    let start: Date, kind: OutingKind
    private(set) var samples: [Sample]
    private(set) var climb: Double?
    var heart: Double?, cadence: Double?

    private var before = 0.0              // moving seconds before this stretch
    private var since: Date?              // nil while paused
    private var anchor: Fix?              // last reading that counted
    private var jump: Fix?                // a reading too far from the anchor to be reached on foot
    private var lastMove = 0.0
    private var height: Double?, altitude: Double?, low: Double?
    private var barometer = false         // heard: from then on it alone makes the climb
    private var zeros: [Int] = []         // samples at which the barometer started from 0

    /// Pauses by itself while the person stands still, and goes on when they walk.
    var autoPause = false
    /// Paused by itself, not by hand.
    private(set) var resting = false
    private var heard: Date?              // last good reading
    private var still: Date?              // the readings have stayed around the anchor since then
    private var inside: Date?             // resting: the last reading right at the place
    private(set) var leaving: Fix?        // resting: one reading away from here; a second one means walking

    static let worstAccuracy = 25.0       // metres

    init(start: Date, kind: OutingKind = .hike) { self.start = start; self.kind = kind; since = start; samples = [Sample(t: 0, d: 0, at: 0)] }

    var distance: Double { samples[samples.count - 1].d }
    var paused: Bool { since == nil }
    /// Seconds since Start, pauses left out.
    func moving(at now: Date) -> Double { before + max(0, since.map { now.timeIntervalSince($0) } ?? 0) }
    /// Seconds since Start.
    func elapsed(at now: Date) -> Double { max(0, now.timeIntervalSince(start)) }

    mutating func pause(at now: Date) {
        guard !paused || resting else { return }
        tick(at: now, force: true)
        before = moving(at: now)
        since = nil; resting = false; still = nil; leaving = nil
        anchor = nil; jump = nil; low = nil // moving while paused must not count
    }
    mutating func resume(at now: Date) {
        guard paused else { return }
        since = now; lastMove = before; resting = false; still = nil; leaving = nil
    }

    /// Standing still: the clock goes back to when the standing began. The place is kept, to see when the person leaves it.
    private mutating func rest(from: Date) {
        before = moving(at: from); since = nil; resting = true
        let at = elapsed(at: from)
        // The readings since then moved nothing. The first of them marks where the pause begins.
        if let first = samples.firstIndex(where: { ($0.at ?? 0) > at }) {
            samples[first].at = at
            for i in first..<samples.count { samples[i].t = before }
        }
        lastMove = min(lastMove, before)
        still = nil; jump = nil; inside = from
    }
    /// A reading while resting. Two in a row clearly away from here mean walking; the clock then runs from when they left.
    private mutating func leave(_ fix: Fix) -> Bool {
        // The phone is asked for less while it rests, so rough readings have to do here.
        guard let a = anchor, let last = inside, fix.time > last, fix.accuracy >= 0, fix.accuracy <= 100 else { return false }
        let step = a.point.distance(to: fix.point)
        guard step >= max(10, fix.accuracy * 1.5) else { if step < 10 { inside = fix.time }; leaving = nil; return false }
        guard let first = leaving else { leaving = fix; return false }
        guard fix.time > first.time else { return false }
        since = max(last, first.time - a.point.distance(to: first.point) / 1.2)
        lastMove = before; resting = false; leaving = nil; heard = nil
        add(first)
        return add(fix)
    }
    /// Goes on after the app was closed at `stopped`: the time and the way in between are not counted.
    mutating func reopen(at now: Date, stopped: Date) {
        pause(at: stopped)
        height = nil; altitude = nil; barometer = false; heart = nil; cadence = nil
        resume(at: now)
    }
    /// Stops for good. The last sample is at Finish, also when the outing was paused before it.
    mutating func finish(at now: Date) {
        pause(at: now)
        append(at: now, distance: distance, point: nil)
    }

    /// False when the reading was left out.
    @discardableResult mutating func add(_ fix: Fix) -> Bool {
        if resting { return leave(fix) }
        guard let since, fix.time >= since, fix.accuracy >= 0, fix.accuracy <= Self.worstAccuracy else { return false }
        guard let a = anchor else {
            anchor = fix
            append(at: fix.time, distance: distance, point: fix.point)
            return true
        }
        let step = a.point.distance(to: fix.point), time = fix.time.timeIntervalSince(a.time)
        guard time > 0 else { return false }
        if step / time > kind.topSpeed {
            // A jump: a wild reading, or the GPS relocking somewhere else (a bad first fix). The jump never counts;
            // when the next reading is within reach of it, the jump was right and the run goes on from there.
            if let j = jump, fix.time > j.time, j.point.distance(to: fix.point) / fix.time.timeIntervalSince(j.time) <= kind.topSpeed {
                anchor = j; jump = nil
                return add(fix)
            }
            jump = fix
            return false
        }
        jump = nil
        // Standing still makes the reading wander, so a step has to beat the noise.
        guard step >= max(5, fix.accuracy) else {
            // Without readings nobody knows whether you stand, so a gap starts the wait again.
            if heard.map({ fix.time.timeIntervalSince($0) > 15 }) ?? true { still = nil }
            heard = fix.time
            let from = still ?? fix.time
            still = from
            // Longer when the reading is poor: a slow climb takes a while to leave a wide circle.
            if autoPause, (cadence ?? 0) < 20, fix.time.timeIntervalSince(from) >= max(30, max(5, fix.accuracy) / 0.2) { rest(from: from) }
            return false
        }
        still = nil; heard = fix.time
        anchor = fix
        append(at: fix.time, distance: distance + step, point: fix.point)
        lastMove = samples[samples.count - 1].t
        return true
    }

    /// A height reading.
    mutating func rise(to h: Double, by source: Height) {
        guard !paused else { return }
        if source == .barometer {
            if !barometer { barometer = true; zeros.append(samples.count); low = nil }
            height = h
        } else {
            altitude = h
            if barometer { return }
        }
        if climb == nil { climb = 0 }
        guard let l = low else { low = h; return }
        if h < l { low = h } else if h - l >= source.noise { climb! += h - l; low = h }
    }

    /// The samples with one kind of height: the barometer's smooth shape, lifted to metres above the sea by what the GPS
    /// says on average. Without a barometer the GPS heights; without GPS heights only the shape, and `aboveSea` is false.
    var levelled: (samples: [Sample], aboveSea: Bool) {
        var out = samples
        let known = samples.contains { $0.altitude != nil }
        if zeros.isEmpty { for i in out.indices { out[i].height = out[i].altitude } }
        for (from, to) in zip(zeros, zeros.dropFirst() + [out.count]) where known {
            let gaps = samples[from..<to].compactMap { s in s.altitude.flatMap { a in s.height.map { a - $0 } } }.sorted()
            for i in from..<to { out[i].height = gaps.isEmpty ? nil : out[i].height.map { $0 + gaps[gaps.count / 2] } }
        }
        for i in out.indices { out[i].altitude = nil }
        return (out, known)
    }

    /// Keeps the record going while standing still or without GPS.
    mutating func tick(at now: Date, force: Bool = false) {
        guard !paused, force || moving(at: now) - samples[samples.count - 1].t >= 5 else { return }
        append(at: now, distance: distance, point: nil)
    }

    private mutating func append(at time: Date, distance: Double, point: Point?) {
        samples.append(Sample(t: max(samples[samples.count - 1].t, moving(at: time)), d: distance, climb: climb,
                              height: height, heart: heart, cadence: cadence, point: point, at: elapsed(at: time), altitude: altitude))
    }

    /// Seconds per metre over the last 25 seconds. Nil when standing, or too early to say.
    func pace(at now: Date) -> Double? {
        let t = moving(at: now), end = t - lastMove > 10 ? t : lastMove, from = max(0, end - 25)
        guard end - from >= 8, let i = samples.lastIndex(where: { $0.t <= from }) else { return nil }
        let a = samples[i], b = samples[min(i + 1, samples.count - 1)]
        let d = b.t > a.t ? a.d + (b.d - a.d) * (from - a.t) / (b.t - a.t) : a.d
        let pace = (end - from) / max(0.1, distance - d)
        return pace < 1.8 ? pace : nil    // slower than 30 min/km is standing
    }
}

extension Run {
    /// What a recorder has, with its heights made into one series.
    init(id: UUID, start: Date, mode: String, name: String, target: Double?, _ r: Recorder) {
        let (samples, aboveSea) = r.levelled
        self.init(id: id, start: start, mode: mode, name: name, target: target, samples: samples, aboveSea: aboveSea)
    }
}

enum Way: String, Codable, Sendable { case left, right, straight }
struct Turn: Codable, Sendable, Equatable { var along: Double, way: Way, road: String }

struct Route: Codable, Sendable, Equatable {
    var name: String
    var metres: Double
    var points: [Point]
    var turns: [Turn]

    /// Left or right at a point on the line, from its shape 20 m before and after. Nil for a gentle bend.
    static func way(_ points: [Point], at along: Double) -> Way? {
        func place(_ d: Double) -> Point? {
            var left = d
            for (a, b) in zip(points, points.dropFirst()) {
                let step = a.distance(to: b)
                if step > 0, left <= step {
                    return Point(lat: a.lat + (b.lat - a.lat) * left / step, lon: a.lon + (b.lon - a.lon) * left / step)
                }
                left -= step
            }
            return points.last
        }
        guard along > 1, let a = place(max(0, along - 20)), let b = place(along), let c = place(along + 20) else { return nil }
        let u = b.offset(from: a), v = c.offset(from: b)
        let angle = atan2(u.x * v.y - u.y * v.x, u.x * v.x + u.y * v.y) * 180 / .pi
        return abs(angle) < 30 ? nil : angle > 0 ? .left : .right
    }
}

/// Follows a route: how far along you are, what comes next, and whether you left it.
struct Guide: Codable, Sendable {
    let route: Route
    private(set) var along = 0.0
    private(set) var off = false
    private let marks: [Double]           // metres along the route at every point

    init(_ route: Route) {
        self.route = route
        var sum = 0.0
        marks = [0] + zip(route.points, route.points.dropFirst()).map { sum += $0.distance(to: $1); return sum }
    }

    var length: Double { marks.last ?? 0 }
    var next: (turn: Turn, metres: Double)? {
        route.turns.first { $0.along > along + 5 }.map { ($0, $0.along - along) }
    }

    mutating func update(_ p: Point) {
        var best = (gap: Double.infinity, along: 0.0)
        for i in route.points.indices.dropLast() where marks[i + 1] >= along - 30 && marks[i] <= along + (off ? 500 : 200) {
            let b = route.points[i + 1].offset(from: route.points[i]), q = p.offset(from: route.points[i])
            let len = b.x * b.x + b.y * b.y
            let k = len > 0 ? min(1, max(0, (q.x * b.x + q.y * b.y) / len)) : 0
            let gap = hypot(q.x - b.x * k, q.y - b.y * k), at = marks[i] + (marks[i + 1] - marks[i]) * k
            if at >= along - 30, gap < best.gap - 1 { best = (gap, at) }
        }
        off = best.gap > 50
        if !off { along = max(along, best.along) }
    }
}

/// A walk to a place and back the same way. The place is halfway: only the start again is the end.
struct RoundTrip: Codable, Sendable {
    private(set) var guide: Guide
    private(set) var back = false
    static let close = 30.0               // metres from an end that count as there

    init(to route: Route) { guide = Guide(route) }
    /// Only a way home.
    init(home route: Route) { guide = Guide(route); back = true }

    /// Metres to walk until you are back.
    var left: Double { max(0, guide.length - guide.along) + (back ? 0 : guide.length) }
    var done: Bool { back && left < Self.close }
    /// How much of the way there you have walked, 0 to 1. It stays 1 on the way back.
    var there: Double { back || guide.length == 0 ? 1 : min(1, guide.along / guide.length) }

    mutating func update(_ p: Point) {
        guide.update(p)
        if !back, guide.length - guide.along < Self.close {
            back = true
            guide = Guide(Route(name: guide.route.name, metres: guide.route.metres, points: guide.route.points.reversed(), turns: []))
        }
    }
}

// MARK: Today

/// What the phone knows about you today. Nil means not known, never guessed.
struct Today: Sendable, Equatable {
    var sleep: Double?                    // hours last night
    var resting: Double?, usualResting: Double?
    var week = 0.0                        // metres since Monday or Sunday, by calendar
    var usualPace: Double?                // seconds per metre, from past runs
    var age: Int?

    var tired: Bool {
        if let sleep, sleep < 6 { return true }
        if let resting, let usualResting, resting >= usualResting + 5 { return true }
        return false
    }
}

enum Purpose: String, Codable, CaseIterable, Sendable {
    case better = "Feel better", further = "Go further", faster = "Get faster", places = "See new places"
}

/// The first suggestion: your easy distance, changed by your purpose and by how you slept.
func suggest(easy: Double, for purpose: Purpose?, today: Today) -> Double {
    let grown = purpose == .further ? easy * 1.1 : easy
    return today.tired ? grown * 0.7 : grown
}

/// Total length of sleep when a watch and a phone both recorded the same night.
func union(_ spans: [(Date, Date)]) -> TimeInterval {
    var total = 0.0, end = Date.distantPast
    for (a, b) in spans.sorted(by: { $0.0 < $1.0 }) where b > end {
        total += b.timeIntervalSince(max(a, end))
        end = b
    }
    return total
}

// MARK: Demo

/// prototypes/reel/run.json: simulated data, only ever shown as Demo.
struct DemoFile: Decodable, Sendable {
    struct Turn: Decodable, Sendable { var feet: Double, road: String, direction: String }
    struct Forecast: Decodable, Sendable { var now: Int, end: Int, description: String }
    struct Recovery: Decodable, Sendable { var score: Int }
    struct Week: Decodable, Sendable { var miles: Double }
    struct Other: Decodable, Sendable { var name: String, miles: Double, minutes: Int, climb: Int }
    var route, park, city: String
    var startMinutes: Int, plannedPace, milesPerSample, usualPace, usualHeart: Double
    var liveSample: Int
    var turn: Turn, forecast: Forecast, recovery: Recovery, week: Week
    var surface, water, restrooms: String, shadePercent: Int
    var zones: [Double], alternates: [Other], samples: [[Double]]

    /// Each row is height in feet, seconds per mile, beats and steps per minute.
    var run: Run {
        let step = milesPerSample * 1609.344
        var out: [Sample] = []
        for (i, row) in samples.enumerated() {
            let last = out.last, height = row[0] * 0.3048
            out.append(Sample(t: i == 0 ? 0 : last!.t + row[1] * milesPerSample, d: Double(i) * step,
                              climb: i == 0 ? 0 : last!.climb! + max(0, height - last!.height!),
                              height: height, heart: row[2], cadence: row[3]))
        }
        return Run(start: Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(startMinutes) * 60),
                   name: route, target: Double(samples.count - 1) * step, samples: out)
    }
}
