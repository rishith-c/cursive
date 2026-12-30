import CoreLocation
import MapKit

/// Where one drives to. The middle of a park can lie on a hillside that only another road comes near: for Alum Rock Park
/// in San Jose that made a quarter of an hour into almost a whole one. Apple Maps knows where its entrance is. The drive on
/// a row, the time to leave and the Directions button all go to the same spot.
@MainActor enum Entrance {
    private static var kept: [String: CLLocation] = [:]
    /// Land one enters somewhere. Anything else is where its point is.
    private static let areas: Set<Kind> = [.park, .nationalPark, .natureReserve, .garden, .lake]

    /// The spot as far as it is known now; the place's own point until then.
    static func known(_ gem: Gem) -> CLLocation {
        kept[gem.id] ?? Roads.shared.entrance(of: gem.id) ?? CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude)
    }

    static func of(_ gem: Gem) async -> CLLocation {
        let own = CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude)
        guard areas.contains(gem.kind), gem.candidate.gate != true, kept[gem.id] == nil, Roads.shared.entrance(of: gem.id) == nil else { return known(gem) }
        #if DEBUG
        if PlacesAPI.fixture != nil { return own }
        #endif
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = gem.name; r.resultTypes = .pointOfInterest
        r.region = MKCoordinateRegion(center: own.coordinate, latitudinalMeters: 24_000, longitudinalMeters: 24_000)
        // Without an answer it is asked again next time.
        guard let items = try? await MKLocalSearch(request: r).start().mapItems else { return own }
        let words = PlaceSearch.words(gem.name)
        let found = items.first { i in
            let other = PlaceSearch.words(i.name ?? "")
            return (other == words || Near.alike(other, words)) && i.location.distance(from: own) < 15_000
        }
        kept[gem.id] = found?.location ?? own
        return kept[gem.id] ?? own
    }
}
