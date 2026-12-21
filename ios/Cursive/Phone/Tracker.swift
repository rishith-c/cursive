import Foundation
import Observation
import SwiftData

/// The one outing being recorded. It lives as long as the app, not as long as a screen, so leaving the tracking screen
/// or a redraw never touches the recording.
@MainActor @Observable final class Tracker {
    private(set) var live: LiveRun?
    /// Why the last outing could not be kept, if it could not.
    private(set) var failure: String?
    @ObservationIgnored let outings: Outings
    @ObservationIgnored let health = Health()
    static var units: Units { Locale.current.measurementSystem == .metric ? .kilometres : .miles }

    init(_ context: ModelContext) { outings = Outings(context) }

    /// Starts recording an outing. One at a time: while one runs, this does nothing.
    func start(_ plan: Plan, kind: OutingKind = .hike) {
        guard live == nil else { return }
        let route = plan.walk.count > 1
            ? Route(name: plan.placeName, metres: plan.walkMetres ?? 0, points: plan.walk.map { Point(lat: $0[0], lon: $0[1]) }, turns: []) : nil
        let run = LiveRun(plan: plan, kind: kind, name: plan.placeName, target: plan.walkMetres ?? 0, route: route, units: Self.units)
        live = run
        run.begin(health: health)
    }

    /// Stops and keeps the outing on the phone, before any screen shows it.
    @discardableResult func finish() -> Run? {
        guard let live else { return nil }
        let run = live.finish()
        if let plan = live.plan, live.demo == nil {
            do { try outings.save(run, plan: plan); failure = nil } catch { failure = "This outing could not be saved. \(error.localizedDescription)" }
        }
        self.live = nil
        return run
    }
}
