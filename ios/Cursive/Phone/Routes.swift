import MapKit

extension Point {
    init(_ c: CLLocationCoordinate2D) { self.init(lat: c.latitude, lon: c.longitude) }
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

/// Real walking routes from Apple Maps. The distance shown is the one Apple found, not the one asked for.
enum Routes {
    /// Up to three different loops, nearest to the asked distance first.
    static func loops(from home: Point, metres: Double, by place: Point?) async -> [Route] {
        if let place {
            // Out to the place and home again, with the way home pushed aside so it is not the same street if there is another.
            let o = place.offset(from: home), side = 0.25
            let back = home.moved(east: o.x / 2 - o.y * side, north: o.y / 2 + o.x * side)
            return [await join([home, place, back, home])].compactMap { $0 }
        }
        var found: [Route] = []
        for bearing in [0.6, 2.7, 4.8] {
            var radius = metres / (2 * .pi) * 0.8, best: Route?
            for _ in 0..<2 {
                let middle = home.moved(east: radius * sin(bearing), north: radius * cos(bearing))
                let stops = [2.0, 4.0].map { k in
                    let a = bearing + .pi + k * .pi / 3
                    return middle.moved(east: radius * sin(a), north: radius * cos(a))
                }
                guard let r = await join([home] + stops + [home]) else { break }
                if abs(r.metres - metres) < abs((best?.metres ?? .infinity) - metres) { best = r }
                if abs(r.metres - metres) < metres * 0.05 { break }
                radius *= metres / r.metres
            }
            if let best, !found.contains(where: { $0.name == best.name && abs($0.metres - best.metres) < 100 }) { found.append(best) }
        }
        return found.sorted { abs($0.metres - metres) < abs($1.metres - metres) }
    }

    static func join(_ stops: [Point]) async -> Route? {
        var points: [Point] = [], marks: [(Double, String)] = [], metres = 0.0, roads: [(String, Double)] = []
        for (a, b) in zip(stops, stops.dropFirst()) {
            let ask = MKDirections.Request()
            ask.source = MKMapItem(location: CLLocation(latitude: a.lat, longitude: a.lon), address: nil)
            ask.destination = MKMapItem(location: CLLocation(latitude: b.lat, longitude: b.lon), address: nil)
            ask.transportType = .walking
            guard let leg = try? await MKDirections(request: ask).calculate().routes.first else { return nil }
            var along = metres
            for step in leg.steps {
                if !step.instructions.isEmpty, step.distance > 0 { marks.append((along, step.instructions)) }
                along += step.distance
            }
            metres += leg.distance
            roads.append((leg.name, leg.distance))
            points += leg.polyline.points().withMemoryRebound(to: MKMapPoint.self, capacity: leg.polyline.pointCount) { p in
                (0..<leg.polyline.pointCount).map { Point(p[$0].coordinate) }
            }
        }
        guard points.count > 2, metres > 0 else { return nil }
        // Only real turns: the shape of the line decides left or right.
        let turns = marks.compactMap { mark, words in
            Route.way(points, at: mark).map { Turn(along: mark, way: $0, road: words.replacing(#/^.*\bonto /#, with: "")) }
        }
        var name = roads.max { $0.1 < $1.1 }?.0 ?? ""
        name = name.replacing(#/ (St|Ave|Rd|Dr|Blvd|Ln|Way|Pl|Ct|Street|Avenue|Road|Drive|Boulevard|Lane)\.?$/#, with: "")
        return Route(name: name.isEmpty ? "Your Loop" : name + " Loop", metres: metres, points: points, turns: turns)
    }

    /// The nearest real match for a named place or a kind of place.
    static func find(_ words: String, near home: Point, within metres: Double) async -> (name: String, point: Point)? {
        let ask = MKLocalSearch.Request()
        ask.naturalLanguageQuery = words
        ask.region = MKCoordinateRegion(center: home.coordinate, latitudinalMeters: metres * 2, longitudinalMeters: metres * 2)
        guard let items = try? await MKLocalSearch(request: ask).start().mapItems else { return nil }
        return items.map { ($0.name ?? words, Point($0.location.coordinate)) }
            .filter { $0.1.distance(to: home) <= metres }.min { $0.1.distance(to: home) < $1.1.distance(to: home) }
    }
}
