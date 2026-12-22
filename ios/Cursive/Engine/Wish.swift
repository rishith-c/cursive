import Foundation

/// What someone asked for, in a typed form. The model or the template only fills this in; every fact comes later from tools.
struct Wish: Codable, Equatable, Sendable {
    enum Want: String, Codable, CaseIterable, Sendable { case peak, view, water, waterfall, hotSpring, beach, forest, trail, park, cafe, run, ride, anything }
    enum Mood: String, Codable, CaseIterable, Sendable { case aboveClouds, sunset, sunrise, quiet, snow, none }
    enum Effort: String, Codable, CaseIterable, Sendable { case easy, medium, hard, any }
    enum When: String, Codable, CaseIterable, Sendable { case today, tomorrow, weekend, week }

    var want = Want.anything
    var mood = Mood.none
    var effort = Effort.any
    /// Longest drive, in minutes; nil when not said.
    var driveMinutes: Int?
    var when = When.week
    var people = 1
    /// For a run or a ride.
    var miles: Double?

    /// The kinds of place that answer this wish.
    var kinds: [Kind] {
        if mood == .aboveClouds { return [.peak, .volcano] }
        switch want {
        case .peak: return [.peak]
        case .view: return [.view, .peak]
        case .water: return [.swim, .waterfall, .hotSpring, .beach]
        case .waterfall: return [.waterfall]
        case .hotSpring: return [.hotSpring]
        case .beach: return [.beach]
        case .forest: return [.trail, .nationalPark, .park]
        case .trail: return [.trail]
        case .park: return [.park]
        case .cafe: return [.cafe, .bakery]
        case .run, .ride: return [.park, .trail, .view]
        case .anything: return [.view, .peak, .beach, .waterfall, .trail, .park]
        }
    }

    /// As far as an ask looks, in metres.
    static let farthest = 80_000.0

    /// How far to look: about 0.75 km per minute of driving, an hour for peaks when not said.
    func reach() -> Double {
        let minutes = Double(driveMinutes ?? ([.peak, .view].contains(want) || mood == .aboveClouds ? 60 : 30))
        return min(Self.farthest, max(2_000, minutes * 750))
    }

    /// The one short question Cursive may ask back, or nil.
    var followUp: FollowUp? {
        if [.peak, .view].contains(want), mood == .none { return FollowUp(text: "Sunrise or sunset?", options: ["Sunrise", "Sunset", "Either"]) }
        return nil
    }
    mutating func answer(_ option: String) {
        switch option { case "Sunrise": mood = .sunrise; case "Sunset": mood = .sunset; default: mood = .quiet }
    }
}

struct FollowUp: Equatable, Sendable { var text: String, options: [String] }

extension Wish {
    /// The fallback when the on-device model is off: plain keyword rules.
    static func template(_ sentence: String) -> Wish {
        let s = " " + sentence.lowercased().replacing("’", with: "'") + " "
        func has(_ words: String...) -> Bool { words.contains { s.contains($0) } }
        var w = Wish()
        if has("above the clouds", "above the cloud", "sea of clouds", "cloud inversion", "over the clouds") { w.mood = .aboveClouds; w.want = .peak }
        else if has("sunset", "golden hour", "dusk") { w.mood = .sunset }
        else if has("sunrise", "dawn") { w.mood = .sunrise }
        else if has("snow") { w.mood = .snow }
        else if has("quiet", "nobody", "no one", "empty", "secret", "hidden", "alone", "crowd") { w.mood = .quiet }
        if w.want == .anything {
            w.want = has("hot spring") ? .hotSpring
                : has("waterfall", " falls") ? .waterfall
                : has("swim", "lake", "river", "tide pool") ? .water
                : has("beach", "coast", "ocean", " sea ") ? .beach
                : has("peak", "summit", "mountain", "climb") ? .peak
                : has("view", "lookout", "overlook", "vista") ? .view
                : has("forest", "woods", "redwood", "trees") ? .forest
                : has(" run ", " run,", " run.", "jog", "running") ? .run
                : has(" ride", "bike", "cycl") ? .ride
                : has("trail", "hike", "walk") ? .trail
                : has("coffee", "cafe", "café", "bakery") ? .cafe
                : has("park") ? .park : .anything
        }
        w.effort = has("easy", "chill", "short", "flat", "lazy", "not too hard") ? .easy : has("hard", "steep", "tough", "challenging", "big climb") ? .hard : .any
        w.when = has("today", "tonight", "this evening", "this morning", "now") ? .today : has("tomorrow") ? .tomorrow
            : has("weekend", "saturday", "sunday") ? .weekend : .week
        if let m = s.firstMatch(of: /(\d+)\s*(min|minute|minutes|mins)\b/) { w.driveMinutes = Int(m.1) }
        else if let m = s.firstMatch(of: /(\d+(?:\.\d+)?)\s*(hour|hours|hr|hrs)\b/) { w.driveMinutes = Int((Double(m.1)! * 60).rounded()) }
        else if has("an hour") { w.driveMinutes = 60 } else if has("nearby", "close by", "near me", "close to me") { w.driveMinutes = 20 }
        if let m = s.firstMatch(of: /(\d+(?:\.\d+)?)\s*(mile|miles|mi|k|km|kilometers|kilometres)\b/), [.run, .ride, .trail].contains(w.want) || has("run", "ride", "hike") {
            let n = Double(m.1)!
            w.miles = m.2.hasPrefix("mi") ? n : n / 1.609_344
        }
        let numbers = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "a couple": 2, "a few": 3]
        if let m = s.firstMatch(of: /with (\d+|one|two|three|four|five|six|seven|eight|a couple|a few)(?: of)? (?:my )?(friends|people|others|mates)/) {
            w.people = (Int(m.1) ?? numbers[String(m.1)] ?? 1) + 1
        } else if has("me and ", " and me", "with my girlfriend", "with my boyfriend", "with a friend", "with my friend ", "date") { w.people = 2 }
        else if has("my friends", "the group", "the crew", "squad") { w.people = 4 }
        return w
    }
}
