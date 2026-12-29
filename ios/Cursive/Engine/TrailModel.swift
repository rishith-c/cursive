import CoreLocation
import Observation
import SwiftUI
import WeatherKit

/// The weather at a place and the walk to it, read once for its page.
@MainActor @Observable final class TrailModel {
    enum Forecast: Equatable { case waiting, none, ready(TrailWeather) }
    private(set) var forecast = Forecast.waiting
    private(set) var hike: Hike?
    /// Official warnings Apple Maps has for the way there.
    private(set) var onTheWay: [TrailWarning] = []
    var weather: TrailWeather? { if case .ready(let w) = forecast { w } else { nil } }

    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var read = Date.distantPast
    /// Read less than half an hour ago.
    var fresh: Bool { weather != nil && Clock.now.timeIntervalSince(read) < 1_800 }

    /// Asked for in a task of its own: a page pushed over the one that asks ends that page's task, and it waits for the
    /// same forecast. Coming back keeps what is there.
    func load(_ at: CLLocationCoordinate2D, from source: TrailSource = Trail.live) async {
        if fresh { return }
        if asking == nil {
            if weather == nil { forecast = .waiting }
            asking = Task {
                do {
                    let w = try await source.weather(at: at, now: Clock.now)
                    forecast = w.hours.isEmpty ? .none : .ready(w); read = Clock.now
                } catch { if weather == nil { forecast = .none } }
                asking = nil
            }
        }
        await asking?.value
    }
    func measure(_ legs: Legs) async {
        onTheWay = (legs.notices ?? []).compactMap(TrailWarning.init(notice:))
        if hike == nil { hike = await Hike.measure(legs.walk, metres: legs.walkMetres) }
    }
    /// What is said of a time: the forecast's own warnings, then those on the way; each name once. They come without hours,
    /// so on a page about a morning further off they would only be today's.
    func warnings(for time: Date?, onTheWayOnly: Bool = false) -> [TrailWarning] {
        if let time, !Trail.soon(time, now: Clock.now) { return [] }
        let forecast = onTheWayOnly ? [] : weather?.warnings ?? []
        return (forecast + onTheWay).reduce(into: []) { all, w in
            if !all.contains(where: { $0.title.caseInsensitiveCompare(w.title) == .orderedSame }) { all.append(w) }
        }
    }

    /// When you would set off for the time the page advises. The forecast is waited for, up to three seconds.
    func leaving(for gem: Gem, goal: Date?) async -> Date? {
        for _ in 0..<15 where forecast == .waiting { try? await Task.sleep(for: .milliseconds(200)) }
        return verdict(gem, for: goal).map { Planner.leaving(for: $0.window.start, gem) }
    }

    /// Whole hours out, there and back; two when the walk is not known.
    var hours: Int { hike.map { max(1, Int(($0.seconds / 3_600).rounded(.up))) } ?? 2 }

    /// `goal`: a time to be at the top for, so the walk starts before it; without one, the best time.
    func verdict(_ gem: Gem, for goal: Date?) -> Trail.Verdict? {
        guard let weather else { return nil }
        let start = goal.map { $0 - (hike?.seconds ?? 0) / 2 }.flatMap { $0 > Clock.now ? $0 : nil }
        return Trail.verdict(weather, lasting: hours, at: start, now: Clock.now, lat: gem.candidate.latitude, lon: gem.candidate.longitude, calendar: gem.calendar)
    }
}
