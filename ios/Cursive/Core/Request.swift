import Foundation

/// What you asked for, in plain fields. Filled by Apple's on-device model or by the parser below.
struct Request: Equatable, Sendable {
    enum Feel: String, Sendable, CaseIterable { case easy, steady, hard }
    var mode: String?
    var metres: Double?
    var minutes: Double?
    var feel: Feel?
    var place: String?      // a named place
    var scenery: String?    // a kind of place: peak, water, park, view
    var when: String?
    var with: String?

    /// The words you said decide the numbers. A number the model adds by itself is dropped.
    func checked(against text: String) -> Request {
        let heard = Request(parsing: text)
        var r = self
        r.metres = heard.metres
        r.minutes = heard.minutes
        r.mode = heard.mode ?? mode
        for key in [\Request.place, \.with, \.when] {
            if let v = r[keyPath: key], !text.localizedCaseInsensitiveContains(v) { r[keyPath: key] = heard[keyPath: key] }
        }
        return r
    }
}

extension Request {
    /// Used when Apple Intelligence is not available, and to check the numbers when it is.
    init(parsing text: String) {
        let s = Self.digits(text)
        func has(_ p: String) -> Bool { s.range(of: "\\b(\(p))\\b", options: .regularExpression) != nil }

        // "9 minutes a mile" is a pace, not a distance.
        let bare = s.replacingOccurrences(of: #"\d+([:.]\d+)?( ?min(ute)?s?)?( (an?|per|1) | ?/ ?)(miles?|mi|km|k|kilomet(er|re))\b|\d+([:.]\d+)? ?min(ute)? miles?\b"#, with: " ", options: .regularExpression)
        func sum(_ unit: String) -> Double? {
            let found = bare.matches(of: try! Regex("(\\d+(?:\\.\\d+)?|\\.\\d+) ?(?:\(unit))\\b")).compactMap { Double(String($0.output[1].substring ?? "")) }
            return found.first
        }
        if let v = sum("miles?|milers?|mi") { metres = v * 1609.344 }
        else if let v = sum("k|kms?|kilomet(?:er|re)s?") { metres = v * 1000 }
        else if let v = sum("met(?:er|re)s?|m") { metres = v }
        else if has("half marathon") { metres = 21_097.5 }
        else if has("marathon") { metres = 42_195 }
        if let m = metres, !(200...160_000).contains(m) { metres = nil }
        let h = sum("hours?|hrs?|h"), m = sum("minutes?|mins?")
        if h != nil || m != nil { minutes = (h ?? 0) * 60 + (m ?? 0) }
        if let v = minutes, !(3...1440).contains(v) { minutes = nil }

        // The most particular word wins: "trail run" is Trail, "run to the surf shop" is Run.
        let modes: [(String, String)] = [
            ("trail", "trail (run|running|jog)|run (on )?(the |a |some )?trails?"), ("race", "race|racing"),
            ("night", "night run|run (tonight )?in the dark"),
            ("run", "run|runs|running|jog|jogging|5k|10k|marathon"),
            ("ride", "ride|riding|bike|biking|cycle|cycling|bicycle"), ("hike", "hike|hikes|hiking"),
            ("swim", "swim|swimming|laps"), ("snow", "ski|skiing|snowboard|snowboarding"),
            ("climb", "climb|climbing|boulder|bouldering"), ("paddle", "paddle|paddling|kayak|kayaking|row|rowing|canoe"),
            ("surf", "surf|surfing"), ("wander", "walk|walking|wander|stroll"), ("hike", "peak|summit|mountain")]
        mode = modes.first { has($0.1) }?.0

        if has("easy|slow|gentle|relaxed|recovery|chill|light") { feel = .easy }
        else if has("hard|fast|tempo|intervals?|quick|push") { feel = .hard }
        else if has("steady|moderate|normal") { feel = .steady }

        scenery = [("peak", "peak|summit|mountain"), ("water", "water|lake|river|beach|ocean|sea|coast|creek|bay"),
                   ("park", "park|woods|forest|trees|green"), ("view", "scenic|views?|pretty|beautiful|overlook")].first { has($0.1) }?.0

        func after(_ p: String) -> String? {
            text.firstMatch(of: try! Regex("(?i:\\b(?:\(p)) )((?:[A-Z][\\w'’]*)(?: (?:(?:of|the|de) )?[A-Z][\\w'’]*)*)")).flatMap { $0.output[1].substring.map(String.init) }
        }
        let days: Set = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "I", "I'm", "I’m"]
        with = after("with").flatMap { days.contains($0) ? nil : $0 }
        place = after("to|to the|around|around the|in|at|near|through|along|by|past").flatMap { days.contains($0) ? nil : $0 }

        when = s.firstMatch(of: try! Regex("\\b((?:(?:today|tonight|tomorrow|this|monday|tuesday|wednesday|thursday|friday|saturday|sunday)(?: (?:morning|afternoon|evening|night))?|after work|before work|now)(?: at \\d+(?::\\d\\d)?(?: ?[ap]m)?)?|at \\d+(?::\\d\\d)?(?: ?[ap]m)?)\\b")).flatMap { $0.output[1].substring.map(String.init) }
        if when == "this" { when = nil }
    }

    /// The workout a sentence asks for, when it names nothing to see and nowhere to go: "3 mile run", "a 30 minute walk",
    /// "go for a run". A hike without a length is a wish for a place.
    static func workout(_ text: String) -> (kind: OutingKind, metres: Double?, seconds: Double?)? {
        let text = Heard.inEnglish(text)
        let r = Request(parsing: text), kinds: [String: OutingKind] = ["run": .run, "night": .run, "race": .run, "ride": .ride, "hike": .hike, "wander": .walk]
        guard r.place == nil, r.scenery == nil, let kind = r.mode.flatMap({ kinds[$0] }) else { return nil }
        guard r.metres != nil || r.minutes != nil else {
            let words = text.lowercased().split { !$0.isLetter }.map(String.init)
            return kind != .hike && words.count <= 4 && Set(words).isDisjoint(with: ["find", "somewhere", "where", "nice", "easy"]) ? (kind, nil, nil) : nil
        }
        return (kind, r.metres, r.metres == nil ? r.minutes.map { $0 * 60 } : nil)
    }

    /// Lower case, no hyphens, number words as digits: "a three-mile run" becomes "a 3 mile run".
    static func digits(_ text: String) -> String {
        let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
                    "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
        let tens = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]
        var words: [String] = [], ten: Int?
        // "1,500" is one number.
        for w in text.lowercased().replacingOccurrences(of: #"(?<![\d.,])(\d{1,3}),(\d{3})(?![\d,])"#, with: "$1$2", options: .regularExpression)
            .replacingOccurrences(of: #"[-–,!?]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\.(?!\d)"#, with: " ", options: .regularExpression).split(separator: " ").map(String.init) {
            if let t = ten {
                ten = nil
                if let o = ones.firstIndex(of: w), (1...9).contains(o) { words.append(String(t + o)); continue }
                words.append(String(t))
            }
            if let t = tens[w] { ten = t } else { words.append(ones.firstIndex(of: w).map(String.init) ?? w) }
        }
        if let ten { words.append(String(ten)) }
        var s = words.joined(separator: " ")
        for (p, r) in [(#"\b(\d+) ?(?:h|hrs?|hours?) ?(\d{1,2}) ?(?:m|mins?|minutes?)\b"#, "$1 hours $2 minutes"), (#"\b(\d+)h(\d{1,2})\b"#, "$1 hours $2 minutes"),
                       (#"\b(\d+) and a half\b"#, "$1.5"), (#"\b(\d+) point (\d+)\b"#, "$1.$2"), (#"\bhalf an? (mile|hour|kilomet\w+|k)\b"#, "0.5 $1"),
                       (#"\b(?:an?|1) (mile|hour|kilomet\w+) and a half\b"#, "1.5 $1"), (#"\ba couple (of )?"#, "2 "),
                       (#"(?<!\d )(?<!minutes )(?<!minute )(?<!mins )(?<!min )\ban? (mile|hour|kilomet\w+)\b"#, "1 $1")] {
            s = s.replacingOccurrences(of: p, with: r, options: .regularExpression)
        }
        return s
    }
}

/// One short question, asked only when the answer changes the plan.
struct Question: Equatable, Sendable {
    struct Answer: Equatable, Sendable { var text: String, metres: Double }
    var text: String
    var answers: [Answer]

    static func next(for r: Request, easy: Double, today: Today, units: Units) -> Question? {
        func round(_ m: Double) -> Double { max(0.5, (m / units.metres * 2).rounded() / 2) * units.metres }
        func short(_ m: Double) -> String { let v = m / units.metres; return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", locale: Tongue.locale, v) }
        guard let asked = r.metres ?? r.minutes.map({ $0 * 60 / (today.usualPace ?? assumedPace) }) else {
            // "Somewhere nice for a run": the distance is yours to choose.
            let all = [0.7, 1, 1.5].map { round(easy * $0) }
            return Question(text: tr("How far?"), answers: all.enumerated().filter { !all[..<$0].contains($1) }.map { Answer(text: "\(short($1)) \(units.short)", metres: $1) })
        }
        let less = round(asked * 0.7)
        guard today.tired, r.feel != .easy, less < asked - 100, asked > 1500 else { return nil }
        let why: String
        if let s = today.sleep, s < 6 { why = tr("You slept \(spoken(hours: s)).") }
        else { why = tr("Your resting heart rate is \(Int((today.resting! - today.usualResting!).rounded())) above usual.") }
        return Question(text: why + " " + tr("Make it an easy \(short(less))?"),
                        answers: [Answer(text: tr("Easy \(short(less))"), metres: less), Answer(text: tr("Keep it"), metres: asked)])
    }

    static func spoken(hours: Double) -> String {
        let m = Int((hours * 60).rounded())
        return m == 60 ? tr("1 hour") : m % 60 == 0 ? tr("\(m / 60) hours") : tr("\(m / 60) h \(m % 60) min")
    }
}

/// 10 minutes a mile, used for a time until there is a real run to learn from. The app says so when it uses it.
let assumedPace = 600 / 1609.344

/// What you can say during a run.
enum Command: String, Sendable, CaseIterable {
    case status, home, slower, faster, pause, resume, finish

    init?(parsing text: String) {
        let s = Request.digits(text)
        let table: [(Command, String)] = [
            (.home, "home|take me back|head back|way back"), (.finish, "finish|end (the |my )?run|stop the run|i'?m done|i’m done"),
            (.resume, "resume|continue|keep going|start again"), (.pause, "pause|stop|wait|hold on"),
            (.slower, "slower|slow down|too fast|easier|ease"), (.faster, "faster|speed up|too slow|push"),
            (.status, "how am i doing|how'?s it going|how far|how fast|how long|how much|pace|status|heart")]
        guard let c = table.first(where: { s.range(of: "\\b(\($0.1))\\b", options: .regularExpression) != nil })?.0 else { return nil }
        self = c
    }
}
