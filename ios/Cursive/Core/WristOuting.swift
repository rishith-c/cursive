import Foundation

// An outing as the Apple Watch records it: all of it but the sensors, the workout session and the drawing. No UI and no
// Apple sensor types, so it runs on a Mac and in the tests; of the two apps only the watch uses it.

/// What the wrist feels: each to be told from the others without looking.
enum Feel: Equatable, Sendable { case start, pause, harder, easier, soon, mile, half, done, finish, turn }

/// Something has just happened: felt, and on the screen for two seconds when it has a title.
struct News: Equatable, Sendable {
    var feel: Feel?
    /// "Mile 3", large "9:04", small "−0:08 vs. mile 2".
    var title = "", value = "", note = ""
}

/// A number and its unit, as the wrist shows them. "–" is not known.
struct WristReading: Equatable, Sendable { var value: String, unit = "" }

/// The watch always records for itself, with the phone's own `Recorder` and `Coach`. An outing begun on the phone shows the
/// phone's numbers while they are fresh, so both screens say the same. All of it stands on the watch's disk.
struct WristOuting: Codable, Sendable {
    private(set) var what: Briefing
    /// Begun on the phone, which records it too.
    let joined: Bool
    /// When the watch began to record.
    let from: Date
    var recorder: Recorder
    private(set) var coach: Coach
    private(set) var trip: RoundTrip?
    /// What the screens show, as of `shown.at`.
    private(set) var shown: Numbers
    private(set) var over = false

    private var phone: Numbers?, own: Numbers?             // the last the phone said, and what the watch had measured then
    private var asked: Bool?, askedAt = Date.distantPast   // pause or go on was pressed here; the phone has not done it yet
    private var mile: Double?, seen = true                 // seconds of the mile before; whether its end was seen as it came
    private var there = false, home = false                // said: the place, and the start again

    init(_ what: Briefing, joined: Bool = false, at now: Date) {
        self.what = what; self.joined = joined; from = now
        recorder = Recorder(start: what.start, kind: what.kind)
        coach = Coach(what.workout ?? Workout(kind: what.kind), units: what.units)
        func way(_ name: String, _ points: [Point]) -> Route { Route(name: name, metres: zip(points, points.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }, points: points, turns: []) }
        if let g = what.going, g.way.count > 1 { trip = RoundTrip(to: way(g.name, g.way)) } else { trip = what.workout?.loop.map(RoundTrip.init(home:)) }
        shown = Numbers(at: now, metres: 0, moving: 0)
        // A timed step goes on while someone catches their breath, as on the phone.
        recorder.autoPause = what.autoPause && what.workout?.steps.isEmpty != false
    }

    /// The phone was late to say what it had begun: what was recorded until now belongs to that.
    mutating func take(_ b: Briefing) {
        guard joined, b.id != what.id else { return }
        var mine = recorder
        self = WristOuting(b, joined: true, at: from)
        mine.autoPause = recorder.autoPause
        recorder = mine
    }

    // MARK: On the way

    mutating func add(_ fix: Fix) {
        recorder.add(fix)
        if fix.accuracy >= 0, fix.accuracy <= Recorder.worstAccuracy, !recorder.paused { trip?.update(fix.point) }
    }

    /// Every second: what has happened since the last.
    mutating func tick(at now: Date) -> [News] {
        guard !over else { return [] }
        recorder.tick(at: now)
        show(now)
        var news: [News] = []
        let cues = shown.paused ? [] : coach.update(seconds: shown.moving, metres: shown.metres)
        let step = cues.last { if case .step = $0 { true } else { false } }
        for cue in cues {
            switch cue {
            case .step: if cue != step { continue }                              // only the one under way is still news
            case .unit(let n, let took, let total):
                let now = shown.moving - total < 10, all = now && seen ? took : nil
                if now { news.append(done(n, all)) }
                mile = all; seen = now
                continue
            case .done: if what.workout?.loop != nil, trip?.guide.off == false { continue }   // on a loop, home is the end
            case .half, .soon: break
            }
            news.append(said(cue))
        }
        if let trip, trip.back, what.going != nil, !there { there = true; news.append(News(feel: .half, title: what.name, note: tr("You are there"))) }
        if trip?.done == true, !home {
            home = true
            if !heard(within: Numbers.fresh, of: now) { news.append(News(feel: .done, title: tr("You are back"))) }   // else the phone says it
        }
        return news
    }

    /// Paused by hand.
    var held: Bool { recorder.paused && !recorder.resting }
    /// `pressed`: here, so the phone has to be told. Until it has done it, its numbers do not turn this back.
    mutating func pause(_ on: Bool, at time: Date, pressed: Bool) {
        guard !over else { return }
        let at = max(time, last)
        if on { recorder.pause(at: at) } else { recorder.resume(at: at) }
        asked = pressed && joined ? on : nil; askedAt = at
        show(at)
    }

    /// The phone's numbers. True when it still has not done what was pressed here: then it is told again.
    mutating func hear(_ n: Numbers, at now: Date) -> Bool {
        guard !over, n.at > phone?.at ?? .distantPast else { return false }
        phone = n; own = mine(now)
        var again = false
        if let want = asked {
            if n.paused == want { asked = nil } else if n.at.timeIntervalSince(askedAt) > 3 { askedAt = n.at; again = true }
        } else if (n.paused && !n.resting) != held { pause(!held, at: n.at, pressed: false) }
        show(now)
        return again
    }
    /// The phone has said its numbers in the last so many seconds.
    func heard(within seconds: Double, of now: Date) -> Bool { phone.map { now.timeIntervalSince($0.at) < seconds } ?? false }

    /// What the watch has measured itself.
    private func mine(_ now: Date) -> Numbers {
        Numbers(at: now, metres: recorder.distance, moving: recorder.moving(at: now), climb: recorder.climb,
                pace: recorder.paused ? nil : recorder.pace(at: now), paused: recorder.paused, resting: recorder.resting)
    }
    /// The phone's numbers while they are fresh. After that the watch's own go on from where the phone's stood, so nothing
    /// jumps when it falls silent.
    private mutating func show(_ now: Date) {
        var n = mine(now)
        if let phone, let own {
            if heard(within: Numbers.fresh, of: now) {
                n = phone; n.at = now
                if !n.paused { n.moving += max(0, now.timeIntervalSince(phone.at)) }
            } else {
                n.metres = phone.metres + max(0, n.metres - own.metres)
                n.moving = phone.moving + max(0, n.moving - own.moving)
                n.climb = phone.climb.map { $0 + max(0, (n.climb ?? 0) - (own.climb ?? 0)) } ?? n.climb
            }
        }
        if let asked { n.paused = asked; n.resting = false }
        shown = n
    }

    // MARK: The end

    /// The last moment recorded: nothing may be put before it, and the two clocks differ a little.
    private var last: Date { recorder.start + (recorder.samples.last?.at ?? 0) }

    mutating func finish(at time: Date) {
        guard !over else { return }
        let end = max(time, last)
        show(end)
        recorder.finish(at: end); over = true
    }
    /// Picked up after a crash: the time that nobody recorded counts as a pause.
    mutating func reopen(at now: Date) {
        let was = held
        recorder.reopen(at: now, stopped: max(shown.at, last))
        if was { recorder.pause(at: now) }
        show(now)
    }
    /// The outing as the watch recorded it. One still under way, as if it had ended when it was last heard of.
    var run: Run {
        var r = recorder
        if !over { r.finish(at: max(shown.at, last)) }
        let whole = what.workout?.metres ?? trip.map { $0.guide.length * 2 }
        return Run(id: what.id, start: r.start, mode: what.kind.rawValue, name: what.name, target: whole, r)
    }
    var handed: FromWrist { FromWrist(run: run, plan: what.going?.id, workout: what.workout) }
    /// Worth a workout in Health, from this watch: not a slip of the finger, and with the whole way in it.
    var counts: Bool { run.elapsed >= 60 && from.timeIntervalSince(what.start) < 60 }

    // MARK: Words

    private func said(_ cue: Cue) -> News {
        let u = what.units, whole = what.workout?.whole
        switch cue {
        case .step(let s, _, _):
            let easy = s.kind.map { $0 == .walk } ?? (s.effort == .easy || s.effort == .coolDown)
            // Start itself has just been felt.
            return News(feel: shown.moving < 5 ? nil : easy ? .easier : .harder, title: s.word(what.kind), value: s.size(u))
        case .half: return News(feel: .half, title: tr("Half way"), value: whole?.half.written(u) ?? "", note: tr("to go"))
        case .done: return News(feel: .done, title: tr("Done"), value: whole?.written(u) ?? time)
        case .soon, .unit: return News(feel: .soon)
        }
    }
    /// `took` is nil when nobody saw all of that mile.
    private func done(_ n: Int, _ took: Double?) -> News {
        let miles = what.units == .miles
        var news = News(feel: .mile, title: Cue.title(n, what.units))
        guard let took else { return news }
        if what.kind == .ride { let r = rate(took / what.units.metres); news.value = r.value; news.note = r.unit; return news }
        news.value = clock(took)
        if let mile {
            let more = Int(took.rounded()) - Int(mile.rounded())
            let gap = (more < 0 ? "−" : "+") + clock(Double(abs(more)))
            news.note = more == 0 ? miles ? tr("Same as mile \(n - 1)") : tr("Same as kilometre \(n - 1)") : miles ? tr("\(gap) vs. mile \(n - 1)") : tr("\(gap) vs. kilometre \(n - 1)")
        }
        return news
    }

    /// A ride is told by its speed, the others by their pace.
    private func rate(_ secondsPerMetre: Double?) -> WristReading {
        let u = what.units, ride = what.kind == .ride
        return WristReading(value: secondsPerMetre.map { ride ? String(format: "%.1f", locale: Tongue.locale, 3600 / ($0 * u.metres)) : u.pace($0) } ?? "–",
                       unit: ride ? (u == .miles ? tr("mph") : tr("km/h")) : "/\(u.short)")
    }
    var pace: WristReading { rate(shown.pace) }
    var average: WristReading { rate(shown.metres >= 50 ? shown.moving / shown.metres : nil) }
    var distance: WristReading { WristReading(value: what.units.distance(shown.metres), unit: what.units.short) }
    var climb: WristReading { WristReading(value: shown.climb.map { String(what.units.height($0)) } ?? "–", unit: what.units.climb) }
    /// Moving time.
    var time: String { clock(shown.moving) }
    /// The one large number, and the one beside the time: a run or a ride leads with how fast, a walk or a hike with how far.
    var first: WristReading { what.kind.paced ? pace : distance }
    var second: WristReading { what.kind.paced ? distance : pace }

    /// How much of it is done, 0 to 1, and what all of it is: "5 mi", "30 min". Nil when open.
    var aim: (part: Double, words: String)? {
        if let trip, what.going != nil { return (trip.there, Step.Length.distance(trip.guide.length).written(what.units)) }
        return coach.part.map { ($0, what.workout?.whole?.written(what.units) ?? "") }
    }
    /// "1.58" and "mi to go": to the place, then back; or what the workout asks for.
    var left: WristReading? {
        let short = what.units.short, toGo = tr("\(short) to go")
        func far(_ m: Double, _ unit: String) -> WristReading { WristReading(value: what.units.distance(max(0, m)), unit: unit) }
        if let trip, trip.back || !trip.guide.off { return trip.back ? far(trip.left, what.going == nil ? toGo : tr("\(short) back")) : far(trip.guide.length - trip.guide.along, toGo) }
        if let place = what.going?.place { return here.map { far($0.distance(to: place), tr("\(short) away")) } }
        switch what.workout?.whole {
        case .distance(let m)?: return far(m - shown.metres, toGo)
        case .time(let s)?: return WristReading(value: clock(max(0, s - shown.moving).rounded(.up)), unit: tr("to go"))
        case nil: return nil
        }
    }

    /// The step under way: "Fast", the 3rd of 6, "0:42" left, then "Easy 1 min".
    struct Stage: Equatable, Sendable {
        var word: String, left: WristReading
        var round: Int?, rounds: Int?
        var next: String?
    }
    /// Nil without steps, and once they are done.
    var stage: Stage? {
        coach.now.map { now in
            let u = what.units, left = now.step.length.timed ? WristReading(value: clock(now.left.rounded(.up))) : WristReading(value: u.distance(now.left), unit: u.short)
            return Stage(word: now.step.word(what.kind), left: left, round: coach.round?.0, rounds: coach.round?.1, next: coach.next.map { "\($0.word(what.kind)) \($0.size(u))" })
        }
    }

    // MARK: The map

    var here: Point? { recorder.samples.last { $0.point != nil }?.point }
    /// The way walked, thinned for a small screen.
    var walked: [Point] {
        let all = recorder.samples.compactMap(\.point), most = 240
        return all.count <= most ? all : (0..<most).map { all[$0 * (all.count - 1) / (most - 1)] }
    }
    /// The planned way from where the person is on it to its end: the place, or the start again.
    var ahead: [Point] {
        guard let guide = trip?.guide else { return [] }
        let points = guide.route.points
        var sum = 0.0
        for i in points.indices.dropLast() {
            sum += points[i].distance(to: points[i + 1])
            if sum > guide.along { return Array(points[(i + 1)...]) }
        }
        return []
    }
}

/// The five zones of the heart rate, for one person, the same on the phone and on the wrist. None without an age: a guessed
/// zone would be worse than no zone.
struct HeartZones: Equatable, Sendable {
    /// Where each begins, in beats per minute: what `Run.zones` takes.
    let starts: [Double]

    /// The fastest a heart of this age beats (Tanaka 2001: 208 - 0.7 x age), in steps from half of it upwards. With a resting
    /// heart rate the steps are taken from the room between the two, as Apple Watch does.
    init?(age: Int?, resting: Double? = nil) {
        guard let age, (5...110).contains(age) else { return nil }
        let most = 208 - 0.7 * Double(age), least = resting.map { min(max($0, 30), 100) } ?? 0
        starts = [0.5, 0.6, 0.7, 0.8, 0.9].map { (least + (most - least) * $0).rounded() }
    }
    /// As the phone worked them out.
    init?(_ starts: [Double]?) { guard let starts, starts.count == 5 else { return nil }; self.starts = starts }
    /// 1 to 5. Nil below the first.
    func zone(_ rate: Double) -> Int? { starts.lastIndex { $0 <= rate }.map { $0 + 1 } }
}

extension Briefing {
    /// An outing begun on the wrist.
    init(_ kind: OutingKind, going: Going? = nil, workout: Workout? = nil, _ shelf: Shelf, at start: Date) {
        self.init(id: UUID(), kind: kind, name: going?.name ?? workout?.name ?? Workout.name(kind, at: start, calendar: .current), start: start,
                  units: shelf.units, autoPause: shelf.autoPause, going: going, workout: workout)
    }
}

extension Shelf {
    /// The next plan, until three hours after its time: some start late, and the phone may not have been near since.
    func plan(at now: Date) -> Going? { going.flatMap { now < $0.date + 3 * 3600 ? $0 : nil } }
    /// What can be started from here. Never nothing.
    var choices: [Workout] { workouts.isEmpty ? [.run, .ride, .walk, .hike].map { Workout(kind: $0) } : workouts }
}
