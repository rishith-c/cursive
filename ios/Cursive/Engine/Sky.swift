import CoreLocation
import Foundation
import WeatherKit

/// One hour of sky at a place.
struct SkyHour: Codable, Sendable, Equatable {
    var date: Date
    /// Cloud cover from 0 to 1 by height: low (below about 2 km), middle, high.
    var low, mid, high: Double
    var rain: Double
    /// Metres per second.
    var wind: Double
    var daylight: Bool
}

/// Where the hours come from: Apple WeatherKit in the app, fixed hours in tests.
protocol SkySource: Sendable {
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour]
}

struct AppleSky: SkySource {
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] {
        let start = Date.now
        let forecast = try await WeatherService.shared.weather(for: CLLocation(latitude: place.latitude, longitude: place.longitude),
                                                               including: .hourly(startDate: start, endDate: start + 7 * 86_400))
        return forecast.map { h in
            SkyHour(date: h.date, low: h.cloudCoverByAltitude.low, mid: h.cloudCoverByAltitude.medium, high: h.cloudCoverByAltitude.high,
                    rain: h.precipitationChance, wind: h.wind.speed.converted(to: .metersPerSecond).value, daylight: h.isDaylight)
        }
    }
}

struct FixedSky: SkySource {
    var list: [SkyHour]
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { list }
}

/// A chance, never a promise.
struct SkyCall: Codable, Sendable, Equatable {
    enum Chance: String, Codable, Sendable { case good, fair, poor }
    var chance: Chance
    var hour: Date?
    var reason: String
}

enum Sky {
    /// The best hour in the coming week to stand above the clouds on a summit `relief` metres above where you start.
    static func aboveClouds(_ hours: [SkyHour], relief: Double, calendar: Calendar = .current) -> SkyCall {
        let percent = { (x: Double) in "\(Int((x * 100).rounded()))%" }
        guard relief >= 250 else {
            return SkyCall(chance: .poor, hour: nil, reason: "The top is only \(Int(relief)) m above where you start, so low cloud would most likely cover it too.")
        }
        func value(_ h: SkyHour) -> Double { h.low - h.mid - 0.5 * h.high - h.rain }
        let fits = hours.filter { $0.daylight && $0.low >= 0.6 && $0.mid <= 0.3 && $0.high <= 0.4 && $0.rain < 0.2 }
        guard let best = fits.max(by: { value($0) < value($1) }) else {
            return SkyCall(chance: .poor, hour: nil, reason: "No daylight hour this week has thick low cloud with clear sky above it.")
        }
        let good = best.low >= 0.8 && best.mid <= 0.15 && best.high <= 0.25 && relief >= 500
        var reason = "Low cloud \(percent(best.low)), middle \(percent(best.mid)), high \(percent(best.high)) at "
            + best.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).weekday(.wide))
            + ", and the top is \(Int(relief)) m above where you start."
        if best.wind >= 10 { reason += " It will be windy at the top." }
        reason += " A chance, not a promise: how high the cloud reaches is not known."
        return SkyCall(chance: good ? .good : .fair, hour: best.date, reason: reason)
    }
}
