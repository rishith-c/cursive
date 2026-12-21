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
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)>
}

/// Reads heart rate from Health, and writes each finished outing to it as a workout with its route, when the person
/// allows it. Cursive sends none of it anywhere; Health is the person's own, on this phone.
/// Health never says that reading was refused, so "no data" and "not allowed" look the same. For writing it does say.
@MainActor final class Health: HealthLog {
    private let store = HKHealthStore()
    private let heart = HKQuantityType(.heartRate), resting = HKQuantityType(.restingHeartRate), sleep = HKCategoryType(.sleepAnalysis)
    private let beats = HKUnit.count().unitDivided(by: .minute())

    private var shares: Set<HKSampleType> { [.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)] }

    var writing: Permission {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        return switch store.authorizationStatus(for: .workoutType()) {
        case .notDetermined: .notAsked
        case .sharingAuthorized: .allowed
        default: .denied
        }
    }

    /// Asked before an outing starts, and only for what an outing uses. iOS shows its page once; later calls return at once.
    func ask() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await store.requestAuthorization(toShare: shares, read: [heart])
    }

    func write(_ run: Run) async throws {
        guard writing == .allowed, try await workouts(of: run.id).isEmpty else { return }
        let ride = run.mode == OutingKind.ride.rawValue
        let what = HKWorkoutConfiguration()
        what.activityType = ride ? .cycling : run.mode == OutingKind.run.rawValue ? .running : .hiking
        what.locationType = .outdoor
        let end = run.start + run.elapsed, id = run.id.uuidString
        let workout = HKWorkoutBuilder(healthStore: store, configuration: what, device: .local())
        try await workout.beginCollection(at: run.start)
        let far = HKQuantityType(ride ? .distanceCycling : .distanceWalkingRunning)
        let pauses = run.pauses.filter { $0.upperBound < run.elapsed }
        // One piece of distance for each stretch between pauses: Health takes away the part of a piece that lies in a pause.
        let edges: [Double] = [0] + pauses.flatMap { [$0.lowerBound, $0.upperBound] } + [run.elapsed]
        let pieces: [HKSample] = stride(from: 0, to: edges.count, by: 2).compactMap { i -> HKSample? in
            let m = run.metres(at: edges[i + 1]) - run.metres(at: edges[i])
            return m > 0 ? HKQuantitySample(type: far, quantity: HKQuantity(unit: .meter(), doubleValue: m), start: run.start + edges[i], end: run.start + edges[i + 1]) : nil
        }
        if !pieces.isEmpty, store.authorizationStatus(for: far) == .sharingAuthorized { try await workout.addSamples(pieces) }
        if !pauses.isEmpty {
            try await workout.addWorkoutEvents(pauses.flatMap { p in
                [(HKWorkoutEventType.pause, p.lowerBound), (.resume, p.upperBound)].map { HKWorkoutEvent(type: $0.0, dateInterval: DateInterval(start: run.start + $0.1, duration: 0), metadata: nil) }
            })
        }
        // The outing's id: Health itself keeps one object per sync identifier, and `workouts(of:)` finds it by it.
        var facts: [String: Any] = [HKMetadataKeySyncIdentifier: id, HKMetadataKeySyncVersion: 1, HKMetadataKeyExternalUUID: id]
        if let climb = run.climb { facts[HKMetadataKeyElevationAscended] = HKQuantity(unit: .meter(), doubleValue: climb) }
        try await workout.addMetadata(facts)
        try await workout.endCollection(at: end)
        guard let saved = try await workout.finishWorkout() else { return }
        // Without permission for routes the workout stands on its own.
        let way = run.locations
        guard way.count > 1, store.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized else { return }
        let route = HKWorkoutRouteBuilder(healthStore: store, device: .local())
        try await route.insertRouteData(way)
        try await route.finishRoute(with: saved, metadata: [HKMetadataKeySyncIdentifier: id + "-route", HKMetadataKeySyncVersion: 1])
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
            if let s = try? await HKSampleQueryDescriptor(predicates: [.quantitySample(type: resting, predicate: month)], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)]).result(for: store),
               let latest = s.first {
                let v = s.map { $0.quantity.doubleValue(for: beats) }
                if latest.endDate > now - 2 * 86_400 { t.resting = v[0] }
                if v.count >= 5 { t.usualResting = v.reduce(0, +) / Double(v.count) }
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
            if let birth = try? store.dateOfBirthComponents(), let date = calendar.date(from: birth) { t.age = calendar.dateComponents([.year], from: date, to: now).year }
        }
        t.week = weekRuns.reduce(0) { $0 + $1.2 }
        if !paces.isEmpty { t.usualPace = paces.reduce(0, +) / Double(paces.count) }
        return t
    }

    /// Heart rate as it arrives, from a watch, earphones or a strap that writes to Health.
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)> {
        let store = store, beats = beats
        let query = HKAnchoredObjectQueryDescriptor(predicates: [.quantitySample(type: heart, predicate: HKQuery.predicateForSamples(withStart: start, end: nil))], anchor: nil)
        return AsyncStream { out in
            let task = Task {
                guard HKHealthStore.isHealthDataAvailable() else { return }
                do {
                    for try await update in query.results(for: store) {
                        if let s = update.addedSamples.max(by: { $0.endDate < $1.endDate }) { out.yield((s.quantity.doubleValue(for: beats), s.endDate)) }
                    }
                } catch {}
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
