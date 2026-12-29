import Foundation

// What stands on the Workouts page: the workouts that are ready to start, and what someone set up there last. No UI, so
// it runs on a Mac.

/// A few workouts for each sport. Each knows its name, its steps and what they add up to. The names are kept in English, in
/// the history too: a screen shows them with `Tongue.known`.
enum ReadyMade {
    /// The names in the language of now: it is here that the translators find them.
    static var names: [String] {
        [tr("Run and walk"), tr("Six pickups"), tr("Three miles"), tr("Five kilometres"), tr("Brisk walk"), tr("Trail rhythm"), tr("Steady spin")]
    }
    static func all(_ kind: OutingKind, _ units: Units) -> [Workout] {
        switch kind {
        case .run: [
            timed(kind, "Run and walk", ends: 3, times: 6, .hard, 2, easy: 1, swaps: true),
            timed(kind, "Six pickups", ends: 5, times: 6, .hard, 1, easy: 1),
            // As far as people run there: three miles, or five kilometres.
            units == .miles ? far(kind, "Three miles", [1, 1, 1], units) : far(kind, "Five kilometres", [1, 3, 1], units)]
        case .walk: [timed(kind, "Brisk walk", ends: 3, times: 4, .hard, 2, easy: 1)]
        case .hike: [timed(kind, "Trail rhythm", ends: 5, times: 3, .steady, 8, easy: 2)]
        case .ride: [timed(kind, "Steady spin", ends: 5, times: 4, .steady, 3, easy: 2)]
        }
    }

    /// Minutes: easy to begin with, the pairs, and as long easy at the end. Every pair is whole, also the last (`Workout.rounds`
    /// drops the easy part before a cool-down), so "6 rounds" is what happens and the steps add up to the total.
    /// `swaps`: running and walking take turns instead of fast and easy.
    private static func timed(_ kind: OutingKind, _ name: String, ends: Double, times: Int, _ effort: Step.Effort, _ on: Double, easy: Double, swaps: Bool = false) -> Workout {
        func step(_ e: Step.Effort, _ minutes: Double) -> Step { Step(effort: e, length: .time(minutes * 60), kind: swaps ? e == effort ? .run : .walk : nil) }
        var w = Workout.rounds(kind, name: name, times: times, hard: step(effort, on), easy: step(.easy, easy), warmUp: nil, coolDown: nil)
        w.aim = .steps([step(.warmUp, ends)] + w.steps + [step(.coolDown, ends)])
        return w
    }
    /// Miles or kilometres: easy, steady, easy.
    private static func far(_ kind: OutingKind, _ name: String, _ lengths: [Double], _ units: Units) -> Workout {
        let steps = zip([Step.Effort.easy, .steady, .easy], lengths).map { Step(effort: $0, length: .distance($1 * units.metres)) }
        return Workout(kind: kind, aim: .steps(steps), name: name)
    }
}

extension Workout {
    /// The steps as a page lists them: two that come again and again stand there once, under how many times.
    enum Part: Equatable, Sendable { case step(Step), rounds(Int, [Step]) }
    var parts: [Part] {
        let all = steps
        var out: [Part] = [], i = 0
        while i < all.count {
            var n = 1
            while i + 2 * n + 1 < all.count, all[i + 2 * n] == all[i], all[i + 2 * n + 1] == all[i + 1] { n += 1 }
            if n > 1 { out.append(.rounds(n, [all[i], all[i + 1]])); i += 2 * n } else { out.append(.step(all[i])); i += 1 }
        }
        return out
    }
}

/// What someone set up for a sport: open, a distance or a time. The distance stays while a time is chosen, and the other
/// way round.
struct WorkoutSetup: Equatable, Sendable {
    enum Aim: String, CaseIterable, Sendable { case open, distance, time }
    var aim = Aim.open
    var metres: Double, seconds: Double

    /// Before anything was set.
    static func usual(_ kind: OutingKind, _ units: Units) -> WorkoutSetup {
        let (miles, kilometres, minutes): (Double, Double, Double) = switch kind {
        case .run: (3, 5, 30)
        case .walk: (2, 3, 30)
        case .hike: (5, 8, 120)
        case .ride: (10, 15, 60)
        }
        return WorkoutSetup(metres: (units == .miles ? miles : kilometres) * units.metres, seconds: minutes * 60)
    }

    /// How an amount is set, counted in miles, kilometres or minutes: a step at a time, and no further than makes sense.
    struct Scale: Equatable, Sendable {
        var step: Double, range: ClosedRange<Double>
        func held(_ v: Double) -> Double { min(max(v, range.lowerBound), range.upperBound) }
        /// So many steps on, or back. The first one goes to the next whole step: beside 3.11 stand 3.25 and 3.
        func moved(_ v: Double, _ n: Int) -> Double {
            guard n != 0 else { return v }
            let at = v / step, from = n > 0 ? (at + 1e-6).rounded(.down) : (at - 1e-6).rounded(.up)
            return held((from + Double(n)) * step)
        }
    }
    func scale(_ units: Units) -> Scale { Self.scale(aim, units) }
    static func scale(_ aim: Aim, _ units: Units) -> Scale {
        if aim == .time { return Scale(step: 5, range: 5...720) }
        return units == .miles ? Scale(step: 0.25, range: 0.25...100) : Scale(step: 0.5, range: 0.5...160)
    }
    /// The amount the aim asks for, as it is counted. Nil when open.
    func amount(_ units: Units) -> Double? { aim == .open ? nil : aim == .time ? seconds / 60 : metres / units.metres }
    func with(_ amount: Double, _ units: Units) -> WorkoutSetup {
        var s = self
        let v = scale(units).held(amount)
        if aim == .distance { s.metres = v * units.metres } else if aim == .time { s.seconds = v * 60 }
        return s
    }
    /// What was typed: "3.1", or "3,1" where people write it so. Nil when it says no amount.
    static func typed(_ text: String) -> Double? {
        // Arabic and Indian keyboards have digits, and a comma, of their own.
        let plain = String(text.trimmingCharacters(in: .whitespaces).map { (c: Character) -> Character in c == "," || c == "٫" ? "." : c.wholeNumberValue.flatMap { 0...9 ~= $0 ? Character(String($0)) : nil } ?? c })
        guard let v = Double(plain), v > 0, v < .infinity else { return nil }
        return (v * 100).rounded() / 100
    }

    /// "3" and "mi", "45" and "min", "2:30" and "hr". Below two hours people count in minutes.
    func words(_ units: Units) -> (value: String, unit: String)? {
        guard let v = amount(units) else { return nil }
        if aim == .distance { return (String(format: "%g", locale: Tongue.locale, (v * 100).rounded() / 100), units.short) }
        let m = Int(v.rounded())
        return m < 120 ? ("\(m)", tr("min")) : (m % 60 == 0 ? "\(m / 60)" : String(format: "%d:%02d", m / 60, m % 60), tr("hr"))
    }
    /// The same for VoiceOver: "3 miles", "2 hours 30 minutes".
    func spoken(_ units: Units) -> String? { workout(.run).whole?.spoken(units) }

    func workout(_ kind: OutingKind) -> Workout {
        let asks: Workout.Aim = switch aim { case .open: .open; case .distance: .distance(metres); case .time: .time(seconds) }
        return Workout(kind: kind, aim: asks)
    }

    // MARK: Kept on the phone, one for each sport

    static func key(_ kind: OutingKind) -> String { "workout.\(kind.rawValue)" }
    static func kept(_ kind: OutingKind, _ units: Units, in store: UserDefaults = .standard) -> WorkoutSetup {
        var s = usual(kind, units)
        guard let was = store.dictionary(forKey: key(kind)) else { return s }
        if let m = was["metres"] as? Double { s.metres = scale(.distance, units).held(m / units.metres) * units.metres }
        if let t = was["seconds"] as? Double { s.seconds = scale(.time, units).held(t / 60) * 60 }
        s.aim = (was["aim"] as? String).flatMap(Aim.init) ?? .open
        return s
    }
    func keep(_ kind: OutingKind, in store: UserDefaults = .standard) {
        store.set(["aim": aim.rawValue, "metres": metres, "seconds": seconds] as [String: Any], forKey: Self.key(kind))
    }
}

/// What was asked for in words elsewhere ("3 mile run" on Home), laid where the Workouts page reads it when it opens.
enum WorkoutDraft {
    /// With neither a distance nor a time only the sport changes, and what was last set up for it stands.
    static func prepare(_ kind: OutingKind, metres: Double?, seconds: Double?, in store: UserDefaults = .standard) {
        store.set(kind.rawValue, forKey: "sport")
        var set = store.dictionary(forKey: WorkoutSetup.key(kind)) ?? [:]
        if let metres, metres > 0 { set["aim"] = WorkoutSetup.Aim.distance.rawValue; set["metres"] = metres }
        else if let seconds, seconds > 0 { set["aim"] = WorkoutSetup.Aim.time.rawValue; set["seconds"] = seconds }
        else { return }
        store.set(set, forKey: WorkoutSetup.key(kind))
    }
}
