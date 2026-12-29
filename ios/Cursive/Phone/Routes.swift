import MapKit

extension Point {
    init(_ c: CLLocationCoordinate2D) { self.init(lat: c.latitude, lon: c.longitude) }
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

/// Real ways from Apple Maps: on foot, or on the roads and paths it gives for a bike. Each is as long as the line Apple
/// drew, not as long as was asked for.
enum Routes {
    /// The directions a loop can set out in, one after another: each gives a different loop.
    static let bearings = [0.6, 2.7, 4.8]

    /// One loop of about this distance that starts and ends here and sets out to one side. Nil when Apple Maps has no way,
    /// or none that comes near the distance. Throws when it could not be asked, or nobody waits for it any more.
    static func loop(from home: Point, metres: Double, bearing: Double, by kind: OutingKind = .run) async throws -> Route? {
        // Three places on a circle this long round: streets between them come out at about its length.
        var radius = metres / (2 * .pi), best: Route?
        for _ in 0..<2 {
            let middle = home.moved(east: radius * sin(bearing), north: radius * cos(bearing))
            let stops = [2.0, 4.0].map { k in
                let a = bearing + .pi + k * .pi / 3
                return middle.moved(east: radius * sin(a), north: radius * cos(a))
            }
            let found: Route?
            do { found = try await way([home] + stops + [home], by: kind) } catch {
                // With one in hand, a second look that fails takes nothing away.
                if best != nil, !Task.isCancelled { break }
                throw error
            }
            guard let r = found else { break }
            if abs(r.metres - metres) < abs((best?.metres ?? .infinity) - metres) { best = r }
            if abs(r.metres - metres) < metres * 0.05 { break }
            radius *= min(2, max(0.5, metres / r.metres))
        }
        // Asked for three miles, five is not an answer.
        return best.flatMap { abs($0.metres - metres) <= metres * 0.35 ? $0 : nil }
    }

    /// Whether two are the same way, whatever they are called, and also when one goes round it the other way: most of each
    /// lies beside the other.
    static func same(_ a: Route, _ b: Route) -> Bool {
        func beside(_ p: Route, _ q: Route) -> Bool {
            let line = Measured(p.points)
            return (0..<40).count { gap(line.at(line.length * (Double($0) + 0.5) / 40), q.points) <= 30 } >= 32
        }
        return beside(a, b) && beside(b, a)
    }
    /// Metres from a place to the nearest part of a line.
    private static func gap(_ p: Point, _ line: [Point]) -> Double {
        zip(line, line.dropFirst()).reduce(.infinity) { best, part in
            let b = part.1.offset(from: part.0), q = p.offset(from: part.0), long = b.x * b.x + b.y * b.y
            let k = long > 0 ? min(1, max(0, (q.x * b.x + q.y * b.y) / long)) : 0
            return min(best, hypot(q.x - b.x * k, q.y - b.y * k))
        }
    }

    /// The way through these places, or nil also when Apple Maps could not be asked.
    static func join(_ stops: [Point], by kind: OutingKind = .walk) async -> Route? { try? await way(stops, by: kind) }

    /// The way through these places, a leg after another. Nil when there is none; throws when Apple Maps could not be asked.
    static func way(_ stops: [Point], by kind: OutingKind) async throws -> Route? {
        var points: [Point] = [], said: [Said] = [], bends: [Double] = [], metres = 0.0, roads: [(String, Double)] = []
        for (a, b) in zip(stops, stops.dropFirst()) {
            // Apple answers only so many questions a minute: none for a page that has closed.
            try Task.checkCancellation()
            let ask = MKDirections.Request()
            ask.source = MKMapItem(location: CLLocation(latitude: a.lat, longitude: a.lon), address: nil)
            ask.destination = MKMapItem(location: CLLocation(latitude: b.lat, longitude: b.lon), address: nil)
            ask.transportType = kind == .ride ? .cycling : .walking
            let leg: MKRoute
            do {
                guard let first = try await MKDirections(request: ask).calculate().routes.first else { return nil }
                leg = first
            } catch let e as MKError where e.code == .directionsNotFound || e.code == .placemarkNotFound { return nil }
            let line = Measured(leg.polyline.line)
            // What a step says happens where the step ends: "Take a right onto 5th Ave" is the corner after it. A step is a
            // piece of the same line, so that corner is one of its points, and a turn stands there also after miles. The
            // last one only says that this is the end.
            var i = 0
            for step in leg.steps.dropLast() {
                guard let corner = step.polyline.line.last else { continue }
                i = (i..<line.points.count).min { line.points[$0].distance(to: corner) < line.points[$1].distance(to: corner) } ?? i
                if !step.instructions.isEmpty { said.append(Said(along: metres + line.marks[i], words: step.instructions)) }
            }
            if !points.isEmpty { bends.append(metres) }
            metres += line.length; points += line.points
            roads.append((leg.name, line.length))
        }
        guard points.count > 2, metres > 0 else { return nil }
        let name = (roads.max { $0.1 < $1.1 }?.0 ?? "").replacing(#/ (St|Ave|Rd|Dr|Blvd|Ln|Way|Pl|Ct|Street|Avenue|Road|Drive|Boulevard|Lane)\.?$/#, with: "")
        return made(points, said, bends: bends, name: name.isEmpty ? "Your Loop" : name + " Loop")
    }

    /// What Apple says at a place on the way: "Take a right onto Baker Street".
    struct Said: Equatable { var along: Double, words: String }

    /// A route out of a line and what was said along it. A place the way was led through can lie in a side street: then the
    /// way goes in and comes straight back out, and nobody running a loop does. Those stretches are taken out.
    static func made(_ points: [Point], _ said: [Said], bends: [Double] = [], name: String) -> Route {
        var points = points, said = said, gone = 0.0
        for bend in bends {
            let line = Measured(points), at = bend - gone, s = spur(line, at: at)
            guard s > 0 else { continue }
            let into = line.at(at - s), out = line.at(at + s), step = into.distance(to: out)
            points = line.points.indices.filter { line.marks[$0] < at - s }.map { line.points[$0] } + [into, out] + line.points.indices.filter { line.marks[$0] > at + s }.map { line.points[$0] }
            // What is said inside goes with it, and so does the turn into it when there is one out of it: that one is said
            // at its mouth, where the way now goes on.
            let leaves = said.contains { $0.along > at + s - 25 && $0.along <= at + s + 25 }
            said = said.compactMap { x in
                if x.along > at + s { return Said(along: x.along - 2 * s + step, words: x.words) }
                if x.along > at + s - 25 { return Said(along: at - s + step / 2, words: x.words) }
                return x.along > at - s - (leaves ? min(25, s) : 0) ? nil : x
            }
            gone += 2 * s - step
        }
        // Only real turns: the shape of the line decides left or right.
        let turns = said.compactMap { x in Route.way(points, at: x.along).map { Turn(along: x.along, way: $0, road: road(in: x.words)) } }
        return Route(name: name, metres: Measured(points).length, points: points, turns: turns)
    }
    /// How far before a place, and as far after it, the way is one and the same street, there and back. 0 when it goes on.
    private static func spur(_ line: Measured, at bend: Double) -> Double {
        var s = 0.0
        while s + 5 <= min(bend, line.length - bend), line.at(bend - s - 5).distance(to: line.at(bend + s + 5)) <= min(15, max(6, (s + 5) * 0.35)) { s += 5 }
        return s >= 10 ? s : 0
    }
    /// The road that Apple names. Empty when it names none ("Take a left"), or no road ("Take a right onto the path").
    static func road(in words: String) -> String {
        words.firstMatch(of: #/\b(?:onto|on to|on) ([\p{Lu}\d].*?)(?: towards? .*)?$/#).map { String($0.1) } ?? ""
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

/// The loops found so far for one distance from one place.
struct Loops: Equatable, Sendable {
    let home: Point, asked: Double
    private(set) var all: [Route] = []
    /// The one looked at.
    var at = 0
    /// How many of `Routes.bearings` were asked for: with all of them there is nothing left to ask.
    private(set) var tried = 0
    var finished: Bool { tried >= Routes.bearings.count }
    var one: Route? { all.indices.contains(at) ? all[at] : nil }

    init(home: Point, asked: Double) { self.home = home; self.asked = asked }

    /// An answer for the next direction. The closest length comes first, but the one looked at stays where it is; what is
    /// there already is not added again.
    mutating func add(_ route: Route?) {
        tried += 1
        guard let route, !all.contains(where: { Routes.same($0, route) }) else { return }
        let seen = one.map { _ in all.remove(at: at) }
        all.append(route); sort()
        if let seen { all.insert(seen, at: min(at, all.count)) }
    }
    /// Looked at anew: the closest one first again.
    mutating func restart() { at = 0; sort() }
    private mutating func sort() { all.sort { abs($0.metres - asked) < abs($1.metres - asked) } }

    /// As good as asked again: the same distance, from within a street's width of the same place.
    func fits(_ home: Point, _ asked: Double) -> Bool { abs(self.asked - asked) < 1 && self.home.distance(to: home) < 50 }
}

/// A line with the metres to each of its points.
struct Measured {
    let points: [Point], marks: [Double]
    init(_ points: [Point]) {
        self.points = points
        var sum = 0.0
        marks = points.isEmpty ? [] : [0] + zip(points, points.dropFirst()).map { sum += $0.distance(to: $1); return sum }
    }
    var length: Double { marks.last ?? 0 }
    /// From its start to so much of it, 0 to 1.
    func first(_ part: Double) -> [Point] {
        guard part < 1 else { return points }
        return points.indices.prefix { marks[$0] < length * part }.map { points[$0] } + [at(length * part)]
    }
    /// The place so many metres along. The ends hold.
    func at(_ d: Double) -> Point {
        guard let i = marks.firstIndex(where: { $0 >= d }) else { return points.last ?? Point(lat: 0, lon: 0) }
        guard i > 0, marks[i] > marks[i - 1] else { return points[i] }
        let k = (d - marks[i - 1]) / (marks[i] - marks[i - 1]), a = points[i - 1], b = points[i]
        return Point(lat: a.lat + (b.lat - a.lat) * k, lon: a.lon + (b.lon - a.lon) * k)
    }
}

private extension MKPolyline {
    var line: [Point] { let p = points(); return (0..<pointCount).map { Point(p[$0].coordinate) } }
}
