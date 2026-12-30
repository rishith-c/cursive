import Foundation

/// "Best mornings": when and where to get up. Ranks (place, sunrise or above the clouds) pairs, all before noon, over the days the
/// forecast reaches. A pure function of what is passed in: no clock, network or settings.
enum BestMornings {
    /// The forecast asked for, in days, today included; the answer says how many it really got.
    static let days = 10
    /// The short list Home swipes through: this many at most, one for a place and two for a day. Its page shows them all.
    static let most = 7, aDay = 2

    /// What makes a time worth it, least first. `none` is only ever shown when nothing else is there.
    enum Sight: Int, Codable, Hashable, Sendable { case none, clear, colour, aboveClouds }

    struct Morning: Codable, Hashable, Sendable, Identifiable {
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
        /// Rain is in the forecast for it: the words for that are in the person's language.
        var rain: Bool?
        var id: String { "\(gem.id) \(date.timeIntervalSince1970)" }
        /// The reason in as few words as say it.
        var short: String { switch sight { case .aboveClouds: tr("Fog likely below"); case .colour: tr("Colorful sky possible"); case .clear: tr("Clear sky"); case .none: reason } }
    }

    struct Ranked: Codable, Equatable, Sendable {
        var list: [Morning]
        /// Every good morning of every place, best first: `list` is the short way through them.
        var all: [Morning] = []
        /// The best of each day, in their order, also of a day that is not a good one: the row of small skies.
        var each: [Morning] = []
        /// Nothing good in the forecast: `list` is then the one least cloudy time.
        var poor: Bool
        var days: Int

        /// The cases on Home, one for each day: the best of all on its own day, and on the others a place not shown yet where
        /// that day has another good one, so the row is no line of the same peak.
        func cases(_ zone: TimeZone) -> [Morning] {
            guard let best = list.first else { return each }
            let calendar = Zones.calendar(zone)
            var used: Set<String> = [best.gem.id]
            let out = each.map { m -> Morning in
                if calendar.isDate(m.date, inSameDayAs: best.date) { return best }
                let pick = used.contains(m.gem.id) ? all.first { !used.contains($0.gem.id) && calendar.isDate($0.date, inSameDayAs: m.date) } ?? m : m
                used.insert(pick.gem.id); return pick
            }
            return out.contains { $0.id == best.id } ? out : [best] + out
        }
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
                        judged = (.aboveClouds, Sky.clouds(h), tr("Clear above, fog below"))
                    } else if m.good {
                        judged = (.colour, SkyColour.broken(low: h.low, mid: h.mid, high: h.high) - h.rain, tr("Some cloud to catch the light"))
                    } else if h.low < 0.3, Sky.open(h, lat: lat, lon: lon) == .good {
                        judged = (.clear, 1 - cover - h.rain, tr("Clear sky at sunrise"))
                    } else {
                        let words = h.danger == nil && h.rain >= 0.2 && h.rain < 0.4 ? tr("Rain possible at sunrise")
                            : Sky.openVerdict(Sky.open(h, lat: lat, lon: lon), h, sunAltitude: Sun.altitude(at: m.date, lat: lat, lon: lon), morning: event == .sunrise, place: gem.name)
                        // The one that is shown when nothing is good is not one to stay at home for.
                        judged = (.none, (h.danger == nil ? 0 : -10) - cover - h.rain, words)
                    }
                    all.append(Morning(gem: gem, date: m.date, event: event, sight: judged.0, score: judged.1, reason: judged.2,
                                       relief: event == .aboveClouds ? relief : nil, rain: h.rain >= 0.2))
                }
            }
        }
        guard !all.isEmpty else { return nil }
        all.sort(by: better)
        // What a forecast says of a sky more than a week ahead is little more than a guess: after everything sooner.
        let week = cal.date(byAdding: .day, value: 7, to: today)!
        all = all.filter { $0.date < week } + all.filter { $0.date >= week }
        var list: [Morning] = [], used: Set<String> = [], perDay: [Date: Int] = [:]
        for m in all where m.sight != .none && list.count < most {
            let day = cal.startOfDay(for: m.date)
            guard !used.contains(m.gem.id), perDay[day, default: 0] < aDay else { continue }
            list.append(m); used.insert(m.gem.id); perDay[day, default: 0] += 1
        }
        let each = daily(all, cal)
        guard !list.isEmpty else { return Ranked(list: [all[0]], each: each, poor: true, days: reach) }
        // Sunrise and the fog below it are one morning at one place: the better of the two stands for it.
        var seen: Set<String> = []
        let good = all.filter { $0.sight != .none && seen.insert("\($0.gem.id) \(cal.startOfDay(for: $0.date))").inserted }
        return Ranked(list: list, all: good, each: each, poor: false, days: reach)
    }
    /// One morning for each day, out of all of them, best first: another place each day where another one is good too.
    static func daily(_ all: [Morning], _ cal: Calendar) -> [Morning] {
        var each: [Date: Morning] = [:], used: Set<String> = []
        for m in all where m.sight != .none && each[cal.startOfDay(for: m.date)] == nil && used.insert(m.gem.id).inserted { each[cal.startOfDay(for: m.date)] = m }
        for m in all where each[cal.startOfDay(for: m.date)] == nil { each[cal.startOfDay(for: m.date)] = m }
        return each.values.sorted { $0.date < $1.date }
    }
    /// Saturday's and Sunday's, on the clock of `zone`: the coming weekend, or the one it is.
    static func weekend(_ all: [Morning], now: Date, zone: TimeZone) -> [Morning] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        guard let next = cal.dateIntervalOfWeekend(containing: now) ?? cal.nextWeekend(startingAfter: now) else { return [] }
        return all.filter { next.contains($0.date) }
    }

    /// The rarer sight, then the better sky, the sooner, the nearer, and the name, so one forecast gives one answer.
    static func better(_ a: Morning, _ b: Morning) -> Bool {
        if a.sight != b.sight { return a.sight.rawValue > b.sight.rawValue }
        if abs(a.score - b.score) > 0.001 { return a.score > b.score }
        if a.date != b.date { return a.date < b.date }
        if a.gem.candidate.metres != b.gem.candidate.metres { return a.gem.candidate.metres < b.gem.candidate.metres }
        return (a.gem.name, a.gem.id) < (b.gem.name, b.gem.id)
    }

    /// Not within the coming week, where a weekday alone would name another day: ten days hold two Saturdays.
    static func far(_ date: Date, _ now: Date, _ zone: TimeZone) -> Bool { !(0..<7).contains(Zones.calendar(zone).days(from: now, to: date)) }

    /// "Wed, 7:00 AM", or past a week "Wed, Jan 6, 7:00 AM", on the clock of `zone`.
    static func brief(_ date: Date, now: Date, zone: TimeZone, locale: Locale = Tongue.locale) -> String {
        var day = Date.FormatStyle(locale: locale).weekday(.abbreviated), time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        if far(date, now, zone) { day = day.month(.abbreviated).day() }
        day.timeZone = zone; time.timeZone = zone
        return date.formatted(day) + Tongue.beforeTime + date.formatted(time)
    }
    /// "Wed", or past a week "Wed 6".
    static func weekday(_ date: Date, now: Date, zone: TimeZone, locale: Locale = Tongue.locale) -> String {
        var day = Date.FormatStyle(locale: locale).weekday(.abbreviated); day.timeZone = zone
        return date.formatted(far(date, now, zone) ? day.day() : day)
    }

    /// "Tomorrow, 7:22 AM", "Saturday, 7:22 AM", or past a week "Saturday, Jan 9, 7:22 AM", on the clock of `zone`.
    static func when(_ date: Date, now: Date, zone: TimeZone, locale: Locale = Tongue.locale) -> String {
        let ahead = Zones.calendar(zone).days(from: now, to: date)
        var day = Date.FormatStyle(locale: locale).weekday(.wide)
        if far(date, now, zone) { day = day.month(.abbreviated).day() }
        var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        day.timeZone = zone; time.timeZone = zone
        return (ahead == 0 ? tr("Today") : ahead == 1 ? tr("Tomorrow") : date.formatted(day)) + Tongue.beforeTime + date.formatted(time)
    }
}
