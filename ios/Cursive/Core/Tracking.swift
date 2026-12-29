import Foundation

// Tracking maths. No UI and no Apple sensor types, so Checks/ can run it on a Mac.

enum Units: String, Codable, CaseIterable, Sendable {
    case miles, kilometres
    var metres: Double { self == .miles ? 1609.344 : 1000 }
    var short: String { self == .miles ? tr("mi") : tr("km") }
    var climb: String { self == .miles ? tr("ft") : tr("m") }
    func height(_ m: Double) -> Int { Int((self == .miles ? m / 0.3048 : m).rounded()) }
    func distance(_ m: Double, _ places: Int = 2) -> String { String(format: "%.\(places)f", locale: Tongue.locale, m / metres) }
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
    /// The point this many metres east and north. Past the 180th meridian it goes on from the other side.
    func moved(east: Double, north: Double) -> Point {
        Point(lat: lat + north / 111_195, lon: remainder(lon + east / (111_195 * cos(lat * .pi / 180)), 360))
    }
    /// Metres east and north of another point. Good for a few kilometres.
    func offset(from p: Point) -> (x: Double, y: Double) {
        (remainder(lon - p.lon, 360) * 111_195 * cos(p.lat * .pi / 180), (lat - p.lat) * 111_195)
    }
}
extension Sequence<[Double]> {
    /// The [lat, lon] pairs of a plan or a way. What is not a pair is left out: a plan can come from somebody else.
    var points: [Point] { compactMap { $0.count > 1 ? Point(lat: $0[0], lon: $0[1]) : nil } }
}

/// What an outing is.
enum OutingKind: String, Codable, CaseIterable, Sendable {
    case run, walk, hike, ride
    /// "Run": alone, or at the start of a line.
    var name: String { switch self { case .run: tr("Run"); case .walk: tr("Walk"); case .hike: tr("Hike"); case .ride: tr("Ride") } }
    /// Distance leads for someone on foot who does not race the clock; for a run or a ride the pace or speed does.
    var paced: Bool { self == .run || self == .ride }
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
    /// Kilocalories burnt by moving, as a watch measured them. Nil when nothing did.
    var energy: Double?
    /// The name of the time zone it was made in, from `Outing.zone`.
    var zone: String?
    /// Its day and hour are said by the clock of where it was made, also after the way home.
    var local: TimeZone { zone.flatMap(TimeZone.init(identifier:)) ?? .current }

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

    /// What a workout in Health is told about them. Finish is only there while an outing is paused, so its last pause has no
    /// end: left out, the time until somebody finished would count as moving.
    var stops: [(at: Double, paused: Bool)] {
        pauses.flatMap { p in [(at: p.lowerBound, paused: true)] + (p.upperBound < elapsed - 0.01 ? [(at: p.upperBound, paused: false)] : []) }
    }

    /// Distance covered by this many seconds after Start.
    func metres(at elapsed: Double) -> Double { samples.last { ($0.at ?? $0.t) <= elapsed + 0.01 }?.d ?? 0 }

    /// As if Finish had been pressed so many seconds after Start: what was recorded later is left out.
    func until(_ end: Double) -> Run {
        guard end > 0, let i = samples.firstIndex(where: { ($0.at ?? $0.t) > end }), i > 0 else { return self }
        var run = self, last = samples[i - 1]
        // A pause comes before the moving seconds of the next sample.
        last.t = max(last.t, samples[i].t - ((samples[i].at ?? samples[i].t) - end))
        last.at = end; last.point = nil
        run.samples = samples[..<i] + [last]
        return run
    }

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

    /// Moving seconds at which this distance was reached. What was covered without GPS arrives all at once when it is back:
    /// it is spread over the time that took.
    func time(at metres: Double) -> Double {
        guard let i = samples.firstIndex(where: { $0.d >= metres - 0.01 }) else { return seconds }
        guard i > 0 else { return samples[0].t }
        let b = samples[i], jump = b.d - samples[i - 1].d
        var from = i - 1
        if jump > 40, jump > 15 * (b.t - samples[i - 1].t) { while from > 0, samples[from - 1].d > samples[i - 1].d - 0.01 { from -= 1 } }
        let a = samples[from]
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
struct Fix: Codable, Sendable {
    var time: Date, point: Point, accuracy: Double
    var motion: Motion?

    /// How fast and which way. The GPS hears it from the satellites themselves, far steadier than from two places apart.
    struct Motion: Codable, Sendable, Equatable {
        /// Metres per second, degrees from north, and by how much the two may be wrong together, in metres per second.
        var speed, course, accuracy: Double

        /// Nil when the GPS does not know it, which it says with a number below zero. Standing has no direction.
        init?(speed: Double, course: Double, speedAccuracy: Double, courseAccuracy: Double) {
            guard speed >= 0, speedAccuracy >= 0, course >= 0 || speed < 0.5 else { return nil }
            self.speed = course < 0 ? 0 : speed
            self.course = max(0, course)
            accuracy = max(0.1, speedAccuracy, self.speed * max(0, courseAccuracy) * .pi / 180)
        }
        /// Clearly on the move, not only the noise of standing.
        var goes: Bool { speed > max(0.6, 2 * accuracy) }
        /// Metres per second to the east and to the north. Noise makes every speed look a little faster than it was: that part goes.
        var way: (east: Double, north: Double) {
            let real = speed > 0 ? speed * max(0, 1 - pow(accuracy / speed, 2) / 2).squareRoot() : 0
            return (real * sin(course * .pi / 180), real * cos(course * .pi / 180))
        }
    }
}

/// Carries the place along with the told speed and lets every reading pull it back a little: places wander by metres, the speed does not.
struct Carried: Codable, Sendable {
    private var at: Fix, motion: Fix.Motion, told: Date
    /// How far off the place may be, in square metres.
    private var doubt: Double
    /// The same in metres.
    var spread: Double { doubt.squareRoot() }

    init?(_ fix: Fix) {
        guard let m = fix.motion else { return nil }
        at = fix; motion = m; told = fix.time
        doubt = Self.spread(of: fix)
    }
    /// The accuracy is the radius that two of three readings fall in.
    private static func spread(of fix: Fix) -> Double { pow(fix.accuracy / 1.5, 2) }

    /// The reading with its better place. Nil when it does not go on from the last one, or no speed has been told for a while.
    mutating func next(_ fix: Fix) -> Fix? {
        let time = fix.time.timeIntervalSince(at.time)
        guard time > 0, time <= Recorder.silence, fix.motion != nil || fix.time.timeIntervalSince(told) <= 5 else { return nil }
        let was = motion.way
        if let m = fix.motion { motion = m; told = fix.time }
        // The told speed comes a little late, so its change goes on for half as much again.
        let now = motion.way
        let place = at.point.moved(east: (now.east * 1.5 - was.east * 0.5) * time, north: (now.north * 1.5 - was.north * 0.5) * time)
        let off = fix.point.offset(from: place)
        guard hypot(off.x, off.y) < max(30, 4 * fix.accuracy) else { return nil }
        doubt += (4 * pow(motion.accuracy, 2) + 0.1) * time * (motion.goes ? 1 : 0.1)
        // One reading is wrong the same way as the one before it, so each counts for a sixth.
        let pull = doubt / (doubt + 6 * Self.spread(of: fix))
        doubt *= 1 - pull
        at = fix
        at.motion = motion
        at.point = place.moved(east: off.x * pull, north: off.y * pull)
        return at
    }
}

/// Turns raw readings into a run.
struct Recorder: Codable, Sendable {
    /// Where a height comes from. The barometer reads 0 where it started, the GPS reads metres above the sea.
    enum Height { case barometer, gps
        /// The swing up or down that is a hill and not noise.
        var noise: Double { self == .barometer ? 1 : 8 }
        /// The seconds a change must last to count in full: a gust or a wild reading does not.
        var calm: Double { self == .barometer ? 3 : 20 }
    }

    let start: Date, kind: OutingKind
    private(set) var samples: [Sample]
    private(set) var climb: Double?
    var heart: Double?, cadence: Double?
    /// Kilocalories from Start until now, from a watch.
    var energy: Double?

    private var before = 0.0              // moving seconds before this stretch
    private var since: Date?              // nil while paused
    private var anchor: Fix?              // last reading that counted
    private var jump: Fix?                // a reading that counts only once the next one agrees with it
    private var lastMove = 0.0
    private var height: Double?, altitude: Double?
    private var smooth: Double?, risen: Date? // the height without its noise, and when it was heard
    private var low: Double?, high: Double?   // where a hill begins; going up, how high it counted already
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
    private var carried: Carried?         // the place, made steadier by the told speed
    private var strode: Double?           // metres by the step counter, until now
    private var counted: Double?          // and until the last reading that counted

    static let worstAccuracy = 25.0       // metres
    static let silence = 15.0             // seconds without a reading, after which nobody knows what went on

    init(start: Date, kind: OutingKind = .hike) { self.start = start; self.kind = kind; since = start; samples = [Sample(t: 0, d: 0, at: 0)] }

    var distance: Double { samples[samples.count - 1].d }
    var paused: Bool { since == nil }
    /// Seconds since Start, pauses left out.
    func moving(at now: Date) -> Double { before + max(0, since.map { now.timeIntervalSince($0) } ?? 0) }
    /// Seconds since Start.
    func elapsed(at now: Date) -> Double { max(0, now.timeIntervalSince(start)) }

    mutating func pause(at now: Date) {
        guard !paused || resting else { return }
        if let a = anchor, let j = jump, reaches(j, from: a) { count(j, from: a) }   // nothing comes after it to agree
        // No reading may come back to end a way without GPS: the steps say how long it was until here. An outing that never
        // had a reading stays one of time only.
        if let since, let strode, let counted, strode > counted, samples.contains(where: { $0.point != nil }) {
            let from = max(since, anchor?.time ?? since)
            if now.timeIntervalSince(max(from, heard ?? from)) > Self.silence {
                append(at: now, distance: distance + min(strode - counted, kind.topSpeed * now.timeIntervalSince(from)), point: nil)
            }
        }
        tick(at: now, force: true)
        before = moving(at: now)
        since = nil; resting = false; still = nil; leaving = nil
        anchor = nil; jump = nil; low = nil; carried = nil // moving while paused must not count
    }
    mutating func resume(at now: Date) {
        guard paused else { return }
        since = now; lastMove = before; resting = false; still = nil; leaving = nil
        counted = strode   // steps made in a pause are not on the way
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
        counted = strode; carried = nil   // steps made while resting are not on the way
        add(first)
        return add(fix)
    }
    /// Goes on after the app was closed at `stopped`: the time and the way in between are not counted.
    mutating func reopen(at now: Date, stopped: Date) {
        pause(at: stopped)
        height = nil; altitude = nil; barometer = false; heart = nil; cadence = nil; strode = nil; counted = nil
        resume(at: now)
    }
    /// Stops for good. The last sample is at Finish, also when the outing was paused before it.
    mutating func finish(at now: Date) {
        pause(at: now)
        append(at: now, distance: distance, point: nil)
    }

    /// Metres walked since the start by the step counter. They fill in a way without GPS.
    mutating func stepped(_ metres: Double) {
        if metres < strode ?? .infinity { counted = metres }   // it began to count anew
        strode = metres
    }

    /// False when the reading was left out.
    @discardableResult mutating func add(_ raw: Fix) -> Bool {
        if resting { return leave(raw) }
        guard let since, raw.time >= since, raw.accuracy >= 0, raw.accuracy <= Self.worstAccuracy else { return false }
        let better = carried?.next(raw)
        if better == nil { carried = Carried(raw) }
        return place(better ?? raw)
    }
    private mutating func place(_ fix: Fix) -> Bool {
        guard let a = anchor else {
            // The first reading came late, as when the way began indoors: the steps say how long it was until here.
            if let since, let strode, let counted, strode > counted, fix.time.timeIntervalSince(since) > Self.silence {
                append(at: fix.time, distance: distance + min(strode - counted, kind.topSpeed * fix.time.timeIntervalSince(since)), point: nil)
            }
            anchor = fix; counted = strode
            append(at: fix.time, distance: distance, point: fix.point)
            return true
        }
        guard fix.time > a.time else { return false }
        // Standing still makes the readings wander, so a step has to beat the noise of both.
        let step = a.point.distance(to: fix.point), noise = noise(of: fix, from: a)
        if !reaches(fix, from: a) || step >= noise && fix.time.timeIntervalSince(max(a.time, heard ?? a.time)) > Self.silence {
            // Too far for the time, or the first after a silence. It is a wild reading, or the right place: the GPS was wrong
            // before, or the person came out of a tunnel. The next one tells.
            guard let j = jump, reaches(fix, from: j) else { jump = fix; return false }
            jump = nil
            // What nobody can have gone never counts: the way goes on from there, and begins there when it had only begun.
            if reaches(j, from: a) { count(j, from: a) } else { if let i = beginning { samples[i].point = j.point }; anchor = j }
            return place(fix)
        }
        jump = nil
        guard step >= noise else {
            // The readings get better in the first seconds: a much better one says where it really began.
            if fix.accuracy <= a.accuracy / 2, let i = beginning { samples[i].point = fix.point; anchor = fix }
            // Without readings nobody knows whether you stand, so a gap starts the wait again.
            if heard.map({ fix.time.timeIntervalSince($0) > Self.silence }) ?? true { still = nil }
            heard = fix.time
            let from = still ?? fix.time
            still = from
            // Longer when the reading is poor: a slow climb takes a while to leave a wide circle.
            if autoPause, (cadence ?? 0) < 20, fix.time.timeIntervalSince(from) >= max(30, noise / 0.2) { rest(from: from) }
            return false
        }
        count(fix, from: a)
        return true
    }
    /// The metres a step has to have to be one. Fewer do when the GPS says you are on the move.
    private func noise(of fix: Fix, from a: Fix) -> Double {
        guard let m = fix.motion else { return max(5, fix.accuracy, a.accuracy) }
        return m.goes ? max(2.5, 8 * m.accuracy, carried?.spread ?? 0) : max(5, 0.7 * fix.accuracy)
    }
    /// Whether someone can have gone from one reading to a later one.
    private func reaches(_ b: Fix, from a: Fix) -> Bool {
        let time = b.time.timeIntervalSince(a.time)
        return time > 0 && a.point.distance(to: b.point) / time <= kind.topSpeed
    }
    private mutating func count(_ fix: Fix, from a: Fix) {
        var far = a.point.distance(to: fix.point)
        // Without GPS the way was at least as long as the straight line, and by the steps often longer.
        if let strode, let counted, fix.time.timeIntervalSince(max(a.time, heard ?? a.time)) > Self.silence {
            far = max(far, min(strode - counted, kind.topSpeed * fix.time.timeIntervalSince(a.time)))
        }
        still = nil; heard = fix.time; anchor = fix; counted = strode
        append(at: fix.time, distance: distance + far, point: fix.point)
        lastMove = samples[samples.count - 1].t
    }
    /// The sample where this stretch begins, while nothing has counted after it.
    private var beginning: Int? { samples.lastIndex { $0.point != nil }.flatMap { samples[$0].d == samples[$0 - 1].d ? $0 : nil } }

    /// A height reading. Climb counts in whole hills, so that noise on the way up is not counted again and again.
    mutating func rise(to h: Double, by source: Height, at time: Date? = nil) {
        guard !paused else { return }
        if source == .barometer {
            if !barometer { barometer = true; zeros.append(samples.count); low = nil }
            height = h
        } else {
            altitude = h
            if barometer { return }
        }
        if climb == nil { climb = 0 }
        let past = time.flatMap { t in risen.map { max(0, t.timeIntervalSince($0)) } }
        risen = time
        guard let was = smooth, let l = low else { smooth = h; low = h; high = nil; return }
        let now = was + (h - was) * (past.map { 1 - exp(-$0 / source.calm) } ?? 1)
        smooth = now
        if let top = high {
            if now > top { climb! += now - top; high = now } else if top - now >= source.noise { high = nil; low = now }
        } else if now < l { low = now } else if now - l >= source.noise { climb! += now - l; high = now }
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

    /// A reading can come a little late: the record does not run backwards for it.
    private mutating func append(at time: Date, distance: Double, point: Point?) {
        let last = samples[samples.count - 1]
        samples.append(Sample(t: max(last.t, moving(at: time)), d: distance, climb: climb,
                              height: height, heart: heart, cadence: cadence, point: point, at: max(last.at ?? 0, elapsed(at: time)), altitude: altitude))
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
        self.init(id: id, start: start, mode: mode, name: name, target: target, samples: samples, aboveSea: aboveSea, energy: r.energy)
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
