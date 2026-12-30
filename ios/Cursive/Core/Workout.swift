import Foundation

// Workouts that start from anywhere: what someone sets out to do, and what to tell them on the way. No UI and no Apple
// sensor types, so it runs on a Mac.

/// What someone sets out to do with no place chosen.
struct Workout: Codable, Sendable, Equatable {
    /// Metres, seconds, or steps one after another.
    enum Aim: Codable, Sendable, Equatable { case open, distance(Double), time(Double), steps([Step]) }
    var kind: OutingKind
    var aim = Aim.open
    /// A ready-made workout's name.
    var name: String? = nil
    /// A way that starts and ends here.
    var loop: Route? = nil

    /// The steps of the aim, or none.
    var steps: [Step] { if case .steps(let all) = aim { all } else { [] } }
    /// Metres this asks for in all: the loop's own length, the distance, or the sum of the steps when every one is a
    /// distance. Nil otherwise.
    var metres: Double? {
        if let loop { return loop.metres }
        if case .distance(let m) = whole { return m }
        return nil
    }
    /// Seconds this asks for in all: the time, or the sum of the steps when every one is timed. Nil otherwise.
    var seconds: Double? { if case .time(let s) = whole { s } else { nil } }

    /// What it asks for in one measure: what it is called by, and what is said at its end. On a loop a distance is the loop's
    /// own, whatever was asked for. Nil when open, and when some steps are timed and others are a distance.
    var whole: Step.Length? {
        let parts = steps.map(\.length).filter(\.counts), sum = parts.reduce(0) { $0 + $1.value }
        let all: Step.Length? = switch aim {
        case .time(let s): .time(s)
        case .distance(let m): .distance(loop?.metres ?? m)
        case .steps where !parts.isEmpty: parts.allSatisfy(\.timed) ? .time(sum) : parts.contains(where: \.timed) ? nil : .distance(sum)
        case .open, .steps: loop.map { .distance($0.metres) }
        }
        return all?.counts == true ? all : nil
    }
}

/// One part of a workout: how hard, and for how long or how far.
struct Step: Codable, Sendable, Equatable {
    enum Effort: String, Codable, CaseIterable, Sendable { case warmUp, hard, steady, easy, coolDown }
    /// Seconds or metres.
    enum Length: Codable, Sendable, Equatable { case time(Double), distance(Double) }
    var effort: Effort, length: Length
    /// "Run and walk" swaps the activity itself: then the words say Run or Walk instead of Fast or Easy.
    var kind: OutingKind? = nil
}

extension Step.Length {
    var value: Double { switch self { case .time(let v), .distance(let v): v } }
    var timed: Bool { if case .time = self { true } else { false } }
    /// A length of nothing is none: such a step is passed over in silence, and can never go round for ever.
    var counts: Bool { value > 0 && value < .infinity }
    var half: Self { switch self { case .time(let s): .time(s / 2); case .distance(let m): .distance(m / 2) } }
}

extension Workout {
    /// Warm up, then hard and easy so many times, then cool down. The last hard one is followed by the cool-down, when there
    /// is one, and not by an easy one before it.
    static func rounds(_ kind: OutingKind, name: String, times: Int, hard: Step, easy: Step, warmUp: Step.Length?, coolDown: Step.Length?) -> Workout {
        var steps = Array(repeating: [hard, easy], count: max(0, times)).flatMap { $0 }
        if let coolDown, coolDown.counts { steps = steps.dropLast() + [Step(effort: .coolDown, length: coolDown)] }
        if let warmUp, warmUp.counts { steps.insert(Step(effort: .warmUp, length: warmUp), at: 0) }
        return Workout(kind: kind, aim: .steps(steps), name: name)
    }
}

/// What has just happened in a workout, said once.
enum Cue: Codable, Sendable, Equatable {
    /// This step begins; the first one too, at the first update.
    case step(Step, index: Int, count: Int)
    /// Three seconds are left of a timed step.
    case soon
    /// The n-th whole mile or kilometre is behind: how long it took, and the moving seconds so far.
    case unit(Int, seconds: Double, total: Double)
    /// Half of a distance or a time. Not for steps, nor for less than 10 minutes or 1.5 km.
    case half
    /// The aim is reached, or the last step ended.
    case done
}

/// Follows a workout: told the moving seconds and the metres at every tick, it says what has just happened. Two ticks can be
/// a minute or more apart (the app was asleep, or a pause ended). In between the pace is taken to be even, so each step and
/// each mile is placed where it was reached, never where the late tick landed.
struct Coach: Codable, Sendable, Equatable {
    private struct Mark: Codable, Sendable, Equatable { var seconds = 0.0, metres = 0.0 }

    private let steps: [Step]
    private let aim: Step.Length?         // without steps: the distance or the time to reach; nil when open
    private var unit: Double              // metres in a mile or a kilometre
    private var last = Mark()             // the tick before
    private var from = Mark()             // where the step under way began
    private var at: Int                   // the step under way; past the last one when there is none
    private var begun = false             // the first step was said
    private var warned = false            // the last three seconds of this step were said
    private var behind = 0                // whole miles or kilometres said
    private var since = 0.0               // moving seconds at the last of them
    private var grew = 0.0                // moving seconds when the metres last grew
    private var halved = false            // half way is behind
    /// The aim is reached, or the last step ended. Whoever goes on is still told the miles.
    private(set) var done = false

    init(_ workout: Workout, units: Units) {
        steps = workout.steps; unit = units.metres
        at = steps.firstIndex { $0.length.counts } ?? steps.count
        aim = at < steps.count ? nil : workout.whole
    }

    /// Goes on in miles or in kilometres. What is behind counts as said. `seconds`: the moving seconds at so many metres.
    mutating func count(in units: Units, seconds: (Double) -> Double) {
        guard units.metres != unit else { return }
        unit = units.metres
        behind = Int((last.metres + 1e-6) / unit)
        since = behind > 0 ? seconds(Double(behind) * unit) : 0
    }

    /// Everything since the last tick, in the order it happened. Seconds are moving seconds: a pause is not in them.
    mutating func update(seconds: Double, metres: Double) -> [Cue] {
        guard seconds.isFinite, metres.isFinite else { return [] }
        // When someone stands still long enough the recorder pauses by itself, and takes back the seconds they stood. A step
        // that began in those seconds then begins where the clock stands now, and nothing already said is said again.
        let wentBack = seconds < last.seconds
        let was = Mark(seconds: min(last.seconds, seconds), metres: min(last.metres, metres))
        from.seconds = min(from.seconds, seconds); grew = min(grew, seconds)
        last = Mark(seconds: seconds, metres: metres)

        var cues: [Cue] = []
        if !begun, let now { cues.append(.step(now.step, index: now.index, count: now.count)) }
        begun = true

        /// How much of the way since the last tick was gone when this was reached, 0 to 1. Nil while it is still ahead.
        func reached(_ goal: Step.Length?) -> Double? {
            guard let goal else { return nil }
            let (a, b) = goal.timed ? (was.seconds, seconds) : (was.metres, metres)
            // A hair short of it is there: a sum of tenths is never exact.
            guard b >= goal.value - 1e-6 else { return nil }
            return b > a ? min(1, max(0, (goal.value - a) / (b - a))) : 1
        }
        while let part = [reached(mile), reached(half), reached(end)].compactMap({ $0 }).min() {
            let here = Mark(seconds: was.seconds + (seconds - was.seconds) * part, metres: was.metres + (metres - was.metres) * part)
            // Of what falls on one moment, the mile behind comes first, then half way, then what begins or ends there.
            func due(_ goal: Step.Length?) -> Bool { reached(goal).map { $0 <= part + 1e-9 } ?? false }
            if due(mile) {
                behind += 1
                // Without GPS the metres stand still, then come all at once: more than anyone covers in a second. They were
                // covered in all that time, or the second mile in a tunnel would be told as "0 seconds". The few metres
                // after a wait at a crossing were not: the wait came before them. But when the clock went back, the wait is
                // off it already, and all the time since then was spent on the way.
                let atOnce = wentBack || metres - was.metres > 40
                let passed = atOnce ? grew + (seconds - grew) * part : here.seconds
                cues.append(.unit(behind, seconds: passed - since, total: passed))
                since = passed
            } else if due(half) {
                halved = true
                // After a long silence the end can be behind as well, and then half way is no news.
                if reached(end) == nil { cues.append(.half) }
            } else if let end {
                // The next step begins where this one was to end, so being late never adds up.
                from = here
                if end.timed { from.seconds = end.value } else { from.metres = end.value }
                at = following ?? steps.count; warned = false
                if let now { cues.append(.step(now.step, index: now.index, count: now.count)) } else { done = true; cues.append(.done) }
            }
        }
        if metres > was.metres { grew = seconds }
        // Only while it is still ahead: nobody counts down to what a late tick finds over.
        if !warned, let now, now.step.length.timed, now.left <= 3 { warned = true; cues.append(.soon) }
        return cues
    }

    /// The next whole mile or kilometre.
    private var mile: Step.Length? { .distance(Double(behind + 1) * unit) }
    private var half: Step.Length? { halved || done ? nil : aim.flatMap { $0.value >= ($0.timed ? 600 : 1500) ? $0.half : nil } }
    /// Where the step under way ends, or the aim is. Nil when there is no end, or it is behind.
    private var end: Step.Length? {
        guard !done else { return nil }
        guard at < steps.count else { return aim }
        return switch steps[at].length { case .time(let s): .time(from.seconds + s); case .distance(let m): .distance(from.metres + m) }
    }
    private var following: Int? { steps.indices.first { $0 > at && steps[$0].length.counts } }

    /// The step under way. `index` and `count` are those of the workout's own list, `left` is in the step's own measure.
    struct Now: Equatable, Sendable { var index: Int, count: Int, step: Step, left: Double }
    /// Nil without steps, and once they are done.
    var now: Now? {
        guard at < steps.count else { return nil }
        let step = steps[at], all = step.length.value, gone = step.length.timed ? last.seconds - from.seconds : last.metres - from.metres
        return Now(index: at, count: steps.count, step: step, left: min(all, max(0, all - gone)))
    }
    /// The step after it.
    var next: Step? { following.map { steps[$0] } }

    /// 0 to 1 of the aim. Nil when open.
    var part: Double? {
        if done { return 1 }
        guard let now else { return aim.map { min(1, max(0, ($0.timed ? last.seconds : last.metres) / $0.value)) } }
        // Metres and seconds on one scale, at ten minutes a mile. When all steps are of one kind the scale does not matter.
        func size(_ s: Step) -> Double { !s.length.counts ? 0 : s.length.timed ? s.length.value : s.length.value * 600 / Units.miles.metres }
        func sum(_ some: ArraySlice<Step>) -> Double { some.reduce(0) { $0 + size($1) } }
        return (sum(steps[..<now.index]) + size(now.step) * (1 - now.left / now.step.length.value)) / sum(steps[...])
    }

    /// "3 of 6": which hard step this is or follows, of how many; the steady ones are counted where nothing is hard ("Trail
    /// rhythm" is three times steady and easy). Nil without repeats, and in the warm-up and the cool-down, which are not
    /// part of a round.
    var round: (Int, Int)? {
        guard let now, now.step.effort != .warmUp, now.step.effort != .coolDown else { return nil }
        let real = steps.indices.filter { steps[$0].length.counts }, counted: Step.Effort = real.contains { steps[$0].effort == .hard } ? .hard : .steady
        let hard = real.filter { steps[$0].effort == counted }, this = hard.count { $0 <= now.index }
        return hard.count > 1 && this > 0 ? (this, hard.count) : nil
    }
}

// MARK: Words

extension Cue {
    /// Spoken aloud: "Mile 1. 9 minutes 12 seconds." "Fast. 1 minute." "Half way." Nil for `.soon`, which is only felt.
    func spoken(_ workout: Workout, units: Units) -> String? {
        guard let (title, body) = written(workout, units: units) else { return nil }
        return self == .half ? "\(title)." : "\(title). \(body)" + (body.last?.isPunctuation == true ? "" : ".")
    }

    /// The same as a short title and body, for a notification while the phone is in a pocket.
    func written(_ workout: Workout, units: Units) -> (title: String, body: String)? {
        switch self {
        case .step(let step, _, _): return (step.word(workout.kind), step.length.spoken(units))
        case .soon: return nil
        case .unit(let n, let seconds, _):
            // A ride is told by its speed, the others by the time it took.
            return (Self.title(n, units), workout.kind == .ride ? anHour((36_000 / seconds).rounded() / 10, units) : Step.Length.time(seconds).spoken(units))
        case .half: return (tr("Half way"), workout.whole.map { tr("\($0.half.spoken(units)) to go") } ?? "")
        case .done:
            let on = tr("Keep going, or finish when you like.")
            if let whole = workout.whole {
                let end = switch workout.kind { case .run: tr("That is your run."); case .walk: tr("That is your walk."); case .hike: tr("That is your hike."); case .ride: tr("That is your ride.") }
                return (whole.spoken(units), "\(end) \(on)")
            }
            let end = switch workout.kind { case .run: tr("That is your run"); case .walk: tr("That is your walk"); case .hike: tr("That is your hike"); case .ride: tr("That is your ride") }
            return (end, on)
        }
    }
    /// "Mile 3": what is said when the third is behind.
    static func title(_ n: Int, _ units: Units) -> String { units == .miles ? tr("Mile \(n)") : tr("Kilometre \(n)") }
}

extension Step {
    /// "Warm up", "Fast", "Steady", "Easy", "Cool down". A step with its own activity is called by it: "Run", "Walk".
    func word(_ workout: OutingKind) -> String {
        if let kind { return kind.name }
        return switch effort {
        case .warmUp: tr("Warm up")
        case .hard: workout == .walk || workout == .hike ? tr("Brisk") : tr("Fast")
        case .steady: tr("Steady")
        case .easy: tr("Easy")
        case .coolDown: tr("Cool down")
        }
    }
    /// "1 min", "90 sec", "½ mi", "400 m".
    func size(_ units: Units) -> String { length.written(units) }
    /// "Easy for 1 min": the step and its size in one line.
    func line(_ workout: OutingKind, _ units: Units) -> String {
        let size = self.size(units)
        if let kind { return switch kind { case .run: tr("Run for \(size)"); case .walk: tr("Walk for \(size)"); case .hike: tr("Hike for \(size)"); case .ride: tr("Ride for \(size)") } }
        return switch effort {
        case .warmUp: tr("Warm up for \(size)")
        case .hard: workout == .walk || workout == .hike ? tr("Brisk for \(size)") : tr("Fast for \(size)")
        case .steady: tr("Steady for \(size)")
        case .easy: tr("Easy for \(size)")
        case .coolDown: tr("Cool down for \(size)")
        }
    }
}

extension Turn {
    /// "Left in 130 feet": the turn ahead, as it is said and as its notification is called.
    static func words(_ way: Way, in n: Int, _ units: Units) -> String {
        switch way {
        case .left: units == .miles ? tr("Left in \(n) feet") : tr("Left in \(n) metres")
        case .right: units == .miles ? tr("Right in \(n) feet") : tr("Right in \(n) metres")
        case .straight: units == .miles ? tr("Straight on in \(n) feet") : tr("Straight on in \(n) metres")
        }
    }
}

extension Step.Length {
    /// For the eye: "90 sec", "1 hr 30 min", "½ mi", "3.1 mi", "400 m".
    func written(_ units: Units) -> String { words(units, short: true) }
    /// For the ear, and for VoiceOver: "90 seconds", "1 hour 30 minutes", "Half a mile", "3.1 miles", "400 metres".
    func spoken(_ units: Units) -> String { words(units, short: false) }

    private func words(_ units: Units, short: Bool) -> String {
        switch self {
        case .time(let seconds):
            let s = Int(seconds.rounded())
            // Below two minutes people count in seconds, but for the one minute.
            func sec(_ n: Int) -> String { short ? tr("\(n) sec") : n == 1 ? tr("1 second") : tr("\(n) seconds") }
            if s < 120, s != 60 { return sec(s) }
            let h = s / 3600, m = s / 60 % 60
            return [h == 0 ? nil : short ? tr("\(h) hr") : h == 1 ? tr("1 hour") : tr("\(h) hours"),
                    m == 0 ? nil : short ? tr("\(m) min") : m == 1 ? tr("1 minute") : tr("\(m) minutes"),
                    s % 60 == 0 ? nil : sec(s % 60)].compactMap { $0 }.joined(separator: " ")
        case .distance(let metres):
            // Below a kilometre people count in metres, and in miles too what was set in round metres: a track is 400 m to all.
            // A hair beside it is round too: 900 m that were miles for a moment are 899.9999999999999.
            if units == .kilometres ? metres < 999.5 : metres < units.metres && abs(metres - (metres / 50).rounded() * 50) < 0.001 {
                let m = Int(metres.rounded())
                return short ? "\(m) \(Units.kilometres.climb)" : m == 1 ? tr("1 metre") : tr("\(m) metres")
            }
            let all = metres / units.metres, quarters = (all * 4).rounded(), exact = quarters > 0 && abs(all * 4 - quarters) < 0.004
            if units == .miles, exact, let i = [1.0, 2, 3].firstIndex(of: quarters) {
                return short ? [tr("¼ mi"), tr("½ mi"), tr("¾ mi")][i] : [tr("A quarter mile"), tr("Half a mile"), tr("Three quarters of a mile")][i]
            }
            let places = all < 1 ? 100.0 : 10
            let n = exact ? quarters / 4 : (all * places).rounded() / places
            return short ? "\(plain(n)) \(units.short)" : many(n, units)
        }
    }
}

extension Workout {
    /// "Run", "3 mi run", "30 min walk", or the ready-made name.
    func title(_ units: Units) -> String {
        if let name { return Tongue.known(name) }
        guard let size = whole?.written(units) else { return kind.name }
        return switch kind { case .run: tr("\(size) run"); case .walk: tr("\(size) walk"); case .hike: tr("\(size) hike"); case .ride: tr("\(size) ride") }
    }

    /// Kept in the history when no place was chosen: "Morning run", "Afternoon walk", "Evening ride", "Night run", by the hour
    /// it began. Morning begins at four: whoever is out then is early, not late. Kept in English: a screen shows it with
    /// `Tongue.known`.
    static func name(_ kind: OutingKind, at start: Date, calendar: Calendar) -> String {
        let part = switch calendar.component(.hour, from: start) { case 4..<12: "Morning"; case 12..<17: "Afternoon"; case 17..<21: "Evening"; default: "Night" }
        return "\(part) \(kind.rawValue)"
    }
    /// All of these names in the language of now: it is here that the translators find them.
    static var names: [String] {
        [tr("Morning run"), tr("Morning walk"), tr("Morning hike"), tr("Morning ride"), tr("Afternoon run"), tr("Afternoon walk"), tr("Afternoon hike"), tr("Afternoon ride"),
         tr("Evening run"), tr("Evening walk"), tr("Evening hike"), tr("Evening ride"), tr("Night run"), tr("Night walk"), tr("Night hike"), tr("Night ride")]
    }
}

/// "3.1", "12", as the language writes it.
private func plain(_ n: Double) -> String { String(format: "%g", locale: Tongue.locale, n) }
/// A whole number is counted, which many languages do in several forms; one with a fraction is a text of its own.
private func counted(_ n: Double) -> Int? { n == n.rounded() && abs(n) < 1e6 ? Int(n) : nil }
/// "1 mile", "2 miles", "3.1 miles".
private func many(_ n: Double, _ units: Units) -> String {
    if n == 1 { return units == .miles ? tr("1 mile") : tr("1 kilometre") }
    if let n = counted(n) { return units == .miles ? tr("\(n) miles") : tr("\(n) kilometres") }
    return units == .miles ? tr("\(plain(n)) miles") : tr("\(plain(n)) kilometres")
}
/// The same for a speed: "12.4 miles an hour".
private func anHour(_ n: Double, _ units: Units) -> String {
    if n == 1 { return units == .miles ? tr("1 mile an hour") : tr("1 kilometre an hour") }
    if let n = counted(n) { return units == .miles ? tr("\(n) miles an hour") : tr("\(n) kilometres an hour") }
    return units == .miles ? tr("\(plain(n)) miles an hour") : tr("\(plain(n)) kilometres an hour")
}
