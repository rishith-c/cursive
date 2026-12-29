import CoreLocation
import MapKit

extension Wish.Spot {
    var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }

    /// Where the place is that a sentence names, as Apple's maps know it. After "near" the nearest whose name holds the words
    /// does ("tahoe"); else it is just that name, or one within a day's drive.
    @MainActor static func find(_ wish: Wish, from here: CLLocation?) async -> Wish.Spot? {
        for name in wish.names {
            let r = MKLocalSearch.Request()
            r.naturalLanguageQuery = PlaceSearch.whole(name)
            r.resultTypes = [.address, .physicalFeature]
            r.addressFilter = MKAddressFilter(including: [.locality, .subLocality, .administrativeArea, .subAdministrativeArea, .country])
            if let here { r.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 600_000, longitudinalMeters: 600_000) }
            guard let found = try? await MKLocalSearch(request: r).start() else { continue }
            for item in found.mapItems {
                guard let title = item.name?.bare else { continue }
                let fit = Self.fit(name, title), far = here.map { item.location.distance(from: $0) } ?? .infinity
                guard fit == 3 || fit > 0 && (wish.said == true || far < 600_000) else { continue }
                // The map shows all of it: half of what it shows is how far it reaches.
                let span = found.boundingRegion.span, wide = found.mapItems.count == 1 ? max(span.latitudeDelta, span.longitudeDelta * cos(item.location.coordinate.latitude * .pi / 180)) * 111_000 / 2 : 0
                return Wish.Spot(name: title, lat: item.location.coordinate.latitude, lon: item.location.coordinate.longitude, wide: min(400_000, max(0, wide)))
            }
        }
        return nil
    }

    /// `PlaceSearch.fit`, but "Lisbon, Portugal" and "Portland Oregon" are Lisbon and Portland: the maps name the town alone.
    nonisolated static func fit(_ name: String, _ title: String) -> Int {
        let said = PlaceSearch.words(name), town = PlaceSearch.words(title.split(separator: ",").first.map(String.init) ?? title).count
        let first = town > 0 && town < said.count ? PlaceSearch.fit(said.prefix(town).joined(separator: " "), title) : 0
        return first == 3 ? 3 : PlaceSearch.fit(name, title)
    }
}
