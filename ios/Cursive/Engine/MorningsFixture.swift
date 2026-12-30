#if DEBUG
import CoreLocation
import Foundation

/// Debug only: `-mornings near|later|cloudy|nosky` (`later`: the best is not the first day) gives Best mornings made-up places and skies with no network: seven around
/// San Francisco, and for any typed town seven around Denver, on Denver's clock.
@MainActor enum MorningsFixture {
    enum Weather { case fog, colour, clear }
    struct Spot: Sendable { var name: String; var lat, lon: Double; var ele: Double; var shot: Int?; var day: Int; var weather: Weather }

    nonisolated static let near = [
        Spot(name: "East Peak", lat: 37.929, lon: -122.578, ele: 784, shot: 0, day: 1, weather: .fog),
        Spot(name: "Mount Davidson", lat: 37.738, lon: -122.454, ele: 282, shot: 1, day: 1, weather: .colour),
        Spot(name: "Rodeo Beach", lat: 37.832, lon: -122.539, ele: 3, shot: 2, day: 2, weather: .colour),
        Spot(name: "Twin Peaks", lat: 37.754, lon: -122.448, ele: 281, shot: 3, day: 2, weather: .clear),
        Spot(name: "Mount Diablo", lat: 37.881, lon: -121.914, ele: 1173, shot: nil, day: 3, weather: .fog),
        Spot(name: "San Bruno Mountain", lat: 37.693, lon: -122.439, ele: 400, shot: 1, day: 4, weather: .clear),
        Spot(name: "Muir Beach Overlook", lat: 37.861, lon: -122.581, ele: 90, shot: 2, day: 6, weather: .colour),
    ]
    nonisolated static let denver = [
        Spot(name: "Lookout Mountain", lat: 39.732, lon: -105.239, ele: 2234, shot: 1, day: 1, weather: .colour),
        Spot(name: "Green Mountain", lat: 39.997, lon: -105.305, ele: 2480, shot: 0, day: 2, weather: .fog),
        Spot(name: "Red Rocks Overlook", lat: 39.665, lon: -105.205, ele: 1950, shot: 3, day: 3, weather: .clear),
        Spot(name: "Mount Falcon", lat: 39.639, lon: -105.239, ele: 2393, shot: nil, day: 4, weather: .colour),
        Spot(name: "Flagstaff Summit", lat: 40.001, lon: -105.308, ele: 2130, shot: 2, day: 5, weather: .clear),
    ]

    static var source: MorningsSource? {
        guard let i = Dump.args.firstIndex(of: "-mornings"), i + 1 < Dump.args.count else { return nil }
        let mode = Dump.args[i + 1]
        return MorningsSource(
            here: { CLLocation(latitude: 37.7749, longitude: -122.4194) },
            town: { _ in (CLLocation(latitude: 39.7392, longitude: -104.9903), "Denver", TimeZone(identifier: "America/Denver")) },
            places: { centre in
                await MainActor.run {
                    (centre.coordinate.longitude < -115 ? near : denver).map { s in
                        let metres = centre.distance(from: CLLocation(latitude: s.lat, longitude: s.lon))
                        return Gem(candidate: Candidate(id: "mornings \(s.name)", name: s.name, kind: s.name.contains("Beach") ? .beach : .peak, metres: metres,
                                                        latitude: s.lat, longitude: s.lon, ele: s.ele), area: nil, shot: s.shot.map { SkyPhotos.all[$0] })
                    }
                }
            },
            ground: { $0.coordinate.longitude < -115 ? 0 : 1_600 },
            sky: { MorningsSky(mode: mode) },
            online: { true })
    }
}

private struct MorningsSky: SkySource {
    var mode: String
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { try await hours(at: place, days: 7) }
    func hours(at place: CLLocationCoordinate2D, days: Int) async throws -> [SkyHour] {
        if mode == "nosky" { throw URLError(.notConnectedToInternet) }
        let spot = (MorningsFixture.near + MorningsFixture.denver).first { abs($0.lat - place.latitude) < 0.0005 }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: place.longitude < -115 ? "America/Los_Angeles" : "America/Denver")!
        let today = cal.startOfDay(for: Clock.now)
        return (0..<days * 24).map { n in
            let date = cal.date(byAdding: .hour, value: n, to: today)!
            var sky = (low: 0.5, mid: 0.95, high: 0.9)
            if mode != "cloudy", let spot, spot.day == n / 24, mode != "later" || spot.name != "East Peak" {
                switch spot.weather {
                case .fog: if (4...10).contains(n % 24) { sky = (0.9, 0.05, 0.1) }
                case .colour: sky = (0.05, 0.6, 0.3)
                case .clear: sky = (0.05, 0.05, 0.1)
                }
            }
            return SkyHour(date: date, low: sky.low, mid: sky.mid, high: sky.high, rain: 0, wind: 3,
                           // As the real forecasts have it: day once the sun is up, so the hour before a sunrise is night.
                           daylight: Sun.altitude(at: date, lat: place.latitude, lon: place.longitude) > -0.833)
        }
    }
}
#endif
