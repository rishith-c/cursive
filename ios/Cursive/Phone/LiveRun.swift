import CoreLocation
import CoreMotion
import Observation
import UserNotifications

/// A run in progress: the real one from the phone's sensors, or the Demo replayed from run.json.
@MainActor @Observable final class LiveRun: NSObject, CLLocationManagerDelegate {
    let id: UUID, plan: Plan?, kind: OutingKind, name: String, target: Double, units: Units, start: Date
    private(set) var trip: RoundTrip?
    private(set) var recorder: Recorder
    private(set) var now = Clock.now
    private(set) var accuracy: Double?
    /// Back at the start after the place, or a Demo at its end.
    private(set) var complete = false
    let demo: DemoFile?
    static let demoSpeed = 20.0

    @ObservationIgnored private let location = CLLocationManager()
    /// Made only for a real run: making them is enough for iOS to ask about Motion.
    @ObservationIgnored private lazy var altimeter = CMAltimeter()
    @ObservationIgnored private lazy var pedometer = CMPedometer()
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var heardAt = Date.distantPast
    @ObservationIgnored private var steppedAt = Date.distantPast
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
    @ObservationIgnored var say: (String) -> Void = { _ in }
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
        self.plan = plan; self.kind = kind; self.name = name; self.target = target; self.units = units; self.demo = demo
        trip = route.map(RoundTrip.init(to:))
        recorder = Recorder(start: start, kind: kind)
        super.init()
        recorder.autoPause = Self.autoPause
        demoRun = demo?.run
    }

    /// The same outing, picked up again: the time the app was closed counts as a pause. Not reopened, it stands paused
    /// where it was saved, as the card shows it while nothing records it.
    init(_ u: Unfinished, units: Units, reopen: Bool = true) {
        id = u.id; plan = u.plan; kind = u.kind; name = u.plan.placeName; target = (u.plan.walkMetres ?? 0) * 2
        self.units = units; start = u.recorder.start; demo = nil; checkpointed = start
        trip = u.trip; recorder = u.recorder
        super.init()
        if reopen { recorder.reopen(at: Clock.now, stopped: u.saved) } else { recorder.pause(at: u.saved); now = u.saved }
    }
    /// What goes on disk while recording.
    var unfinished: Unfinished? { plan.map { Unfinished(id: id, plan: $0, kind: kind, recorder: recorder, trip: trip, saved: now) } }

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
                    Task { @MainActor in self?.recorder.rise(to: h, by: .barometer) }
                }
            }
            if motion, CMPedometer.isCadenceAvailable() {
                pedometer.startUpdates(from: start) { @Sendable [weak self] data, _ in
                    let steps = data?.currentCadence.map { $0.doubleValue * 60 }
                    Task { @MainActor in self?.recorder.cadence = steps; self?.steppedAt = .now }
                }
            }
            tasks.append(Task { [weak self] in
                for await (beats, at) in health.heartRate(from: .now) {
                    guard let self else { return }
                    self.recorder.heart = beats; self.heardAt = at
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

    /// Starts the GPS when it is allowed, and again when it is allowed later.
    private func listen() {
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
            if now.timeIntervalSince(checkpointed) >= Self.checkpointEvery { checkpointed = now; checkpoint() }
        }
        announce()
        changed()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { take(locations) }
    }
    func take(_ locations: [CLLocation]) {
        for l in locations {
            accuracy = l.horizontalAccuracy
            let fix = Fix(time: l.timestamp, point: Point(l.coordinate), accuracy: l.horizontalAccuracy)
            if l.verticalAccuracy > 0, l.verticalAccuracy <= 10 { recorder.rise(to: l.altitude, by: .gps) }
            recorder.add(fix)
            guard l.horizontalAccuracy >= 0, l.horizontalAccuracy <= Recorder.worstAccuracy else { continue }
            fixed = max(fixed ?? l.timestamp, l.timestamp); lastHeard = recorder.moving(at: max(l.timestamp, start)); lost = false
            if !paused { trip?.update(fix.point) }
        }
        tune()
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
    func toggle(at time: Date = Clock.now) {
        now = time
        if demo != nil { demoPaused.toggle() } else if paused { recorder.resume(at: now) } else { recorder.pause(at: now) }
        // The wait for a reading starts again: there may have been none in a long pause.
        if fixed != nil { fixed = now }
        lost = false
        if demo == nil { tune() }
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
        if demo == nil { recorder.finish(at: now) }
        tasks.forEach { $0.cancel() }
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
    /// Metres until you are back at the start. Nil without a route: then nobody knows.
    var left: Double? { demo == nil ? trip?.left : max(0, target - distance) }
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
        case .distance: return (hasDistance ? u.distance(distance) : nil, hasDistance ? "Distance · \(u.short)" : "No GPS yet")
        case .pace: return (pace.map(u.pace), "Pace · /\(u.short)")
        case .time: return (clock(shownSeconds), lost ? "Time at last GPS" : "Time")
        case .heart:
            let h = demo == nil ? recorder.heart : current.heart
            return (h.map { String(Int($0.rounded())) }, h == nil ? "No heart rate yet" : "Heart rate · bpm")
        case .climb:
            let c = demo == nil ? recorder.climb : current.climb
            return (c.map { String(u.height($0)) }, c == nil ? "No climb yet" : "Climb · \(u.climb)")
        case .remaining: return (left.map { u.distance($0) }, left == nil ? "No route" : "Remaining · \(u.short)")
        case .cadence:
            let c = demo == nil ? recorder.cadence : current.cadence
            return (c.map { String(Int($0.rounded())) }, c == nil ? "No cadence yet" : "Cadence · steps/min")
        case .averagePace: return (averagePace.map(u.pace), "Average · /\(u.short)")
        case .lastSplit:
            let run = Run(start: start, name: "", samples: soFar), n = Double(Int(run.metres / u.metres))
            let whole = n < 1 ? nil : run.time(at: n * u.metres) - run.time(at: (n - 1) * u.metres)
            return (whole.map(clock), whole == nil ? "No split yet" : "Last \(u == .miles ? "mile" : "kilometre")")
        case .gps:
            if demo != nil { return ("\(Int(Self.demoSpeed))×", "Demo speed") }
            return (accuracy.map { "±\(u.height($0))" }, accuracy == nil ? "No GPS yet" : "GPS · \(u.climb)")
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
        }.joined(separator: "\n") + (target > 0 ? "\nTarget: \(units.distance(target)) \(units.short)" : "")
    }
    var summary: String {
        guard distance >= 50 else { return "You have only just started." }
        var s = "\(units.distance(distance, 1)) \(units.long) in \(clock(seconds))"
        if let p = averagePace { s += ", averaging \(units.pace(p))" }
        return s + (left.map { $0 > 0 ? ". \(units.distance($0, 1)) to go." : "." } ?? ".")
    }

    // MARK: Turns and the finish, spoken and as notifications

    private func announce() {
        guard !paused else { return }
        if let n = next, n.metres < 60, warned != n.turn.along {
            warned = n.turn.along
            let way = n.turn.way == .left ? "Left" : n.turn.way == .right ? "Right" : "Straight on"
            tell("\(way) in \(units.height(n.metres)) \(units == .miles ? "feet" : "metres")", n.turn.road)
        }
        if !complete, demo == nil ? trip?.done == true : left == 0 {
            complete = true
            tell("\(units.distance(distance, 1)) \(units.long)", demo == nil ? "You are back where you started. Finish when you like." : "That is your run. Keep going, or finish when you like.")
        }
    }
    private func tell(_ title: String, _ body: String) {
        say("\(title). \(body)")
        guard demo == nil else { return }
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}
