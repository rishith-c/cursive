import CoreLocation
import Foundation
import HealthKit
import Observation
import SwiftData
import UIKit

/// Where workouts from before come from. A protocol, so tests and pictures need no Health.
protocol PastSource: Sendable {
    /// The workouts new since `anchor`, all of them without one, and where to go on the next time.
    func found(since anchor: Data?) async throws -> (all: [Past], next: Data)
    /// The recording of one of them.
    func run(_ past: Past) async throws -> Run
}

/// Reads runs, walks, hikes and rides from Health, whichever app or device put them there.
actor HealthReader: PastSource {
    private let store = HKHealthStore()
    private let beats = HKUnit.count().unitDivided(by: .minute())
    private var workouts: [UUID: HKWorkout] = [:]
    private static let kinds: [HKWorkoutActivityType: OutingKind] = [.running: .run, .walking: .walk, .hiking: .hike, .cycling: .ride]

    func found(since anchor: Data?) async throws -> (all: [Past], next: Data) {
        let from = anchor.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
        let sports = NSCompoundPredicate(orPredicateWithSubpredicates: Self.kinds.keys.map { HKQuery.predicateForWorkouts(with: $0) })
        let new = try await HKAnchoredObjectQueryDescriptor(predicates: [.workout(sports)], anchor: from).result(for: store)
        let next = try NSKeyedArchiver.archivedData(withRootObject: new.newAnchor, requiringSecureCoding: true)
        guard let first = new.addedSamples.map(\.startDate).min() else { return ([], next) }
        for w in new.addedSamples { workouts[w.uuid] = w }
        // Which of them have a way: asked once for all, not once for each. A route is its workout's by app and time.
        func day(_ s: HKSample, _ at: Date) -> String { s.sourceRevision.source.bundleIdentifier + " \(Int(at.timeIntervalSinceReferenceDate / 86_400))" }
        let routes = try await HKSampleQueryDescriptor(predicates: [.workoutRoute(HKQuery.predicateForSamples(withStart: first - 60, end: nil))], sortDescriptors: []).result(for: store)
        let ways = Dictionary(grouping: routes) { day($0, $0.startDate) }
        return (new.addedSamples.map { w in
            past(w, route: [w.startDate, w.endDate].contains { ways[day(w, $0)]?.contains { $0.startDate > w.startDate - 60 && $0.startDate < w.endDate } ?? false })
        }, next)
    }

    private func past(_ w: HKWorkout, route: Bool) -> Past {
        let kind = Self.kinds[w.workoutActivityType] ?? .run, from = w.sourceRevision, app = from.source.bundleIdentifier, facts = w.metadata ?? [:]
        // `duration` leaves the pauses out.
        var p = Past(id: w.uuid, kind: kind, start: w.startDate, end: w.endDate, moving: w.duration, route: route)
        p.metres = (w.statistics(for: HKQuantityType(kind == .ride ? .distanceCycling : .distanceWalkingRunning))?.sumQuantity() ?? w.totalDistance)?.doubleValue(for: .meter()) ?? 0
        p.climb = (facts[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter())
        p.heart = w.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: beats)
        p.energy = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
        p.indoor = facts[HKMetadataKeyIndoorWorkout] as? Bool ?? false
        // Cursive's own stay without a source: they never come in. An older Cursive also wrote some under a longer name.
        if app != "app.cursive", !app.hasPrefix("app.cursive.") { p.source = Past.source(app: from.source.name, bundle: app, device: from.productType) }
        return p
    }

    func run(_ past: Past) async throws -> Run {
        guard let w = workouts[past.id] else { throw CocoaError(.fileNoSuchFile) }
        let its = HKQuery.predicateForObjects(from: w)
        var way: [Dot] = [], pulse: [Pulse] = []
        for r in try await HKSampleQueryDescriptor(predicates: [.workoutRoute(its)], sortDescriptors: []).result(for: store) {
            for try await l in HKWorkoutRouteQueryDescriptor(r).results(for: store) where l.horizontalAccuracy >= 0 && l.horizontalAccuracy <= 50 {
                way.append(Dot(at: l.timestamp, point: Point(lat: l.coordinate.latitude, lon: l.coordinate.longitude), height: l.verticalAccuracy > 0 ? l.altitude : nil))
            }
        }
        // Its own heart rate, else whatever was measured meanwhile. One by one: of older workouts Health keeps them rolled up.
        for which in [its, HKQuery.predicateForSamples(withStart: w.startDate, end: w.endDate, options: .strictStartDate)] where pulse.isEmpty {
            for try await h in HKQuantitySeriesSampleQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: which)).results(for: store) {
                pulse.append(Pulse(at: h.dateInterval.start, rate: h.quantity.doubleValue(for: beats)))
            }
        }
        let halts = (w.workoutEvents ?? []).compactMap { e -> Halt? in
            switch e.type {
            case .pause, .motionPaused: Halt(at: e.dateInterval.start, stops: true, byItself: e.type == .motionPaused)
            case .resume, .motionResumed: Halt(at: e.dateInterval.start, stops: false, byItself: e.type == .motionResumed)
            default: nil
            }
        }
        // A morning run in Tokyo stays one at home.
        var calendar = Calendar.current
        if let zone = (w.metadata?[HKMetadataKeyTimeZone] as? String).flatMap(TimeZone.init(identifier:)) { calendar.timeZone = zone }
        return past.run(named: Workout.name(past.kind, at: past.start, calendar: calendar), way: way, pulse: pulse, halts: halts)
    }
}

/// Makes outings of the workouts that are in Health already, so that history, goal, streak and badges begin with what somebody
/// has really done. It lives as long as the app: a page may be left while it works.
@MainActor @Observable final class HealthImport {
    /// Nil until `look()` has asked.
    private(set) var link: HealthLink?
    /// What could come in now. Nil until somebody looked; nothing found can also mean that Cursive may not read it.
    private(set) var found: Intake.Sum?
    /// While they come in: so many of so many.
    private(set) var going: (done: Int, of: Int)?
    /// Outings on this phone that came from Health.
    private(set) var here: Int
    /// New workouts come in by themselves when the app opens. From now on, unless the past is in already.
    var follows: Bool { didSet { store.set(follows, forKey: "healthFollows"); if follows, since == nil { since = Clock.now } } }

    @ObservationIgnored private let outings: Outings
    @ObservationIgnored private let health: Health
    @ObservationIgnored private let source: any PastSource
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private var task: Task<Void, Never>?

    init(_ context: ModelContext, health: Health = Health(), source: (any PastSource)? = nil, store: UserDefaults = .standard) {
        var source = source, store = store
        #if DEBUG
        if let p = Health.pretends { source = source ?? MadeUp(count: p.found); store = MadeUp.store }
        #endif
        outings = Outings(context); self.health = health; self.source = source ?? HealthReader(); self.store = store
        here = outings.imported; follows = store.bool(forKey: "healthFollows")
    }

    /// The past is being brought in and was neither finished nor stopped: the next opening goes on with it.
    private var unfinished: Bool { get { store.bool(forKey: "healthUnfinished") } set { store.set(newValue, forKey: "healthUnfinished") } }
    /// From when on workouts belong here. Everything, once the past is in.
    private var since: Date? { get { store.object(forKey: "healthSince") as? Date } set { store.set(newValue, forKey: "healthSince") } }
    /// Where the last look ended. It means nothing on another phone, so one out of a backup is not taken.
    private var anchor: Data? { get { store.data(forKey: mark) } set { store.set(newValue, forKey: mark) } }
    @ObservationIgnored private let mark = "healthAnchor " + (UIDevice.current.identifierForVendor?.uuidString ?? "")

    /// "Connect": iOS shows its page, then Cursive looks.
    func connect() async { await health.ask(); await look() }

    /// How things stand, and what could come in. Brings nothing.
    func look() async {
        link = await health.link(); here = outings.imported
        guard case .asked = link, task == nil else { return }
        found = try? await Self.plan(source, outings.context.container, anchor: nil, from: .distantPast).take.sum
    }

    /// Brings in all that is not here yet, the newest first; after `stop()` it goes on with the rest.
    func start() {
        guard task == nil else { return }
        unfinished = true
        task = Task { await bring(all: true); task = nil; await look() }
    }
    /// What is in stays in.
    func stop() { unfinished = false; task?.cancel() }

    /// Each time the app opens: goes on where it was cut off, and brings in what is new if that is wanted.
    func refresh() async {
        guard task == nil else { return }
        if unfinished { start() } else if follows { task = Task { await bring(all: false); task = nil } }
        await task?.value
    }

    /// Takes every outing that came from Health away again, and only those. Nothing changes in Health.
    func removeAll() async throws {
        stop(); await task?.value
        try outings.takeAway()
        follows = false; since = nil; anchor = nil
        await look()
    }

    private func bring(all: Bool) async {
        // Leaving the app gives it another half minute.
        let held = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.task?.cancel() } }
        defer { going = nil; here = outings.imported; UIApplication.shared.endBackgroundTask(held) }
        let box = outings.context.container
        // A locked phone keeps Health closed: the next opening tries again.
        guard let plan = try? await Self.plan(source, box, anchor: all ? nil : anchor, from: all ? .distantPast : since ?? .distantPast) else { return }
        let new = plan.take.new
        if all { going = (0, new.count) }
        let whole = await Self.carry(new, source, box) { [weak self] n in if all { await self?.tell(n, of: new.count) } }
        if whole { try? outings.takeAway(plan.take.gone) }
        // Stopped by hand: from here on only what is new. Cut off: everything is looked at once more.
        let stopped = all && !unfinished
        if whole ? !plan.waits : stopped { anchor = plan.next }
        if all, whole || stopped { since = whole ? .distantPast : Clock.now; unfinished = false }
    }
    private func tell(_ n: Int, of all: Int) { going = (n, all) }

    /// How long after its end a workout may still be getting its way.
    nonisolated static let patience: TimeInterval = 600
    /// `waits`: a workout has only just ended, and its way may still be coming. It is left for the next time.
    @concurrent private static func plan(_ source: any PastSource, _ box: ModelContainer, anchor: Data?, from: Date) async throws -> (take: Intake, next: Data, waits: Bool) {
        let (all, next) = try await source.found(since: anchor), late = Clock.now - Self.patience
        let wanted = all.filter { anchor != nil || $0.start >= from }, ready = wanted.filter { $0.route || $0.end < late }
        let here = try ModelContext(box).fetch(FetchDescriptor<Outing>()).map(\.past)
        return (Intake(ready, here: here, deleted: Outings.deleted(box)), next, ready.count < wanted.count)
    }

    /// Reads, packs and keeps them beside the main thread. False when it was stopped or Health closed. Saved a hundred at a time,
    /// since every save makes the open pages count again; the first ten at once, because those are this week's.
    @concurrent private static func carry(_ new: [Past], _ source: any PastSource, _ box: ModelContainer, done: @Sendable (Int) async -> Void) async -> Bool {
        let context = ModelContext(box)
        context.autosaveEnabled = false
        var whole = true
        for (i, p) in new.enumerated() {
            if Task.isCancelled { whole = false; break }
            do { context.insert(try Outing(await source.run(p), from: p)) }
            // One that cannot be read does not keep the others out.
            catch { if Task.isCancelled || (error as? HKError)?.code == .errorDatabaseInaccessible { whole = false; break } }
            if i == 9 || i % 100 == 99 { try? context.save() }
            await done(i + 1)
        }
        do { try context.save() } catch { whole = false }
        return whole
    }
}
