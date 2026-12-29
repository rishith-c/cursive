import CoreLocation
import CoreMotion
import HealthKit
import Observation
import WatchKit

/// The outing on the wrist: its sensors, its workout session, what it says to the phone and what it feels like. What it has
/// recorded, and every number and word for the screens, is in `outing`; the screens decide nothing.
///
/// Begun here, the watch records alone, with the phone near or at home. Begun on the phone, the phone wakes this app: the
/// session starts at once, and the phone says through it what it has begun.
@MainActor @Observable final class WristRun: NSObject {
    enum State: Equatable, Sendable { case ready, starting, live, paused, finishing, finished }

    /// The outing under way, or the one just finished.
    private(set) var outing: WristOuting?
    /// What went wrong, in plain words: shown until it is put to nil.
    var problem: String?
    /// What has just happened: on the screen for two seconds.
    private(set) var news: News?
    /// Kilocalories burnt by moving, from Start until now.
    private(set) var energy: Double?
    /// The average of the one just finished.
    private(set) var heartThen: Double?
    /// The one just finished is in Health.
    private(set) var inHealth = false
    /// The numbers for a wrist that is down: renewed every ten seconds, so the screen rests in between.
    private(set) var glance: Glance?
    struct Glance: Equatable, Sendable { var kind: OutingKind, first: WristReading, second: WristReading, paused: Bool }

    var state: State { step == .live && outing?.shown.paused == true ? .paused : step }
    var heart: Int? { outing?.recorder.heart.map { Int($0.rounded()) } }
    /// 1 to 5. Nil when the heart, or the person's age, is not known.
    var zone: Int? { outing?.recorder.heart.flatMap { (HeartZones(shelves.shelf.zones) ?? HeartZones(age: age))?.zone($0) } }

    let shelves: ShelfStore
    /// `state` without the pause: this one does not change every second.
    private(set) var step = State.ready
    private var age: Int?
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private let location = CLLocationManager()
    @ObservationIgnored private lazy var altimeter = CMAltimeter()
    @ObservationIgnored private lazy var pedometer = CMPedometer()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var starting: Task<Void, Never>?
    @ObservationIgnored private var clock: Task<Void, Never>?
    /// The outing before is being put into Health, or picked up after a crash. The next one waits for it: there is one session at a time.
    @ObservationIgnored private var closing: Task<Void, Never>?
    /// The phone has this outing.
    @ObservationIgnored private var kept = false
    /// The watch has all of it, from the phone's Start to its Finish: only then may it be the one that stands in Health.
    @ObservationIgnored private var whole = true
    /// Woken by the phone, which has yet to say for what.
    @ObservationIgnored private var joining = false
    /// The phone never said: the outing under way has an id made up here.
    @ObservationIgnored private var guessed = false
    /// What the phone has begun, as it came the slow way.
    @ObservationIgnored private var told: Briefing?
    /// Not yet looked whether an outing was cut short. What the phone says until then waits in `early`.
    @ObservationIgnored private var waking = true
    @ObservationIgnored private var early: [(Talk, UUID?)] = []
    /// When pause was last pressed, here or there: a word from before that comes too late.
    @ObservationIgnored private var turnedAt = Date.distantPast
    @ObservationIgnored private var beat = 0
    @ObservationIgnored private var fixes: [Fix] = []
    @ObservationIgnored private var heardAt = Date.distantPast
    @ObservationIgnored private var steppedAt = Date.distantPast
    @ObservationIgnored private var linkedAt = Date.distantPast
    @ObservationIgnored private var newsAt = Date.distantPast

    init(_ shelves: ShelfStore) {
        self.shelves = shelves
        super.init()
        location.delegate = self
        location.activityType = .fitness
        shelves.heard = { [weak self] talk, id in self?.hear(talk, about: id) }
    }

    // MARK: Start

    func start(_ workout: Workout) { begin(workout.kind, workout: workout) }
    func start(_ going: Going) { begin(going.kind, going: going) }

    private func begin(_ kind: OutingKind, going: Going? = nil, workout: Workout? = nil) {
        guard idle else { return }
        clear(.starting)
        starting = Task {
            await closing?.value
            await ask()
            // Given up meanwhile, or an outing was picked up that a crash had cut short.
            guard !Task.isCancelled, step == .starting else { return }
            if let refused { return fail(refused) }
            guard open(Self.outdoor(kind)) else { return }
            go(Briefing(kind, going: going, workout: workout, shelves.shelf, at: .now), joined: false)
        }
    }
    private static func outdoor(_ kind: OutingKind) -> HKWorkoutConfiguration {
        let what = HKWorkoutConfiguration()
        what.activityType = kind.activity; what.locationType = .outdoor
        return what
    }

    /// The phone has begun an outing and has opened this app for it.
    func join(_ what: HKWorkoutConfiguration) {
        let task = Task {
            await closing?.value
            guard idle else { return link() }   // it asks again for the one under way
            clear(.starting); joining = true
            let now = Date.now
            if store.authorizationStatus(for: .workoutType()) == .notDetermined { await askHealth() }
            guard !Task.isCancelled, step == .starting else { return }
            // The phone goes on alone.
            if store.authorizationStatus(for: .workoutType()) == .sharingDenied { return fail(Self.noHealth) }
            guard open(what), let session else { return }
            session.prepare()                   // without it the first words between the two get lost
            listen(); link()
            await wait(10) { self.step != .starting || self.told.map { Self.near($0, now) } == true }
            guard !Task.isCancelled, step == .starting, session === self.session else { return }
            if let told, Self.near(told, now) { return go(told, joined: true) }
            // Not a word from the phone: recorded all the same, and the phone's as soon as it says what it has begun.
            go(Briefing(OutingKind(what.activityType), shelves.shelf, at: now), joined: true)
            guessed = true
        }
        if step != .starting { starting = task }   // Cancel stays with what was started here
    }
    /// Begun at about that time: the same outing, and not one from before.
    private static func near(_ b: Briefing, _ start: Date) -> Bool { abs(b.start.timeIntervalSince(start)) < 120 }

    /// Start was pressed by mistake.
    func cancel() {
        guard step == .starting else { return }
        starting?.cancel(); drop(); clear(.ready)
    }
    /// The finished outing was looked at.
    func done() { if step == .finished { clear(.ready) } }

    private var idle: Bool { step == .ready || step == .finished }
    private func clear(_ next: State) { step = next; outing = nil; problem = nil; news = nil; energy = nil; heartThen = nil; inHealth = false; glance = nil; kept = false; whole = true; joining = false; guessed = false; turnedAt = .distantPast }
    private func fail(_ why: String) { drop(); clear(.ready); problem = why }
    private func drop() { hush(); builder?.discardWorkout(); session?.end(); session = nil; builder = nil }

    private func open(_ what: HKWorkoutConfiguration) -> Bool {
        do { take(try HKWorkoutSession(healthStore: store, configuration: what)); return true } catch { fail(Self.words(error)); return false }
    }
    private func take(_ s: HKWorkoutSession) {
        let b = s.associatedWorkoutBuilder()
        b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: s.workoutConfiguration)
        // The pauses are written at the end, as the recorder knows them: it takes back the time someone stood still.
        b.shouldCollectWorkoutEvents = false
        s.delegate = self; b.delegate = self
        session = s; builder = b; linkedAt = .distantPast
    }

    private func go(_ what: Briefing, joined: Bool) {
        guard let session, let builder else { return }
        outing = WristOuting(what, joined: joined, at: .now)
        step = .live
        let start = min(what.start, .now)
        session.startActivity(with: start)
        Task { try? await builder.beginCollection(at: start) }
        run()
        play([.start])
    }

    /// The sensors and the clock, for a new outing and for one picked up after a crash.
    private func run() {
        guard let start = outing?.recorder.start else { return }
        age = (try? store.dateOfBirthComponents()).flatMap { Calendar.current.date(from: $0) }.flatMap { Calendar.current.dateComponents([.year], from: $0, to: .now).year }
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
        listen()
        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: .main) { @Sendable [weak self] data, _ in
                guard let h = data?.relativeAltitude.doubleValue else { return }
                inTurn { self?.outing?.recorder.rise(to: h, by: .barometer, at: .now) }
            }
        }
        if CMPedometer.isCadenceAvailable() {
            pedometer.startUpdates(from: start) { @Sendable [weak self] data, _ in
                let steps = data?.currentCadence.map { $0.doubleValue * 60 }, metres = data?.distance?.doubleValue
                inTurn {
                    guard let self else { return }
                    self.outing?.recorder.cadence = steps; self.steppedAt = .now
                    // The steps fill a gap in the GPS.
                    if let metres, self.outing?.what.kind != .ride { self.outing?.recorder.stepped(metres) }
                }
            }
        }
        beat = 0; fixes = []; save()
        clock?.cancel()
        clock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }
    private func hush() {
        clock?.cancel()
        location.stopUpdatingLocation()
        altimeter.stopRelativeAltitudeUpdates(); pedometer.stopUpdates()
    }

    // MARK: On the way

    private func tick() {
        guard step == .live, outing != nil else { return }
        let now = Date.now
        if now.timeIntervalSince(heardAt) > 60 { outing?.recorder.heart = nil }       // no longer the heart rate now
        if now.timeIntervalSince(steppedAt) > 10 { outing?.recorder.cadence = nil }   // the pedometer goes quiet with the steps
        if now.timeIntervalSince(newsAt) > 2 { news = nil }
        tell(outing?.tick(at: now) ?? [])
        guard let outing else { return }
        if beat % 10 == 0 { look() }
        beat += 1
        if outing.joined, beat % 2 == 0 {
            let r = outing.recorder
            say(.senses(Senses(at: now, of: outing.what.id, heart: r.heart, heartAt: r.heart == nil ? nil : heardAt, cadence: r.cadence, energy: energy, fixes: fixes)))
            fixes = []
        }
        if beat % 20 == 0 { save() }
        // It is tried again while the phone is near: it may have been far at the start, or its app was closed meanwhile.
        if outing.joined, !outing.heard(within: 30, of: now), now.timeIntervalSince(linkedAt) > 30, shelves.near { link() }
    }
    private func save() { if let outing { Disk.write(outing) } }

    private func look() { if let o = outing { glance = Glance(kind: o.what.kind, first: o.first, second: o.second, paused: o.shown.paused) } }

    func toggle() { hold(!(outing?.shown.paused ?? true)) }
    private func hold(_ on: Bool) {
        guard step == .live else { return }
        let now = Date.now
        outing?.pause(on, at: now, pressed: true)
        turnedAt = now
        if outing?.joined == true { say(.pause(on, at: now)) }
        held(on)
    }
    /// The session rests with it: no energy is counted in a pause.
    private func held(_ on: Bool) {
        if on { session?.pause() } else { session?.resume() }
        play([on ? .pause : .start]); look(); tune(); save()
    }

    /// Starts the GPS when it is allowed, and again when it is allowed later. Without it an outing begun on the phone goes on:
    /// the phone measures the way.
    private func listen() {
        guard step == .starting || step == .live, [.authorizedWhenInUse, .authorizedAlways].contains(location.authorizationStatus) else { return }
        location.desiredAccuracy = kCLLocationAccuracyBest
        location.allowsBackgroundLocationUpdates = true   // the wrist is down most of the time
        location.startUpdatingLocation()
    }
    /// Asks the GPS for less in a pause, as the phone does.
    private func tune() {
        guard let r = outing?.recorder else { return }
        let need = !r.paused || r.leaving != nil ? kCLLocationAccuracyBest : r.resting ? kCLLocationAccuracyNearestTenMeters : kCLLocationAccuracyHundredMeters
        if location.desiredAccuracy != need { location.desiredAccuracy = need }
    }
    private func take(_ places: [CLLocation]) {
        guard step == .live else { return }
        for l in places {
            let fix = Fix(time: l.timestamp, point: Point(lat: l.coordinate.latitude, lon: l.coordinate.longitude), accuracy: l.horizontalAccuracy,
                          motion: Fix.Motion(speed: l.speed, course: l.course, speedAccuracy: l.speedAccuracy, courseAccuracy: l.courseAccuracy))
            if l.verticalAccuracy > 0, l.verticalAccuracy <= 10 { outing?.recorder.rise(to: l.altitude, by: .gps, at: l.timestamp) }
            outing?.add(fix)
            if outing?.joined == true, fix.accuracy >= 0 { fixes.append(fix) }
        }
        fixes = fixes.suffix(30)
        tune()
    }

    // MARK: The phone

    /// The phone's app opens in the background and hears this one. Only for an outing of the phone's: one begun here is the
    /// watch's alone, and goes over when it is finished.
    private func link() {
        guard outing?.joined != false else { return }
        linkedAt = .now
        session?.startMirroringToCompanionDevice { _, _ in }
    }
    /// `sure`: it also goes the slow way, which always arrives. Nobody waits for an answer: some never come.
    private func say(_ talk: Talk, sure: Bool = false) {
        session?.sendToRemoteWorkoutSession(data: talk.data) { _, _ in }
        if sure, let id = outing?.what.id { shelves.say(talk, about: id) }
    }

    /// The slow way: it can be hours old, and about another outing.
    private func hear(_ talk: Talk, about id: UUID?) {
        if waking { return early.append((talk, id)) }
        let over = talk.ends && id != nil && id == told?.id
        if over { told = nil }
        if case .briefing(let b) = talk {
            if b.id != outing?.what.id { told = b }
            if step == .live, guessed, let start = outing?.recorder.start, Self.near(b, start) { hear(talk) }
        } else if id == nil || id == outing?.what.id {
            hear(talk)
        } else if over, joining, step == .starting {
            cancel()   // over before the watch was there
        }
    }
    private func hear(_ talk: Talk) {
        switch talk {
        case .briefing(let b):
            if step == .starting, joining, session != nil { go(b, joined: true) }
            guard step == .live, let outing, outing.joined, b.id != outing.what.id else { return }
            if guessed { self.outing?.take(b); guessed = false; return save() }
            // The one under way here was over on the phone, and the watch was not told.
            whole = false; finish(told: true); join(Self.outdoor(b.kind))
        case .numbers(let n):
            guard step == .live, outing?.joined == true, let was = outing?.held else { return }
            if outing?.hear(n, at: .now) == true { say(.pause(was, at: .now)) }
            if let now = outing?.held, now != was { turnedAt = max(turnedAt, n.at); held(now) }
        case .cue(let nudge):
            if step == .live, outing?.joined == true { tell([news(nudge)]) }
        case .pause(let on, let at):
            guard step == .live, outing?.joined == true, at > turnedAt - 2 else { return }   // the two clocks differ a little
            turnedAt = max(turnedAt, at)
            if outing?.held != on { outing?.pause(on, at: at, pressed: false); held(on) }
        case .finish(let at):
            if step == .starting { if joining { cancel() } } else if step == .live, outing?.joined == true {
                // Late, the way home is in it as well: the phone's own goes into Health.
                if at.timeIntervalSinceNow < -60 { whole = false }
                finish(at: at, told: true)
            }
        case .kept(let id):
            guard id == outing?.what.id else { return }
            kept = true
            if step == .live { whole = false; finish(told: true) }   // the phone would not keep one that goes on
        case .senses, .inHealth: break
        }
    }

    // MARK: What it feels like

    /// What only the phone knows, in the watch's own language.
    private func news(_ nudge: Nudge) -> News {
        let units = outing?.what.units ?? shelves.shelf.units
        return switch nudge {
        case .turn(let way, let metres, let road): News(feel: .turn, title: Turn.words(way, in: units.height(metres), units), note: road)
        case .home: News(feel: .done, title: tr("You are back"))
        }
    }
    private func tell(_ all: [News]) {
        if let last = all.last(where: { !$0.title.isEmpty }) { news = last; newsAt = .now }
        play(all.compactMap(\.feel))
    }
    /// One after another: two at once cut each other short.
    private func play(_ feels: [Feel]) {
        guard !feels.isEmpty else { return }
        Task {
            for (i, h) in feels.flatMap(\.taps).enumerated() {
                if i > 0 { try? await Task.sleep(for: .seconds(0.7)) }
                WKInterfaceDevice.current().play(h)
            }
        }
    }

    // MARK: The end

    func finish() { finish(told: false) }
    private func finish(at time: Date = .now, told: Bool) {
        guard step == .live, outing != nil else { return }
        outing?.finish(at: time)
        if outing?.joined == true, !told { say(.finish(at: time), sure: true) }
        play([.finish])
        close()
    }

    /// Puts the outing into Health and hands it to the phone. It stands on the disk until the phone has it.
    private func close() {
        guard let outing else { return }
        hush(); news = nil; step = .finishing; save()
        if told?.id == outing.what.id { told = nil }
        closing = Task {
            let run = outing.run, end = run.start + run.elapsed
            heartThen = run.heart
            var out = outing.handed
            if let session, let builder {
                session.stopActivity(with: end)
                await wait(5) { session.state == .stopped || session.state == .ended }
                if outing.counts, whole { out.inHealth = await keep(run, builder, until: end) } else { builder.discardWorkout() }
                if out.inHealth, outing.joined { say(.inHealth(run.id), sure: true) }
            }
            Disk.put(out)
            inHealth = out.inHealth
            step = .finished
            // A word from the phone that it has this one saves sending it.
            if outing.joined { await wait(5) { self.kept } }
            if kept { Disk.forget(run.id) }
            session?.end(); session = nil; builder = nil
            shelves.hand()
        }
    }

    /// True when the workout is in Health.
    private func keep(_ run: Run, _ builder: HKLiveWorkoutBuilder, until end: Date) async -> Bool {
        // The outing's id, the same the phone writes: Health is asked by it before anything is written twice. Should both arrive,
        // this one stays, for it knows more: the phone writes version 1.
        let id = run.id.uuidString
        var facts: [String: Any] = [HKMetadataKeySyncIdentifier: id, HKMetadataKeySyncVersion: 2, HKMetadataKeyExternalUUID: id]
        if let climb = run.climb { facts[HKMetadataKeyElevationAscended] = HKQuantity(unit: .meter(), doubleValue: climb) }
        let stops = run.stops.map { HKWorkoutEvent(type: $0.paused ? .pause : .resume, dateInterval: DateInterval(start: run.start + $0.at, duration: 0), metadata: nil) }
        if !stops.isEmpty { try? await builder.addWorkoutEvents(stops) }
        do {
            try await builder.addMetadata(facts)
            try await builder.endCollection(at: end)
            // Nothing and no error: it is saved, but the watch is off the wrist and locked. Then its way cannot go with it.
            guard let workout = try await builder.finishWorkout() else { return true }
            let way = run.locations
            if way.count > 1, store.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized {
                let route = HKWorkoutRouteBuilder(healthStore: store, device: .local())
                try? await route.insertRouteData(way)
                _ = try? await route.finishRoute(with: workout, metadata: [HKMetadataKeySyncIdentifier: id + "-route", HKMetadataKeySyncVersion: 2])
            }
            return true
        } catch { return false }
    }

    /// The app was closed in the middle of an outing. While its session still runs it goes on; otherwise it ended when the disk
    /// last heard of it, and is handed over like any other. `crashed`: the system says that a session still runs.
    func wake(crashed: Bool = false) {
        guard idle, closing == nil else { return }
        guard let left = Disk.outing else {
            catchUp()
            // Nothing is left to record: handed over already, or cut short in its first second.
            if crashed { closing = Task { if let s = try? await store.recoverActiveWorkoutSession() { s.associatedWorkoutBuilder().discardWorkout(); s.end() } } }
            return
        }
        clear(.starting)
        closing = Task {
            guard let s = try? await store.recoverActiveWorkoutSession() else {
                Disk.put(left.handed); clear(.ready); shelves.hand(); catchUp()
                return
            }
            take(s)
            outing = left
            let stopped = s.state == .stopped || s.state == .ended
            // The phone has what is missing here.
            if left.joined, !left.over, stopped || left.shown.at.timeIntervalSinceNow < -60 { whole = false }
            if left.over || stopped { outing?.finish(at: left.shown.at); close(); catchUp(); await closing?.value; return }
            outing?.reopen(at: .now)
            step = .live
            run(); link(); catchUp()
        }
    }
    private func catchUp() {
        waking = false
        let all = early
        early = []
        for (talk, id) in all { hear(talk, about: id) }
    }

    // MARK: Permission

    private func ask() async {
        await askHealth()
        if location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()
            await wait(60) { self.location.authorizationStatus != .notDetermined }
        }
        if location.accuracyAuthorization == .reducedAccuracy { try? await location.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Outing") }
        if CMPedometer.authorizationStatus() == .notDetermined {
            await withCheckedContinuation { done in pedometer.queryPedometerData(from: .now - 60, to: .now) { @Sendable _, _ in done.resume() } }
        }
    }
    private func askHealth() async {
        try? await store.requestAuthorization(toShare: [.workoutType(), HKSeriesType.workoutRoute()], read: [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKCharacteristicType(.dateOfBirth)])
    }
    /// What stands in the way of an outing begun here.
    private var refused: String? {
        if store.authorizationStatus(for: .workoutType()) != .sharingAuthorized { return Self.noHealth }
        return [.authorizedWhenInUse, .authorizedAlways].contains(location.authorizationStatus) ? nil : Self.noPlace
    }
    static var noHealth: String { tr("Cursive needs Health to record on your watch. On your iPhone, open Health, tap your picture, then Apps.") }
    static var noPlace: String { tr("Cursive needs your location to measure the way. On your iPhone, open Settings, Apps, Cursive.") }
    private static func words(_ error: Error) -> String {
        switch (error as? HKError)?.code {
        case .errorAuthorizationDenied, .errorAuthorizationNotDetermined, .errorRequiredAuthorizationDenied: noHealth
        case .errorAnotherWorkoutSessionStarted: tr("Another app started a workout.")
        default: tr("The workout stopped. Please start again.")
        }
    }

    /// Looks four times a second, for so many seconds at most.
    private func wait(_ seconds: Double, until done: () -> Bool) async {
        let end = Date.now + seconds
        while !done(), Date.now < end, !Task.isCancelled { try? await Task.sleep(for: .seconds(0.25)) }
    }
}

/// HealthKit and CoreMotion call from threads of their own: the main queue takes what they say in the order they said it.
func inTurn(_ work: @escaping @MainActor @Sendable () -> Void) { DispatchQueue.main.async { MainActor.assumeIsolated(work) } }

extension WristRun: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, CLLocationManagerDelegate {
    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        guard to == .stopped || to == .ended else { return }
        inTurn { [weak self] in self?.ended(s, nil) }
    }
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) {
        let why = error as NSError
        inTurn { [weak self] in self?.ended(s, why) }
    }
    /// Another app's workout, or the system, has ended the session: what there is, is kept.
    private func ended(_ s: HKWorkoutSession, _ error: NSError?) {
        guard s === session else { return }
        let why = error.map { Self.words($0) } ?? tr("The workout stopped.")
        if step == .starting { return fail(why) }
        guard step == .live else { return }
        let joined = outing?.joined == true
        if joined, error != nil { whole = false }
        finish(told: true)   // an outing of the phone's goes on there
        // Without an error it was the phone that ended it: nothing went wrong.
        if !joined || error != nil { problem = why + " " + tr("What you did is saved.") }
    }
    nonisolated func workoutSession(_ s: HKWorkoutSession, didGenerate event: HKWorkoutEvent) {
        // Both buttons at once.
        if event.type == .pauseOrResumeRequest { inTurn { [weak self] in self?.toggle() } }
    }
    nonisolated func workoutSession(_ s: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let all = data.compactMap(Talk.init)
        inTurn { [weak self] in
            guard let self, s === session else { return }
            all.forEach { self.hear($0) }
        }
    }

    nonisolated func workoutBuilder(_ b: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        let beats = types.contains(HKQuantityType(.heartRate)) ? b.statistics(for: HKQuantityType(.heartRate)) : nil
        if let rate = beats?.mostRecentQuantity()?.doubleValue(for: .count().unitDivided(by: .minute())), let at = beats?.mostRecentQuantityDateInterval()?.end {
            inTurn { [weak self] in self?.outing?.recorder.heart = rate; self?.heardAt = at }
        }
        if types.contains(HKQuantityType(.activeEnergyBurned)), let all = b.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) {
            inTurn { [weak self] in self?.energy = all; self?.outing?.recorder.energy = all }
        }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ b: HKLiveWorkoutBuilder) {}

    // The manager was made on the main thread, so it calls there.
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations places: [CLLocation]) { MainActor.assumeIsolated { take(places) } }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { MainActor.assumeIsolated { listen() } }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

private extension Talk {
    /// The outing is over.
    var ends: Bool { switch self { case .finish, .kept: true; default: false } }
}

private extension Feel {
    /// The watch's own taps, by what they mean everywhere on it: up for harder, down for easier.
    var taps: [WKHapticType] {
        switch self {
        case .start: [.start]
        case .pause: [.stop]
        case .harder: [.directionUp]
        case .easier: [.directionDown]
        case .soon: [.click]
        case .mile: [.notification]
        case .half: [.notification, .notification]
        case .done: [.success, .success]
        case .finish: [.success]
        case .turn: [.retry]
        }
    }
}

private extension OutingKind {
    var activity: HKWorkoutActivityType { switch self { case .run: .running; case .walk: .walking; case .hike: .hiking; case .ride: .cycling } }
    init(_ a: HKWorkoutActivityType) { self = switch a { case .running: .run; case .walking: .walk; case .cycling: .ride; default: .hike } }
}

private extension Run {
    /// The recorded way with its times, as the phone writes it. The accuracy given is the worst a recorded point may have.
    var locations: [CLLocation] {
        samples.compactMap { s in
            s.point.map { CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon), altitude: aboveSea ? s.height ?? 0 : 0, horizontalAccuracy: Recorder.worstAccuracy,
                                     verticalAccuracy: aboveSea && s.height != nil ? 10 : -1, timestamp: start + (s.at ?? s.t)) }
        }
    }
}
