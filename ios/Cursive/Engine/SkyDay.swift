import Foundation

/// What a watched place is watched for.
enum SkyEvent: String, Codable, CaseIterable, Sendable { case aboveClouds, sunrise, sunset }

/// One day of the forecast at one place, judged. The only rule for a good sky: the Sky screen draws its window and its
/// best time from it, and the evening alerts are sent by it. Minutes count from midnight as time passes, so a clock change
/// inside the day moves nothing.
struct SkyDay {
    /// Midnight.
    var start: Date
    var lat: Double, lon: Double
    /// Set for a summit, judged on standing above the clouds; nil for how open the sky is.
    var relief: Double?
    var hours: [SkyHour]
    /// The first time you can be there and set up.
    var first = Date.distantPast
    var calendar = Calendar.current

    func minute(_ t: Date) -> Int { Int(t.timeIntervalSince(start) / 60) }
    func date(_ minute: Int) -> Date { start + Double(minute) * 60 }
    func rate(_ h: SkyHour) -> SkyCall.Chance { relief.map { Sky.chance(h, relief: $0, lat: lat, lon: lon) } ?? Sky.open(h, lat: lat, lon: lon) }

    /// First and last light of the day `start` begins. In a northern June last light comes after midnight: the one in the
    /// small hours is the evening before's, and this day has none before it ends.
    static func civil(on start: Date, lat: Double, lon: Double, calendar: Calendar) -> (rise: Date?, set: Date?) {
        let c = Sun.crossings(-6, on: start, lat: lat, lon: lon, calendar: calendar)
        guard let rise = c.rise, let set = c.set, set < rise else { return c }
        return (rise, nil)
    }
    private var civil: (rise: Date?, set: Date?) { Self.civil(on: start, lat: lat, lon: lon, calendar: calendar) }
    /// The first and the last whole minute with light to see by.
    private var light: (from: Int, to: Int) { let c = civil; return (c.rise.map { minute($0) + 1 } ?? 0, c.set.map(minute) ?? 1440) }

    /// How many minutes past the hour the hours of a forecast fall here: 30 in India and Adelaide, 45 in Nepal.
    private var past: Int { hours.first.map { ((minute($0.date) % 60) + 60) % 60 } ?? 0 }
    /// The minute at which the hour with this number begins, and the number of the hour a minute is in.
    private func time(_ number: Int) -> Int { number * 60 + past }
    private func number(_ minute: Int) -> Int { Int((Double(minute - past) / 60).rounded(.down)) }

    /// The minutes on the panel: from an hour before civil dawn to an hour after civil dusk.
    var span: ClosedRange<Int> {
        // Without a last light the day stays light to its end; without either it is light, or dark, all day.
        let c = civil, light = c.rise != nil || Sun.altitude(at: start, lat: lat, lon: lon) >= -6
        let dawn = c.rise.map { minute($0) - 60 } ?? (light ? 0 : 360), dusk = c.set.map { minute($0) + 60 } ?? (light ? 1440 : 1080)
        return max(0, dawn)...min(1440, max(dusk, dawn + 1))
    }

    /// The first minute that may be chosen: the first you can be there and set up, on the day that falls on.
    var earliest: Int {
        let s = span
        guard first > start else { return s.lowerBound }
        guard calendar.isDate(first, inSameDayAs: start) else { return s.upperBound }
        // The whole minute after it: the one before is a moment too early.
        return min(s.upperBound, max(s.lowerBound, Int((first.timeIntervalSince(start) / 60).rounded(.up))))
    }

    /// The chance of each hour of the day still ahead, by its number from midnight.
    var chances: [Int: SkyCall.Chance] {
        var out: [Int: SkyCall.Chance] = [:]
        let from = number(earliest)
        for h in hours where calendar.isDate(h.date, inSameDayAs: start) {
            let n = number(minute(h.date))
            if n >= from { out[n] = rate(h) }
        }
        return out
    }

    /// The best-rated run of hours, as minutes, cut to daylight (a summit needs light) and to what is ahead.
    var window: (word: String, chance: SkyCall.Chance, minutes: ClosedRange<Int>)? {
        let s = span, shown = chances.filter { s.contains(time($0.key)) }
        guard let top = shown.values.max(), top != .poor else { return nil }
        let good = shown.filter { $0.value == top }.map(\.key).sorted()
        var runs: [[Int]] = []
        for h in good { if let l = runs.last?.last, l == h - 1 { runs[runs.count - 1].append(h) } else { runs.append([h]) } }
        let around = number(best)
        guard let run = runs.first(where: { $0.contains(around) }) ?? runs.first else { return nil }
        // Every kind needs light to see by: a window never runs into the dark.
        let light = light, lo = max(time(run.first!), earliest, light.from), hi = min(time(run.last! + 1), s.upperBound, light.to)
        guard lo < hi else { return nil }
        return (top.name, top, lo...hi)
    }

    /// The best time, in minutes: the best-rated hour nearest sunrise (summits) or the evening golden hour; sunrise
    /// itself when it falls in that hour. Never before `earliest`.
    var best: Int {
        let rise = Sun.rise(on: start, lat: lat, lon: lon, calendar: calendar)
        let golden = Sun.golden(on: start, lat: lat, lon: lon, calendar: calendar).evening?.lowerBound
        let anchor = ((relief != nil ? rise : golden) ?? rise).map(minute), prefer = number(anchor ?? 420)
        let s = span, light = light, shown = chances.filter { s.contains(time($0.key)) }, top = shown.values.max() ?? .poor
        let h = top == .poor ? prefer : shown.filter { $0.value == top }.map(\.key).min { (abs($0 - prefer), $0) < (abs($1 - prefer), $1) } ?? prefer
        // An hour that begins or ends in the dark: the part of it with light.
        var m = light.from < light.to ? min(light.to, max(light.from, time(h))) : time(h)
        // The minute is judged by its nearest hour: late in the hour that is the next one, which may be worse.
        if let anchor, number(anchor) == h, top == .poor || Sky.hour(near: date(anchor), in: hours).map(rate) ?? .poor >= top { m = anchor }
        return min(s.upperBound, max(earliest, m))
    }

    /// When a watched event falls on this day, on the whole minute, with the hour it is judged by and whether it is
    /// worth a message.
    func moment(_ event: SkyEvent) -> (date: Date, hour: SkyHour, good: Bool)? {
        let t: Date? = switch event {
        case .sunrise: Sun.rise(on: start, lat: lat, lon: lon, calendar: calendar)
        case .sunset: Sun.set(on: start, lat: lat, lon: lon, calendar: calendar)
        case .aboveClouds: date(best)
        }
        guard let t = t.map({ date(minute($0)) }), let hour = Sky.hour(near: t, in: hours) else { return nil }
        return (t, hour, event == .aboveClouds ? rate(hour) == .good : Sky.colourful(hour, lat: lat, lon: lon))
    }
}
