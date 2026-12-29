import CoreLocation
import Foundation

/// What Best mornings asks of the world, so the debug fixture and tests can stand in for it.
struct MorningsSource: Sendable {
    var here: @MainActor () async -> CLLocation?
    var town: @MainActor (String) async -> (location: CLLocation, name: String, zone: TimeZone?)?
    /// The best places around a point, best first, each with its distance from it.
    var places: @Sendable (CLLocation) async throws -> [Gem]
    /// The height of the ground at a point; nil when it cannot be had.
    var ground: @Sendable (CLLocation) async -> Double?
    var sky: @MainActor () -> SkySource
    var online: @MainActor () async -> Bool

    @MainActor static var live: MorningsSource {
        #if DEBUG
        if let fixture = MorningsFixture.source { return fixture }
        #endif
        return MorningsSource(here: { await Here.now() }, town: { await Here.find($0) }, places: { try await best(around: $0, api: PlacesAPI.live) },
                              ground: { await Relief.low(near: $0.coordinate) },
                              sky: { Sky.live }, online: { await Here.online() })
    }

    /// At most this many places are asked about in one search: each needs its own forecast.
    static let most = 12

    /// Places with a wide view (a waterfall has none of the sky) and a photograph, within Discover's near step, hidden ones first.
    static func best(around here: CLLocation, api: PlacesAPI) async throws -> [Gem] {
        func ask(photo: Bool) async throws -> [Gem] {
            let rows = try await api.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude, radius_km: Feed.near,
                                                  kinds: Feed.wide.subtracting([.waterfall]).flatMap(\.server).sorted(), hidden_first: true, photo_only: photo, lim: 30))
            return Feed.order(rows.map(Feed.gem).filter { !Feed.indoors($0.name) }, here: here)
        }
        async let out = Abroad.foreign(here)
        var found: [Gem] = [], failure: (any Error)?
        do {
            found = try await ask(photo: true)
            if found.isEmpty { found = try await ask(photo: false) }
        } catch { failure = error }
        if let failure, failure as? PlacesError == .offline { throw failure }
        // Outside the United States: tops, views and beaches from Apple's maps, those with a photo first; ours across the border after them.
        let foreign = await out
        if foreign || found.isEmpty && failure == nil {
            let abroad = Feed.order(await Abroad.places(around: here, radius: 80_000, kinds: [.peak, .view, .beach, .historicSite], count: 24), here: here)
            found = abroad + (await Abroad.others(found, than: abroad))
        }
        if found.isEmpty, let failure { throw failure }
        return Array(found.prefix(most))
    }
}

/// Forecasts kept in memory for half an hour, asked four at a time.
@MainActor final class Forecasts {
    static let shared = Forecasts()
    static let keep: TimeInterval = 1800, together = 4
    private var kept: [String: (at: Date, hours: [SkyHour])] = [:]

    /// A place with no entry could not be checked.
    func hours(for places: [Gem], from source: SkySource, now: Date = Clock.now) async -> [String: [SkyHour]] {
        kept = kept.filter { now.timeIntervalSince($0.value.at) < Self.keep }
        var waiting = places.filter { kept[$0.id] == nil }.map { (id: $0.id, lat: $0.candidate.latitude, lon: $0.candidate.longitude) }[...]
        let got = await withTaskGroup(of: (String, [SkyHour]?).self) { group in
            var out: [String: [SkyHour]] = [:]
            func next() {
                guard let p = waiting.popFirst() else { return }
                group.addTask { (p.id, try? await source.hours(at: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), days: BestMornings.days)) }
            }
            for _ in 0..<Self.together { next() }
            for await (id, hours) in group { out[id] = hours; next() }
            return out
        }
        for (id, hours) in got where !hours.isEmpty { kept[id] = (now, hours) }
        return Dictionary(places.compactMap { p in kept[p.id].map { (p.id, $0.hours) } }, uniquingKeysWith: { a, _ in a })
    }
}
