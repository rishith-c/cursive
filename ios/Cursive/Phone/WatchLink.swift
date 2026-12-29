import CoreLocation
import HealthKit
import Observation
import WatchConnectivity

/// The Apple Watch as the pages need it. Made once in CursiveApp and put in the environment beside the tracker.
///
/// An outing begun here opens Cursive on the watch, which shares its workout session with the phone: through it go the phone's
/// numbers one way, and heart, steps, energy and GPS the other. Outings begun on the wrist come over as files. How the two
/// talk is written in WatchTalk.swift. None of it goes anywhere else, and none of it is ever logged.
@MainActor @Observable final class WatchLink: NSObject {
    /// No watch; a watch without Cursive; it can start along; it records along now; it did and is silent.
    enum State: Equatable { case none, missing, ready, joined, lost }
    private(set) var state = State.none
    /// Beats per minute from the wrist (or from Health while an outing runs), nil when none has come for 15 seconds.
    private(set) var heart: Double?
    /// The person wants the watch to start along with the phone.
    var along: Bool { didSet { UserDefaults.standard.set(along, forKey: "startOnWatch") } }

    @ObservationIgnored private let tracker: Tracker
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private let watch = WCSession.isSupported() ? WCSession.default : nil
    /// The watch's workout session, as the phone sees it while the two are in touch.
    @ObservationIgnored private var session: HKWorkoutSession?
    /// That session is of an outing that is over here: the next one needs one of its own.
    @ObservationIgnored private var spent = false
    /// The watch was asked along, or has said something, since this outing began.
    @ObservationIgnored private var asked = false
    @ObservationIgnored private var heardAt: Date?
    @ObservationIgnored private var toldAt = Date.distantPast
    /// Paused by hand, as the watch knows it: only a change is said.
    @ObservationIgnored private var held = false
    @ObservationIgnored private var member: Bool?
    /// The last shelf that went over, with its language.
    @ObservationIgnored private var sent: (Shelf, String)?

    static let silent: TimeInterval = 15

    init(_ tracker: Tracker) {
        self.tracker = tracker
        along = UserDefaults.standard.object(forKey: "startOnWatch") as? Bool ?? true
        super.init()
        #if DEBUG
        if let s = Self.pretended { state = s; heart = s == .joined ? 142 : nil }
        #endif
    }
    #if DEBUG
    /// `-watch none|missing|ready|joined|lost`: how it looks, without any watch.
    static let pretended: State? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-watch"), i + 1 < args.count else { return nil }
        return switch args[i + 1] { case "missing": .missing; case "ready": .ready; case "joined": .joined; case "lost": .lost; default: State.none }
    }()
    #endif

    /// Before launch ends, or what woke the app is lost. It asks the person for nothing.
    func listen() {
        #if DEBUG
        if Self.pretended != nil { return }
        #endif
        guard let watch else { return }
        tracker.follow = { [weak self] in self?.follow($0) }
        watch.delegate = self
        watch.activate()
        if HKHealthStore.isHealthDataAvailable() {
            store.workoutSessionMirroringStartHandler = { [weak self] s in inTurn { self?.take(s) } }
        }
        unpack()
    }

    private var there: Bool { watch.map { $0.activationState == .activated && $0.isPaired && $0.isWatchAppInstalled } ?? false }

    private func look() {
        var now = State.none
        if let watch, watch.activationState == .activated, watch.isPaired {
            now = !watch.isWatchAppInstalled ? .missing : tracker.live == nil ? .ready : heardAt.map { Date.now.timeIntervalSince($0) <= Self.silent ? .joined : .lost } ?? .ready
        }
        if state != now { state = now }
        var beats: Double?
        if let live = tracker.live, live.demo == nil, Date.now.timeIntervalSince(live.beatAt) <= Self.silent { beats = live.recorder.heart }
        if heart != beats { heart = beats }
    }

    // MARK: To the watch

    private func follow(_ moment: Tracker.Moment) {
        switch moment {
        case .began(let live):
            guard live.demo == nil else { return }
            asked = false; heardAt = nil; held = live.held
            live.joined = { [weak self] in self?.state == .joined }
            live.nudge = { [weak self] in if self?.asked == true { self?.say(.cue($0)) } }
            look()
            // It is in touch already when this outing was picked up again.
            if session != nil, !spent { greet(live) } else if along, there, tracker.health.writing != .denied { call(live) }
        case .on(let live):
            guard live.demo == nil else { return }
            if live.held != held { held = live.held; if asked { say(.pause(held, at: live.now)) } }
            if session != nil, !spent, abs(Date.now.timeIntervalSince(toldAt)) >= 0.9 { toldAt = .now; say(.numbers(Self.numbers(live))) }
            look()
        case .over(let live, let time):
            guard live.demo == nil else { return }
            if asked { say(.finish(at: time), sure: live.id) }
            heardAt = nil; spent = true
            look()
        case .kept(let id, let more):
            let along = tracker.outings.one(id)?.onWatch == true
            // It ends what it may still be recording, and hands over what it has.
            if more { say(.finish(at: .now), sure: id); spent = true } else if asked || along { say(.kept(id), sure: id) }
            if tracker.live == nil { asked = false }
            // What it handed over already has waited for this. After this one, for that may be where it comes from.
            inTurn { [weak self] in self?.unpack() }
        }
    }

    /// Opens Cursive on the watch, which starts to record at once.
    private func call(_ live: LiveRun) {
        asked = true
        say(.briefing(Briefing(live)), sure: live.id)
        let what = HKWorkoutConfiguration()
        what.activityType = switch live.kind { case .run: .running; case .walk: .walking; case .hike: .hiking; case .ride: .cycling }
        what.locationType = .outdoor
        // A watch that cannot be reached stays out of it: the phone goes on alone.
        Task { if (try? await store.startWatchApp(toHandle: what)) != nil { live.along() } }
    }
    private func greet(_ live: LiveRun) {
        asked = true
        say(.briefing(Briefing(live)))
        if held { say(.pause(true, at: live.now)) }
        toldAt = .now
        say(.numbers(Self.numbers(live)))
    }
    private static func numbers(_ live: LiveRun) -> Numbers {
        Numbers(at: live.now, metres: live.distance, moving: live.seconds, climb: live.recorder.climb, pace: live.pace, paused: live.paused, resting: live.resting)
    }

    /// `sure`: it also goes the slow way, which always arrives, with the id of its outing.
    private func say(_ talk: Talk, sure id: UUID? = nil) {
        let data = talk.data
        if let session { session.sendToRemoteWorkoutSession(data: data) { @Sendable _, _ in } }
        else if let watch, there, watch.isReachable { watch.sendMessageData(data, replyHandler: nil) { @Sendable _ in } }
        if let id, there { watch?.transferUserInfo([Talk.key: data, Talk.outing: id.uuidString]) }
    }

    // MARK: From the watch

    private func take(_ s: HKWorkoutSession) {
        s.delegate = self
        session = s; spent = false
        if let live = tracker.live, live.demo == nil { heardAt = .now; greet(live); look() }
        // Nothing runs here: the watch did not hear the end. One the app was closed in the middle of may still go on.
        else if tracker.unfinished == nil {
            spent = true
            let last = tracker.outings.all().first(where: \.onWatch), more = last.map { tracker.mayGrow($0.id) } ?? false
            say(.finish(at: more ? .now : last?.end ?? .now))
            if let last, !more { say(.kept(last.id)) }
        }
    }

    private func hear(_ talk: Talk) {
        if case .inHealth(let id) = talk { return tracker.isInHealth(id) }
        guard let live = tracker.live, live.demo == nil else { return }
        asked = true
        switch talk {
        case .senses(let s):
            // It is still with another outing: what it felt there is not of this one.
            if let of = s.of, of != live.id { return say(.briefing(Briefing(live))) }
            heardAt = .now
            live.feel(s)
            look()
        case .pause(let on, let at):
            held = on   // it knows
            tracker.pauseFromWatch(on, at: at)
        case .finish(let at): tracker.finishFromWatch(at: at)
        case .briefing, .numbers, .cue, .kept, .inHealth: break
        }
    }
    /// The slow way: it can be hours old, and about another outing.
    private func hear(_ talk: Talk, about id: UUID?) {
        if case .inHealth = talk { hear(talk) } else if let id, id == tracker.live?.id { hear(talk) }
    }

    /// Where an outing from the wrist waits until it is kept.
    private nonisolated static let box = URL.applicationSupportDirectory.appending(path: "from-watch")

    /// Keeps what has come over. What cannot be kept, or read, yet stays for the next launch.
    private func unpack() {
        for file in (try? FileManager.default.contentsOfDirectory(at: Self.box, includingPropertiesForKeys: nil)) ?? [] {
            guard let f = (try? Data(contentsOf: file)).flatMap(FromWrist.init), tracker.take(f) else { continue }
            try? FileManager.default.removeItem(at: file)
            say(.kept(f.run.id), sure: f.run.id)
        }
    }

    // MARK: The shelf

    /// Where the person's zones of the heart rate begin, once Health has said so.
    var zones: [Double]?
    /// Leaves on the watch what it needs to start without the phone, whenever something of it is new.
    func stock(member: Bool? = nil) {
        if let member { self.member = member }
        guard let member = self.member, let watch, there else { return }
        let shelf = Shelf(member: member, units: Tracker.units, autoPause: LiveRun.autoPause, going: next, workouts: Self.workouts, zones: zones), code = Tongue.code
        guard sent.map({ $0 != (shelf, code) }) ?? true else { return }
        // Beside the shelf stands the phone's language, which the watch follows.
        if (try? watch.updateApplicationContext([Shelf.key: shelf.data, "tongue": code])) != nil { sent = (shelf, code) }
    }
    /// The next plan, until three hours after its time: some start late.
    private var next: Going? {
        PlanStore.all().filter { $0.moment > Clock.now - 3 * 3600 && !tracker.finished($0) }.min { $0.moment < $1.moment }
            .map { Going($0, kind: UserDefaults.standard.string(forKey: "outingKind").flatMap(OutingKind.init) ?? .hike) }
    }
    /// What was set up last for each sport, the sport chosen last first, then the ready-made ones.
    static var workouts: [Workout] {
        let last = UserDefaults.standard.string(forKey: "sport").flatMap(OutingKind.init) ?? .run, units = Tracker.units
        let kinds = [last] + [OutingKind.run, .ride, .walk, .hike].filter { $0 != last }
        return kinds.map { WorkoutSetup.kept($0, units).workout($0) } + kinds.flatMap { ReadyMade.all($0, units) }
    }
}

/// HealthKit and WatchConnectivity call from threads of their own: the main queue takes what they say in the order they said it.
private func inTurn(_ work: @escaping @MainActor @Sendable () -> Void) { DispatchQueue.main.async { MainActor.assumeIsolated(work) } }

extension WatchLink: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        if to == .ended { gone(s) }
    }
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) { gone(s) }
    /// Out of reach. The watch asks again by itself when it is near.
    nonisolated func workoutSession(_ s: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) { gone(s) }
    nonisolated func workoutSession(_ s: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let all = data.compactMap(Talk.init)
        inTurn { [weak self] in
            guard let self else { return }
            // A session of an outing that is over has only one thing left to say about it.
            for talk in all { if s === session, !spent { hear(talk) } else if case .inHealth = talk { hear(talk) } }
        }
    }
    private nonisolated func gone(_ s: HKWorkoutSession) { inTurn { [weak self] in if self?.session === s { self?.session = nil } } }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { renew() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) { renew() }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) { renew() }
    /// Another watch is worn now: it gets the shelf too.
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    private nonisolated func renew() { inTurn { [weak self] in self?.sent = nil; self?.look(); self?.stock() } }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo info: [String: Any] = [:]) {
        guard let talk = (info[Talk.key] as? Data).flatMap(Talk.init) else { return }
        let id = (info[Talk.outing] as? String).flatMap(UUID.init)
        inTurn { [weak self] in self?.hear(talk, about: id) }
    }
    /// The file is gone when this returns, so it is put away before anything else.
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        try? FileManager.default.createDirectory(at: Self.box, withIntermediateDirectories: true)
        try? FileManager.default.moveItem(at: file.fileURL, to: Self.box.appending(path: UUID().uuidString))
        inTurn { [weak self] in self?.unpack() }
    }
}

extension Going {
    /// The way thinned: the watch's screen is small, and so is what may be sent at once.
    init(_ plan: Plan, kind: OutingKind) {
        self.init(id: plan.id, name: plan.placeName, kind: kind, date: plan.moment, place: Point(lat: plan.lat, lon: plan.lon), way: plan.walk.points.thinned)
    }
}

extension Briefing {
    @MainActor init(_ live: LiveRun) {
        var workout = live.workout
        // The phone says the turns itself.
        if let loop = workout?.loop { workout?.loop = Route(name: loop.name, metres: loop.metres, points: loop.points.thinned, turns: []) }
        self.init(id: live.id, kind: live.kind, name: live.name, start: live.start, units: live.units, autoPause: LiveRun.autoPause,
                  going: live.plan.map { Going($0, kind: live.kind) }, workout: workout)
    }
}

extension [Point] {
    /// At most 150 of them, with the first and the last.
    var thinned: [Point] { count <= 150 ? self : (0..<150).map { self[$0 * (count - 1) / 149] } }
}
