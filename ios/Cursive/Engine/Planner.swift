import CoreLocation
import MapKit

/// Builds a plan with Apple Maps: the drive, the walk from the road and parking.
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
        var legs = if let known { known } else { await travel(to: gem, from: here, leaving: chosen.map { leaving(for: $0, gem, now: now) }) }
        let first = PlanMath.earliest(now: now, lead: PlanMath.lead(legs, metres: gem.candidate.metres))
        if let chosen, chosen < first { return .late(legs) }
        let hours = (try? await (weather ?? Sky.live).hours(at: destination.coordinate, reaching: chosen)) ?? []
        let lat = destination.coordinate.latitude, lon = destination.coordinate.longitude
        let picked = chosen.map { ($0, PlanMath.name(for: $0, gem: gem, sky: sky, hours: hours, lat: lat, lon: lon, calendar: gem.calendar)) }
        guard let (moment, name) = picked ?? PlanMath.moment(for: wish, sky: sky, hours: hours, lat: lat, lon: lon, now: now, ready: first.timeIntervalSince(now), calendar: gem.calendar)
        else { return .none }
        // A time found here, not chosen: the drive is measured again for the hour you would leave.
        if chosen == nil, known == nil {
            let then = await travel(to: gem, from: here, leaving: leaving(for: moment, gem, now: now))
            if then.driveSeconds != nil, now + PlanMath.lead(then, metres: gem.candidate.metres) <= moment { legs = then }
        }
        legs.parkingName = await parking(for: gem, legs)
        return .plan(PlanMath.make(place: gem, wish: wish, moment: moment, momentName: name, legs: legs, sky: sky, hours: hours))
    }

    /// Keeps a plan that was just made. Made before for the same place and minute it stays that plan, with the friends in it.
    static func keep(_ made: Plan, _ social: Social) async throws -> Plan {
        var p = made
        let old = PlanStore.kept(for: p).flatMap { social.mayMove($0) ? $0 : nil }
        if let old { p.id = old.id }
        try await social.move(p)
        if old == nil { Planned.add() }
        return p
    }

    /// The car park nearest to where the drive ends, if there is one within 800 m.
    static func parking(for gem: Gem, _ legs: Legs) async -> String? { await nearest(.parking, around: end(of: legs, gem), within: 800)?.name }
    private static func end(of legs: Legs, _ gem: Gem) -> CLLocationCoordinate2D {
        legs.drive.last.map { .init(latitude: $0[0], longitude: $0[1]) } ?? gem.coordinate
    }

    /// Each place's drive as first measured, for 20 minutes: the place page, the sky screen, the builder and the ticket
    /// all say the same number (coordinator's photos: 72 min on the place page, 71 on the ticket).
    private static var kept: [String: (legs: Legs, at: Date, from: CLLocation, leaving: Date)] = [:]
    /// What Apple Maps is being asked right now.
    private static var asking: [String: Task<Legs, Never>] = [:]

    /// When to set off to be there at `moment`, roughly.
    static func leaving(for moment: Date, _ gem: Gem, now: Date = Clock.now) -> Date {
        max(now, moment - PlanMath.lead(kept[gem.id]?.legs, metres: gem.candidate.metres))
    }

    /// The drive there, and the walk from where the road ends. `leaving` is when you set off: Apple Maps answers for the
    /// traffic and the closed gates of that hour (a summit road shut until 7 AM is a longer walk to its sunrise). Without
    /// it, the drive measured last is as good.
    static func travel(to gem: Gem, from here: CLLocation, leaving: Date? = nil) async -> Legs {
        if let k = kept[gem.id], Date.now.timeIntervalSince(k.at) < 20 * 60, k.from.distance(from: here) < 2_000,
           leaving.map({ abs(k.leaving.timeIntervalSince($0)) < 45 * 60 }) ?? true { return k.legs }
        // In a task of its own: a page pushed over the one that asks ends that page's task, and both want the answer.
        let key = "\(gem.id) \(leaving.map { Int($0.timeIntervalSince1970 / 900) } ?? 0)"
        let task = asking[key] ?? Task { await measure(to: gem, from: here, leaving: leaving) }
        asking[key] = task
        let legs = await task.value
        asking[key] = nil
        if legs.driveSeconds != nil { kept[gem.id] = (legs, .now, here, leaving ?? Clock.now) }
        return legs
    }

    private static func measure(to gem: Gem, from here: CLLocation, leaving: Date?) async -> Legs {
        #if DEBUG
        // -drive 68: a drive of that many minutes, instead of Apple Maps.
        if let i = Dump.args.firstIndex(of: "-drive"), i + 1 < Dump.args.count, let m = Double(Dump.args[i + 1]) {
            if Dump.slow > 0 { try? await Task.sleep(for: .seconds(Dump.slow)) }
            return Legs(driveSeconds: m * 60)
        }
        #endif
        let destination = await Entrance.of(gem)
        var legs = Legs()
        legs.away = here.distance(from: destination)
        let request = MKDirections.Request()
        request.source = MKMapItem(location: here, address: nil)
        request.destination = MKMapItem(location: destination, address: nil)
        request.transportType = .automobile
        if let leaving, leaving.timeIntervalSince(.now) > 30 * 60 { request.departureDate = leaving }
        if let route = try? await MKDirections(request: request).calculate().routes.first {
            legs.driveSeconds = route.expectedTravelTime; legs.driveMetres = route.distance
            legs.notices = route.advisoryNotices.isEmpty ? nil : route.advisoryNotices
            // Apple's drive now goes on past the car park, on foot, to the place itself: only its driven steps are the drive.
            let feet = route.steps.filter { $0.transportType == .walking }
            let driven = feet.isEmpty ? route.polyline.coordinates : route.steps.filter { $0.transportType != .walking }.flatMap(\.polyline.coordinates)
            legs.drive = points(driven.isEmpty ? route.polyline.coordinates : driven, every: 20)
            // The walk from where the road ends.
            if let end = legs.drive.last.map({ CLLocation(latitude: $0[0], longitude: $0[1]) }), end.distance(from: destination) > 80 {
                let w = MKDirections.Request()
                w.source = MKMapItem(location: end, address: nil); w.destination = MKMapItem(location: destination, address: nil); w.transportType = .walking
                if let walk = try? await MKDirections(request: w).calculate().routes.first, walk.distance > 0 {
                    legs.walkSeconds = walk.expectedTravelTime; legs.walkMetres = walk.distance; legs.walk = points(walk.polyline.coordinates, every: 1)
                } else if !feet.isEmpty {
                    // No answer for the walk alone: its own steps, at 5 km an hour.
                    let metres = feet.map(\.distance).reduce(0, +)
                    legs.walkSeconds = metres / 1.39; legs.walkMetres = metres; legs.walk = points(feet.flatMap(\.polyline.coordinates), every: 1)
                }
                if !feet.isEmpty {
                    let onFoot = feet.map(\.distance).reduce(0, +)
                    legs.driveMetres = route.distance - onFoot
                    legs.driveSeconds = Self.driven(whole: route.expectedTravelTime, onFoot: onFoot)
                }
            }
        }
        return legs
    }

    /// The driven part of a way that Apple Maps ends on foot. It counts those steps at 1.31 metres a second, uphill or not
    /// (measured on Half Dome, Mount Tamalpais, Mission Peak and Mount Whitney, each to the minute). The walk asked for by
    /// itself is longer and knows the climb, so taking that away made a 45 minute drive 19.
    nonisolated static func driven(whole seconds: Double, onFoot metres: Double) -> Double { max(60, seconds - metres / 1.31) }

    private static func nearest(_ category: MKPointOfInterestCategory, around c: CLLocationCoordinate2D, within metres: Double) async -> MKMapItem? {
        let r = MKLocalPointsOfInterestRequest(center: c, radius: metres)
        r.pointOfInterestFilter = MKPointOfInterestFilter(including: [category])
        let here = CLLocation(latitude: c.latitude, longitude: c.longitude)
        let items = (try? await MKLocalSearch(request: r).start().mapItems) ?? []
        return items.min { $0.location.distance(from: here) < $1.location.distance(from: here) }
    }

    private static func points(_ all: [CLLocationCoordinate2D], every n: Int) -> [[Double]] {
        all.enumerated().filter { $0.offset % n == 0 || $0.offset == all.count - 1 }.map { [$0.element.latitude, $0.element.longitude] }
    }
}

extension MKMultiPoint {
    var coordinates: [CLLocationCoordinate2D] {
        var list = [CLLocationCoordinate2D](repeating: .init(), count: pointCount)
        getCoordinates(&list, range: NSRange(location: 0, length: pointCount))
        return list
    }
}
