import CoreLocation
import MapKit

/// Builds a plan with Apple Maps: the drive, the walk from the road, parking and a coffee stop that is not a chain.
@MainActor enum Planner {
    enum Outcome {
        case plan(Plan)
        /// The chosen time cannot be made, leaving now (audit 6); with the drive and walk it was judged by.
        case late(Legs)
        /// No time in the days asked for fits.
        case none
    }

    static func build(_ gem: Gem, wish: Wish, sky: SkyCall?, from here: CLLocation, weather: SkySource? = nil, at chosen: Date? = nil, now: Date = Clock.now, legs known: Legs? = nil) async -> Outcome {
        let destination = CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude)
        var legs = if let known { known } else { await travel(to: gem, from: here) }
        let first = PlanMath.earliest(now: now, lead: PlanMath.lead(legs, metres: gem.candidate.metres))
        if let chosen, chosen < first { return .late(legs) }
        legs.parkingName = await parking(for: gem, legs)
        let end = end(of: legs, gem)
        // Coffee near the far end of the drive, so it is on the way back.
        let coffeeAt = legs.drive.count > 4 ? legs.drive[legs.drive.count * 3 / 4] : [end.latitude, end.longitude]
        if let cafe = await nearest(.cafe, around: .init(latitude: coffeeAt[0], longitude: coffeeAt[1]), within: 4_000, skipChains: true) {
            legs.coffeeName = cafe.name; legs.coffeeTown = cafe.addressRepresentations?.cityName
        }
        let hours = (try? await (weather ?? Sky.live).hours(at: destination.coordinate)) ?? []
        let lat = destination.coordinate.latitude, lon = destination.coordinate.longitude
        let picked = chosen.map { ($0, PlanMath.name(for: $0, gem: gem, sky: sky, hours: hours, lat: lat, lon: lon)) }
        guard let (moment, name) = picked ?? PlanMath.moment(for: wish, sky: sky, hours: hours, lat: lat, lon: lon, now: now, ready: first.timeIntervalSince(now))
        else { return .none }
        return .plan(PlanMath.make(place: gem, wish: wish, moment: moment, momentName: name, legs: legs, sky: sky, hours: hours))
    }

    /// The car park nearest to where the drive ends, if there is one within 800 m.
    static func parking(for gem: Gem, _ legs: Legs) async -> String? { await nearest(.parking, around: end(of: legs, gem), within: 800)?.name }
    private static func end(of legs: Legs, _ gem: Gem) -> CLLocationCoordinate2D {
        legs.drive.last.map { .init(latitude: $0[0], longitude: $0[1]) } ?? gem.coordinate
    }

    /// Each place's drive as first measured, for 20 minutes: the place page, the sky screen, the builder and the ticket
    /// all say the same number (coordinator's photos: 72 min on the place page, 71 on the ticket).
    private static var kept: [String: (legs: Legs, at: Date, from: CLLocation)] = [:]

    /// The drive there, and the walk from where the road ends.
    static func travel(to gem: Gem, from here: CLLocation) async -> Legs {
        if let k = kept[gem.id], Date.now.timeIntervalSince(k.at) < 20 * 60, k.from.distance(from: here) < 2_000 { return k.legs }
        let legs = await measure(to: gem, from: here)
        if legs.driveSeconds != nil { kept[gem.id] = (legs, .now, here) }
        return legs
    }

    private static func measure(to gem: Gem, from here: CLLocation) async -> Legs {
        #if DEBUG
        // -drive 68: a drive of that many minutes, instead of Apple Maps.
        if let i = Dump.args.firstIndex(of: "-drive"), i + 1 < Dump.args.count, let m = Double(Dump.args[i + 1]) {
            if Dump.slow > 0 { try? await Task.sleep(for: .seconds(Dump.slow)) }
            return Legs(driveSeconds: m * 60)
        }
        #endif
        let destination = CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude)
        var legs = Legs()
        let request = MKDirections.Request()
        request.source = MKMapItem(location: here, address: nil)
        request.destination = MKMapItem(location: destination, address: nil)
        request.transportType = .automobile
        if let route = try? await MKDirections(request: request).calculate().routes.first {
            legs.driveSeconds = route.expectedTravelTime; legs.driveMetres = route.distance
            legs.drive = points(route.polyline, every: 20)
            // The walk from where the road ends.
            if let end = legs.drive.last.map({ CLLocation(latitude: $0[0], longitude: $0[1]) }), end.distance(from: destination) > 80 {
                let w = MKDirections.Request()
                w.source = MKMapItem(location: end, address: nil); w.destination = MKMapItem(location: destination, address: nil); w.transportType = .walking
                if let walk = try? await MKDirections(request: w).calculate().routes.first {
                    legs.walkSeconds = walk.expectedTravelTime; legs.walkMetres = walk.distance; legs.walk = points(walk.polyline, every: 1)
                }
            }
        }
        return legs
    }

    private static func nearest(_ category: MKPointOfInterestCategory, around c: CLLocationCoordinate2D, within metres: Double, skipChains: Bool = false) async -> MKMapItem? {
        let r = MKLocalPointsOfInterestRequest(center: c, radius: metres)
        r.pointOfInterestFilter = MKPointOfInterestFilter(including: [category])
        let here = CLLocation(latitude: c.latitude, longitude: c.longitude)
        let items = (try? await MKLocalSearch(request: r).start().mapItems) ?? []
        return items.filter { !skipChains || !Hidden.isChain($0.name ?? "") }.min { $0.location.distance(from: here) < $1.location.distance(from: here) }
    }

    private static func points(_ line: MKPolyline, every n: Int) -> [[Double]] {
        let all = line.coordinates
        return all.enumerated().filter { $0.offset % n == 0 || $0.offset == all.count - 1 }.map { [$0.element.latitude, $0.element.longitude] }
    }
}

extension MKMultiPoint {
    var coordinates: [CLLocationCoordinate2D] {
        var list = [CLLocationCoordinate2D](repeating: .init(), count: pointCount)
        getCoordinates(&list, range: NSRange(location: 0, length: pointCount))
        return list
    }
}
