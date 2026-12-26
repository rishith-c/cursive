import Foundation

/// "Best mornings": when and where to get up. Ranks (place, sunrise or above the clouds) pairs, all before noon, over the days the
/// forecast reaches. A pure function of what is passed in: no clock, network or settings.
enum BestMornings {
    /// The forecast asked for, in days, today included; the answer says how many it really got.
    static let days = 10
    /// A short list: this many at most, one for a place and two for a day.
    static let most = 7, aDay = 2

    /// What makes a time worth it, least first. `none` is only ever shown when nothing else is there.
    enum Sight: Int, Hashable, Sendable { case none, clear, colour, aboveClouds }

    struct Morning: Hashable, Sendable, Identifiable {
        var gem: Gem
        var date: Date
        var event: SkyEvent
        var sight: Sight
        /// Within one sight, the higher the better.
        var score: Double
        /// What the forecast shows.
        var reason: String
        /// The summit's height above the ground at the centre, when it was judged by it.
        var relief: Double?
        var id: String { "\(gem.id) \(date.timeIntervalSince1970)" }
    }

    struct Ranked: Equatable, Sendable {
        var list: [Morning]
        /// Nothing good in the forecast: `list` is then the one least cloudy time.
        var poor: Bool
        var days: Int
    }

    /// The clock to show a place by when its town's time zone is not known: the phone's nearby, else by the longitude.
    static func zone(lat: Double, lon: Double, phone: TimeZone = .current, at now: Date) -> TimeZone {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = phone
        return Watched(Gem(candidate: Candidate(id: "", name: "", kind: .place, metres: 0, latitude: lat, longitude: lon))).calendar(cal, at: now).timeZone
    }

    /// `places` carry their distance from the centre; `ground` is the height there, nil when not known, and then nothing
    /// is said about standing above the clouds. Days are counted, two to a day, in `zone`. nil: no forecast at all.
    static func rank(places: [Gem], forecasts: [String: [SkyHour]], now: Date, zone: TimeZone, ground: Double?) -> Ranked? {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        let today = cal.startOfDay(for: now)
        guard let last = places.compactMap({ forecasts[$0.id]?.map(\.date).max() }).max() else { return nil }
        let reach = min(days, (cal.dateComponents([.day], from: today, to: last).day ?? -1) + 1)
        guard reach > 0 else { return nil }
        var all: [Morning] = []
        for gem in places {
            guard let hours = forecasts[gem.id], !hours.isEmpty else { continue }
            let lat = gem.candidate.latitude, lon = gem.candidate.longitude
            let relief = ground.flatMap { g in gem.candidate.ele.map { $0 - g } }.flatMap { $0 >= Sky.goodRelief && [.peak, .volcano].contains(gem.kind) ? $0 : nil }
            // Not a time you could no longer get there for.
            let first = now + PlanMath.lead(nil, metres: gem.candidate.metres)
            for d in 0..<reach {
                let start = cal.date(byAdding: .day, value: d, to: today)!
                for event in [SkyEvent.sunrise, .aboveClouds] where event != .aboveClouds || relief != nil {
                    let day = SkyDay(start: start, lat: lat, lon: lon, relief: event == .aboveClouds ? relief : nil, hours: hours, first: first, calendar: cal)
                    guard let m = day.moment(event), m.date >= first, cal.component(.hour, from: m.date) < 12 else { continue }
                    let h = m.hour, cover = max(h.low, h.mid, h.high)
                    let judged: (Sight, Double, String)
                    if event == .aboveClouds {
                        guard m.good else { continue }
                        judged = (.aboveClouds, Sky.clouds(h), "Clear above, fog below")
                    } else if m.good {
                        judged = (.colour, SkyColour.broken(low: h.low, mid: h.mid, high: h.high) - h.rain, "Some cloud to catch the light")
                    } else if h.low < 0.3, Sky.open(h, lat: lat, lon: lon) == .good {
                        judged = (.clear, 1 - cover - h.rain, "Clear sky at sunrise")
                    } else {
                        let words = h.rain >= 0.2 && h.rain < 0.4 ? "Rain possible at sunrise"
                            : Sky.openVerdict(Sky.open(h, lat: lat, lon: lon), h, sunAltitude: Sun.altitude(at: m.date, lat: lat, lon: lon), morning: event == .sunrise, place: gem.name)
                        judged = (.none, -cover - h.rain, words)
                    }
                    all.append(Morning(gem: gem, date: m.date, event: event, sight: judged.0, score: judged.1, reason: judged.2,
                                       relief: event == .aboveClouds ? relief : nil))
                }
            }
        }
        guard !all.isEmpty else { return nil }
        all.sort(by: better)
        var list: [Morning] = [], used: Set<String> = [], perDay: [Date: Int] = [:]
        for m in all where m.sight != .none && list.count < most {
            let day = cal.startOfDay(for: m.date)
            guard !used.contains(m.gem.id), perDay[day, default: 0] < aDay else { continue }
            list.append(m); used.insert(m.gem.id); perDay[day, default: 0] += 1
        }
        return list.isEmpty ? Ranked(list: [all[0]], poor: true, days: reach) : Ranked(list: list, poor: false, days: reach)
    }

    /// The rarer sight, then the better sky, the sooner, the nearer, and the name, so one forecast gives one answer.
    static func better(_ a: Morning, _ b: Morning) -> Bool {
        if a.sight != b.sight { return a.sight.rawValue > b.sight.rawValue }
        if abs(a.score - b.score) > 0.001 { return a.score > b.score }
        if a.date != b.date { return a.date < b.date }
        if a.gem.candidate.metres != b.gem.candidate.metres { return a.gem.candidate.metres < b.gem.candidate.metres }
        return (a.gem.name, a.gem.id) < (b.gem.name, b.gem.id)
    }

    /// "Tomorrow, 7:22 AM" or "Saturday, Jan 2, 7:22 AM", on the clock of `zone`: ten days hold two Saturdays.
    static func when(_ date: Date, now: Date, zone: TimeZone, locale: Locale = .current) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        var day = Date.FormatStyle(locale: locale).weekday(.wide).month(.abbreviated).day()
        var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        day.timeZone = zone; time.timeZone = zone
        let ahead = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day
        return "\(ahead == 0 ? "Today" : ahead == 1 ? "Tomorrow" : date.formatted(day)), \(date.formatted(time))"
    }
}
