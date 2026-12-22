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

#if DEBUG
/// PROTOTYPE ONLY, never in a release build: Open-Meteo's free hourly forecast (low, mid and high cloud cover),
/// so debug screens show real numbers before the app is signed for WeatherKit. Its free tier is non-commercial.
struct OpenMeteoSky: SkySource {
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [.init(name: "latitude", value: "\(place.latitude)"), .init(name: "longitude", value: "\(place.longitude)"),
                        .init(name: "hourly", value: "cloud_cover_low,cloud_cover_mid,cloud_cover_high,precipitation_probability,wind_speed_10m,is_day"),
                        .init(name: "forecast_days", value: "7"), .init(name: "wind_speed_unit", value: "ms"), .init(name: "timeformat", value: "unixtime")]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        return try Self.parse(data)
    }

    static func parse(_ data: Data) throws -> [SkyHour] {
        struct Reply: Decodable {
            struct Hourly: Decodable {
                var time: [Double]
                var cloud_cover_low, cloud_cover_mid, cloud_cover_high: [Double?]
                var precipitation_probability: [Double?]
                var wind_speed_10m: [Double?]
                var is_day: [Int?]
            }
            var hourly: Hourly
        }
        let h = try JSONDecoder().decode(Reply.self, from: data).hourly
        return h.time.indices.map { i in
            SkyHour(date: Date(timeIntervalSince1970: h.time[i]), low: (h.cloud_cover_low[i] ?? 0) / 100, mid: (h.cloud_cover_mid[i] ?? 0) / 100,
                    high: (h.cloud_cover_high[i] ?? 0) / 100, rain: (h.precipitation_probability[i] ?? 0) / 100,
                    wind: h.wind_speed_10m[i] ?? 0, daylight: h.is_day[i] == 1)
        }
    }
}
#endif

struct FixedSky: SkySource {
    var list: [SkyHour]
    /// Debug: seconds to wait, like a slow network.
    var delay: Double = 0
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] {
        if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
        return list
    }
}

/// A chance, never a promise.
struct SkyCall: Codable, Sendable, Hashable {
    enum Chance: String, Codable, Sendable { case good, fair, poor }
    var chance: Chance
    var hour: Date?
    var reason: String
    /// The summit's height above where you start, as the call judged it; every later screen judges with the same.
    var relief: Double? = nil
}

enum Sky {
    /// Where hours come from: WeatherKit in release; in debug builds the prototype-only Open-Meteo source (see OpenMeteoSky).
    @MainActor static var live: SkySource {
        #if DEBUG
        Dump.sky
        #else
        AppleSky()
        #endif
    }

    /// A height in the phone's own units: feet in the US, metres elsewhere.
    static func height(_ metres: Double, locale: Locale = .current) -> String {
        let feet = locale.measurementSystem == .us
        let v = Measurement(value: feet ? metres / 0.3048 : metres, unit: feet ? UnitLength.feet : UnitLength.meters)
        return v.formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))).locale(locale))
    }

    /// One hour's chance of standing above the clouds on a summit `relief` metres above where you start.
    static func chance(_ h: SkyHour, relief: Double) -> SkyCall.Chance {
        guard relief >= 250, h.daylight, h.low >= 0.6, h.mid <= 0.3, h.high <= 0.4, h.rain < 0.2 else { return .poor }
        return h.low >= 0.8 && h.mid <= 0.15 && h.high <= 0.25 && relief >= 500 ? .good : .fair
    }

    /// For a place without a summit: how open the sky is that hour. Given the place, an hour counts as light while
    /// the sun is above -6 degrees, so the sunrise and sunset hours are judged on their sky, not ruled out as night.
    static func open(_ h: SkyHour, lat: Double? = nil, lon: Double? = nil) -> SkyCall.Chance {
        let cover = max(h.low, h.mid, h.high)
        let light = lat.flatMap { la in lon.map { Sun.altitude(at: h.date, lat: la, lon: $0) > -6 } } ?? h.daylight
        if !light || h.rain >= 0.4 || cover >= 0.8 || h.cover > SkyColour.overcast { return .poor }
        return h.rain < 0.2 && cover < 0.4 ? .good : .fair
    }

    /// The kind of light an hour has, which picks the photo by the same numbers as the sentence under it: overcast is a
    /// covered sky on a summit; anywhere else also a low one, or rain (what `open` calls poor by day).
    static func light(_ h: SkyHour, elevation e: Double, summit: Bool) -> SkyColour.Light {
        let covered = h.cover > SkyColour.overcast || (!summit && (h.rain >= 0.4 || max(h.low, h.mid, h.high) >= 0.8))
        return SkyColour.light(elevation: e, cover: covered ? 1 : 0)
    }

    /// The hour nearest a moment, if one is within 90 minutes.
    static func hour(near t: Date, in hours: [SkyHour]) -> SkyHour? {
        hours.min { abs($0.date.timeIntervalSince(t)) < abs($1.date.timeIntervalSince(t)) }.flatMap { abs($0.date.timeIntervalSince(t)) <= 5400 ? $0 : nil }
    }

    /// The best hour in the coming week to stand above the clouds on a summit `relief` metres above where you start.
    /// Only hours after `now`: an hour already gone is never the answer (audit 1).
    static func aboveClouds(_ hours: [SkyHour], relief: Double, now: Date = .now, calendar: Calendar = .current) -> SkyCall {
        let percent = { (x: Double) in "\(Int((x * 100).rounded()))%" }
        guard relief >= 250 else {
            return SkyCall(chance: .poor, hour: nil, reason: "The top is only \(height(relief)) above where you start, so low cloud would most likely cover it too.", relief: relief)
        }
        func value(_ h: SkyHour) -> Double { h.low - h.mid - 0.5 * h.high - h.rain }
        let fits = hours.filter { $0.date > now && chance($0, relief: relief) != .poor }
        guard let best = fits.max(by: { value($0) < value($1) }) else {
            return SkyCall(chance: .poor, hour: nil, reason: "No daylight hour this week has thick low cloud with clear sky above it.", relief: relief)
        }
        let good = chance(best, relief: relief) == .good
        var reason = "Low cloud \(percent(best.low)) with clear sky above, "
            + best.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).weekday(.wide))
            + ". The top is \(height(relief)) above you."
        if best.wind >= 10 { reason += " Windy at the top." }
        reason += " A chance, not a promise."
        return SkyCall(chance: good ? .good : .fair, hour: best.date, reason: reason, relief: relief)
    }
}
