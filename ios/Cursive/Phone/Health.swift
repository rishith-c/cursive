import Foundation
import HealthKit

/// What an outing needs of Health. A protocol, so tests have one of their own.
@MainActor protocol HealthLog: AnyObject {
    func ask() async
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)>
}

/// Reads Health. Nothing is written and nothing leaves the phone.
/// Health never says that reading was refused, so "no data" and "not allowed" look the same.
@MainActor final class Health: HealthLog {
    private let store = HKHealthStore()
    private let heart = HKQuantityType(.heartRate), resting = HKQuantityType(.restingHeartRate), sleep = HKCategoryType(.sleepAnalysis)
    private let beats = HKUnit.count().unitDivided(by: .minute())

    /// Asked before an outing starts, and only for what an outing uses. iOS shows its page once; later calls return at once.
    func ask() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await store.requestAuthorization(toShare: [], read: [heart])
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
