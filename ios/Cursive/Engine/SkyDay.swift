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
    func rate(_ h: SkyHour) -> SkyCall.Chance { relief.map { Sky.chance(h, relief: $0) } ?? Sky.open(h, lat: lat, lon: lon) }

    private var civil: (rise: Date?, set: Date?) { Sun.crossings(-6, on: start, lat: lat, lon: lon, calendar: calendar) }

    /// The minutes on the panel: from an hour before civil dawn to an hour after civil dusk.
    var span: ClosedRange<Int> {
        let c = civil, dawn = c.rise.map { minute($0) - 60 } ?? 360, dusk = c.set.map { minute($0) + 60 } ?? 1080
        return max(0, dawn)...min(1440, max(dusk, dawn + 1))
    }

    /// The first minute that may be chosen: the first you can be there and set up, on the day that falls on.
    var earliest: Int {
        let s = span
        guard first > start else { return s.lowerBound }
        guard calendar.isDate(first, inSameDayAs: start) else { return s.upperBound }
        return min(s.upperBound, max(s.lowerBound, minute(first)))
    }

    /// The chance of each hour of the day still ahead, by its number from midnight.
    var chances: [Int: SkyCall.Chance] {
        var out: [Int: SkyCall.Chance] = [:]
        let from = earliest / 60
        for h in hours where calendar.isDate(h.date, inSameDayAs: start) {
            let n = minute(h.date) / 60
            if n >= from { out[n] = rate(h) }
        }
        return out
    }

    /// The best-rated run of hours, as minutes, cut to daylight (a summit needs light) and to what is ahead.
    var window: (word: String, minutes: ClosedRange<Int>)? {
        let s = span, shown = chances.filter { s.contains($0.key * 60) }
        guard let top = shown.values.max(), top != .poor else { return nil }
        let good = shown.filter { $0.value == top }.map(\.key).sorted()
        var runs: [[Int]] = []
        for h in good { if let l = runs.last?.last, l == h - 1 { runs[runs.count - 1].append(h) } else { runs.append([h]) } }
        let around = best / 60
        guard let run = runs.first(where: { $0.contains(around) }) ?? runs.first else { return nil }
        let c = civil, light = (c.rise.map(minute) ?? 0, c.set.map(minute) ?? 1440)
        // Every kind needs light to see by: a window never runs into the dark.
        let lo = max(run.first! * 60, earliest, light.0), hi = min((run.last! + 1) * 60, s.upperBound, light.1)
        guard lo < hi else { return nil }
        return (top.rawValue.capitalized, lo...hi)
    }

    /// The best time, in minutes: the best-rated hour nearest sunrise (summits) or the evening golden hour; sunrise
    /// itself when it falls in that hour. Never before `earliest`.
    var best: Int {
        let rise = Sun.rise(on: start, lat: lat, lon: lon, calendar: calendar)
        let golden = Sun.golden(on: start, lat: lat, lon: lon, calendar: calendar).evening?.lowerBound
        let anchor = ((relief != nil ? rise : golden) ?? rise).map(minute), prefer = (anchor ?? 420) / 60
        let s = span, shown = chances.filter { s.contains($0.key * 60) }, top = shown.values.max() ?? .poor
        let h = top == .poor ? prefer : shown.filter { $0.value == top }.map(\.key).min { (abs($0 - prefer), $0) < (abs($1 - prefer), $1) } ?? prefer
        var m = h * 60
        // The minute is judged by its nearest hour: late in the hour that is the next one, which may be worse.
        if let anchor, anchor / 60 == h, top == .poor || Sky.hour(near: date(anchor), in: hours).map(rate) ?? .poor >= top { m = anchor }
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
