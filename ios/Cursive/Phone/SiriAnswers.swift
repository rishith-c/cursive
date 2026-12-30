import Foundation

/// What Siri says to a question, made only of what is on this phone, and the card that comes with it.
struct SiriAnswer: Equatable, Sendable {
    /// For the ear, in English where the phone has no voice for the language of the app.
    var said: String
    /// On the card: what it is about, one large number and a line under it.
    var title: String, number: String, under = ""

    /// "This week: 3 outings, 2 hours 10 minutes, and 8.4 miles." What is too short for the goal is not counted here either.
    static func week(_ all: [Effort], now: Date, calendar: Calendar, units: Units) -> Self {
        let out = all.week(of: now, calendar).flatMap(\.efforts), title = tr("This week")
        guard !out.isEmpty else { return Self(said: Tongue.aloud { tr("No outings this week") }, title: title, number: "0", under: tr("No outings this week")) }
        let time = whole(out.map(\.moving).reduce(0, +)), metres = out.map(\.metres).reduce(0, +)
        // Indoors, or without GPS, there is no distance to tell.
        let far = metres < 10 ? nil : Step.Length.distance(metres)
        func many() -> String { out.count == 1 ? tr("1 outing") : tr("\(out.count) outings") }
        return Self(said: Tongue.aloud { tr("This week") + ": " + [many(), time.spoken(units), far?.spoken(units)].compactMap(\.self).listed + "." },
                    title: title, number: (far ?? time).written(units), under: [many(), far == nil ? nil : time.written(units)].compactMap(\.self).joined(separator: " · "))
    }

    /// "Day streak: 5 days." On its last day it says so.
    static func streak(_ s: Streak, now: Date, calendar: Calendar) -> Self {
        let title = tr("Day streak")
        guard s.days > 0 else { return Self(said: Tongue.aloud { tr("No streak yet. An outing starts one.") }, title: title, number: "0", under: tr("No streak yet. An outing starts one.")) }
        let last = !s.today && s.until.map { calendar.isDate($0, inSameDayAs: now) } == true
        func more() -> String? { last ? tr("Go out today to keep it.") : nil }
        return Self(said: Tongue.aloud { [tr("Day streak") + ": " + (s.days == 1 ? tr("1 day") : tr("\(s.days) days")) + ".", more()].compactMap(\.self).joined(separator: " ") },
                    title: title, number: "\(s.days)", under: more() ?? (s.best > s.days ? tr("Best \(s.best)") : Streak.rule))
    }

    /// "Tomorrow, 7:22 AM. Mission Peak. Clear sky."
    static func morning(_ best: Mornings.Best, now: Date) -> Self {
        let m = best.morning
        func when() -> String { BestMornings.when(m.date, now: now, zone: best.zone) }
        func why() -> String { best.poor && m.sight == .none ? tr("Least cloudy") : m.short }
        func end(_ s: String) -> String { s.last?.isPunctuation == true ? s : s + "." }
        return Self(said: Tongue.aloud { [end(when()), end(m.gem.name), end(why())].joined(separator: " ") }, title: tr("Best mornings"), number: when(), under: [m.gem.name, why()].joined(separator: " · "))
    }

    /// "Workout complete. 3.1 miles and 28 minutes." After Finish was said.
    static func finished(_ run: Run, units: Units) -> Self {
        let time = run.seconds < 120 ? Step.Length.time(max(1, run.seconds.rounded())) : whole(run.seconds), far = run.metres < 10 ? nil : Step.Length.distance(run.metres)
        return Self(said: Tongue.aloud { tr("Workout complete") + ". " + [far?.spoken(units), time.spoken(units)].compactMap(\.self).listed + "." },
                    title: tr("Workout complete"), number: (far ?? time).written(units), under: far == nil ? "" : time.written(units))
    }

    /// Whole minutes: nobody asks Siri for the seconds of a week.
    private static func whole(_ seconds: Double) -> Step.Length { .time(max(60, (seconds / 60).rounded() * 60)) }
}

/// "Take me on a 3 mile run": the lengths Siri knows by name. Everybody can say either kind; `own` are those of the units chosen.
extension RunLength {
    private var size: (many: Double, of: Units) {
        switch self {
        case .mile1: (1, .miles); case .miles2: (2, .miles); case .miles3: (3, .miles); case .miles5: (5, .miles); case .miles10: (10, .miles)
        case .km1: (1, .kilometres); case .km2: (2, .kilometres); case .km3: (3, .kilometres); case .km5: (5, .kilometres); case .km10: (10, .kilometres)
        }
    }
    var metres: Double { size.many * size.of.metres }
    var workout: Workout { Workout(kind: .run, aim: .distance(metres)) }
    static func own(_ units: Units) -> [RunLength] { allCases.filter { $0.size.of == units } }
    /// As Siri hears it: "3 mile run".
    var name: String {
        switch self {
        case .mile1: tr("1 mile run"); case .miles2: tr("2 mile run"); case .miles3: tr("3 mile run"); case .miles5: tr("5 mile run"); case .miles10: tr("10 mile run")
        case .km1: tr("1 km run"); case .km2: tr("2 km run"); case .km3: tr("3 km run"); case .km5: tr("5 km run"); case .km10: tr("10 km run")
        }
    }
}

extension Workout {
    /// The sport of last time, for whoever says none.
    static func again(_ store: UserDefaults = .standard) -> Workout { Workout(kind: store.string(forKey: "sport").flatMap(OutingKind.init) ?? .run) }
}
