import CoreLocation
import CoreMotion
import Observation
import UserNotifications

/// A run in progress: the real one from the phone's sensors, or the Demo replayed from run.json.
@MainActor @Observable final class LiveRun: NSObject, CLLocationManagerDelegate, Identifiable {
    let id: UUID, plan: Plan?, kind: OutingKind, name: String, target: Double, start: Date
    private(set) var units: Units
    /// What someone set out to do with no place chosen. Nil on the way to a planned place.
    let workout: Workout?
    /// Follows the workout: which step it is in, what is left of it, and what has just happened.
    private(set) var coach: Coach?
    private(set) var trip: RoundTrip?
    private(set) var recorder: Recorder
    private(set) var now = Clock.now
    private(set) var accuracy: Double?
    /// Back at the start after the place, a workout done, or a Demo at its end.
    private(set) var complete = false
    let demo: DemoFile?
    static let demoSpeed = 20.0

    /// Its own, or the one that runs since the count of three. Set before `begin`.
    @ObservationIgnored var location = CLLocationManager()
    /// Made only for a real run: making them is enough for iOS to ask about Motion.
    @ObservationIgnored private lazy var altimeter = CMAltimeter()
    @ObservationIgnored private lazy var pedometer = CMPedometer()
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var heardAt = Date.distantPast
    @ObservationIgnored private var steppedAt = Date.distantPast
    /// When a heart rate last came in, by the phone's clock.
    @ObservationIgnored private(set) var beatAt = Date.distantPast
    /// The phone's GPS and the watch's: which of them draws.
    @ObservationIgnored private var best = BestFix()
    /// When the watch last said its steps: its own arm counts them better than a pocket.
    @ObservationIgnored private var armAt = Date.distantPast
    /// A watch has recorded along. It then puts the outing in Health.
    private(set) var onWatch: Bool
    /// The watch was not heard for a while, or the app was closed meanwhile: it may have more of the way than the phone.
    @ObservationIgnored private(set) var apart = false
    @ObservationIgnored private var feltAt = Date.now
    /// The watch is there now: it is felt and shown on the wrist, and no message is needed for it.
    @ObservationIgnored var joined: () -> Bool = { false }
    /// Something happened that the watch cannot know by itself.
    @ObservationIgnored var nudge: (Nudge) -> Void = { _ in }
    /// The last good reading of the GPS, by its own time, and the moving seconds then.
    @ObservationIgnored private var fixed: Date?
    private(set) var lastHeard = 0.0
    /// There were readings and now there are none. While paused the GPS is asked for less, so silence means nothing then.
    private(set) var lost = false
    static let lostAfter = 20.0
    /// The setting: pause by itself while standing still. On unless turned off.
    static var autoPause: Bool { UserDefaults.standard.object(forKey: "autoPause") as? Bool ?? true }
    @ObservationIgnored private var warned: Double?
    @ObservationIgnored private var demoTime = 0.0
    /// Says a line aloud, when the setting is on.
    @ObservationIgnored var say: (String) -> Void = { Voice.shared.say($0) }
    /// Called at least every 30 seconds and at every pause, to put the outing on disk.
    @ObservationIgnored var checkpoint: () -> Void = {}
    /// Called at every tick, reading and pause, for what is shown outside the app.
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private var checkpointed: Date
    static let checkpointEvery = 20.0
    private(set) var demoRun: Run?

    /// Made at Start, never before: its clock runs from the moment it exists.
    init(plan: Plan? = nil, kind: OutingKind = .hike, name: String, target: Double, route: Route?, units: Units, demo: DemoFile? = nil) {
        id = UUID(); start = Clock.now; checkpointed = start
        self.plan = plan; self.kind = kind; self.name = name; self.target = target; self.units = units; self.demo = demo; workout = nil; onWatch = false
        trip = route.map(RoundTrip.init(to:))
        recorder = Recorder(start: start, kind: kind)
        super.init()
        recorder.autoPause = Self.autoPause
        demoRun = demo?.run
    }
    /// A workout from where the person stands. A loop starts and ends here, so it is a way home from its first step.
    init(_ w: Workout, units: Units) {
        id = UUID(); start = Clock.now; checkpointed = start
        plan = nil; workout = w; kind = w.kind; name = w.name ?? Workout.name(w.kind, at: start, calendar: .current); target = w.metres ?? 0
        self.units = units; demo = nil; onWatch = false
        coach = Coach(w, units: units); trip = w.loop.map(RoundTrip.init(home:))
        recorder = Recorder(start: start, kind: w.kind)
        super.init()
        // A timed step goes on while someone catches their breath: standing still must not stop its clock.
        recorder.autoPause = Self.autoPause && w.steps.isEmpty
    }

    /// The same outing, picked up again: the time the app was closed counts as a pause. Not reopened, it stands paused
    /// where it was saved, as the card shows it while nothing records it.
    init(_ u: Unfinished, units: Units, reopen: Bool = true) {
        id = u.id; plan = u.plan; workout = u.workout; coach = u.coach; kind = u.kind; name = u.name; target = u.target ?? 0
        self.units = units; start = u.recorder.start; demo = nil; checkpointed = start
        trip = u.trip; recorder = u.recorder; onWatch = u.onWatch == true
        apart = u.onWatch == true
        super.init()
        if reopen { recorder.reopen(at: Clock.now, stopped: u.saved) } else { recorder.pause(at: u.saved); now = u.saved }
        recount()
    }
    /// Miles or kilometres were chosen on the way: the numbers change at once, and what is said next is the next whole one.
    func measure(in new: Units) {
        guard new != units else { return }
        units = new; recount(); changed()
    }
    private func recount() { let run = run; coach?.count(in: units) { run.time(at: $0) } }
    /// What goes on disk while recording. A Demo is nobody's outing.
    var unfinished: Unfinished? { demo == nil ? Unfinished(id: id, plan: plan, kind: kind, recorder: recorder, trip: trip, saved: now, workout: workout, coach: coach, onWatch: onWatch) : nil }

    func begin(health: any HealthLog) {
        if demo == nil {
            location.delegate = self
            location.desiredAccuracy = kCLLocationAccuracyBest
            location.activityType = .fitness
            location.pausesLocationUpdatesAutomatically = false
            listen()
            // Motion was asked before the start; without it there are no steps and the GPS measures the climb.
            let motion = CMPedometer.authorizationStatus() == .authorized
            if motion, CMAltimeter.isRelativeAltitudeAvailable() {
                altimeter.startRelativeAltitudeUpdates(to: .main) { @Sendable [weak self] data, _ in
                    guard let h = data?.relativeAltitude.doubleValue else { return }
                    Task { @MainActor in self?.recorder.rise(to: h, by: .barometer, at: .now) }
                }
            }
            if motion, CMPedometer.isStepCountingAvailable() {
                pedometer.startUpdates(from: start) { @Sendable [weak self] data, _ in
                    let steps = data?.currentCadence.map { $0.doubleValue * 60 }, metres = data?.distance?.doubleValue
                    Task { @MainActor in self?.stepped(steps, metres) }
                }
            }
            tasks.append(Task { [weak self] in
                for await (beats, at) in health.heartRate(from: .now) {
                    guard let self else { return }
                    self.beat(beats, at: at)
                }
            })
        }
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(self?.demo == nil ? 1 : 0.1))
                guard let self else { return }
                self.tick()
            }
        })
    }

    private func stepped(_ cadence: Double?, _ metres: Double?) {
        // Pedalling is no walking.
        if let metres, kind != .ride { recorder.stepped(metres) }
        if Date.now.timeIntervalSince(armAt) > 10 { recorder.cadence = cadence; steppedAt = .now }
    }
    /// The same beat can come twice, from the watch at once and through Health later: only a newer one counts.
    private func beat(_ rate: Double, at time: Date) {
        guard time > heardAt else { return }
        recorder.heart = rate; heardAt = time; beatAt = .now
    }
    /// Cursive is open on the watch: from now on it may record, whether it is heard or not.
    func along() { stray(); onWatch = true; feltAt = .now }
    private func stray() { if onWatch, abs(Date.now.timeIntervalSince(feltAt)) > 60 { apart = true } }
    /// What the watch has felt.
    func feel(_ s: Senses) {
        guard demo == nil else { return }
        along()
        if let rate = s.heart, let at = s.heartAt { beat(rate, at: at) }
        if let steps = s.cadence { recorder.cadence = steps; steppedAt = .now; armAt = .now }
        if let energy = s.energy { recorder.energy = max(energy, recorder.energy ?? 0) }
        for fix in s.fixes { draw(fix, from: .wrist) }
        tune()
    }

    /// Starts the GPS when it is allowed, and again when it is allowed later.
    private func listen() { Self.start(location) }
    /// A GPS that runs before there is an outing to hear it.
    static func gps() -> CLLocationManager {
        let gps = CLLocationManager()
        gps.desiredAccuracy = kCLLocationAccuracyBest; gps.activityType = .fitness; gps.pausesLocationUpdatesAutomatically = false
        start(gps)
        return gps
    }
    private static func start(_ location: CLLocationManager) {
        #if DEBUG
        if OutingFixture.name != nil { return }   // the made-up walk does not hear where the phone really is
        #endif
        guard [.authorizedWhenInUse, .authorizedAlways].contains(location.authorizationStatus) else { return }
        location.allowsBackgroundLocationUpdates = true   // keeps recording with the screen off
        location.showsBackgroundLocationIndicator = true
        location.startUpdatingLocation()
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { MainActor.assumeIsolated { listen() } }

    func tick(at time: Date = Clock.now) {
        let before = now
        now = time
        if demo != nil {
            if !demoPaused { demoTime = min(demoRun!.seconds, demoTime + now.timeIntervalSince(before) * Self.demoSpeed) }
        } else {
            // An old reading is not your heart rate now.
            if now.timeIntervalSince(heardAt) > 60 { recorder.heart = nil }
            // The pedometer goes quiet when the steps stop.
            if now.timeIntervalSince(steppedAt) > 10 { recorder.cadence = nil }
            recorder.tick(at: now)
            lost = !paused && fixed.map { now.timeIntervalSince($0) > Self.lostAfter } == true
        }
        let cues = paused || demo != nil ? [] : coach?.update(seconds: seconds, metres: distance) ?? []
        // After the coach, so what it has just said is not said again by a recording taken up from the disk.
        if demo == nil, now.timeIntervalSince(checkpointed) >= Self.checkpointEvery { checkpointed = now; checkpoint() }
        announce(cues)
        changed()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { take(locations) }
    }
    func take(_ locations: [CLLocation]) {
        for l in locations {
            accuracy = l.horizontalAccuracy
            let motion = Fix.Motion(speed: l.speed, course: l.course, speedAccuracy: l.speedAccuracy, courseAccuracy: l.courseAccuracy)
            if l.verticalAccuracy > 0, l.verticalAccuracy <= 10 { recorder.rise(to: l.altitude, by: .gps, at: l.timestamp) }
            draw(Fix(time: l.timestamp, point: Point(l.coordinate), accuracy: l.horizontalAccuracy, motion: motion), from: .phone)
        }
        tune()
    }
    private func draw(_ reading: Fix, from side: BestFix.Side) {
        for fix in best.take(reading, from: side) {
            recorder.add(fix)
            guard fix.accuracy >= 0, fix.accuracy <= Recorder.worstAccuracy else { continue }
            fixed = max(fixed ?? fix.time, fix.time); lastHeard = recorder.moving(at: max(fix.time, start)); lost = false
            if !paused { trip?.update(fix.point) }
        }
    }
    /// Asks the GPS for less while paused. It never stops, and it is never given a distance filter: either can let iOS
    /// suspend the app in the background (developer.apple.com/forums/thread/726945), and a long pause would end it.
    private func tune() {
        let need = !recorder.paused || recorder.leaving != nil ? kCLLocationAccuracyBest : recorder.resting ? kCLLocationAccuracyNearestTenMeters : kCLLocationAccuracyHundredMeters
        if location.desiredAccuracy != need { location.desiredAccuracy = need }
    }
    /// What the GPS is asked for now, in metres, and how far the phone must move before it reports.
    var asked: Double { location.desiredAccuracy }
    var filter: Double { location.distanceFilter }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    // MARK: Pause, home, finish

    private var demoPaused = false
    var paused: Bool { demo == nil ? recorder.paused : demoPaused }
    /// Paused because the person stands still; it goes on by itself.
    var resting: Bool { demo == nil && recorder.resting }
    func toggle(at time: Date = Clock.now) { hold(!paused, at: time) }
    /// Paused by hand, not because the person stands still.
    var held: Bool { demo == nil ? recorder.paused && !recorder.resting : demoPaused }
    /// A moment the watch tells. Its clock differs a little, and nothing goes back before the last sample.
    func heard(_ time: Date) -> Date { max(min(time, Clock.now), start + (recorder.samples.last?.at ?? 0)) }
    func hold(_ on: Bool, at time: Date) {
        now = time
        if demo != nil { demoPaused = on } else if on { recorder.pause(at: now) } else { recorder.resume(at: now) }
        // The wait for a reading starts again: there may have been none in a long pause.
        if fixed != nil { fixed = now }
        lost = false
        if demo == nil { tune() }
        if paused { Voice.shared.hush() }
        checkpoint(); changed()
    }

    /// Swaps the route for the way back to where you started.
    func goHome() async -> Bool {
        guard demo == nil, let first = recorder.samples.first(where: { $0.point != nil })?.point, let here = recorder.samples.last(where: { $0.point != nil })?.point,
              let way = await Routes.join([here, first]) else { return false }
        trip = RoundTrip(home: way); warned = nil
        return true
    }

    /// Stops every sensor and returns what was recorded.
    func finish(at time: Date = Clock.now) -> Run {
        now = time
        stray()
        if demo == nil { recorder.finish(at: now) }
        tasks.forEach { $0.cancel() }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.cue])
        Voice.shared.hush()
        location.stopUpdatingLocation()
        if demo == nil, CMPedometer.authorizationStatus() == .authorized { altimeter.stopRelativeAltitudeUpdates(); pedometer.stopUpdates() }
        return demoRun ?? run
    }
    /// What is recorded so far.
    var run: Run { Run(id: id, start: start, mode: kind.rawValue, name: name, target: target > 0 ? target : nil, recorder) }

    // MARK: What the screen shows

    private var demoIndex: Int { demoRun!.samples.lastIndex { $0.t <= demoTime + 0.01 } ?? 0 }
    var current: Sample { demo == nil ? recorder.samples.last! : demoRun!.samples[demoIndex] }
    /// Moving seconds: pauses are left out.
    var seconds: Double { demo == nil ? recorder.moving(at: now) : demoTime }
    /// The moving time the app and the card show. While the GPS is lost both stand at the last reading and say so; when
    /// readings come back the gap is counted once, by the recorder's own rule.
    var shownSeconds: Double { lost ? lastHeard : seconds }
    /// Seconds since Start, pauses included.
    var elapsed: Double { demo == nil ? recorder.elapsed(at: now) : demoTime }
    var distance: Double { current.d }
    /// Metres until you are back at the start, or until the distance of the workout. Nil without either: then nobody knows.
    var left: Double? { demo == nil ? trip?.left ?? workout?.metres.map { max(0, $0 - distance) } : max(0, target - distance) }
    /// Moving seconds until the time someone set out for is up. Nil without one.
    var timeLeft: Double? { workout?.seconds.map { max(0, $0 - seconds) } }
    /// Where it goes: the planned place, or for a workout with none the first reading of the GPS.
    var place: Point? { plan.map { Point(lat: $0.lat, lon: $0.lon) } ?? workout?.loop?.points.first ?? recorder.samples.first { $0.point != nil }?.point }
    /// The way it should take, when there is one: the walk to the place, or the loop.
    var planned: [Point] { plan?.walk.points ?? workout?.loop?.points ?? [] }

    /// The step of the workout under way, as the screen and the card say it. Nil without steps and once they are done.
    struct StepNow: Equatable {
        /// "Fast · 3 of 6", or "Warm up".
        var words: String
        /// What is left of it: "0:42" or "0.25 mi". `seconds` for a timed one.
        var left: String, seconds: Double?
        /// 0 to 1 of the step.
        var part: Double
        /// The one after it: "Easy for 1 min". Nil on the last.
        var next: String?
    }
    var step: StepNow? {
        guard let coach, let now = coach.now else { return nil }
        let word = now.step.word(kind), round = coach.round.map { " · " + tr("\($0.0) of \($0.1)") } ?? ""
        let next = coach.next.map { $0.line(kind, units) }
        switch now.step.length {
        case .time(let all): return StepNow(words: word + round, left: clock(now.left.rounded(.up)), seconds: now.left, part: all > 0 ? 1 - now.left / all : 1, next: next)
        case .distance(let all): return StepNow(words: word + round, left: "\(units.distance(now.left)) \(units.short)", seconds: nil, part: all > 0 ? 1 - now.left / all : 1, next: next)
        }
    }
    /// What lies ahead: along the planned way, or as the crow flies when there is none.
    enum Ahead: Equatable { case place(Double), back(Double), away(Double), here }
    var ahead: Ahead? {
        guard demo == nil, let plan else { return nil }
        let place = Point(lat: plan.lat, lon: plan.lon), here = recorder.samples.last { $0.point != nil }?.point
        if let here, here.distance(to: place) < 60 { return .here }
        if let trip { return trip.back ? .back(trip.left) : trip.guide.off ? here.map { .away($0.distance(to: place)) } : .place(max(0, trip.guide.length - trip.guide.along)) }
        return here.map { .away($0.distance(to: place)) }
    }
    /// When this pause began.
    var pausedAt: Date? {
        guard paused, let last = recorder.samples.last, let from = recorder.samples.first(where: { $0.t >= last.t - 0.01 }) else { return nil }
        return start + (from.at ?? from.t)
    }
    /// Seconds per metre right now.
    var pace: Double? {
        if let demo { return demoIndex == 0 ? nil : demo.samples[demoIndex][1] / 1609.344 }
        return paused ? nil : recorder.pace(at: now)
    }
    var averagePace: Double? { distance >= 50 ? seconds / distance : nil }
    var finishTime: Date? {
        if let demo { return Calendar.current.startOfDay(for: now) + Double(demo.startMinutes) * 60 + demoRun!.seconds }
        return averagePace.flatMap { pace in left.map { now + $0 * pace } }
    }
    var next: (turn: Turn, metres: Double)? {
        if let demo {
            // The file holds one turn, written for its sample at 1.42 miles.
            let at = Double(demo.liveSample) * demo.milesPerSample * 1609.344 + demo.turn.feet * 0.3048
            return at > distance ? (Turn(along: at, way: demo.turn.direction == "Right" ? .right : .left, road: demo.turn.road), at - distance) : nil
        }
        return trip?.guide.off == true ? nil : trip?.guide.next
    }

    func value(_ m: Metric) -> (String?, String) {
        let u = units
        switch m {
        case .distance: return (hasDistance ? u.distance(distance) : nil, hasDistance ? tr("Distance") + " · " + u.short : tr("No GPS yet"))
        case .pace: return (pace.map(u.pace), tr("Pace") + " · /" + u.short)
        case .time: return (clock(shownSeconds), lost ? tr("Time at last GPS") : tr("Time"))
        case .heart:
            let h = demo == nil ? recorder.heart : current.heart
            return (h.map { String(Int($0.rounded())) }, h == nil ? tr("No heart rate yet") : tr("Heart rate") + " · " + tr("bpm"))
        case .climb:
            let c = demo == nil ? recorder.climb : current.climb
            return (c.map { String(Measuring.heights.height($0)) }, c == nil ? tr("No climb yet") : tr("Climb") + " · " + Measuring.heights.climb)
        case .remaining: return (left.map { u.distance($0) }, left == nil ? tr("No route") : tr("Remaining") + " · " + u.short)
        case .cadence:
            let c = demo == nil ? recorder.cadence : current.cadence
            return (c.map { String(Int($0.rounded())) }, c == nil ? tr("No cadence yet") : tr("Cadence") + " · " + tr("steps/min"))
        case .averagePace: return (averagePace.map(u.pace), tr("Average") + " · /" + u.short)
        case .lastSplit:
            let run = Run(start: start, name: "", samples: soFar), n = Double(Int(run.metres / u.metres))
            let whole = n < 1 ? nil : run.time(at: n * u.metres) - run.time(at: (n - 1) * u.metres)
            return (whole.map(clock), whole == nil ? tr("No split yet") : u == .miles ? tr("Last mile") : tr("Last kilometre"))
        case .gps:
            if demo != nil { return ("\(Int(Self.demoSpeed))×", tr("Demo speed")) }
            return (accuracy.map { "±\(u.height($0))" }, accuracy == nil ? tr("No GPS yet") : tr("GPS") + " · " + u.climb)
        case .sleep, .resting, .week: return (nil, "")
        }
    }
    private var hasDistance: Bool { demo != nil || accuracy != nil || distance > 0 }
    private var soFar: [Sample] { demo == nil ? recorder.samples : Array(demoRun!.samples[...demoIndex]) }

    /// Heights for the hills. Ahead of you is level on a real run, because the phone does not know it.
    var terrain: Terrain {
        if let demo { return Terrain(heights: demo.samples.map { $0[0] }, at: demoIndex) }
        let total = max(target, distance, 1), n = 150, s = recorder.levelled.samples
        var i = 0, heights: [Double] = []
        for k in 0...n {
            let d = total * Double(k) / Double(n)
            while i < s.count - 1, s[i].d < d { i += 1 }
            heights.append((s[i].height ?? 0) / 0.3048)
        }
        return Terrain(heights: heights, at: Int((distance / total * Double(n)).rounded()))
    }

    /// The facts the assistant may use. Every number it says has to be in here.
    var facts: String {
        ([.distance, .remaining, .pace, .averagePace, .time, .heart, .climb, .cadence] as [Metric]).map { m in
            let (v, label) = value(m)
            return v.map { "\(label): \($0)" } ?? label
        }.joined(separator: "\n") + (target > 0 ? "\n" + tr("Target: \(units.distance(target)) \(units.short)") : "")
    }
    var summary: String {
        guard distance >= 50 else { return tr("You have only just started.") }
        let far = units.distance(distance, 1), time = clock(seconds), s: String
        if let p = averagePace.map(units.pace) { s = units == .miles ? tr("\(far) miles in \(time), averaging \(p).") : tr("\(far) kilometres in \(time), averaging \(p).") }
        else { s = units == .miles ? tr("\(far) miles in \(time).") : tr("\(far) kilometres in \(time).") }
        return left.map { $0 > 0 ? s + " " + tr("\(units.distance($0, 1)) to go.") : s } ?? s
    }

    // MARK: Turns, steps, miles and the finish, spoken and as notifications

    /// The workout is done: its loop is walked, or on no loop its distance, its time or its last step is.
    private var done: Bool {
        if demo != nil { return left == 0 }
        guard workout != nil else { return trip?.done == true }
        if let trip, !trip.guide.off { return trip.done }
        return coach?.done == true
    }

    private func announce(_ cues: [Cue] = []) {
        guard !paused else { return }
        if let n = next, n.metres < 60, warned != n.turn.along {
            warned = n.turn.along
            tell { (Turn.words(n.turn.way, in: units.height(n.metres), units), n.turn.road) }
            nudge(.turn(n.turn.way, metres: n.metres, road: n.turn.road))
        }
        // After a long silence several can come at once: only the last step and the last mile are still news.
        let last = cues.last { if case .step = $0 { true } else { false } }, mile = cues.last { if case .unit = $0 { true } else { false } }
        if let workout {
            for c in cues {
                switch c {
                case .step: if c != last { continue }
                case .unit: if c != mile { continue }
                case .soon: Haptics.play(.tick); continue
                case .done: if trip?.guide.off == false { continue }   // on a loop, home is the end
                case .half: break
                }
                if let words = c.written(workout, units: units) { tell(words, spoken: Tongue.aloud { c.spoken(workout, units: units) ?? "" }) }
                if case .step = c { Haptics.play(.thud) }
            }
        }
        if !complete, done {
            complete = true
            // A workout without a loop has just been told by its own last cue.
            if workout == nil || trip?.done == true {
                tell {
                    let far = units.distance(distance, 1)
                    return (units == .miles ? tr("\(far) miles") : tr("\(far) kilometres"),
                            demo == nil ? tr("You are back where you started.") + " " + tr("Finish when you like.") : tr("That is your run.") + " " + tr("Keep going, or finish when you like."))
                }
                nudge(.home)
            }
        }
    }
    /// Made twice: to be read in the language of the app, to be heard in one the phone has a voice for.
    private func tell(_ words: () -> (title: String, body: String)) { tell(words(), spoken: Tongue.aloud { let w = words(); return "\(w.title). \(w.body)" }) }
    /// The one name of all cues: a new one takes the place of the last, so they do not pile up on the Lock Screen.
    private static let cue = "cue"
    private func tell(_ words: (title: String, body: String), spoken: String) {
        say(spoken)
        guard demo == nil, !joined() else { return }
        let c = UNMutableNotificationContent()
        c.title = words.title; c.body = words.body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.cue, content: c, trigger: nil))
    }
}
