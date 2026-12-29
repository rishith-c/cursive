import CoreLocation
import Foundation
import MapKit
import Synchronization

/// The clock at a place. A time about a place is told as somebody standing there reads it; when to leave home is told on the
/// phone's own clock. Nearly always the two read the same, and then nothing is said about it.
enum Zones {
    /// What Apple's maps answered, by position: asked once for each.
    private static let known = Mutex<[String: TimeZone]>([:])
    private static func key(_ lat: Double, _ lon: Double) -> String { "\((lat * 50).rounded()) \((lon * 50).rounded())" }

    /// The clock when it is known: from the place itself, or asked before.
    static func sure(_ name: String?, lat: Double, lon: Double) -> TimeZone? {
        name.flatMap(TimeZone.init(identifier:)) ?? known.withLock { $0[key(lat, lon)] }
    }
    /// The clock to show times by, also while it is not known: then the phone's nearby, else the one that fits the longitude.
    static func of(_ name: String?, lat: Double, lon: Double, at now: Date = Clock.now) -> TimeZone {
        sure(name, lat: lat, lon: lon) ?? BestMornings.zone(lat: lat, lon: lon, at: now)
    }
    /// Asks Apple's maps, with where the place is and never where the person is.
    @MainActor static func learn(_ lat: Double, _ lon: Double) async -> TimeZone? {
        let k = key(lat, lon)
        if let zone = known.withLock({ $0[k] }) { return zone }
        guard let ask = MKReverseGeocodingRequest(location: CLLocation(latitude: lat, longitude: lon)), let zone = try? await ask.mapItems.first?.timeZone else { return nil }
        known.withLock { $0[k] = zone }
        return zone
    }

    static func calendar(_ zone: TimeZone) -> Calendar {
        guard zone != .current else { return .current }
        var c = Calendar.current; c.timeZone = zone; return c
    }
    /// "Local time, 17 hr ahead of you": nil where both clocks read the same.
    static func note(_ zone: TimeZone?, at date: Date = Clock.now, phone: TimeZone = .current) -> String? {
        guard let zone else { return nil }
        let gap = zone.secondsFromGMT(for: date) - phone.secondsFromGMT(for: date)
        guard gap != 0 else { return nil }
        let size = Duration.seconds(abs(gap)).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return gap > 0 ? tr("Local time, \(size) ahead of you") : tr("Local time, \(size) behind you")
    }
}

extension Date.FormatStyle {
    /// The same words on the clock of `zone`.
    func at(_ zone: TimeZone) -> Self { var f = self; f.timeZone = zone; return f }
}

extension Gem {
    /// The clock at the place, and its days.
    var zone: TimeZone { Zones.of(candidate.zone, lat: candidate.latitude, lon: candidate.longitude) }
    var calendar: Calendar { Zones.calendar(zone) }
    /// Said once on a page of times, where the place's clock is not the phone's.
    var localTime: String? { Zones.note(Zones.sure(candidate.zone, lat: candidate.latitude, lon: candidate.longitude)) }
}

extension Plan {
    var clock: TimeZone { Zones.of(zone, lat: lat, lon: lon) }
    var calendar: Calendar { Zones.calendar(clock) }
    var localTime: String? { Zones.note(Zones.sure(zone, lat: lat, lon: lon), at: moment) }
}
