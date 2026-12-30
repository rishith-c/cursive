import CoreLocation
import Foundation

/// What Best mornings asks of the world, so the debug fixture and tests can stand in for it.
struct MorningsSource: Sendable {
    var here: @MainActor () async -> CLLocation?
    var town: @MainActor (String) async -> (location: CLLocation, name: String, zone: TimeZone?)?
    /// The best places around a point, best first, each with its distance from it.
    var places: @MainActor @Sendable (CLLocation) async throws -> [Gem]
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

    /// The best places with a wide view within the drive the person allows, the same Home knows of; a waterfall has none of
    /// the sky, and from a canyon one sees little of it. In flat country, where there are hardly any, the sun comes up over a
    /// lake or the open land of a reserve.
    @MainActor static func best(around here: CLLocation, api: PlacesAPI, maps: Bool = true, roads: Roads = .shared) async throws -> [Gem] {
        let wide = Feed.wide.subtracting([.waterfall, .canyon]).union([.historicSite, .cape])
        let first = try await Near.choose(around: here, count: most, only: wide, api: api, maps: maps, roads: roads).best
        guard first.count(where: { $0.candidate.photoFile != nil }) < Near.few else { return first }
        return try await Near.choose(around: here, count: most, only: wide.union([.lake, .natureReserve, .nationalPark, .island]), api: api, maps: maps, roads: roads).best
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
