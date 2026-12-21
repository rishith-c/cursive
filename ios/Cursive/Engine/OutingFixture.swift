#if DEBUG
import CoreLocation
import SwiftData
import SwiftUI

/// Made-up outings for pictures and UI tests: `-outing live`, `paused`, `run`, `ride`, `noroute`, `start`. The ways are drawn by a
/// formula, nobody walked them, and they live in a store of their own that is thrown away.
@MainActor enum OutingFixture {
    static var name: String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-outing").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }
    static let top = Point(lat: 37.9235, lon: -122.5965)

    static func way(_ k: Double, side: Double = 1) -> Point {
        let r = 1 - k
        return top.moved(east: -1500 * r + 170 * sin(k * 9) * r, north: side * (-1150 * r + 210 * sin(k * 6 + 1) * r))
    }
    /// The day's real sunrise there, or after it the real sunset. Start with `-clock 7:08` for a hike before a winter dawn.
    static func plan(route: Bool = true) -> Plan {
        let sun = Sun.crossings(-0.833, on: Clock.now, lat: top.lat, lon: top.lon), rise = sun.rise ?? Clock.now, dawn = rise > Clock.now
        var p = Plan(placeID: "fixture-east-peak", placeName: "East Peak", kind: .peak, lat: top.lat, lon: top.lon, moment: dawn ? rise : sun.set ?? Clock.now, momentName: dawn ? "Sunrise" : "Sunset")
        guard route else { return p }
        let line = (0...120).map { way(Double($0) / 120) }
        p.walk = line.map { [$0.lat, $0.lon] }; p.walkMetres = zip(line, line.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        return p
    }
    /// A recorder that has walked to `k` of the way, ending now.
    static func recorder(to k: Double, seconds: Double, kind: OutingKind, end: Date = Clock.now, side: Double = 1, wave: Double = 0.12) -> (Recorder, RoundTrip?) {
        var r = Recorder(start: end - seconds, kind: kind), trip = plan().walk.isEmpty ? nil : RoundTrip(to: Route(name: "", metres: 0, points: plan().walk.map { Point(lat: $0[0], lon: $0[1]) }, turns: []))
        let n = Int(seconds / 5)
        for i in 0...n {
            let u = Double(i) / Double(n), at = k * (u + wave * sin(u * .pi * 2) / .pi / 2), p = way(at, side: side)
            r.rise(to: 500 + 284 * at + 14 * sin(at * 11), by: .gps)
            r.add(Fix(time: r.start + u * seconds, point: p, accuracy: 5)); trip?.update(p)
        }
        r.tick(at: end, force: true)
        return (r, trip)
    }

    static func apply(_ t: Tracker) {
        let kind: OutingKind = name == "run" ? .run : name == "ride" ? .ride : .hike
        switch name {
        case "live", "paused", "run", "ride", "noroute":
            var (r, trip) = recorder(to: 0.9, seconds: kind == .hike ? 1540 : kind == .run ? 530 : 260, kind: kind)
            if name == "paused" { r.pause(at: Clock.now) }
            let u = Unfinished(id: UUID(), plan: plan(route: name != "noroute"), kind: kind, recorder: r, trip: name == "noroute" ? nil : trip, saved: Clock.now)
            t.resume(u)
            t.live?.take([CLLocation(coordinate: way(0.9).coordinate, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: -1, timestamp: Clock.now)])
            if name == "paused" { t.live?.toggle() }
        default: break
        }
    }
    @ViewBuilder static var screen: some View {
        NavigationStack { TrackingView(plan: plan()) }
    }
}
#endif
