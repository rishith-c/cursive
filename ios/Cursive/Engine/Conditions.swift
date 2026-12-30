import CoreLocation
import Foundation
import WeatherKit

/// One hour of weather on a trail, in metric units; the screens turn them into the phone's own.
struct TrailHour: Codable, Sendable, Equatable {
    var date: Date
    /// Celsius: the air, and what it feels like with wind and damp.
    var temp: Double, feels: Double
    /// Metres per second. The gust is not always known.
    var wind: Double, gust: Double?
    /// Chance from 0 to 1, millimetres of rain, centimetres of snow in the hour.
    var rain: Double, rainMM: Double, snowCM: Double
    var humidity: Double
    var uv: Int
    /// Metres; not always known.
    var visibility: Double?
    var cloud: Double
    var thunder = false
    /// Freezing rain, sleet or a wintry mix.
    var ice = false
}

/// An official warning, as its own office words it.
struct TrailWarning: Codable, Sendable, Equatable {
    var title: String, source: String
    var severe: Bool
    var link: URL?
}

extension TrailWarning {
    /// An official warning among what Apple Maps says about the way: "Your route may be affected by High Wind Warning.
    /// Issued by National Weather Service." It gives no hours, so it is said and changes no verdict. Nil for anything else.
    init?(notice: String) {
        guard let m = notice.firstMatch(of: /affected by (.+?)\. Issued by (.+?)\.?$/) else { return nil }
        self.init(title: String(m.1), source: tr("On the drive") + " · \(m.2)", severe: false)
    }
}

/// What is known about the weather at a trail. `past` is empty when it could not be read: then nothing is said of the ground.
struct TrailWeather: Sendable, Equatable {
    var past: [TrailHour] = []
    var hours: [TrailHour]
    var warnings: [TrailWarning] = []
}

protocol TrailSource: Sendable {
    func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather
}

/// Apple Weather: the coming ten days by the hour, the last two days for the ground, and official warnings.
struct AppleTrail: TrailSource {
    func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather {
        let spot = CLLocation(latitude: place.latitude, longitude: place.longitude)
        // The last two days on their own: without them the forecast still stands.
        async let before = Self.past(spot, now: now)
        let (ahead, alerts) = try await WeatherService.shared.weather(for: spot, including: .hourly(startDate: now, endDate: now + 10 * 86_400), .alerts)
        return TrailWeather(past: await before, hours: ahead.map(Self.hour), warnings: Self.warnings(alerts))
    }

    static func past(_ spot: CLLocation, now: Date) async -> [TrailHour] {
        (try? await WeatherService.shared.weather(for: spot, including: .hourly(startDate: now - 48 * 3_600, endDate: now)))?.map(Self.hour) ?? []
    }
    static func warnings(_ alerts: [WeatherAlert]?) -> [TrailWarning] {
        (alerts ?? []).map { TrailWarning(title: $0.summary, source: $0.source, severe: [.severe, .extreme].contains($0.severity), link: $0.detailsURL) }
    }

    static func hour(_ h: HourWeather) -> TrailHour {
        let thunder: Set<WeatherCondition> = [.thunderstorms, .strongStorms, .isolatedThunderstorms, .scatteredThunderstorms, .hurricane, .tropicalStorm]
        let ice: Set<WeatherCondition> = [.freezingRain, .freezingDrizzle, .sleet, .wintryMix]
        return TrailHour(date: h.date, temp: h.temperature.converted(to: .celsius).value, feels: h.apparentTemperature.converted(to: .celsius).value,
                         wind: h.wind.speed.converted(to: .metersPerSecond).value, gust: h.wind.gust?.converted(to: .metersPerSecond).value,
                         rain: h.precipitationChance, rainMM: h.precipitationAmount.converted(to: .millimeters).value, snowCM: h.snowfallAmount.converted(to: .centimeters).value,
                         humidity: h.humidity, uv: h.uvIndex.value, visibility: h.visibility.converted(to: .meters).value, cloud: h.cloudCover,
                         thunder: thunder.contains(h.condition), ice: ice.contains(h.condition))
    }
}

#if DEBUG
/// PROTOTYPE ONLY, never in a release build: the same hours from Open-Meteo, for builds not signed for WeatherKit. Its free
/// tier is non-commercial. It has no official warnings.
struct OpenMeteoTrail: TrailSource {
    func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [.init(name: "latitude", value: "\(place.latitude)"), .init(name: "longitude", value: "\(place.longitude)"),
                        .init(name: "hourly", value: "temperature_2m,apparent_temperature,wind_speed_10m,wind_gusts_10m,precipitation_probability,rain,showers,snowfall,relative_humidity_2m,uv_index,visibility,cloud_cover,weather_code"),
                        .init(name: "past_days", value: "2"), .init(name: "forecast_days", value: "10"), .init(name: "wind_speed_unit", value: "ms"), .init(name: "timeformat", value: "unixtime")]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        return try Self.parse(data, now: now)
    }

    static func parse(_ data: Data, now: Date) throws -> TrailWeather {
        struct Reply: Decodable {
            struct Hourly: Decodable {
                var time: [Double]
                var temperature_2m, apparent_temperature, wind_speed_10m, wind_gusts_10m, precipitation_probability, rain, showers, snowfall: [Double?]
                var relative_humidity_2m, uv_index, visibility, cloud_cover, weather_code: [Double?]
            }
            var hourly: Hourly
        }
        let h = try JSONDecoder().decode(Reply.self, from: data).hourly
        let all = h.time.indices.compactMap { i -> TrailHour? in
            // An hour with no temperature is past the end of the forecast.
            guard let temp = h.temperature_2m[i] else { return nil }
            let code = Int(h.weather_code[i] ?? 0)
            return TrailHour(date: Date(timeIntervalSince1970: h.time[i]), temp: temp, feels: h.apparent_temperature[i] ?? temp,
                             wind: h.wind_speed_10m[i] ?? 0, gust: h.wind_gusts_10m[i], rain: (h.precipitation_probability[i] ?? 0) / 100,
                             rainMM: (h.rain[i] ?? 0) + (h.showers[i] ?? 0), snowCM: h.snowfall[i] ?? 0, humidity: (h.relative_humidity_2m[i] ?? 0) / 100,
                             uv: Int((h.uv_index[i] ?? 0).rounded()), visibility: h.visibility[i], cloud: (h.cloud_cover[i] ?? 0) / 100,
                             thunder: thunder(code), ice: ice(code))
        }
        return TrailWeather(past: all.filter { $0.date <= now && $0.date > now - 48 * 3_600 }, hours: all.filter { $0.date > now - 3_600 })
    }
    /// By the numbers of the World Meteorological Organization.
    static func thunder(_ code: Int) -> Bool { code >= 95 }
    static func ice(_ code: Int) -> Bool { [56, 57, 66, 67].contains(code) }
}

struct FixedTrail: TrailSource {
    var fixed: TrailWeather
    func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather { fixed }
}
#endif

/// How good a trail is to be on, hour by hour. The limits are our own judgement, set on the careful side and in one place;
/// nothing here ever says that a place is safe.
enum Trail {
    enum Level: Int, Comparable, Sendable {
        /// Something that hurts people: lightning, ice, violent wind, extreme heat or cold.
        case stop, poor, fair, good
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
        var word: String { switch self { case .stop: tr("Danger"); case .poor: tr("Poor"); case .fair: tr("Fair"); case .good: tr("Good") } }
    }
    /// An hour's level, and in a few words the worst thing about it; nil when there is nothing against it.
    struct Hour: Equatable, Sendable {
        var level: Level, cause: Cause?
        init(level: Level, cause: Cause? = nil) { self.level = level; self.cause = cause }
        /// By the English words.
        init(level: Level, why: String?) { self.init(level: level, cause: why.flatMap(Cause.init(rawValue:))) }
        var why: String? { cause?.word }
        /// "Poor, rain".
        var said: String { [level.word, cause?.low].compactMap { $0 }.joined(separator: Tongue.comma) }
    }

    /// What can be against an hour.
    enum Cause: String, Codable, Sendable {
        case storm = "Thunderstorms", ice = "Ice", violentWind = "Violent wind", strongWind = "Strong wind", windy = "Windy", extremeHeat = "Extreme heat", veryHot = "Very hot", hot = "Hot"
        case extremeCold = "Extreme cold", veryCold = "Very cold", cold = "Cold", heavySnow = "Heavy snow", snow = "Snow", rain = "Rain", maybeRain = "Maybe rain", fog = "Fog"
        /// Told by no hour of a forecast: an official warning, and ice on the ground.
        case warned = "Official warning", icyGround = "Icy ground"
        var word: String {
            switch self {
            case .storm: tr("Thunderstorms"); case .ice: tr("Ice"); case .violentWind: tr("Violent wind"); case .strongWind: tr("Strong wind"); case .windy: tr("Windy")
            case .extremeHeat: tr("Extreme heat"); case .veryHot: tr("Very hot"); case .hot: tr("Hot"); case .extremeCold: tr("Extreme cold"); case .veryCold: tr("Very cold"); case .cold: tr("Cold")
            case .heavySnow: tr("Heavy snow"); case .snow: tr("Snow"); case .rain: tr("Rain"); case .maybeRain: tr("Maybe rain"); case .fog: tr("Fog")
            case .warned, .icyGround: expected
            }
        }
        /// After a comma: "Poor, rain".
        var low: String {
            switch self {
            case .storm: tr("thunderstorms"); case .ice: tr("ice"); case .violentWind: tr("violent wind"); case .strongWind: tr("strong wind"); case .windy: tr("windy")
            case .extremeHeat: tr("extreme heat"); case .veryHot: tr("very hot"); case .hot: tr("hot"); case .extremeCold: tr("extreme cold"); case .veryCold: tr("very cold"); case .cold: tr("cold")
            case .heavySnow: tr("heavy snow"); case .snow: tr("snow"); case .rain: tr("rain"); case .maybeRain: tr("maybe rain"); case .fog: tr("fog")
            case .warned, .icyGround: expected
            }
        }
        /// The danger itself; only these stop an outing.
        var expected: String {
            switch self {
            case .storm: tr("Thunderstorms expected"); case .ice: tr("Ice expected"); case .violentWind: tr("Violent wind expected")
            case .extremeHeat: tr("Extreme heat expected"); case .extremeCold: tr("Extreme cold expected"); case .icyGround: tr("Ice likely on the trail"); default: tr("Bad weather expected")
            }
        }
    }

    static func judge(_ h: TrailHour) -> Hour {
        let gust = max(h.gust ?? 0, h.wind)
        var found: [(Level, Cause)] = []
        if h.thunder { found.append((.stop, .storm)) }
        if h.ice { found.append((.stop, .ice)) }
        if gust >= 22 { found.append((.stop, .violentWind)) } else if gust >= 16 { found.append((.poor, .strongWind)) } else if gust >= 11 { found.append((.fair, .windy)) }
        if h.feels >= 39 { found.append((.stop, .extremeHeat)) } else if h.feels >= 33 { found.append((.poor, .veryHot)) } else if h.feels >= 28 { found.append((.fair, .hot)) }
        if h.feels <= -20 { found.append((.stop, .extremeCold)) } else if h.feels <= -8 { found.append((.poor, .veryCold)) } else if h.feels <= 1 { found.append((.fair, .cold)) }
        if h.snowCM >= 1 { found.append((.poor, .heavySnow)) } else if h.snowCM >= 0.1 { found.append((.fair, .snow)) }
        if h.snowCM < 0.1 { if h.rain >= 0.6 || h.rainMM >= 1.5 { found.append((.poor, .rain)) } else if h.rain >= 0.3 { found.append((.fair, .maybeRain)) } }
        if let v = h.visibility, v < 1_000 { found.append((.fair, .fog)) }
        guard let worst = found.min(by: { $0.0 < $1.0 }) else { return Hour(level: .good) }
        return Hour(level: worst.0, cause: worst.1)
    }

    /// The hours of a sky, each with the danger nearest to it from three hours before, when you are on the way up, to three
    /// hours after: the walk of every place is not known where many are compared, so this is an outing of six hours. For the
    /// coming two days a severe official warning and ice on the ground count too, as on the place's own page.
    static func marked(_ sky: [SkyHour], by w: TrailWeather, now: Date) -> [SkyHour] {
        let stops = w.hours.compactMap { h -> (at: Date, cause: Cause)? in let j = judge(h); return j.level == .stop ? j.cause.map { (h.date, $0) } : nil }
        let warned = w.warnings.contains(where: \.severe)
        return sky.map { h in
            var h = h
            let away = { (at: Date) in abs(at.timeIntervalSince(h.date)) }
            h.danger = stops.filter { away($0.at) <= 3 * 3_600 }.min { away($0.at) < away($1.at) }?.cause
            if h.danger == nil, soon(h.date, now: now) {
                h.danger = warned ? .warned : ground(w.past, ahead: w.hours.min { away($0.date) < away($1.date) }) == .icy ? .icyGround : nil
            }
            return h
        }
    }

    /// How far an hour is from a perfect one, to choose between hours of the same level: 0 is dry, still and mild.
    static func strain(_ h: TrailHour) -> Double {
        h.rain * 3 + max(h.gust ?? 0, h.wind) / 11 + abs(h.feels - 14) / 14 + Double(max(0, h.uv - 5)) / 6
    }

    /// The best stretch to be out.
    struct Window: Equatable, Sendable { var start: Date, end: Date; var level: Level; var cause: Cause?; var why: String? { cause?.word } }

    /// The best `hours` in a row that start within `span` and are light enough to walk in (the sun above -6 degrees). The
    /// worst hour decides a stretch; the calmer, then the sooner, wins between equals.
    static func best(_ all: [TrailHour], lasting hours: Int, from now: Date, within span: TimeInterval, lat: Double, lon: Double) -> Window? {
        let n = max(1, hours)
        guard all.count >= n else { return nil }
        var top: (Window, Double)?
        for i in 0...(all.count - n) {
            let part = all[i..<(i + n)], first = part.first!
            guard first.date > now - 3_600, first.date < now + span, part.allSatisfy({ Sun.altitude(at: $0.date + 1_800, lat: lat, lon: lon) > -6 }) else { continue }
            let judged = part.map(judge), worst = judged.min { $0.level < $1.level }!
            let strain = part.map(strain).reduce(0, +) / Double(n)
            let w = Window(start: max(first.date, now), end: first.date + Double(n) * 3_600, level: worst.level, cause: worst.cause)
            if let t = top, (t.0.level, -t.1) >= (w.level, -strain - 0.05) { continue }
            top = (w, strain)
        }
        return top?.0
    }

    /// One day's best stretch, for the days ahead.
    struct Day: Equatable, Sendable, Identifiable { var date: Date; var window: Window; var high: Double, low: Double; var rain: Double; var id: Date { date } }
    static func days(_ all: [TrailHour], lasting hours: Int, now: Date, lat: Double, lon: Double, calendar: Calendar = .current) -> [Day] {
        Dictionary(grouping: all) { calendar.startOfDay(for: $0.date) }.sorted { $0.key < $1.key }.compactMap { day, list in
            guard let w = best(list, lasting: hours, from: now, within: 11 * 86_400, lat: lat, lon: lon) else { return nil }
            let light = list.filter { Sun.altitude(at: $0.date + 1_800, lat: lat, lon: lon) > -6 }
            return Day(date: day, window: w, high: list.map(\.temp).max()!, low: list.map(\.temp).min()!, rain: light.map(\.rain).max() ?? 0)
        }
    }

    /// The ground, from what fell in the last two days and the cold since. An estimate: nobody has looked at it. Nil when
    /// the last two days are not known.
    enum Ground: String, Sendable { case dry = "Dry", damp = "Damp", muddy = "Muddy", snowy = "Snowy", icy = "Icy" }
    static func ground(_ past: [TrailHour], ahead: TrailHour?) -> Ground? {
        guard past.count >= 24 else { return nil }
        // Water drains and dries: what fell a day and a half ago counts for half of what fell just now.
        let newest = past.map(\.date).max()!
        let wet = past.reduce(0) { $0 + $1.rainMM * max(0.25, 1 - newest.timeIntervalSince($1.date) / (72 * 3_600)) }
        let snow = past.reduce(0) { $0 + $1.snowCM }, cold = (ahead ?? past.last!).temp
        if snow >= 2, cold <= 4 { return .snowy }
        if wet >= 1 || snow > 0.2, cold <= 0 { return .icy }
        return wet >= 8 ? .muddy : wet >= 1.5 ? .damp : .dry
    }

    /// The stretch of `hours` that an outing at `date` falls in, whatever the light: a sunrise is walked to in the dark.
    static func window(at date: Date, _ all: [TrailHour], lasting hours: Int) -> Window? {
        guard let i = all.lastIndex(where: { $0.date <= date }), i + max(1, hours) <= all.count else { return nil }
        let part = all[i..<(i + max(1, hours))], worst = part.map(judge).min { $0.level < $1.level }!
        return Window(start: part.first!.date, end: part.last!.date + 3_600, level: worst.level, cause: worst.cause)
    }

    /// What a trail's page says first: when to go, how good it is and why, then only what matters.
    struct Verdict: Equatable, Sendable {
        var level: Level
        /// "Tomorrow, 7 – 9 AM", or the danger itself.
        var title: String
        /// "Good, dry and calm"; for a danger, when it is better.
        var line: String
        var details: [String]
        var window: Window
    }

    /// `at`: the start of an outing already chosen (a sunrise above the clouds); without it, the best time in 36 hours.
    static func verdict(_ w: TrailWeather, lasting hours: Int, at chosen: Date? = nil, now: Date, lat: Double, lon: Double, calendar: Calendar = .current) -> Verdict? {
        guard let win = chosen.flatMap({ window(at: $0, w.hours, lasting: hours) }) ?? best(w.hours, lasting: hours, from: now, within: 36 * 3_600, lat: lat, lon: lon) else { return nil }
        let within = w.hours.filter { $0.date > win.start - 3_600 && $0.date < win.end }
        guard !within.isEmpty else { return nil }
        let soon = soon(win.start, now: now), warning = soon ? w.warnings.first(where: \.severe) : nil
        let mid = within[within.count / 2], gust = within.compactMap(\.gust).max(), under = soon ? ground(w.past, ahead: mid) : nil
        var danger: String?
        if let warning { danger = warning.title }
        else if win.level == .stop { danger = win.cause?.expected ?? tr("Bad weather expected") }
        else if under == .icy { danger = tr("Ice likely on the trail") }
        if let danger {
            let next = days(w.hours, lasting: hours, now: now, lat: lat, lon: lon, calendar: calendar).first { $0.window.level >= .fair && $0.window.start > win.end }
            // A warning and the ground come without hours: nothing says when they end.
            let better = warning != nil || under == .icy ? nil : next.map { d in
                let start = d.window.start, hours = range(d.window, calendar.timeZone)
                return calendar.isDate(start, inSameDayAs: now) ? tr("Better today, \(hours)") : calendar.isDate(start, inSameDayAs: now + 86_400) ? tr("Better tomorrow, \(hours)")
                    : tr("Better \(Plan.day(start, calendar: calendar)), \(hours)")
            }
            return Verdict(level: .stop, title: danger, line: better ?? tr("Pick another time"), details: [], window: win)
        }
        let dry = within.allSatisfy { $0.rain < 0.15 }, calm = (gust ?? within.map(\.wind).max()!) < 6
        let reason = win.cause?.low ?? (dry && calm ? tr("dry and calm") : dry ? tr("dry") : nil)
        var details = [[tr("Feels like \(degrees(mid.feels))"), gust.map { tr("gusts to \(speed($0))") }].compactMap { $0 }.joined(separator: Tongue.comma)]
        if let wet = w.hours.first(where: { $0.date >= win.end && $0.date < win.end + 8 * 3_600 && ($0.rain >= 0.5 || $0.thunder) }) {
            let from = wet.date.formatted(.dateTime.hour().at(calendar.timeZone))
            details.append(wet.thunder ? tr("Thunderstorms likely from \(from)") : tr("Rain likely from \(from)"))
        }
        if under == .muddy { details.append(tr("Ground likely muddy")) } else if under == .snowy { details.append(tr("Ground likely snowy")) }
        if let set = Sun.set(on: win.start, lat: lat, lon: lon, calendar: calendar), win.end > set, win.start < set { details.append(tr("Back after sunset: bring a light")) }
        return Verdict(level: win.level, title: when(win, now: now, calendar: calendar), line: [win.level.word, reason].compactMap { $0 }.joined(separator: Tongue.comma), details: details, window: win)
    }

    /// Today's official warnings, which come without hours, and today's ground say nothing about a morning further off.
    static func soon(_ start: Date, now: Date) -> Bool { start < now + 48 * 3_600 }

    /// "Today, 3 – 5 PM", "Thursday, 7 – 9 AM".
    static func when(_ w: Window, now: Date, calendar: Calendar = .current) -> String {
        let day = calendar.isDate(w.start, inSameDayAs: now) ? tr("Today") : calendar.isDate(w.start, inSameDayAs: now + 86_400) ? tr("Tomorrow") : w.start.formatted(.dateTime.weekday(.wide).at(calendar.timeZone))
        return day + Tongue.beforeTime + range(w, calendar.timeZone)
    }
    static func range(_ w: Window, _ zone: TimeZone = .current) -> String { var f = Date.IntervalFormatStyle.interval.hour(); f.timeZone = zone; return (w.start..<w.end).formatted(f) }

    // MARK: Words

    /// "54°", in the unit chosen in Settings; or in that of a place, when one is asked for.
    static func degrees(_ celsius: Double, locale: Locale? = nil) -> String {
        let warm = locale.map { $0.measurementSystem == .us } ?? Measuring.fahrenheit
        return "\(Int((warm ? celsius * 9 / 5 + 32 : celsius).rounded()))°"
    }
    static func speed(_ ms: Double, locale: Locale? = nil) -> String {
        let metric = Measuring.units(locale?.measurementSystem ?? Measuring.system) == .kilometres
        return "\(Int((metric ? ms * 3.6 : ms * 2.23694).rounded())) \(metric ? tr("km/h") : tr("mph"))"
    }

    @MainActor static var live: TrailSource {
        #if DEBUG
        Dump.trail
        #else
        AppleTrail()
        #endif
    }
}

/// The walk in from the road and back, from Apple Maps' path and measured heights: how far, how high, how steep and how hard.
struct Hike: Equatable, Sendable {
    /// One way, in metres.
    var metres: Double
    var up: Double, down: Double
    /// The steepest 100 m, as a part of 1.
    var steepest: Double
    var top: Double
    /// Heights every 20 m of the way there.
    var heights: [Double]
    /// There and back, in seconds, walking without stops.
    var seconds: Double

    static let step = 20.0

    init?(heights raw: [Double], metres: Double) {
        guard raw.count > 2, metres > 80 else { return nil }
        // The land's own noise is a few metres: smoothed over 100 m, and a rise counts once it is 3 m.
        let h = raw.indices.map { i in let r = raw[max(0, i - 2)...min(raw.count - 1, i + 2)]; return r.reduce(0, +) / Double(r.count) }
        let gap = metres / Double(h.count - 1)
        var up = 0.0, down = 0.0, last = h[0]
        for x in h.dropFirst() { if x - last >= 3 { up += x - last; last = x } else if last - x >= 3 { down += last - x; last = x } }
        let reach = max(1, Int((100 / gap).rounded()))
        let steep = h.count > reach ? (0..<(h.count - reach)).map { abs(h[$0 + reach] - h[$0]) / (Double(reach) * gap) }.max() ?? 0 : abs(h.last! - h[0]) / metres
        // Tobler's walking speed for a slope, there and back.
        func pace(_ slope: Double) -> Double { 6 / 3.6 * exp(-3.5 * abs(slope + 0.05)) }
        var seconds = 0.0
        for (a, b) in zip(h, h.dropFirst()) { let s = (b - a) / gap; seconds += gap / pace(s) + gap / pace(-s) }
        self.metres = metres; self.up = up; self.down = down; steepest = steep; top = h.max()!; heights = h; self.seconds = seconds
    }

    /// Climb there and back: what goes down on the way there comes up again.
    var climb: Double { up + down }

    /// The US National Park Service's rating for Shenandoah: the square root of twice the climb in feet times the miles.
    enum Effort: String, Sendable { case easy = "Easy", moderate = "Moderate", hard = "Hard", veryHard = "Very hard" }
    var effort: Effort {
        let x = (2 * climb / 0.3048 * (2 * metres / 1609.344)).squareRoot()
        return x < 50 ? .easy : x < 100 ? .moderate : x < 150 ? .hard : .veryHard
    }

    /// Energy for a person of `kilos`, there and back (ACSM's walking equation; going down is taken as level).
    func energy(kilos: Double = 70) -> Double {
        let minutes = seconds / 60, speed = 2 * metres / minutes
        let oxygen = 3.5 + 0.1 * speed + 1.8 * (climb / minutes)
        return oxygen * kilos / 1_000 * 5 * minutes
    }
    /// Litres to carry: half a litre an hour, more when it is warm.
    func water(feels: Double?) -> Double {
        let hour = 0.5 + ((feels ?? 15) >= 30 ? 0.5 : (feels ?? 15) >= 24 ? 0.25 : 0)
        return max(0.5, (seconds / 3_600 * hour * 2).rounded(.up) / 2)
    }

    /// Reads the heights under a path of [lat, lon] pairs. Nil without a path or when the land cannot be had.
    static func measure(_ way: [[Double]], metres: Double?) async -> Hike? {
        let points = way.points
        guard points.count > 1 else { return nil }
        var along = [0.0]
        for (a, b) in zip(points, points.dropFirst()) { along.append(along.last! + a.distance(to: b)) }
        let length = along.last!
        let lats = points.map(\.lat), lons = points.map(\.lon)
        // Past 25 km it is not a walk in, and the square of land would be too coarse to read. Over the date line the middle
        // of the numbers is on the other side of the earth, and the square as wide as the earth.
        guard length > 80, length < 25_000, lons.max()! - lons.min()! < 180 else { return nil }
        let middle = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2, longitude: (lons.min()! + lons.max()!) / 2)
        let centre = Point(middle), side = 2 * (points.map { $0.distance(to: centre) }.max()! + 200)
        guard let grid = try? await Relief.grid(around: middle, metres: side, zoom: side < 5_000 ? 14 : side < 12_000 ? 13 : 12, cells: 400) else { return nil }
        var heights: [Double] = [], j = 0
        let n = max(3, Int((length / step).rounded()) + 1)
        for i in 0..<n {
            let d = length * Double(i) / Double(n - 1)
            while j < points.count - 2, along[j + 1] < d { j += 1 }
            let gap = along[j + 1] - along[j], k = gap > 0 ? min(1, max(0, (d - along[j]) / gap)) : 0
            let at = CLLocationCoordinate2D(latitude: points[j].lat + (points[j + 1].lat - points[j].lat) * k, longitude: points[j].lon + (points[j + 1].lon - points[j].lon) * k)
            let c = grid.cell(at); heights.append(Double(grid.sample(c.x, c.y)))
        }
        return Hike(heights: heights, metres: metres ?? length)
    }
}
