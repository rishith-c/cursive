import Foundation

// Workouts that are in Health already, from another app or device: which of them become outings here, and what their
// recording looks like. No UI and no Apple sensor types, so it runs on a Mac.

/// Something somebody did, and when.
struct Span: Codable, Sendable, Equatable {
    var id: UUID, start: Date, end: Date
    /// Nobody is out twice at once. A minute in common is two devices with different clocks, or the next one started before
    /// the last was ended; of a very short one it is half.
    func same(as other: Span) -> Bool {
        let shared = min(end, other.end).timeIntervalSince(max(start, other.start))
        return shared > min(60, end.timeIntervalSince(start) / 2, other.end.timeIntervalSince(other.start) / 2)
    }
}

/// A workout as far as it decides whether it comes in. An outing that is here already is told the same way.
struct Past: Sendable, Equatable, Identifiable {
    var id: UUID
    var kind = OutingKind.run
    var start: Date, end: Date
    /// Seconds on the move: pauses are left out.
    var moving: Double
    var metres = 0.0
    var climb: Double?, heart: Double?
    /// Kilocalories burnt by moving.
    var energy: Double?
    /// It has a recorded way.
    var route = false
    var indoor = false
    /// The app or the device it comes from. Empty: Cursive's own.
    var source = ""

    var span: Span { Span(id: id, start: start, end: end) }
    /// Cursive's own never come in. Under a minute is a slip of the finger, as everywhere. Indoors without a distance it was
    /// neither outside nor is there anything to show; a treadmill that knows how far is a run like any other.
    var counts: Bool { !source.isEmpty && end > start && moving >= Effort.least && (metres > 0 || !indoor) }
    /// How much it tells: a route before a distance, a distance before the heart rate, that before the energy.
    var richness: Int { (route ? 8 : 0) + (metres > 0 ? 4 : 0) + (heart != nil ? 2 : 0) + (energy != nil ? 1 : 0) }

    /// Who recorded it, by the name people know. Apple names its source after the owner's device, Garmin's app is only
    /// called "Connect".
    static func source(app: String, bundle: String, device: String?) -> String {
        if bundle.lowercased().hasPrefix("com.apple.") { return device?.hasPrefix("iPhone") == true ? "iPhone" : "Apple Health" }
        return bundle.hasPrefix("com.garmin.") ? "Garmin" : app.isEmpty ? "Apple Health" : app
    }
}

/// Which workouts come in, and which that came before make room for a better recording of the same time.
struct Intake: Sendable {
    /// To bring in, the newest first.
    private(set) var new: [Past] = []
    /// Brought in earlier, and told better by one of `new` or by Cursive itself.
    private(set) var gone: [UUID] = []

    /// `here`: every outing on this phone. `deleted`: what was deleted here; it stays deleted, also as another app's copy.
    init(_ found: [Past], here: [Past], deleted: [Span]) {
        // By day, so that thousands are not each compared with all the others.
        var taken: [Int: [Span]] = [:]
        func days(_ s: Span) -> ClosedRange<Int> {
            let a = Int((s.start.timeIntervalSinceReferenceDate / 86_400).rounded(.down)), b = Int((s.end.timeIntervalSinceReferenceDate / 86_400).rounded(.down))
            return a...max(a, b)
        }
        func take(_ s: Span) { for d in days(s) { taken[d, default: []].append(s) } }
        for p in here where p.source.isEmpty { take(p.span) }

        // What was deleted keeps others out, and never throws out what somebody kept.
        let old = Set(here.map(\.id)), known = old.union(deleted.map(\.id))
        let rest = here.filter { !$0.source.isEmpty }
            + found.filter { p in p.counts && !known.contains(p.id) && !deleted.contains { $0.same(as: p.span) } }
        // The richest first. Between equals what is here stays, then the longer one.
        func rank(_ p: Past) -> (Int, Int, Double, String) { (p.richness, old.contains(p.id) ? 1 : 0, p.moving, p.id.uuidString) }
        for p in rest.sorted(by: { rank($0) > rank($1) }) {
            let s = p.span
            if days(s).contains(where: { taken[$0]?.contains { $0.same(as: s) } ?? false }) { if old.contains(p.id) { gone.append(p.id) } }
            else { take(s); if !old.contains(p.id) { new.append(p) } }
        }
        new.sort { $0.start > $1.start }
    }

    /// How many could come in, how many of each kind, and since when.
    struct Sum: Equatable, Sendable {
        var count = 0, kinds: [OutingKind: Int] = [:], since: Date?
        /// The most frequent first.
        var byKind: [(kind: OutingKind, count: Int)] {
            OutingKind.allCases.compactMap { k in kinds[k].map { (k, $0) } }.sorted { $0.1 > $1.1 }
        }
    }
    var sum: Sum { Sum(count: new.count, kinds: new.reduce(into: [:]) { $0[$1.kind, default: 0] += 1 }, since: new.last?.start) }
}

// MARK: The recording

/// One reading of a recorded way, one of the heart, and where the recording stood still or went on.
struct Dot: Sendable { var at: Date, point: Point, height: Double? }
struct Pulse: Sendable { var at: Date, rate: Double }
struct Halt: Sendable {
    var at: Date, stops: Bool
    /// Made by the other app because nobody moved, not by hand.
    var byItself = false
}

extension Past {
    /// The pauses in seconds since Start. Some apps leave the stops they noticed by themselves out of their moving time, some
    /// do not, and some note stops and count on: what fits the moving time the workout tells is taken.
    func pauses(_ halts: [Halt]) -> [ClosedRange<Double>] {
        let whole = end.timeIntervalSince(start)
        func spans(_ some: [Halt]) -> [ClosedRange<Double>] {
            var out: [ClosedRange<Double>] = [], from: Double?
            for m in some.sorted(by: { $0.at < $1.at }) + [Halt(at: end, stops: false)] {
                let at = min(max(0, m.at.timeIntervalSince(start)), whole)
                if m.stops { from = from ?? at } else if let a = from { if at > a { out.append(a...at) }; from = nil }
            }
            return out
        }
        let hand = spans(halts.filter { !$0.byItself }), itself = spans(halts.filter(\.byItself)).filter { p in !hand.contains { $0.overlaps(p) } }
        let all = [[], hand, (hand + itself).sorted { $0.lowerBound < $1.lowerBound }]
        return all.min { abs(left($0, of: whole) - moving) < abs(left($1, of: whole) - moving) } ?? []
    }
    private func left(_ pauses: [ClosedRange<Double>], of whole: Double) -> Double { pauses.reduce(whole) { $0 - ($1.upperBound - $1.lowerBound) } }

    /// The recording, made the way Cursive makes its own: what Health has is played to a `Recorder`. Distance, climb and moving
    /// time are those of the app it comes from, spread over the way, so both apps say the same.
    func run(named name: String, way: [Dot] = [], pulse: [Pulse] = [], halts: [Halt] = []) -> Run {
        enum Event { case stop, go, dot(Dot), beat(Double) }
        var events: [(at: Date, what: Event)] = pauses(halts).flatMap { [(start + $0.lowerBound, .stop), (start + $0.upperBound, .go)] }
        events += way.map { ($0.at, .dot($0)) } + pulse.map { ($0.at, .beat($0.rate)) }
        var r = Recorder(start: start, kind: kind), felt = Date.distantPast
        for e in events.sorted(by: { $0.at < $1.at }) where e.at >= start && e.at <= end {
            // A strap that fell off says nothing any more.
            if e.at.timeIntervalSince(felt) > 60 { r.heart = nil }
            switch e.what {
            case .stop: r.pause(at: e.at)
            case .go: r.resume(at: e.at)
            case .beat(let rate): r.heart = rate; felt = e.at; r.tick(at: e.at)
            case .dot(let d):
                if let h = d.height { r.rise(to: h, by: .gps) }
                // The other app has already left out its poor readings.
                r.add(Fix(time: d.at, point: d.point, accuracy: 5)); r.tick(at: d.at)
            }
        }
        r.finish(at: end)
        var run = Run(id: id, start: start, mode: kind.rawValue, name: name, target: nil, r)
        run.fit(moving: moving, metres: metres, climb: climb)
        run.thin(to: Self.most)
        return run
    }
    /// Samples kept of one workout: a place every 5 to 10 m of a short run, every 40 m of a marathon.
    static let most = 1_000
}

extension Run {
    /// The same way with these totals. A way that covers less than half the distance does not say where it was made: then it
    /// grows evenly.
    fileprivate mutating func fit(moving: Double, metres all: Double, climb up: Double?) {
        let time = seconds > 0 ? moving / seconds : 1, went = metres, rose = climb ?? 0
        for i in samples.indices {
            samples[i].t *= time
            if all > 0 { samples[i].d = went >= all / 2 ? samples[i].d * all / went : all * samples[i].t / max(1, moving) }
            if let up, rose > 0 { samples[i].climb = samples[i].climb.map { $0 * up / rose } }
        }
        if let up, rose <= 0, let last = samples.indices.last { samples[last].climb = up }
    }
    /// At most `count` samples, first and last kept, and no more decimals than were measured: a third of the size on disk.
    fileprivate mutating func thin(to count: Int) {
        let n = samples.count, all = samples
        if n > count { samples = (0..<count).map { all[$0 * (n - 1) / (count - 1)] } }
        func tenth(_ x: Double) -> Double { (x * 10).rounded() / 10 }
        for i in samples.indices {
            let s = samples[i]
            samples[i].t = tenth(s.t); samples[i].d = tenth(s.d); samples[i].at = s.at.map(tenth)
            samples[i].climb = s.climb.map(tenth); samples[i].height = s.height.map(tenth); samples[i].heart = s.heart?.rounded()
            samples[i].point = s.point.map { Point(lat: ($0.lat * 1e6).rounded() / 1e6, lon: ($0.lon * 1e6).rounded() / 1e6) }
        }
    }
}
