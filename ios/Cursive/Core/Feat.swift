import CryptoKit
import Foundation

/// Something a person did, as friends may see it: an outing, a personal record, a badge, days in a row, a week.
///
/// There is a field for each thing that may be shown, and none for a position, a way, a start, a heart rate or the hour, so none
/// of them can slip in. It holds facts and no sentence: the phone that shows it says them in its own language and units. What came
/// out of Apple Health never becomes one (`Outing.feat`).
struct Feat: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable { case outing, record, badge, streak, week }
    /// What a record is the best of.
    enum Record: String, Codable, CaseIterable, Sendable {
        /// The fewest `seconds` for so many `metres`, for so much `climb`, or to `place`.
        case fastest, climb, place
        /// The most `metres`, `seconds` or `climb` in one outing.
        case farthest, longest, highest
    }
    var kind: Kind
    var sport: OutingKind?
    /// Whole metres and moving seconds.
    var metres: Int?, seconds: Int?, climb: Int?
    /// The name of the public place it was planned to.
    var place: String?
    /// A `Badge` by its name.
    var badge: String?
    var record: Record?
    /// Days in a row, or the outings of a week.
    var count: Int?
    /// The date it was done, as it was there: "2026-12-29". Of a week the first day.
    var day: String
    /// A short sentence of one's own.
    var words: String?
    /// What it is about, so that nobody shows the same thing twice. It stays on this phone: only `mark` leaves it.
    var key = ""

    private enum CodingKeys: String, CodingKey { case kind, sport, metres, seconds, climb, place, badge, record, count, day, words }

    /// As much as the server takes of a sentence, counted as it counts.
    static let sentence = 140

    init(_ kind: Kind, key: String, day: String, sport: OutingKind? = nil, metres: Double? = nil, seconds: Double? = nil, climb: Double? = nil, place: String? = nil,
         badge: Badge? = nil, record: Record? = nil, count: Int? = nil) {
        // Nothing measured is nothing said: never a nought.
        func whole(_ x: Double?) -> Int? { x.flatMap { $0.isFinite && $0 >= 0.5 ? Int($0.rounded()) : nil } }
        self.kind = kind; self.key = key; self.day = day; self.sport = sport
        self.metres = whole(metres); self.seconds = whole(seconds); self.climb = whole(climb)
        self.place = place; self.badge = badge?.rawValue; self.record = record; self.count = count
    }

    /// The date of a moment on the clock of where it was.
    static func day(_ date: Date, _ zone: TimeZone?) -> String { date.formatted(Date.ISO8601FormatStyle(timeZone: zone ?? .current).year().month().day()) }
    /// That date on this phone's calendar, at noon: no change of clocks moves it to another day.
    var date: Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// The number it has on the server, always the same for one thing of one account. It cannot be read backwards.
    func mark(of account: UUID) -> UUID {
        var b = Array(SHA256.hash(data: Data("\(account.uuidString) \(key)".utf8)).prefix(16))
        b[6] = b[6] & 0x0F | 0x80; b[8] = b[8] & 0x3F | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}

// MARK: Making one

extension Feat {
    /// Days in a row, today or up to the last day out. Two are a streak.
    static func streak(_ all: [Effort], now: Date, calendar: Calendar) -> Feat? {
        let s = Streak(all, now: now, calendar: calendar)
        guard s.days > 1, let last = all.filter(\.counts).map({ $0.day(calendar) }).filter({ $0 <= now }).max() else { return nil }
        let day = day(last, calendar.timeZone)
        return Feat(.streak, key: "streak \(s.days) \(day)", day: day, count: s.days)
    }
    /// The week that `time` is in: how often, how long and how far.
    static func week(of time: Date, _ all: [Effort], calendar: Calendar) -> Feat? {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: time) else { return nil }
        let mine = all.filter(\.counts).during(week, calendar)
        guard !mine.isEmpty else { return nil }
        let day = day(week.start, calendar.timeZone)
        return Feat(.week, key: "week \(day)", day: day, metres: mine.reduce(0) { $0 + $1.metres }, seconds: mine.reduce(0) { $0 + $1.moving }, count: mine.count)
    }
    /// A badge, once it is earned.
    static func badge(_ a: Award) -> Feat? {
        a.earned.map { Feat(.badge, key: "badge \(a.badge.rawValue)", day: day($0.date, $0.zone), badge: a.badge) }
    }
}

// MARK: What of it is shown

extension Feat {
    /// What somebody can leave out before they show it.
    enum Part: String, CaseIterable, Identifiable, Sendable { case place, distance, time, climb; var id: Self { self } }
    /// The parts it has that can go without taking its sense with them.
    var parts: [Part] {
        switch kind {
        case .outing: [place == nil ? nil : .place, metres == nil ? nil : .distance, seconds == nil ? nil : .time, climb == nil ? nil : .climb].compactMap { $0 }
        case .week: [metres == nil ? nil : .distance, seconds == nil ? nil : .time].compactMap { $0 }
        case .record, .badge, .streak: []
        }
    }
    /// Without some of its parts. An outing keeps how far or how long it was: with neither it says nothing.
    func without(_ hidden: Set<Part>) -> Feat {
        var f = self
        for p in hidden where parts.contains(p) {
            switch p { case .place: f.place = nil; case .distance: f.metres = nil; case .time: f.seconds = nil; case .climb: f.climb = nil }
        }
        if kind == .outing, f.metres == nil, f.seconds == nil { f.metres = metres; if metres == nil { f.seconds = seconds } }
        return f
    }
    /// Whether this version can say it: a newer one may know badges and records that this one does not.
    var known: Bool {
        guard date != nil else { return false }
        return switch kind {
        case .outing: sport != nil && (metres ?? seconds) != nil
        case .record: sport != nil && record != nil && (metres ?? seconds ?? climb) != nil && (record != .place || place != nil)
        case .badge: badge.flatMap(Badge.init(rawValue:)) != nil
        case .streak, .week: (count ?? 0) > 0
        }
    }
}
