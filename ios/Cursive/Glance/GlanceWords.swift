import Foundation

// What stands on the widgets, in the language the app was told (`Tongue.use`).

extension Glances {
    /// The language of the note. A widget added before the app was ever opened has none: then it is the phone's own.
    static func speak(_ note: Snapshot?) {
        Tongue.use(note.map(\.language).flatMap { Tongue.all.contains($0) ? $0 : nil }
            ?? Bundle.preferredLocalizations(from: Tongue.all, forPreferences: Locale.preferredLanguages).first ?? "en")
    }

    /// Whether Manrope and Inter have the letters of the language. The two files in the app hold those of Western Europe: a word
    /// in Polish, Turkish or Russian would take single letters from another face, so these are set in the system's own.
    static var ours: Bool { Tongue.latin && !beyond.contains(String(Tongue.code.prefix(2))) }
    static let beyond: Set<String> = ["bg", "cs", "el", "hr", "hu", "kk", "lt", "pl", "ro", "ru", "sk", "sl", "tr", "uk", "vi"]

    // MARK: Times and days

    /// A time as a face sets it: "6:42" large, "AM" small beside it. In Chinese and Korean the half of the day comes first.
    struct Time: Equatable, Sendable {
        var digits: String, half: String?, first = false
        var said: String { guard let half else { return digits }; return first ? "\(half) \(digits)" : "\(digits) \(half)" }
    }
    static func time(_ date: Date, _ zone: TimeZone) -> Time {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: Tongue.locale); style.timeZone = zone
        let said = style.attributedStyle.format(date)
        var out = Time(digits: "", half: nil)
        for run in said.runs {
            let words = String(said[run.range].characters)
            if run.dateField == .amPM { out.half = words.trimmingCharacters(in: .whitespaces); out.first = out.digits.allSatisfy(\.isWhitespace) } else { out.digits += words }
        }
        out.digits = out.digits.trimmingCharacters(in: .whitespaces)
        return out
    }

    enum Width: Sendable { case short, wide }
    /// "Sat" or "Saturday", and from a week ahead "Sat 9" or "Saturday, Jan 9", since ten days hold two Saturdays.
    static func weekday(_ date: Date, from now: Date, _ zone: TimeZone, _ width: Width) -> String {
        var style = Date.FormatStyle(locale: Tongue.locale).weekday(width == .wide ? .wide : .abbreviated); style.timeZone = zone
        if distance(date, from: now, zone) == .far { style = width == .wide ? style.month(.abbreviated).day() : style.day() }
        return style.format(date)
    }
    /// "S", "Sa", "Sat" or "Saturday": a day in a row of them.
    static func name(_ day: Day, _ symbol: Date.FormatStyle.Symbol.Weekday) -> String {
        var style = Date.FormatStyle(locale: Tongue.locale).weekday(symbol); style.timeZone = .gmt
        return style.format(day.date(.gmt) + 43_200)
    }
    /// Days in columns, all of them one way: "Fri" where there is room for it, "Fr", or "F". The first way that is short enough
    /// for all: in Portugal the third letter comes after "segunda", in Arabic two letters cannot name a day, and a sign of
    /// Chinese is as wide as two letters.
    static func names(_ days: [Day], _ symbol: Date.FormatStyle.Symbol.Weekday) -> [String] {
        func all(_ s: Date.FormatStyle.Symbol.Weekday) -> [String] { days.map { name($0, s).trimmingCharacters(in: ["."]) } }
        func most(_ names: [String]) -> Int { names.map { $0.count + $0.unicodeScalars.count { $0.value > 0x2E7F } }.max() ?? 0 }
        if symbol == .narrow { return all(.narrow) }
        let short = all(.short), full = all(.abbreviated)
        if symbol == .abbreviated, most(full) < 7 || most(short) > 3 { return full }
        return most(short) < 4 ? short : all(.narrow)
    }
    /// "Saturday, January 2", to be heard.
    static func date(_ day: Day) -> String {
        var style = Date.FormatStyle(locale: Tongue.locale).weekday(.wide).month(.wide).day(); style.timeZone = .gmt
        return style.format(day.date(.gmt) + 43_200)
    }
    static func month(_ day: Day) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.locale = Tongue.locale
        return calendar.shortStandaloneMonthSymbols[day.number / 100 % 100 - 1].trimmingCharacters(in: ["."])
    }

    // MARK: Counts

    /// The app's own name for the number. Not "days in a row": up to two days off keep a streak, and the marks beside it show them.
    static var streak: String { tr("Day streak") }
    static func days(_ days: Int) -> String { days == 1 ? tr("1 day") : tr("\(days) days") }
    /// The words that go with a number standing large on its own: "12 days" without the 12. Arabic and Hebrew write none, one
    /// and two as words: of "one day" the day stays, of "no days" the days.
    static func beside(_ number: Int, _ said: String) -> String {
        for digits in [number.formatted(), "\(number)"] where said.contains(digits) {
            return said.replacing(digits, with: "", maxReplacements: 1).trimmingCharacters(in: .whitespaces)
        }
        let words = said.split(separator: " ")
        guard words.count > 1 else { return said }
        return number == 1 ? String(words[0]) : words.dropFirst().joined(separator: " ")
    }
    static func status(_ week: Week) -> String { week.row == 0 ? tr("Start with a walk") : week.today ? tr("Today included") : tr("Today still open") }
    static func goal(_ week: Week) -> String? { week.goal.map { tr("\(week.out.formatted()) of \($0) days") } }

    /// Sentences for the ear, one after the other.
    static func said(_ parts: [String?]) -> String { parts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ". ") }
}

extension Glances.Sky {
    /// Its sign, and what it is in a few words.
    var sign: String {
        switch self {
        case .fog: "cloud.fog.fill"
        case .colour: "sunrise.fill"
        case .clear: "sun.max.fill"
        case .cloud: "cloud.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "snowflake"
        case .storm: "cloud.bolt.fill"
        }
    }
    var words: String {
        switch self {
        case .fog: tr("Fog likely below")
        case .colour: tr("Colorful sky possible")
        case .clear: tr("Clear sky")
        case .cloud: tr("Cloudy")
        case .rain: tr("Rain")
        case .snow: tr("Snow")
        case .storm: tr("Thunderstorm")
        }
    }
}

/// How a place can be called: its name, or a short form of it, or at least where it is. Where none of them fits it is left out:
/// a name cut off could be another place's.
protocol GlanceNamed { var place: String { get }; var short: String? { get }; var area: String? { get } }
extension GlanceNamed { var names: [[String]] { [[place, short], [area]].map { $0.compactMap(\.self).filter { !$0.isEmpty } } } }
extension Glances.Morning: GlanceNamed {}
extension Glances.Plan: GlanceNamed {}

extension Glances.Plan {
    /// "Light 6:42 AM", or when somebody only wants to be there by day "Arrive 2:00 PM". On the clock of the place.
    var lightLine: String { let t = Glances.time(light, Glances.zone(zone)).said; return lit ? tr("Light \(t)") : tr("Arrive") + " " + t }
    /// "Leave", with its day when that is not today: "Leave · Saturday". Nobody knows the drive: what it is for, "Sunrise · Saturday".
    func heading(at now: Date, _ width: Glances.Width) -> String {
        let word = leave != nil ? tr("Leave") : lit ? Tongue.known(name == "Clouds below, best chance" ? "Clouds below" : name) : tr("Arrive")
        return [word, day(at: now, width)].compactMap(\.self).joined(separator: " · ")
    }
    /// The day of the time that stands large. Nil: today.
    func day(at now: Date, _ width: Glances.Width) -> String? {
        let zone = leave == nil ? Glances.zone(zone) : .current, date = leave ?? light
        return Glances.distance(date, from: now, zone) == .today ? nil : Glances.weekday(date, from: now, zone, width)
    }
    /// The time that stands large.
    var time: Glances.Time { leave.map { Glances.time($0, .current) } ?? Glances.time(light, Glances.zone(zone)) }
    var company: String? { others > 0 ? tr("\(others) coming") : nil }
}

// MARK: Without facts

extension Glances {
    /// The widgets, by what they are about.
    enum Kind: String, CaseIterable, Sendable {
        case morning, week, plan, log, start
        /// What it is called where widgets are chosen, and what it shows.
        var name: String {
            switch self {
            case .morning: tr("Best morning")
            case .week: tr("This week")
            case .plan: tr("Next plan")
            case .log: tr("Training log")
            case .start: tr("Start a workout")
            }
        }
        var about: String {
            switch self {
            case .morning: tr("When and where the light will be best.")
            case .week: tr("Your day streak and this week.")
            case .plan: tr("Where you go next, and when to leave.")
            case .log: tr("Every day outside. The longer, the darker.")
            case .start: tr("Start a run, walk, hike or ride.")
            }
        }
    }
    /// The two lines of a face without facts. `blue`: the second is where a tap leads. `small`: on the Lock Screen.
    static func blank(_ kind: Kind, _ why: Blank, small: Bool = false) -> (title: String, line: String, blue: Bool) {
        switch why {
        case .none: return (tr("No plans yet"), tr("Find a place"), true)
        case .again: return (tr("Check again"), tr("Looking for clear skies"), false)
        case .closed, .first:
            let line = switch kind {
            case .morning: small ? tr("Find a morning") : tr("to find your first morning")
            case .week, .log: small ? tr("Start your week") : tr("to start your week")
            case .plan: small ? tr("Plan an outing") : tr("to plan an outing")
            case .start: tr("Start a workout")
            }
            return (tr("Open Cursive"), line, false)
        }
    }
}
