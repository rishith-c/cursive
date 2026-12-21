import CoreLocation
import MapKit
import SwiftUI

/// A place worth going to, ready to show.
struct Gem: Identifiable, Hashable, Sendable {
    var candidate: Candidate
    var area: String?
    var id: String { candidate.id }
    var name: String { candidate.name }
    var kind: Kind { candidate.kind }
    var coordinate: CLLocationCoordinate2D { .init(latitude: candidate.latitude, longitude: candidate.longitude) }
    var distance: String {
        Measurement(value: candidate.metres, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }
    /// A link anyone can open, in Apple Maps on a Mac or iPhone or in a browser.
    var mapsLink: URL {
        var c = URLComponents(string: "https://maps.apple.com/")!
        c.queryItems = [.init(name: "q", value: name), .init(name: "ll", value: "\(candidate.latitude),\(candidate.longitude)")]
        return c.url!
    }
}

extension Kind {
    /// Apple Maps categories for this kind, or nil when Maps has none and it is found by words instead.
    var categories: [MKPointOfInterestCategory]? {
        switch self {
        case .view: [.scenicView, .landmark]
        case .beach: [.beach]
        case .park: [.park]
        case .cafe: [.cafe]
        case .trail: [.hiking]
        case .nationalPark: [.nationalPark, .nationalMonument]
        case .bakery: [.bakery]
        case .thrift, .records, .gear: nil
        }
    }
    var words: String {
        switch self { case .thrift: "thrift store"; case .records: "record store"; case .gear: "outdoor gear store"; default: title }
    }
}

/// Finds gems around a place with Apple Maps, on this phone. No server.
@MainActor final class GemFinder {
    private var items: [String: MKMapItem] = [:]
    private var scenes: [String: MKLookAroundScene] = [:]

    func find(around here: CLLocation, radius: Double, kinds: [Kind], count: Int = 30) async -> [Gem] {
        // Each search runs at once and writes here; the results never leave the main actor.
        var found: [Candidate] = []
        let searches = kinds.map { kind in
            Task { @MainActor in
                for item in await Self.search(kind, around: here, radius: radius) {
                    guard let name = item.name else { continue }
                    let c = item.location.coordinate
                    let id = item.identifier?.rawValue ?? "\(name)@\(c.latitude),\(c.longitude)"
                    items[id] = item
                    found.append(Candidate(id: id, name: name, kind: kind, metres: item.location.distance(from: here), latitude: c.latitude, longitude: c.longitude))
                }
            }
        }
        for s in searches { await s.value }
        // Look Around counts in the ranking, so ask for it for the likely ones only.
        let likely = Hidden.rank(found, radius: radius, count: count * 2)
        let looks = likely.filter { scenes[$0.id] == nil }.map { c in
            Task { @MainActor in
                let request = items[c.id].map { MKLookAroundSceneRequest(mapItem: $0) } ?? MKLookAroundSceneRequest(coordinate: .init(latitude: c.latitude, longitude: c.longitude))
                if let scene = try? await request.scene { scenes[c.id] = scene }
            }
        }
        for l in looks { await l.value }
        let ranked = Hidden.rank(likely.map { c in var c = c; c.lookAround = scenes[c.id] != nil; return c }, radius: radius, count: count)
        return ranked.map { Gem(candidate: $0, area: items[$0.id]?.addressRepresentations?.cityName) }
    }

    private static func search(_ kind: Kind, around here: CLLocation, radius: Double) async -> [MKMapItem] {
        if let categories = kind.categories {
            let request = MKLocalPointsOfInterestRequest(center: here.coordinate, radius: radius)
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: categories)
            return (try? await MKLocalSearch(request: request).start().mapItems) ?? []
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = kind.words
        request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: radius * 2, longitudinalMeters: radius * 2)
        request.resultTypes = .pointOfInterest
        return (try? await MKLocalSearch(request: request).start().mapItems) ?? []
    }

    /// A real street-level picture of the place, kept on this phone after the first time.
    func photo(for gem: Gem) async -> UIImage? {
        let file = URL.cachesDirectory.appending(path: "gems", directoryHint: .isDirectory)
            .appending(path: gem.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! + ".jpg")
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) { return image }
        guard let scene = scenes[gem.id] else { return nil }
        let options = MKLookAroundSnapshotter.Options()
        options.size = CGSize(width: 900, height: 600)
        guard let image = try? await MKLookAroundSnapshotter(scene: scene, options: options).snapshot.image else { return nil }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? image.jpegData(compressionQuality: 0.85)?.write(to: file, options: .atomic)
        return image
    }

    /// Opens Apple Maps with directions to the gem.
    func directions(to gem: Gem) {
        let item = items[gem.id] ?? {
            let i = MKMapItem(location: CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude), address: nil)
            i.name = gem.name
            return i
        }()
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }
}

/// Where the phone is, once.
@MainActor enum Here {
    static let manager = CLLocationManager()
    static func now() async -> CLLocation? {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location { return location }
                if update.authorizationDenied || update.authorizationRestricted { return nil }
            }
        } catch {}
        return nil
    }
}
