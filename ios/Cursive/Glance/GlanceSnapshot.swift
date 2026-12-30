import Foundation

/// What the widgets know. The app writes it down (`Engine/Glance.swift`), the widgets are a program of their own and read it
/// (`GlanceBox`). Everything in this folder is in both, so the app can show a widget exactly as it stands on the Home Screen.
enum Glances {
    /// One small note that never leaves this phone. It does not hold where somebody is, the name of a friend, or anything out
    /// of Health.
    struct Snapshot: Codable, Equatable, Sendable {
        /// The form of the note. For a few minutes after an update the widgets can be older than the app, or newer: a note in
        /// another form is left alone.
        static let form = 1
        var form = Self.form
        var written: Date
        /// Paid for, or nobody has to pay.
        var member: Bool
        var language: String
        /// The ground that is worn, by its name: "sky".
        var look = "sky"
        var miles = true, fahrenheit = true
        /// Nil: nobody has looked at the sky yet.
        var mornings: Mornings?
        var days = Days()
        /// The next ones, the soonest first.
        var plans: [Plan] = []
    }

    // MARK: The mornings

    struct Mornings: Codable, Equatable, Sendable {
        /// When the sky was looked at.
        var at: Date
        /// The good ones, the best first. None: the forecast had no good one.
        var best: [Morning] = []
        /// The best of each day, good or not, in their order.
        var each: [Ahead] = []
    }
    struct Morning: Codable, Equatable, Sendable, Identifiable {
        /// The place's own name in our lists: "osm:way/1234".
        var id: String
        var place: String
        /// "Mt. Tamalpais", where the name can be said shorter, and what lies around it.
        var short: String?
        var area: String?
        var light: Date
        /// The clock there.
        var zone: String
        var sky: Sky
        /// Minutes on the road, once measured.
        var drive: Int?
        var photo: Photo?
    }
    /// `light`: when it comes that day.
    struct Ahead: Codable, Equatable, Sendable { var day: Day, light: Date, sky: Sky }
    enum Sky: String, Codable, Sendable, CaseIterable { case fog, colour, clear, cloud, rain, snow, storm }

    /// A photo of the place itself: where a small copy of it is to be had, and the name the widgets keep that copy under. The
    /// app's own copy is out of their reach.
    struct Photo: Codable, Equatable, Hashable, Sendable {
        var from: URL, file: String
        /// Where its subject begins and ends, 0 to 1 from the top.
        var top: Double?, foot: Double?
    }

    // MARK: The days

    struct Days: Codable, Equatable, Sendable {
        /// The first day of the log, and a step for every day since: "0" without an outing, "1" to "5" the longer it was.
        var first = Day(20_000_101), steps = ""
        /// Days out in a row when this was written, the last one of them, and the last day on which going out still keeps them.
        var row = 0, last: Day?, until: Day?
        /// Days somebody wants to be out in a week, 1 to 7.
        var goal: Int?
    }

    /// A date without a clock: 20261229. It is the same day wherever the phone is.
    struct Day: Codable, Hashable, Comparable, Sendable {
        let number: Int
        init(_ number: Int) { self.number = number }
        init(_ date: Date, _ zone: TimeZone) {
            let c = Self.calendar(zone).dateComponents([.year, .month, .day], from: date)
            number = (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
        }
        init(from decoder: any Decoder) throws { number = try decoder.singleValueContainer().decode(Int.self) }
        func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(number) }

        static func < (a: Day, b: Day) -> Bool { a.number < b.number }
        /// Its first moment on a clock.
        func date(_ zone: TimeZone) -> Date {
            let c = Self.calendar(zone)
            return c.startOfDay(for: c.date(from: DateComponents(year: number / 10_000, month: number / 100 % 100, day: number % 100, hour: 12)) ?? .distantPast)
        }
        private var noon: Date { date(.gmt) + 43_200 }
        func moved(_ days: Int) -> Day { Day(noon + Double(days) * 86_400, .gmt) }
        /// How many days `other` is after it.
        func days(to other: Day) -> Int { Int((other.noon.timeIntervalSince(noon) / 86_400).rounded()) }
        /// 1 is a Sunday.
        var weekday: Int { Self.calendar(.gmt).component(.weekday, from: noon) }
        /// The first day of the week it is in, for somebody whose week begins on `first`.
        func week(from first: Int) -> Day { moved(-((weekday - first + 7) % 7)) }
        private static func calendar(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    }

    // MARK: The plans

    struct Plan: Codable, Equatable, Sendable, Identifiable {
        var id: UUID
        var place: String
        var short: String? = nil, area: String? = nil
        /// When to be there, on the clock of the place, and what it is for: "Sunrise", in English as the app keeps it.
        var light: Date, zone: String, name: String
        /// Nil: nobody knows the drive.
        var leave: Date?, drive: Int?
        /// How many come along. Never who.
        var others = 0
        var photo: Photo?
        /// It is for the light, and not only for being there by day.
        var lit: Bool { !["Morning", "Afternoon", "Evening"].contains(name) }
    }
}

extension Glances {
    /// A name said shorter without naming another place: only "Mount" is ever cut.
    static func short(_ name: String) -> String? {
        let cut = name.replacing(/\bMount\s/, with: "Mt. ")
        return cut == name ? nil : cut
    }
    static func zone(_ name: String) -> TimeZone { TimeZone(identifier: name) ?? .current }
}
