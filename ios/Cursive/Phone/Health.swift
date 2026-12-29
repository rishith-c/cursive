import CoreLocation
import Foundation
import HealthKit

/// What an outing needs of Health. A protocol, so tests have one of their own.
@MainActor protocol HealthLog: AnyObject {
    /// Whether finished outings may be written.
    var writing: Permission { get }
    func ask() async
    /// Writes a finished outing as a workout with its route. Writing the same one again changes nothing.
    func write(_ run: Run) async throws
    /// The same with the kilocalories it took, where a watch measured them.
    func write(_ run: Run, energy: Double?) async throws
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)>
}
extension HealthLog { func write(_ run: Run, energy: Double?) async throws { try await write(run) } }

/// What can honestly be said about Health. Whether it may be read it never tells, so no page claims to know: it shows what
/// was found.
enum HealthLink: Equatable, Sendable {
    /// This device has no Health.
    case unavailable
    /// iOS would still show its page: for the first time, or because something new is asked for.
    case notAsked
    /// It was asked. Whether outings may be saved as workouts is known.
    case asked(saves: Bool)
}

/// Reads heart rate and past workouts from Health, and writes each finished outing to it as a workout with its route, when
/// the person allows it. Cursive sends none of it anywhere; Health is the person's own, on this phone.
/// Health never says that reading was refused, so "no data" and "not allowed" look the same. For writing it does say.
@MainActor final class Health: HealthLog {
    private let store = HKHealthStore()
    private let heart = HKQuantityType(.heartRate), resting = HKQuantityType(.restingHeartRate), sleep = HKCategoryType(.sleepAnalysis)
    private let beats = HKUnit.count().unitDivided(by: .minute())

    /// All that is ever asked for, in one page of iOS: before the first outing, or with "Connect".
    private var shares: Set<HKSampleType> {
        [.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling), HKQuantityType(.activeEnergyBurned)]
    }
    private var reads: Set<HKObjectType> { Set<HKObjectType>(shares).union([heart, resting, HKCharacteristicType(.dateOfBirth)]) }

    /// What a page can say.
    func link() async -> HealthLink {
        #if DEBUG
        if let p = Self.pretends { return p.link }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        let ask = try? await store.statusForAuthorizationRequest(toShare: shares, read: reads)
        return ask == .shouldRequest || writing == .notAsked ? .notAsked : .asked(saves: writing == .allowed)
    }

    var writing: Permission {
        #if DEBUG
        if let p = Self.pretends { return switch p.link { case .unavailable: .unavailable; case .notAsked: .notAsked; case .asked(let saves): saves ? .allowed : .denied } }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        return switch store.authorizationStatus(for: .workoutType()) {
        case .notDetermined: .notAsked
        case .sharingAuthorized: .allowed
        default: .denied
        }
    }

    /// iOS shows its page once; later calls return at once.
    func ask() async {
        #if DEBUG
        if Self.pretends != nil { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await store.requestAuthorization(toShare: shares, read: reads)
    }

    func write(_ run: Run) async throws { try await write(run, energy: nil) }
    func write(_ run: Run, energy: Double?) async throws {
        guard writing == .allowed, try await workouts(of: run.id).isEmpty else { return }
        // The outing's id: Health itself keeps one object per sync identifier, and `workouts(of:)` finds it by it. A watch
        // writes the same outing as version 2: should both ever arrive, its copy, which knows more, stays.
        let id = run.id.uuidString
        try await save(run, energy: energy, facts: [HKMetadataKeySyncIdentifier: id, HKMetadataKeySyncVersion: 1, HKMetadataKeyExternalUUID: id])
    }
    /// As a new workout, whatever is there already.
    func save(_ run: Run, energy: Double?, facts: [String: Any]) async throws {
        let ride = run.mode == OutingKind.ride.rawValue
        let what = HKWorkoutConfiguration()
        what.activityType = switch OutingKind(rawValue: run.mode) { case .ride: .cycling; case .run: .running; case .walk: .walking; case .hike, nil: .hiking }
        what.locationType = .outdoor
        let end = run.start + run.elapsed
        let workout = HKWorkoutBuilder(healthStore: store, configuration: what, device: .local())
        try await workout.beginCollection(at: run.start)
        let far = HKQuantityType(ride ? .distanceCycling : .distanceWalkingRunning)
        let stops = run.stops.map { HKWorkoutEvent(type: $0.paused ? .pause : .resume, dateInterval: DateInterval(start: run.start + $0.at, duration: 0), metadata: nil) }
        // One piece for each stretch between pauses: Health takes away the part of a piece that lies in a pause.
        let edges: [Double] = [0] + run.pauses.flatMap { [$0.lowerBound, $0.upperBound] } + [run.elapsed]
        let stretches = stride(from: 0, to: edges.count, by: 2).map { (from: edges[$0], to: edges[$0 + 1]) }, moving = stretches.reduce(0) { $0 + $1.to - $1.from }
        func add(_ type: HKQuantityType, _ unit: HKUnit, _ amount: (_ from: Double, _ to: Double) -> Double) async throws {
            let pieces: [HKSample] = stretches.compactMap { s in
                let n = amount(s.from, s.to)
                return n > 0 ? HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: n), start: run.start + s.from, end: run.start + s.to) : nil
            }
            if !pieces.isEmpty, store.authorizationStatus(for: type) == .sharingAuthorized { try await workout.addSamples(pieces) }
        }
        try await add(far, .meter()) { run.metres(at: $1) - run.metres(at: $0) }
        // Only what was measured: Cursive never guesses it from weight and distance.
        if let energy { try await add(HKQuantityType(.activeEnergyBurned), .kilocalorie()) { energy * ($1 - $0) / max(1, moving) } }
        if !stops.isEmpty { try await workout.addWorkoutEvents(stops) }
        var facts = facts
        if let climb = run.climb { facts[HKMetadataKeyElevationAscended] = HKQuantity(unit: .meter(), doubleValue: climb) }
        try await workout.addMetadata(facts)
        try await workout.endCollection(at: end)
        guard let saved = try await workout.finishWorkout() else { return }
        // Without permission for routes the workout stands on its own.
        let way = run.locations
        guard way.count > 1, store.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized else { return }
        let route = HKWorkoutRouteBuilder(healthStore: store, device: .local())
        try await route.insertRouteData(way)
        try await route.finishRoute(with: saved, metadata: (facts[HKMetadataKeySyncIdentifier] as? String).map { [HKMetadataKeySyncIdentifier: $0 + "-route", HKMetadataKeySyncVersion: 1] })
    }

    /// The workouts Cursive wrote for one outing: none or one.
    func workouts(of id: UUID) async throws -> [HKWorkout] {
        let mine = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [id.uuidString])
        return try await HKSampleQueryDescriptor(predicates: [.workout(mine)], sortDescriptors: []).result(for: store)
    }
    func route(of workout: HKWorkout) async throws -> [CLLocation] {
        let routes = try await HKSampleQueryDescriptor(predicates: [.workoutRoute(HKQuery.predicateForObjects(from: workout))], sortDescriptors: []).result(for: store)
        var out: [CLLocation] = []
        for r in routes { for try await l in HKWorkoutRouteQueryDescriptor(r).results(for: store) { out.append(l) } }
        return out
    }

    /// Everything known before a run. `runs` are the ones Cursive recorded.
    func today(runs: [Run], now: Date = .now) async -> Today {
        var t = Today()
        let calendar = Calendar.current
        let week = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        var weekRuns = runs.filter { $0.start >= week }.map { ($0.start, $0.start + $0.seconds, $0.metres) }
        var paces = runs.prefix(10).filter { $0.metres >= 1000 }.compactMap(\.pace)

        if HKHealthStore.isHealthDataAvailable() {
            let month = HKQuery.predicateForSamples(withStart: now - 30 * 86_400, end: now)
            let night = HKQuery.predicateForSamples(withStart: calendar.startOfDay(for: now) - 6 * 3600, end: now)

            if let s = try? await HKSampleQueryDescriptor(predicates: [.categorySample(type: sleep, predicate: night)], sortDescriptors: []).result(for: store) {
                let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
                let seconds = union(s.filter { asleep.contains($0.value) }.map { ($0.startDate, $0.endDate) })
                if seconds > 0 { t.sleep = seconds / 3600 }
            }
            let s = await rested(now)
            if let latest = s.first {
                if latest.at > now - 2 * 86_400 { t.resting = latest.rate }
                if s.count >= 5 { t.usualResting = s.reduce(0) { $0 + $1.rate } / Double(s.count) }
            }
            let running = NSCompoundPredicate(andPredicateWithSubpredicates: [month, HKQuery.predicateForWorkouts(with: .running)])
            if let s = try? await HKSampleQueryDescriptor(predicates: [.workout(running)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]).result(for: store) {
                for w in s {
                    let d = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
                    // The same run from a watch must not count twice.
                    if w.startDate >= week, !weekRuns.contains(where: { $0.0 < w.endDate && w.startDate < $0.1 }) { weekRuns.append((w.startDate, w.endDate, d)) }
                    if d >= 1000, paces.count < 10 { paces.append(w.duration / d) }
                }
            }
            t.age = age(now)
        }
        t.week = weekRuns.reduce(0) { $0 + $1.2 }
        if !paces.isEmpty { t.usualPace = paces.reduce(0, +) / Double(paces.count) }
        return t
    }

    /// The heart rate zones of this person, by age and by the resting heart rate of the last month where a watch knows it. Nil
    /// when Health does not know the age, or was not allowed to say.
    func zones(now: Date = .now) async -> HeartZones? {
        #if DEBUG
        if let p = Self.pretends { return p.link == .asked(saves: true) ? HeartZones(age: 31, resting: 58) : nil }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let s = await rested(now)
        return HeartZones(age: age(now), resting: s.isEmpty ? nil : s.reduce(0) { $0 + $1.rate } / Double(s.count))
    }
    private func age(_ now: Date) -> Int? {
        (try? store.dateOfBirthComponents()).flatMap { Calendar.current.date(from: $0) }.flatMap { Calendar.current.dateComponents([.year], from: $0, to: now).year }
    }
    /// The resting heart rates of the last 30 days, the latest first.
    private func rested(_ now: Date) async -> [Pulse] {
        let month = HKQuery.predicateForSamples(withStart: now - 30 * 86_400, end: now)
        let s = try? await HKSampleQueryDescriptor(predicates: [.quantitySample(type: resting, predicate: month)], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)]).result(for: store)
        return (s ?? []).map { Pulse(at: $0.endDate, rate: $0.quantity.doubleValue(for: beats)) }
    }

    /// Heart rate as it arrives, from a watch, earphones or a strap that writes to Health.
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)> {
        let store = store, beats = beats
        let query = HKAnchoredObjectQueryDescriptor(predicates: [.quantitySample(type: heart, predicate: HKQuery.predicateForSamples(withStart: start, end: nil))], anchor: nil)
        return AsyncStream { out in
            let task = Task {
                guard HKHealthStore.isHealthDataAvailable() else { return }
                // Health can end it with an error, for one while the phone is locked: asked again until the outing is over.
                while !Task.isCancelled {
                    do {
                        for try await update in query.results(for: store) {
                            if let s = update.addedSamples.max(by: { $0.endDate < $1.endDate }) { out.yield((s.quantity.doubleValue(for: beats), s.endDate)) }
                        }
                    } catch {}
                    try? await Task.sleep(for: .seconds(30))
                }
                out.finish()
            }
            out.onTermination = { _ in task.cancel() }
        }
    }
}

extension Run {
    /// The recorded way with its times. The accuracy given is the worst a recorded point may have.
    var locations: [CLLocation] {
        samples.compactMap { s in
            s.point.map { CLLocation(coordinate: $0.coordinate, altitude: aboveSea ? s.height ?? 0 : 0, horizontalAccuracy: Recorder.worstAccuracy,
                                     verticalAccuracy: aboveSea && s.height != nil ? 10 : -1, timestamp: start + (s.at ?? s.t)) }
        }
    }
}
