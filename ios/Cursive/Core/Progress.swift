import Foundation

/// One finished outing as plain facts. The goal, the streak and the badges are all worked out from these each time and
/// never stored, so an outing from before they existed counts, and a deleted one stops counting.
struct Effort: Equatable, Sendable, Identifiable {
    var id: UUID, start: Date, end: Date
    var kind = OutingKind.walk
    /// Seconds spent moving, metres, and metres climbed where that was measured.
    var moving = 0.0, metres = 0.0, climb = 0.0
    /// The planned place, and whether it was reached. Empty for a workout from anywhere.
    var placeID = "", placeKind = "", reached = false
    /// Where it was, for the sun. Nil without GPS and without a place.
    var at: Point?
    /// The clock where it was made. Nil: the phone's.
    var zone: TimeZone?
    /// Its best stretches, from its recording. Nil: nobody has looked yet.
    var bests: Bests?

    /// Under a minute on the move is a slip of the finger, or a test at the door: the same line as for Apple Health.
    static let least = 60.0
    var counts: Bool { moving >= Self.least }
    /// The day it belongs to, by that day's first moment in `calendar`: the date it was where it was made, as its own page says.
    func day(_ calendar: Calendar) -> Date {
        guard let zone, zone != calendar.timeZone else { return calendar.startOfDay(for: start) }
        var there = Calendar(identifier: .gregorian), here = there
        there.timeZone = zone; here.timeZone = calendar.timeZone
        var date = there.dateComponents([.era, .year, .month, .day], from: start); date.hour = 12
        return calendar.startOfDay(for: here.date(from: date) ?? start)
    }
}

extension Calendar {
    /// How many days `b` is after the day of `a`; less than nothing before it. Where the clocks change at midnight a day has
    /// 23 hours from its first moment, and the calendar's own count of whole days is one short.
    func days(from a: Date, to b: Date) -> Int { Int((startOfDay(for: b).timeIntervalSince(startOfDay(for: a)) / 86_400).rounded()) }
}

extension Collection where Element == Effort {
    /// The local days with an outing that counts, each once. An outing belongs whole to the day it started on.
    func days(_ calendar: Calendar) -> Set<Date> { Set(filter(\.counts).map { $0.day(calendar) }) }
    func during(_ time: DateInterval, _ calendar: Calendar) -> [Effort] { filter { let day = $0.day(calendar); return time.start <= day && day < time.end } }

    /// The week that `now` is in, day by day from the calendar's own first weekday.
    func week(of now: Date, _ calendar: Calendar) -> [OutDay] { Self.seven(now, byDay(calendar), calendar) }
    /// Every week with an outing that counts, the latest first.
    func weeks(_ calendar: Calendar) -> [[OutDay]] {
        let days = byDay(calendar)
        return Set(days.keys.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }).sorted(by: >).map { Self.seven($0, days, calendar) }
    }
    private func byDay(_ calendar: Calendar) -> [Date: [Effort]] {
        Dictionary(grouping: filter(\.counts)) { $0.day(calendar) }.mapValues { $0.sorted { ($0.moving, $1.start) > ($1.moving, $0.start) } }
    }
    private static func seven(_ now: Date, _ days: [Date: [Effort]], _ calendar: Calendar) -> [OutDay] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return (0..<7).map { n in
            let day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: n, to: week.start) ?? week.start)
            return OutDay(date: day, efforts: days[day] ?? [])
        }
    }
}

/// A day and what was recorded on it, the longest first.
struct OutDay: Equatable, Sendable, Identifiable {
    var date: Date, efforts: [Effort]
    var id: Date { date }
}

/// Days outside in a row. Each day adds one; up to two days off in a row keep it, because rest is part of moving.
struct Streak: Equatable, Sendable {
    private(set) var days = 0
    private(set) var best = 0
    /// Today is in it already.
    private(set) var today = false
    /// The last day on which going out still keeps it, by its first moment. Nil when there is none to keep.
    private(set) var until: Date?
    static let rest = 2

    init(_ all: some Collection<Effort>, now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        // A clock that was wrong once can leave an outing in the future: it does not count before its day. One from the far side
        // of the world can carry tomorrow's date, and counts.
        let out = Self.runs(all.filter { calendar.startOfDay(for: $0.start) <= today }.days(calendar), calendar)
        best = out.map(\.run).max() ?? 0
        guard let last = out.last, Self.gap(last.day, today, calendar) <= Self.rest + 1 else { return }
        days = last.run; self.today = last.day >= today
        until = calendar.date(byAdding: .day, value: Self.rest + 1, to: last.day)
    }

    /// Each day out with its place in its run, oldest first: 1, 2, 3, and 1 again after a third day off.
    static func runs(_ days: Set<Date>, _ calendar: Calendar) -> [(day: Date, run: Int)] {
        days.sorted().reduce(into: []) { out, day in
            let goes = out.last.map { gap($0.day, day, calendar) <= rest + 1 } ?? false
            out.append((day, goes ? out[out.count - 1].run + 1 : 1))
        }
    }
    private static func gap(_ a: Date, _ b: Date, _ calendar: Calendar) -> Int { calendar.days(from: a, to: b) }
}

/// What someone wants from each week. One at a time; it starts again with the week.
struct Goal: Codable, Equatable, Sendable {
    enum Measure: String, Codable, CaseIterable, Sendable { case days, time, distance }
    var measure = Measure.days
    /// Days, moving seconds, or metres.
    var amount = 3.0
    /// Distance is of one kind: a single ride would beat five runs.
    var kind: OutingKind?

    /// What this week has of it so far, in the same unit.
    func done(_ all: some Collection<Effort>, now: Date, calendar: Calendar) -> Double {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        let mine = all.during(week, calendar)
        switch measure {
        case .days: return Double(mine.days(calendar).count)
        case .time: return mine.reduce(0) { $0 + $1.moving }
        case .distance: return mine.filter { kind == nil || $0.kind == kind }.reduce(0) { $0 + $1.metres }
        }
    }
    func met(_ all: some Collection<Effort>, now: Date, calendar: Calendar) -> Bool { amount > 0 && done(all, now: now, calendar: calendar) >= amount }

    static let key = "goal"
    static func stored(_ data: Data?) -> Goal? { data.flatMap { try? JSONDecoder().decode(Goal.self, from: $0) } }
    var stored: Data? { try? JSONEncoder().encode(self) }
}

// MARK: Badges

/// What can be earned, in the order it is shown. One rule each, and only `onFire` asks anyone to hurry.
enum Badge: String, CaseIterable, Sendable, Identifiable {
    case firstTracks, oneMile, fiveK, tenK, onFire, tenOnWheels, highGround, hourOut, firstLight, lastLight, fivePlaces, backAgain, allFour, sevenDays, hundredMiles
    var id: String { rawValue }

    /// What it takes, in its own measure: miles, kilometres, feet, minutes, places, dates, sports or days. For `onFire` the
    /// slowest time that earns it over the time it took.
    var target: Double {
        switch self {
        case .firstTracks, .oneMile, .firstLight, .lastLight, .onFire: 1
        case .backAgain: 2
        case .allFour: Double(OutingKind.allCases.count)
        case .fiveK, .fivePlaces: 5
        case .sevenDays: 7
        case .tenK, .tenOnWheels: 10
        case .hourOut: 60
        case .hundredMiles: 100
        case .highGround: 1_000
        }
    }
}

/// How one badge stands: the outing that earned it and when, or how much of it there is so far.
struct Award: Equatable, Sendable, Identifiable {
    /// Where in the outing it was earned: what to look for in its recording.
    enum Moment: Equatable, Sendable { case finish, metres(Double), climb(Double), moving(Double), arrival, sun }
    struct Earned: Equatable, Sendable {
        var outing: UUID
        /// As at an even pace, so that a list needs no recording. `Run.date(of:)` knows the very minute.
        var date: Date
        var moment: Moment
        /// Where the outing was, for the sky over it. Nil when nobody knows.
        var at: Point?
        /// The clock there, for its day. Nil: the phone's.
        var zone: TimeZone?
    }
    var badge: Badge
    var earned: Earned?
    /// The most so far, in the badge's own measure: of one outing where one outing has to do it, else of them all.
    var amount = 0.0
    var id: String { badge.id }
}

extension Badge {
    /// Every badge in its order, with the first outing that earned it or how far it is. `sun`: how high the sun stands in
    /// degrees, at a moment and a place.
    static func awards(_ all: some Collection<Effort>, now: Date, calendar: Calendar, sun: (Date, Point) -> Double) -> [Award] {
        let today = calendar.startOfDay(for: now), out = all.filter { $0.counts && calendar.startOfDay(for: $0.start) <= today }.sorted { $0.start < $1.start }
        let runs = Dictionary(Streak.runs(out.days(calendar), calendar).map { ($0.day, $0.run) }) { a, _ in a }
        var won: [Badge: Award.Earned] = [:], most: [Badge: Double] = [:]
        var metres = 0.0, kinds: Set<OutingKind> = [], dates: [String: Set<Date>] = [:]
        for e in out {
            let day = e.day(calendar), before = metres
            metres += e.metres; kinds.insert(e.kind)
            if e.reached, !e.placeID.isEmpty { dates[e.placeID, default: []].insert(day) }
            for badge in allCases where won[badge] == nil {
                // As its summary says it: 4,996 m are 5.00 km there, and have to be here.
                func far(_ m: Double, _ u: Units, if done: Bool = true) -> Double { done ? (m / u.metres * 100).rounded() / 100 : 0 }
                let lit = badge == .firstLight || badge == .lastLight ? crossing(e, up: badge == .firstLight, sun) : nil
                let (amount, moment): (Double, Award.Moment) = switch badge {
                case .firstTracks: (e.metres > 0 ? 1 : 0, .finish)
                case .oneMile: (far(e.metres, .miles, if: e.kind == .walk || e.kind == .hike), .metres(Units.miles.metres))
                case .fiveK, .tenK: (far(e.metres, .kilometres, if: e.kind == .run), .metres(badge.target * Units.kilometres.metres))
                case .tenOnWheels: (far(e.metres, .miles, if: e.kind == .ride), .metres(badge.target * Units.miles.metres))
                case .onFire: fire(e)
                case .highGround: (Double(Units.miles.height(e.climb)), .climb(badge.target * 0.3048))
                case .hourOut: (e.moving.rounded() / 60, .moving(badge.target * 60))
                case .firstLight, .lastLight: (lit == nil ? 0 : 1, .sun)
                case .fivePlaces: (Double(dates.count), .arrival)
                case .backAgain: (Double(dates.values.map(\.count).max() ?? 0), .arrival)
                case .allFour: (Double(kinds.count), .finish)
                case .sevenDays: (Double(runs[day] ?? 0), .moving(Effort.least))
                case .hundredMiles: (far(metres, .miles), .metres(badge.target * Units.miles.metres - before))
                }
                if amount >= badge.target { won[badge] = .init(outing: e.id, date: lit ?? even(e, moment), moment: moment, at: e.at, zone: e.zone) }
                else { most[badge] = max(most[badge] ?? 0, amount) }
            }
        }
        // A streak that has ended is no part of the next one.
        most[.sevenDays] = Double(Streak(all, now: now, calendar: calendar).days)
        return allCases.map { Award(badge: $0, earned: won[$0], amount: won[$0] == nil ? most[$0] ?? 0 : $0.target) }
    }

    /// Five kilometres in under 25 minutes: 24:59 is the slowest that is, in the whole seconds people read.
    fileprivate static let fast = 1_499.0
    /// Its fastest five kilometres against that, and when they were done.
    private static func fire(_ e: Effort) -> (Double, Award.Moment) {
        guard e.kind == .run, let best = e.bests?[.km5] else { return (0, .finish) }
        return (fast / max(1, best.seconds.rounded()), .moving(best.end))
    }

    /// When that moment was, had the pace been even all the way.
    private static func even(_ e: Effort, _ moment: Award.Moment) -> Date {
        let part = switch moment { case .metres(let m): m / max(1, e.metres); case .climb(let m): m / max(1, e.climb); case .moving(let s): s / max(1, e.moving); case .finish, .arrival, .sun: 1.0 }
        return e.start + e.end.timeIntervalSince(e.start) * min(1, max(0, part))
    }
    /// When the sun came up, or went down, while an outing was under way: its upper edge, as in every table of sunrises.
    private static func crossing(_ e: Effort, up: Bool, _ sun: (Date, Point) -> Double) -> Date? {
        guard let p = e.at else { return nil }
        func risen(_ d: Date) -> Bool { sun(d, p) >= -0.833 }
        var a = e.start, was = risen(a)
        while a < e.end {
            var b = min(a + 600, e.end)
            let is_ = risen(b)
            if was != up, is_ == up {
                for _ in 0..<12 { let mid = a + b.timeIntervalSince(a) / 2; if risen(mid) == up { b = mid } else { a = mid } }
                return b
            }
            a = b; was = is_
        }
        return nil
    }
}

extension Collection where Element == Award {
    /// What is earned, the latest first.
    var latest: [Award] { enumerated().filter { $0.element.earned != nil }.sorted { ($0.element.earned!.date, $0.offset) > ($1.element.earned!.date, $1.offset) }.map(\.element) }
}

extension Run {
    /// The very minute a badge was earned, from the recording of its outing.
    func date(of e: Award.Earned) -> Date {
        func first(_ there: (Sample) -> Bool) -> Date { (samples.first(where: there) ?? samples.last).map { start + ($0.at ?? $0.t) } ?? e.date }
        return switch e.moment {
        case .finish: start + elapsed
        case .metres(let m): first { $0.d >= m - 0.01 }
        case .climb(let m): first { ($0.climb ?? 0) >= m - 0.01 }
        case .moving(let s): first { $0.t >= s - 0.01 }
        case .arrival: first { s in e.at.flatMap { at in s.point.map { $0.distance(to: at) <= Self.near } } ?? false }
        case .sun: e.date
        }
    }
}

// What was earned is worked out each time and never kept. Only what someone has been shown is, by name.
extension Badge {
    static let key = "badgesSeen"
    /// What an outing has just earned, until it was shown. The first time, whatever the others had earned counts as seen, so
    /// that years of outings are not announced at once.
    static func fresh(_ all: [Award], from outing: UUID, in store: UserDefaults = .standard) -> [Award] {
        let earned = all.filter { $0.earned != nil }, mine = earned.filter { $0.earned?.outing == outing }
        guard let seen = store.stringArray(forKey: key) else {
            store.set(earned.filter { $0.earned?.outing != outing }.map(\.id), forKey: key)
            return mine
        }
        return mine.filter { !seen.contains($0.id) }
    }
    static func seen(_ some: [Award], in store: UserDefaults = .standard) {
        store.set(Set(store.stringArray(forKey: key) ?? []).union(some.map(\.id)).sorted(), forKey: key)
    }
}

// MARK: Words

extension Badge {
    var name: String {
        switch self {
        case .firstTracks: tr("First tracks")
        case .oneMile: tr("One mile")
        case .fiveK: tr("Five K")
        case .tenK: tr("Ten K")
        case .onFire: tr("On fire")
        case .tenOnWheels: tr("Ten on wheels")
        case .highGround: tr("High ground")
        case .hourOut: tr("An hour out")
        case .firstLight: tr("First light")
        case .lastLight: tr("Last light")
        case .fivePlaces: tr("Five places")
        case .backAgain: tr("Back again")
        case .allFour: tr("All four")
        case .sevenDays: tr("Seven days")
        case .hundredMiles: tr("Hundred miles")
        }
    }
    /// How it is earned, and the same once it is.
    var rule: (todo: String, done: String) {
        switch self {
        case .firstTracks: (tr("Save your first recorded route."), tr("You saved your first route."))
        case .oneMile: (tr("Walk one mile in one outing."), tr("You walked one mile in one outing."))
        case .fiveK: (tr("Run five kilometres in one outing."), tr("You ran five kilometres in one outing."))
        case .tenK: (tr("Run ten kilometres in one outing."), tr("You ran ten kilometres in one outing."))
        case .onFire: (tr("Run five kilometers in under 25 minutes."), tr("You ran five kilometers in under 25 minutes."))
        case .tenOnWheels: (tr("Ride ten miles in one outing."), tr("You rode ten miles in one outing."))
        case .highGround: (tr("Climb 1,000 feet in one outing."), tr("You climbed 1,000 feet in one outing."))
        case .hourOut: (tr("Move for 60 minutes in one outing."), tr("You moved for 60 minutes in one outing."))
        case .firstLight: (tr("Be under way when the sun rises."), tr("You were under way when the sun rose."))
        case .lastLight: (tr("Be under way when the sun sets."), tr("You were under way when the sun set."))
        case .fivePlaces: (tr("Reach five different places."), tr("You reached five different places."))
        case .backAgain: (tr("Reach the same place on two dates."), tr("You reached the same place on two dates."))
        case .allFour: (tr("Record an outing in each sport."), tr("You recorded an outing in each sport."))
        case .sevenDays: (tr("Reach seven days on your Cursive streak."), tr("You reached seven days on your Cursive streak."))
        case .hundredMiles: (tr("Cover 100 miles across all outings."), tr("You covered 100 miles across all outings."))
        }
    }
    /// "3 of 5 places", "2.1 of 5 km", "Fastest so far: 26:40". Rounded down, so that what is not done never reads as if it were.
    /// Nil where it is done or not, with nothing in between.
    fileprivate func words(_ amount: Double) -> String? {
        if self == .onFire { return amount > 0 ? tr("Fastest so far: \(clock(Self.fast / amount))") : nil }
        let parts = switch self { case .oneMile, .tenOnWheels, .hundredMiles, .fiveK, .tenK: 10.0; default: 1.0 }
        let shown = (amount * parts + 1e-6).rounded(.down) / parts, all = Int(target)
        guard shown > 0 else { return nil }
        let far = shown.formatted(.number.precision(.fractionLength(0...1)))
        func of(_ unit: String) -> String { tr("\(far) of \(all.formatted()) \(unit)") }
        return switch self {
        case .firstTracks, .firstLight, .lastLight, .onFire: nil
        case .oneMile, .tenOnWheels, .hundredMiles: of(Units.miles.short)
        case .fiveK, .tenK: of(Units.kilometres.short)
        case .highGround: of(Units.miles.climb)
        case .hourOut: tr("\(far) of \(all) min")
        case .fivePlaces: tr("\(far) of \(all) places")
        case .backAgain: tr("\(far) of \(all) dates")
        case .allFour: tr("\(far) of \(all) sports")
        case .sevenDays: tr("\(far) of \(all) days")
        }
    }
}

extension Award {
    /// How far it is, once something is done for it.
    var progress: String? { earned == nil ? badge.words(amount) : nil }
}
