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
    /// What would stop an outing around this hour, by the trail's own rule (`Trail.marked`): however fine the sky, such an
    /// hour is never a good one, so no page names a morning that the place's own page warns of.
    var danger: Trail.Cause?
}

/// Where the hours come from: Apple WeatherKit in the app, fixed hours in tests.
protocol SkySource: Sendable {
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour]
    /// Further ahead than the week the rest of the app reads (Best mornings).
    func hours(at place: CLLocationCoordinate2D, days: Int) async throws -> [SkyHour]
}

extension SkySource {
    func hours(at place: CLLocationCoordinate2D, days: Int) async throws -> [SkyHour] { try await hours(at: place) }
    /// The week, or as far as Best mornings looks when `moment` is past it.
    func hours(at place: CLLocationCoordinate2D, reaching moment: Date?) async throws -> [SkyHour] {
        if let moment, moment > Clock.now + 6 * 86_400 { try await hours(at: place, days: BestMornings.days) } else { try await hours(at: place) }
    }
}

struct AppleSky: SkySource {
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { try await hours(at: place, days: 7) }
    func hours(at place: CLLocationCoordinate2D, days: Int) async throws -> [SkyHour] {
        let start = Date.now, spot = CLLocation(latitude: place.latitude, longitude: place.longitude)
        // The official warnings come in the same request.
        let (forecast, alerts) = try await WeatherService.shared.weather(for: spot, including: .hourly(startDate: start, endDate: start + Double(days) * 86_400), .alerts)
        var ground = TrailWeather(hours: forecast.map(AppleTrail.hour), warnings: AppleTrail.warnings(alerts))
        // Ice on the ground needs frost: only then are the last two days asked for as well.
        if ground.hours.contains(where: { $0.temp <= 0 && Trail.soon($0.date, now: start) }) { ground.past = await AppleTrail.past(spot, now: start) }
        return Trail.marked(forecast.map { h in
            SkyHour(date: h.date, low: h.cloudCoverByAltitude.low, mid: h.cloudCoverByAltitude.medium, high: h.cloudCoverByAltitude.high,
                    rain: h.precipitationChance, wind: h.wind.speed.converted(to: .metersPerSecond).value, daylight: h.isDaylight)
        }, by: ground, now: start)
    }
}

#if DEBUG
/// PROTOTYPE ONLY, never in a release build: Open-Meteo's free hourly forecast (low, mid and high cloud cover),
/// so debug screens show real numbers before the app is signed for WeatherKit. Its free tier is non-commercial.
struct OpenMeteoSky: SkySource {
    func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { try await hours(at: place, days: 7) }
    func hours(at place: CLLocationCoordinate2D, days: Int) async throws -> [SkyHour] {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [.init(name: "latitude", value: "\(place.latitude)"), .init(name: "longitude", value: "\(place.longitude)"),
                        .init(name: "hourly", value: "cloud_cover_low,cloud_cover_mid,cloud_cover_high,precipitation_probability,wind_speed_10m,is_day,temperature_2m,apparent_temperature,wind_gusts_10m,weather_code,rain,showers,snowfall"),
                        .init(name: "past_days", value: "2"), .init(name: "forecast_days", value: "\(days)"), .init(name: "wind_speed_unit", value: "ms"), .init(name: "timeformat", value: "unixtime")]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        return try Self.parse(data, past: 48)
    }

    /// The first `past` hours are over: they tell what lies on the ground, and are not given back.
    static func parse(_ data: Data, past: Int = 0, now: Date = .now) throws -> [SkyHour] {
        struct Reply: Decodable {
            struct Hourly: Decodable {
                var time: [Double]
                var cloud_cover_low, cloud_cover_mid, cloud_cover_high: [Double?]
                var precipitation_probability: [Double?]
                var wind_speed_10m: [Double?]
                var is_day: [Int?]
                /// For the danger; older answers do not have them.
                var temperature_2m, apparent_temperature, wind_gusts_10m, weather_code, rain, showers, snowfall: [Double?]?
            }
            var hourly: Hourly
        }
        let h = try JSONDecoder().decode(Reply.self, from: data).hourly
        let all = h.time.indices.compactMap { i -> TrailHour? in
            guard let temp = h.temperature_2m?[i] else { return nil }
            let code = Int(h.weather_code?[i] ?? 0)
            return TrailHour(date: Date(timeIntervalSince1970: h.time[i]), temp: temp, feels: h.apparent_temperature?[i] ?? temp, wind: h.wind_speed_10m[i] ?? 0, gust: h.wind_gusts_10m?[i],
                             rain: 0, rainMM: (h.rain?[i] ?? 0) + (h.showers?[i] ?? 0), snowCM: h.snowfall?[i] ?? 0, humidity: 0, uv: 0, cloud: 0,
                             thunder: OpenMeteoTrail.thunder(code), ice: OpenMeteoTrail.ice(code))
        }
        let ground = TrailWeather(past: all.filter { $0.date <= now && $0.date > now - 48 * 3_600 }, hours: all.filter { $0.date > now - 3_600 })
        return Trail.marked(h.time.indices.dropFirst(past).map { i in
            SkyHour(date: Date(timeIntervalSince1970: h.time[i]), low: (h.cloud_cover_low[i] ?? 0) / 100, mid: (h.cloud_cover_mid[i] ?? 0) / 100,
                    high: (h.cloud_cover_high[i] ?? 0) / 100, rain: (h.precipitation_probability[i] ?? 0) / 100,
                    wind: h.wind_speed_10m[i] ?? 0, daylight: h.is_day[i] == 1)
        }, by: ground, now: now)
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
    enum Chance: String, Codable, Sendable, Comparable {
        case good, fair, poor
        var rank: Int { self == .good ? 2 : self == .fair ? 1 : 0 }
        var name: String { switch self { case .good: tr("Good"); case .fair: tr("Fair"); case .poor: tr("Poor") } }
        /// A summit's chance in three words, the same on every page.
        var fog: String? { switch self { case .good: tr("Fog likely below"); case .fair: tr("Fog possible below"); case .poor: nil } }
        static func < (a: Self, b: Self) -> Bool { a.rank < b.rank }
    }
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

    /// A height in the units chosen in Settings; or in those of a place, when one is asked for.
    static func height(_ metres: Double, locale: Locale? = nil) -> String {
        let feet = (locale?.measurementSystem ?? Measuring.system) == .us
        let v = Measurement(value: feet ? metres / 0.3048 : metres, unit: feet ? UnitLength.feet : UnitLength.meters)
        return v.formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))).locale(locale ?? Tongue.locale))
    }

    /// Light to see by: the sun above -6 degrees. At a moment; or, for an hour as a whole, at any time it is told for, from
    /// half an hour before it to half an hour after: near the equator the night ends inside that. Without a place, what
    /// the forecast says; but it calls the hour before sunrise night, and that is the one to be up there for.
    static func lit(_ h: SkyHour, at t: Date? = nil, lat: Double?, lon: Double?) -> Bool {
        guard let lat, let lon else { return h.daylight }
        return (t.map { [$0] } ?? [-1_800, 0, 1_800].map { h.date + $0 }).contains { Sun.altitude(at: $0, lat: lat, lon: lon) > -6 }
    }

    /// One hour's chance of standing above the clouds on a summit `relief` metres above where you start; at `t`, that of a
    /// moment in it.
    static func chance(_ h: SkyHour, at t: Date? = nil, relief: Double, lat: Double? = nil, lon: Double? = nil) -> SkyCall.Chance {
        guard relief >= 250, h.danger == nil, lit(h, at: t, lat: lat, lon: lon), h.low >= 0.6, h.mid <= 0.3, h.high <= 0.4, h.rain < 0.2 else { return .poor }
        return h.low >= 0.8 && h.mid <= 0.15 && h.high <= 0.25 && relief >= goodRelief ? .good : .fair
    }
    /// A summit less high than this above where you start is never a good chance.
    static let goodRelief = 500.0

    /// A sunrise or sunset worth a message: cloud above to catch the light, and a clear low horizon to let it in. A
    /// plain clear sky is pleasant but common, so it is not enough; nor is a covered or a wet one. In numbers: low cloud
    /// under 30% (above that `openVerdict` says "Low cloud on the horizon"), broken cloud of at least 0.4 (about 25%
    /// middle cloud or 50% high cloud), rain under 20%, and not cloudy by `open`.
    static func colourful(_ h: SkyHour, lat: Double, lon: Double) -> Bool {
        h.low < 0.3 && h.rain < 0.2 && SkyColour.broken(low: h.low, mid: h.mid, high: h.high) >= 0.4 && open(h, lat: lat, lon: lon) != .poor
    }

    /// For a place without a summit: how open the sky is that hour, or at a moment in it.
    static func open(_ h: SkyHour, at t: Date? = nil, lat: Double? = nil, lon: Double? = nil) -> SkyCall.Chance {
        let cover = max(h.low, h.mid, h.high)
        if h.danger != nil || !lit(h, at: t, lat: lat, lon: lon) || h.rain >= 0.4 || cover >= 0.8 || h.cover > SkyColour.overcast { return .poor }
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

    /// How good an hour is for standing above the clouds: thick low cloud, nothing over it, no rain. Higher is better.
    static func clouds(_ h: SkyHour) -> Double { h.low - h.mid - 0.5 * h.high - h.rain }

    /// The best hour in the coming week to stand above the clouds on a summit `relief` metres above where you start.
    /// Only hours after `now`: an hour already gone is never the answer (audit 1).
    static func aboveClouds(_ hours: [SkyHour], relief: Double, lat: Double? = nil, lon: Double? = nil, now: Date = .now, calendar: Calendar = .current) -> SkyCall {
        guard relief >= 250 else { return low(relief) }
        let fits = hours.filter { $0.date > now && chance($0, relief: relief, lat: lat, lon: lon) != .poor }
        guard let best = fits.max(by: { clouds($0) < clouds($1) }) else { return none(relief, hours.filter { $0.date > now }, lat, lon) }
        return call(best, at: best.date, chance: chance(best, relief: relief, lat: lat, lon: lon), relief: relief, calendar: calendar)
    }

    /// The best time for a wish to stand above the clouds: on the days it allows, and at the sunrise or the sunset when
    /// that was said too. Each day is judged as Home and the light of the day judge it (`SkyDay`), so all of them name the
    /// same minute. When no sunrise or sunset has fog below, it is the best time of any hour, which says itself when it is.
    /// `first`: when someone leaving now could be there.
    static func aboveClouds(_ hours: [SkyHour], relief: Double, for wish: Wish, lat: Double, lon: Double, first: Date, now: Date = .now, calendar: Calendar = .current) -> SkyCall {
        guard relief >= 250 else { return low(relief) }
        let today = calendar.startOfDay(for: now), reach = hours.map(\.date).max().map { calendar.days(from: now, to: $0) } ?? -1
        let days = wish.dated ? PlanMath.days(wish, now: now, calendar: calendar) : (0..<max(0, reach + 1)).map { calendar.date(byAdding: .day, value: $0, to: today)! }
        func best(_ light: Wish.Mood?) -> SkyCall? {
            var top: (at: Date, hour: SkyHour, chance: SkyCall.Chance)?
            for start in days {
                let day = SkyDay(start: start, lat: lat, lon: lon, relief: relief, hours: hours, first: first, calendar: calendar)
                let t: Date? = switch light {
                case .sunrise: Sun.rise(on: start, lat: lat, lon: lon, calendar: calendar).map { day.date(day.minute($0)) }
                case .sunset: Sun.set(on: start, lat: lat, lon: lon, calendar: calendar).map { day.date(day.minute($0)) }
                default: day.date(day.best)
                }
                guard let t, t >= first, let h = hour(near: t, in: hours) else { continue }
                let c = chance(h, relief: relief, lat: lat, lon: lon)
                guard c != .poor else { continue }
                if let was = top, c < was.chance || (c == was.chance && clouds(h) <= clouds(was.hour) + 0.001) { continue }
                top = (t, h, c)
            }
            return top.map { call($0.hour, at: $0.at, chance: $0.chance, relief: relief, calendar: calendar) }
        }
        return wish.light.flatMap { best($0) } ?? best(nil) ?? none(relief, hours.filter { $0.date >= first }, lat, lon)
    }

    private static func low(_ relief: Double) -> SkyCall {
        SkyCall(chance: .poor, hour: nil, reason: tr("The top is only \(height(relief)) above where you start, so low cloud would most likely cover it too."), relief: relief)
    }
    private static func none(_ relief: Double, _ hours: [SkyHour], _ lat: Double?, _ lon: Double?) -> SkyCall {
        // There may be such an hour, in weather to stay at home in.
        let danger = hours.first { h in h.danger != nil && chance({ var h = h; h.danger = nil; return h }(), relief: relief, lat: lat, lon: lon) != .poor }?.danger
        return SkyCall(chance: .poor, hour: nil, reason: danger?.expected ?? tr("No daylight hour this week has thick low cloud with clear sky above it."), relief: relief)
    }
    private static func call(_ best: SkyHour, at t: Date, chance: SkyCall.Chance, relief: Double, calendar: Calendar) -> SkyCall {
        let when = t.formatted(Date.FormatStyle(date: .omitted, time: .shortened).weekday(.wide).at(calendar.timeZone))
        var said = [tr("Low cloud \(Int((best.low * 100).rounded()))% with clear sky above, \(when)."), tr("The top is \(height(relief)) above you.")]
        if best.wind >= 10 { said.append(tr("Windy at the top.")) }
        said.append(tr("A chance, not a promise."))
        return SkyCall(chance: chance, hour: t, reason: said.joined(separator: " "), relief: relief)
    }

    /// A summit's: the chance of standing above the clouds, and why when it is poor. `window`: the day has a good one.
    static func summitVerdict(_ v: SkyCall.Chance, _ h: SkyHour, sunAltitude: Double, morning: Bool, window: Bool, place: String) -> String {
        if v != .poor { return v == .good ? tr("Good chance above the clouds") : tr("Fair chance above the clouds") }
        if let danger = h.danger { return danger.expected }
        if h.cover > SkyColour.overcast { return tr("Overcast at the summit") }
        if h.low < 0.3, h.cover < 0.5 {
            if abs(sunAltitude) < 6 { return morning ? tr("Clear skies at sunrise") : tr("Clear skies at sunset") }
            return window ? tr("Mostly clear over \(place)") : tr("Clear, with no fog below the peak")
        }
        return tr("Poor chance above the clouds")
    }

    /// A place without a summit, in the peaks' voice: what you will see, from the same hour and verdict.
    static func openVerdict(_ v: SkyCall.Chance, _ h: SkyHour, sunAltitude: Double, morning: Bool, place: String) -> String {
        let cover = h.cover
        if let danger = h.danger { return danger.expected }
        if h.rain >= 0.4 { return tr("Rain likely over \(place)") }
        if abs(sunAltitude) < 6 {
            // Poor may only mean that the hour itself falls just into the night: that is not cloud.
            if Sky.light(h, elevation: 0, summit: false) == .overcast {
                return cover > SkyColour.overcast ? (morning ? tr("Overcast at sunrise") : tr("Overcast at sunset")) : morning ? tr("Cloudy at sunrise") : tr("Cloudy at sunset")
            }
            if h.low >= 0.3 { return tr("Low cloud on the horizon") }
            if v == .good || max(h.low, h.mid, h.high) < 0.4 { return morning ? tr("Clear at sunrise") : tr("Clear at sunset") }
            return morning ? tr("Some cloud at sunrise") : tr("Some cloud at sunset")
        }
        switch v {
        case .good: return tr("Mostly clear over \(place)")
        case .fair: return tr("Some cloud over \(place)")
        case .poor: return cover > SkyColour.overcast ? tr("Overcast over \(place)") : tr("Cloudy over \(place)")
        }
    }
}
