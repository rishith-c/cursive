import Foundation

/// Where the sun is, worked out on the phone (low-precision solar position, good to about a minute for rise and set).
enum Sun {
    /// Sun height above the horizon in degrees.
    static func altitude(at date: Date, lat: Double, lon: Double) -> Double { position(at: date, lat: lat, lon: lon).altitude }

    /// Sun height above the horizon and compass bearing (0 north, 90 east), in degrees.
    static func position(at date: Date, lat: Double, lon: Double) -> (altitude: Double, azimuth: Double) {
        let rad = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545.0
        let L = (280.460 + 0.985_647_4 * n).truncatingRemainder(dividingBy: 360)
        let g = (357.528 + 0.985_600_3 * n).truncatingRemainder(dividingBy: 360) * rad
        let lambda = (L + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
        let epsilon = (23.439 - 0.000_000_4 * n) * rad
        let ra = atan2(cos(epsilon) * sin(lambda), cos(lambda))
        let dec = asin(sin(epsilon) * sin(lambda))
        let gmst = (280.460_618_37 + 360.985_647_366_29 * n).truncatingRemainder(dividingBy: 360) * rad
        let h = gmst + lon * rad - ra
        let phi = lat * rad
        let alt = asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h))
        let az = atan2(-sin(h), tan(dec) * cos(phi) - sin(phi) * cos(h))
        return (alt / rad, (az / rad + 360).truncatingRemainder(dividingBy: 360))
    }

    /// When the sun crosses `degrees` on the local day of `day`, rising and setting. nil when it does not (polar days).
    static func crossings(_ degrees: Double, on day: Date, lat: Double, lon: Double, calendar: Calendar = .current) -> (rise: Date?, set: Date?) {
        let start = calendar.startOfDay(for: day)
        var rise: Date?, set: Date?
        var t = start, a = altitude(at: t, lat: lat, lon: lon) - degrees
        while t < start + 86_400 {
            let next = t + 600, b = altitude(at: next, lat: lat, lon: lon) - degrees
            if (a < 0) != (b < 0) {
                var lo = t, hi = next
                for _ in 0..<12 {
                    let mid = lo + hi.timeIntervalSince(lo) / 2
                    if (altitude(at: mid, lat: lat, lon: lon) - degrees < 0) == (a < 0) { lo = mid } else { hi = mid }
                }
                if a < 0 { rise = rise ?? lo } else { set = set ?? lo }
            }
            t = next; a = b
        }
        return (rise, set)
    }

    static func rise(on day: Date, lat: Double, lon: Double, calendar: Calendar = .current) -> Date? { crossings(-0.833, on: day, lat: lat, lon: lon, calendar: calendar).rise }
    static func set(on day: Date, lat: Double, lon: Double, calendar: Calendar = .current) -> Date? { crossings(-0.833, on: day, lat: lat, lon: lon, calendar: calendar).set }

    /// Golden hour: the sun between 6 degrees up and 4 degrees down. Morning and evening windows.
    static func golden(on day: Date, lat: Double, lon: Double, calendar: Calendar = .current) -> (morning: ClosedRange<Date>?, evening: ClosedRange<Date>?) {
        let low = crossings(-4, on: day, lat: lat, lon: lon, calendar: calendar), high = crossings(6, on: day, lat: lat, lon: lon, calendar: calendar)
        let morning = low.rise.flatMap { a in high.rise.flatMap { b in a < b ? a...b : nil } }
        // In a northern June it goes on past midnight, or until morning: this day's part of it ends with the day.
        let evening = high.set.map { a in a...max(a, low.set.flatMap { $0 > a ? $0 : nil } ?? calendar.startOfDay(for: day) + 86_400) }
        return (morning, evening)
    }
}
