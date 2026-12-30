import Foundation

// What a widget says at a moment, and the moments at which that changes. All of it follows from the note and the clock: iOS
// draws the coming hours ahead, and the app may not run in between.

extension Glances {
    /// What stands there instead of facts.
    enum Blank: String, Equatable, Sendable {
        /// Not paid for.
        case closed
        /// The app has not said anything yet.
        case first
        /// It is known that there is no plan.
        case none
        /// It is known that no good morning is coming, or what is known is too old.
        case again
    }

    // MARK: Best morning

    enum MorningFace: Equatable, Sendable {
        case blank(Blank)
        /// `now`: its light is there. `ahead`: the ten days from the next one still to come.
        case one(Morning, now: Bool, ahead: [Look])
    }
    /// One day of the outlook. Nil: no forecast.
    struct Look: Equatable, Sendable { var day: Day, sky: Sky? }

    /// How long a morning goes on after its light has come, and how long a forecast is worth showing.
    static let lasts: TimeInterval = 30 * 60, worth: TimeInterval = 3 * 86_400
    static let ahead = 10

    static func morning(_ note: Snapshot?, at now: Date) -> MorningFace {
        guard let note else { return .blank(.first) }
        guard note.member else { return .blank(.closed) }
        guard let sky = note.mornings else { return .blank(.first) }
        // The best of what is still to come. One whose light came while the forecast was worth showing stays until it is over: "Now".
        guard let pick = sky.best.first(where: { now < $0.light + lasts }), min(now, pick.light) < sky.at + worth else { return .blank(.again) }
        return .one(pick, now: pick.light <= now, ahead: outlook(sky, from: Day(pick.light, zone(pick.zone)), zone(pick.zone), now))
    }
    private static func outlook(_ sky: Mornings, from pick: Day, _ zone: TimeZone, _ now: Date) -> [Look] {
        let today = Day(now, zone), known = Dictionary(sky.each.map { ($0.day, $0) }) { a, _ in a }
        // Today is left out once its light has gone. Looked at later in the day, the forecast does not even have it.
        let first = min(pick, known[today].map { now < $0.light + lasts } ?? false ? today : today.moved(1))
        return (0..<ahead).map { let day = first.moved($0); return Look(day: day, sky: known[day]?.sky) }
    }

    // MARK: Next plan

    enum PlanFace: Equatable, Sendable {
        case blank(Blank)
        case one(Plan, Phase)
        /// `leave`: it is time to go. `light`: it is there.
        enum Phase: String, Sendable { case ahead, leave, light }
    }
    static func plan(_ note: Snapshot?, at now: Date) -> PlanFace {
        guard let note else { return .blank(.first) }
        guard note.member else { return .blank(.closed) }
        guard let plan = note.plans.filter({ now < $0.light + lasts }).min(by: { $0.light < $1.light }) else { return .blank(.none) }
        return .one(plan, now >= plan.light ? .light : plan.leave.map { now >= $0 } ?? false ? .leave : .ahead)
    }

    // MARK: The week, the days in a row and the log

    enum WeekFace: Equatable, Sendable { case blank(Blank), one(Week) }
    /// The days as they stand on one of them.
    struct Week: Equatable, Sendable {
        struct Spot: Equatable, Sendable { var day: Day, step: Int, today: Bool, ahead: Bool; var out: Bool { step > 0 } }
        /// Days out in a row, and whether today is one of them.
        var row: Int, today: Bool
        var goal: Int?
        /// This week, from the first weekday.
        var week: [Spot]
        /// The last weeks, this one at the end, each with its seven days.
        var log: [[Spot]]
        var out: Int { week.count(where: \.out) }
        var met: Bool { goal.map { out >= $0 } ?? false }
    }
    /// Weeks kept in the note.
    static let weeks = 26

    static func week(_ note: Snapshot?, at now: Date, zone: TimeZone = .current, first: Int = Calendar.current.firstWeekday) -> WeekFace {
        guard let note else { return .blank(.first) }
        guard note.member else { return .blank(.closed) }
        let today = Day(now, zone), start = today.week(from: first)
        func seven(_ from: Day) -> [Week.Spot] {
            (0..<7).map { let day = from.moved($0); return Week.Spot(day: day, step: note.days.step(day), today: day == today, ahead: day > today) }
        }
        // One made on the far side of the world can carry tomorrow's date, and keeps today as well.
        return .one(Week(row: note.days.row(on: today), today: note.days.step(today) > 0 || note.days.last.map { $0 >= today } ?? false, goal: note.days.goal,
                         week: seven(start), log: (0..<weeks).map { seven(start.moved(-7 * (weeks - 1 - $0))) }))
    }

    // MARK: The moments

    /// The moments from `now` at which a face changes, `now` first. `most`: iOS keeps every one of them as a picture.
    static func moments<Face: Equatable>(from now: Date, _ some: [Date], most: Int = 12, _ face: (Date) -> Face) -> [Date] {
        var out = [now], last = face(now)
        for t in Set(some).sorted() where t > now {
            let next = face(t)
            if next != last { out.append(t); last = next }
            if out.count == most { break }
        }
        return out
    }
    static func mornings(_ note: Snapshot?, from now: Date) -> [Date] {
        guard let sky = note?.mornings else { return [now] }
        let turns = sky.best.flatMap { [$0.light, $0.light + lasts] } + [sky.at + worth] + midnights(now, 4, sky.best.first.map { zone($0.zone) } ?? .current)
        return moments(from: now, turns, most: 8) { morning(note, at: $0) }
    }
    static func plans(_ note: Snapshot?, from now: Date) -> [Date] {
        let turns = (note?.plans ?? []).flatMap { [$0.leave, $0.light, $0.light + lasts].compactMap(\.self) }
        // Its day is said only while it is not today: at midnight the words change, and not the face.
        return moments(from: now, turns + midnights(now, 14, .current), most: 8) { t in
            let face = plan(note, at: t)
            guard case .one(let p, _) = face else { return Turn(face: face, day: .today) }
            return Turn(face: face, day: distance(p.leave ?? p.light, from: t, p.leave == nil ? zone(p.zone) : .current))
        }
    }
    private struct Turn: Equatable { var face: PlanFace, day: Distance }
    /// Within a week a weekday says which day it is. Past that it needs its date.
    enum Distance: Equatable, Sendable { case today, week, far }
    static func distance(_ date: Date, from now: Date, _ zone: TimeZone) -> Distance {
        switch Day(now, zone).days(to: Day(date, zone)) { case ...0: .today; case 1..<7: .week; default: .far }
    }
    /// Every midnight for a week: the ring round today moves on, and a run of days can end.
    static func weeks(_ note: Snapshot?, from now: Date, zone: TimeZone = .current) -> [Date] {
        note?.member == true ? [now] + midnights(now, 7, zone) : [now]
    }
    static func midnights(_ now: Date, _ count: Int, _ zone: TimeZone) -> [Date] { (1...count).map { Day(now, zone).moved($0).date(zone) } }
}

extension Glances.Days {
    /// How dark a day is: 0 without an outing.
    func step(_ day: Glances.Day) -> Int {
        let n = first.days(to: day)
        guard n >= 0, n < steps.utf8.count else { return 0 }
        return min(5, max(0, Int(steps.utf8[steps.utf8.index(steps.utf8.startIndex, offsetBy: n)]) - 48))
    }
    /// Days in a row on that day: none once it has ended.
    func row(on day: Glances.Day) -> Int { until.map { day <= $0 } ?? false ? row : 0 }
}
