import CoreLocation
import Foundation
import Observation
import SwiftData
import UIKit

/// An outing in progress as it stands on disk, so nothing is lost when the app is closed, killed or crashes.
struct Unfinished: Codable, Sendable {
    var id: UUID
    /// The plan it is recorded for. Nil for a workout started with no place chosen.
    var plan: Plan?
    var kind: OutingKind
    var recorder: Recorder
    var trip: RoundTrip?
    /// When this was written: the recording is known up to here.
    var saved: Date
    var workout: Workout? = nil
    /// Where the workout stands, so a step or a mile is not said twice.
    var coach: Coach? = nil

    var name: String { plan?.placeName ?? workout?.name ?? Workout.name(kind, at: recorder.start, calendar: .current) }
    var target: Double? { plan == nil ? workout?.metres : plan?.walkMetres.map { $0 * 2 } }

    /// The outing as if Finish had been pressed when this was written.
    var run: Run {
        var r = recorder
        r.finish(at: saved)
        return Run(id: id, start: r.start, mode: kind.rawValue, name: name, target: target, r)
    }
    /// The phone stays readable to the app when locked in a pocket, so a checkpoint must not need it unlocked.
    func write(to url: URL) throws { try Packed.encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    static func read(_ url: URL) -> Unfinished? { disk.sync { try? Packed.decode(Unfinished.self, from: Data(contentsOf: url)) } }
    /// Everything done with the file, one after the other and away from the screen: packing a long day takes a while.
    static let disk = DispatchQueue(label: "cursive.outing", qos: .utility)
}

/// The one outing being recorded. It lives as long as the app, not as long as a screen, so leaving the tracking screen
/// or a redraw never touches the recording.
@MainActor @Observable final class Tracker {
    private(set) var live: LiveRun?
    /// An outing the app was closed in the middle of. Offer to resume it or save it.
    private(set) var unfinished: Unfinished?
    /// What is allowed now, kept up to date also when it changes in Settings.
    private(set) var location = Permission.notAsked
    private(set) var motion = Permission.notAsked
    /// Start was pressed and the outing begins as soon as location is allowed.
    private(set) var wanted: Wanted?
    /// A plan to go on, or a workout from here.
    struct Wanted {
        var plan: Plan?
        var kind: OutingKind
        var workout: Workout?
    }
    /// 3, 2, 1: the seconds until a workout begins. Nil when none is about to.
    private(set) var counting: Int?
    @ObservationIgnored private var count: Task<Void, Never>?
    /// The GPS from the count of three on: iOS lets it go on in a pocket only when it was started with the app on screen.
    @ObservationIgnored private var early: CLLocationManager?
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var writing = false
    @ObservationIgnored private var tried: Set<UUID> = []
    /// A finished outing the store did not take. The next one waits until it is kept, for both have one place on disk.
    @ObservationIgnored private var unsaved: Unfinished?
    /// Why the last outing could not be kept, if it could not.
    private(set) var failure: String?
    /// The tracking screen is open, so nothing else has to say that an outing is being recorded.
    var watched = false
    @ObservationIgnored let outings: Outings
    @ObservationIgnored let health: any HealthLog
    @ObservationIgnored private let asking: any Asking
    @ObservationIgnored private let lockScreen: LockScreen?
    /// Finish was tapped once on the Lock Screen, and until when a second tap counts.
    @ObservationIgnored private var armed: Date?
    /// When Finish was first tapped on the card, and how long after it "Tap again" still counts.
    @ObservationIgnored private var firstFinish: Date?
    static let sureFor: TimeInterval = 15
    /// Finished from the Lock Screen while the tracking screen was open: that screen goes on to the summary.
    var elsewhere: (over: LiveRun, run: Run)?
    /// Resumed from the Lock Screen after the app was closed: the tracking screen opens for it.
    var resumed: LiveRun?
    /// The GPS can be started now: the app is on screen, or location is allowed always. Otherwise iOS does not start it.
    @ObservationIgnored var canStartLocation: () -> Bool = {
        UIApplication.shared.applicationState == .active || CLLocationManager().authorizationStatus == .authorizedAlways
    }
    /// Resume was tapped while it could not start: it does as soon as the app is on screen, and the offer to resume or
    /// save is not shown meanwhile.
    private(set) var resumeWhenOpen = false
    /// The offer to resume or save is on the screen, or is just going. iOS shows one thing at a time and drops what comes too
    /// early: whatever opens at the same moment, by Siri, a link or a tapped message, waits for it.
    var offers = false
    @ObservationIgnored private let file: URL
    static var units: Units { Measuring.units }
    static var file: URL { URL.applicationSupportDirectory.appending(path: "outing-in-progress") }

    init(_ context: ModelContext, file: URL = Tracker.file, asking: any Asking = PhonePermissions(), health: any HealthLog = Health(), lockScreen: LockScreen? = nil) {
        outings = Outings(context); self.file = file; self.asking = asking; self.health = health; self.lockScreen = lockScreen
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        unfinished = Unfinished.read(file)
        // Killed between saving and tidying up: it is already kept.
        if let u = unfinished, outings.one(u.id) != nil { forget() }
        location = asking.location; motion = asking.motion
        if let lockScreen {
            lockScreen.launch(keeping: unfinished)
            OutingControl.pause = { [weak self] in self?.pauseFromLockScreen($0) ?? false }
            OutingControl.finish = { [weak self] in self?.finishFromLockScreen(sure: $0) ?? false }
            OutingControl.calm = { [weak self] in self?.calmUnfinished() }
        }
        asking.changed = { [weak self] in
            guard let self else { return }
            location = asking.location
            Task { await self.proceed() }
        }
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { self?.live?.tick(); self?.checkpoint(); Unfinished.disk.sync {} } }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { if self?.resumeWhenOpen == true { self?.pauseFromLockScreen(false) } }
        }
        // Other units were chosen: the outing under way goes on in them, and so does its card.
        NotificationCenter.default.addObserver(forName: Measuring.changed, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { self?.measure() } }
        // Swiped away while recording: from now on nothing records, so the card stands paused with Resume and Finish.
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { if let u = self?.live?.unfinished { self?.lockScreen?.stopped(u, wait: true) } }
        }
    }

    /// Start: asks what has not been asked yet, then records. Without location it waits, and records from the moment
    /// location is allowed. One at a time: while one runs, this does nothing.
    func start(_ plan: Plan, kind: OutingKind = .hike) async {
        guard live == nil else { return }
        wanted = Wanted(plan: plan, kind: kind)
        await proceed()
    }
    /// Start of a workout from where the person stands. What has to be asked is asked first; then it counts down from
    /// three, so the phone can go into the pocket.
    func start(_ workout: Workout) async {
        guard live == nil, counting == nil else { return }
        wanted = Wanted(kind: workout.kind, workout: workout)
        await proceed()
    }
    /// The screen was left before the outing could begin, or Cancel was tapped in the countdown.
    func cancel() { wanted = nil; count?.cancel(); count = nil; counting = nil; early?.stopUpdatingLocation(); early = nil }

    private func proceed() async {
        guard wanted != nil, !busy else { return }
        busy = true; defer { busy = false }
        location = asking.location
        switch location {
        case .notAsked: asking.askLocation(); return          // `changed` comes back here with the answer
        case .denied, .restricted, .unavailable: return       // the screen says so; allowing it in Settings comes back here
        case .approximate: await asking.askPrecise(); location = asking.location
        case .allowed: break
        }
        await asking.askMotion(); motion = asking.motion
        await health.ask()
        guard let wanted, live == nil, counting == nil else { return }
        if unfinished == nil { unfinished = unsaved; unsaved = nil }
        saveUnfinished()   // a new outing takes its place on disk
        guard unfinished == nil else { self.wanted = nil; return }
        if let workout = wanted.workout { countDown(workout) }
        else if let plan = wanted.plan { self.wanted = nil; begin(plan, wanted.kind) }
    }

    private func countDown(_ workout: Workout) {
        counting = 3
        early = LiveRun.gps()
        count = Task { [weak self] in
            for n in [2, 1, 0] {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, counting != nil else { return }
                if n > 0 { counting = n }
            }
            self?.go(workout)
        }
    }
    private func measure() { if let live { live.measure(in: Self.units) } else if let u = unfinished { lockScreen?.stopped(u) } }
    /// The countdown is over, or was tapped away: the recording begins.
    func go(_ workout: Workout) {
        let gps = live == nil ? early : nil
        if gps != nil { early = nil }   // it goes on without a gap, so the phone never sleeps in between
        cancel()
        guard live == nil else { return }
        let run = LiveRun(workout, units: Self.units)
        if let gps { run.location = gps }
        record(run)
    }

    private func begin(_ plan: Plan, _ kind: OutingKind) {
        let route = plan.walk.count > 1
            ? Route(name: plan.placeName, metres: plan.walkMetres ?? 0, points: plan.walk.points, turns: []) : nil
        record(LiveRun(plan: plan, kind: kind, name: plan.placeName, target: (plan.walkMetres ?? 0) * 2, route: route, units: Self.units))
    }

    private func record(_ run: LiveRun) {
        live = run
        run.checkpoint = { [weak self] in self?.checkpoint() }
        run.changed = { [weak self, weak run] in
            guard let self, let run, live === run else { return }
            if let until = armed, Clock.now > until { armed = nil }
            lockScreen?.show(run, sure: armed != nil)
        }
        armed = nil
        lockScreen?.begin(run)
        checkpoint()
        run.begin(health: health)
    }

    private func checkpoint() {
        guard let u = live?.unfinished else { return }
        Unfinished.disk.async { [file] in try? u.write(to: file) }
    }
    private func forget() { unfinished = nil; Unfinished.disk.sync { try? FileManager.default.removeItem(at: file) } }

    /// Stops and keeps the outing on the phone, before any screen shows it.
    @discardableResult func finish(at time: Date = Clock.now) -> Run? {
        guard let live else { return nil }
        let run = live.finish(at: time)
        checkpoint()
        self.live = nil
        lockScreen?.end()
        if live.demo == nil, !keep(run, live.plan, live.workout) { unsaved = live.unfinished }
        return run
    }

    /// The plan was gone on and finished: an outing of a minute or more, recorded for it around its own time. One made
    /// days ahead (a look round the place) leaves the plan coming.
    func finished(_ plan: Plan) -> Bool {
        let id: UUID? = plan.id, from = plan.moment - 12 * 3600
        return ((try? outings.context.fetch(FetchDescriptor<Outing>(predicate: #Predicate { $0.planID == id && $0.start > from }))) ?? []).contains { $0.elapsed >= 60 }
    }

    // MARK: From the Lock Screen

    /// After the app was closed the outing is on disk: Pause leaves it paused there, Resume goes on with it, and the time
    /// in between is not counted. True when Resume needs the app on screen first, to start the GPS. Without either the
    /// card is left over: it goes.
    @discardableResult func pauseFromLockScreen(_ on: Bool) -> Bool {
        armed = nil
        if on { resumeWhenOpen = false }
        if let live {
            if live.paused != on { live.toggle() } else { live.changed() }
        } else if let u = unfinished {
            if on { lockScreen?.stopped(u) }
            else if canStartLocation() { resumeWhenOpen = false; resumeUnfinished(); resumed = live }
            else { resumeWhenOpen = true; return true }
        } else { LockScreen.clear() }
        return false
    }
    /// A pocket can touch a Lock Screen. So Finish is there only once the outing is paused or at the place, the first tap
    /// asks, and only a second one finishes. "Tap again" shows for five seconds; a tap on it counts if it reaches the app
    /// within `sureFor` of the first, since iOS can take several seconds to bring each tap to the app.
    /// After the app was closed it saves the outing as it was on disk.
    @discardableResult func finishFromLockScreen(sure: Bool, at now: Date = Clock.now) -> Bool {
        if let live {
            let twice = sure && firstFinish.map { now <= $0 + Self.sureFor } == true
            guard live.paused || live.ahead == .here || live.plan == nil && live.complete else { return false }
            if twice {
                let run = finish()
                if watched, let run { elsewhere = (live, run) }
            } else { armed = now + 5; firstFinish = now; live.changed() }
        } else if let u = unfinished {
            // iOS may start the app afresh for each tap on the card of a closed app, so the first tap is kept on disk.
            let key = "finish tapped " + u.id.uuidString, first = UserDefaults.standard.object(forKey: key) as? Date
            if sure, let first, now <= first + Self.sureFor {
                UserDefaults.standard.removeObject(forKey: key); saveUnfinished()
            } else { UserDefaults.standard.set(now, forKey: key); lockScreen?.stopped(u, sure: true); return true }
        } else { LockScreen.clear() }
        return false
    }
    /// Five seconds after the first Finish tap on the card of an outing on disk, "Tap again" goes back to Finish.
    func calmUnfinished(at now: Date = Clock.now) {
        guard let u = unfinished, let first = UserDefaults.standard.object(forKey: "finish tapped " + u.id.uuidString) as? Date,
              now >= first + 5 else { return }
        lockScreen?.stopped(u)
    }

    /// Goes on with the outing the app was closed in the middle of.
    func resumeUnfinished() {
        guard let u = unfinished else { return }
        unfinished = nil
        resume(u)
    }
    func resume(_ u: Unfinished) { if live == nil { record(LiveRun(u, units: Self.units)) } }
    /// Keeps it as it was when the app was closed. Its card goes with it.
    func saveUnfinished() {
        guard let u = unfinished else { return }
        // A Resume that never came to it was for this one: the next must not go on by itself.
        resumeWhenOpen = false
        keep(u.run, u.plan, u.workout)
        if unfinished == nil { lockScreen?.end() }
    }

    /// Writes what Health does not have yet: after Finish, and at launch for one that did not get there. The mark on the
    /// outing, one writer at a time and Health's own copy each keep an outing from being written twice.
    func writeToHealth() async {
        guard !writing else { return }
        writing = true; defer { writing = false }
        while let o = outings.dueInHealth.first(where: { !tried.contains($0.id) }) {
            tried.insert(o.id)
            guard let run = o.run, (try? await health.write(run)) != nil else { continue }
            // It may have been deleted meanwhile.
            if let o = outings.one(run.id) { o.inHealth = true; try? outings.context.save() }
        }
        tried = []
    }

    /// The copy on disk goes only once the outing is safely in the store.
    @discardableResult private func keep(_ run: Run, _ plan: Plan?, _ workout: Workout?) -> Bool {
        do {
            let outing = try outings.save(run, plan: plan, workout: workout)
            failure = nil
            // The file may be that of another one, under way or waiting.
            if live == nil, (unfinished ?? unsaved).map({ $0.id == run.id }) ?? true { unsaved = nil; forget() }
            // Under a minute is a slip of the finger: kept here, but not put among the person's workouts.
            outing.wantsHealth = health.writing == .allowed && run.elapsed >= 60
            try? outings.context.save()
            if outing.wantsHealth, !outing.inHealth { Task { await writeToHealth() } }
            return true
        } catch {
            failure = tr("This outing could not be saved yet. Cursive will offer it again when you next open the app.")
            return false
        }
    }
}

extension Permission {
    /// What is wrong with location and what to do about it, in plain words. Nil when there is nothing to say.
    var locationProblem: String? {
        switch self {
        case .denied: tr("Location is off for Cursive, so it cannot record an outing. Turn it on in Settings to start.")
        case .restricted: tr("Location is blocked on this iPhone by Screen Time or a management profile, so Cursive cannot record an outing.")
        case .approximate: tr("Precise Location is off, so the distance and the route will be missing. Turn it on in Settings.")
        case .unavailable: tr("This device has no location, so Cursive cannot record an outing.")
        case .notAsked, .allowed: nil
        }
    }
    /// Settings can fix it.
    var fixedInSettings: Bool { self == .denied || self == .approximate }
}
