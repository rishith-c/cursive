import Foundation

/// What someone asked for, in a typed form. The model or the template only fills this in; every fact comes later from tools.
struct Wish: Codable, Equatable, Sendable {
    enum Want: String, Codable, CaseIterable, Sendable {
        case peak, view, water, waterfall, hotSpring, beach, forest, trail, park, run, ride, anything
        case lake, river, lighthouse, cave, island, garden, canyon, volcano, castle, bridge
    }
    enum Mood: String, Codable, CaseIterable, Sendable { case aboveClouds, sunset, sunrise, quiet, snow, none }
    enum Effort: String, Codable, CaseIterable, Sendable { case easy, medium, hard, any }
    enum When: String, Codable, CaseIterable, Sendable { case today, tomorrow, weekend, week }

    var want = Want.anything
    var mood = Mood.none
    /// Asked for together with "above the clouds": the sunrise or the sunset; else nil, and `mood` says it.
    var light: Mood?
    var effort = Effort.any
    /// Longest drive, in minutes; nil when not said.
    var driveMinutes: Int?
    var when = When.week
    /// The one day that was named, as calendars count them: 1 is Sunday.
    var weekday: Int?
    /// It names a day, or more than one, to go on.
    var dated: Bool { when != .week || weekday != nil }
    var people = 1
    /// For a run or a ride.
    var miles: Double?
    /// Where to look instead of around the person, as it was said: "tahoe".
    var near: String?
    /// It was said as a place ("near tahoe"), not only left over once every other word was understood ("waterfalls yosemite").
    var said: Bool?
    /// The same once the map knows it.
    var spot: Spot?
    /// `wide`: how far it reaches from its middle, in metres: a country is no town.
    struct Spot: Codable, Equatable, Sendable { var name: String, lat: Double, lon: Double, wide = 0.0 }

    /// The kinds of place that answer this wish.
    var kinds: [Kind] {
        if mood == .aboveClouds { return [.peak, .volcano] }
        switch want {
        case .peak: return [.peak]
        case .view: return [.view, .peak]
        case .water: return [.swim, .lake, .river, .spring, .waterfall, .hotSpring, .beach]
        case .lake: return [.lake]
        case .river: return [.river]
        case .lighthouse: return [.lighthouse]
        case .cave: return [.cave]
        case .island: return [.island]
        case .garden: return [.garden]
        case .canyon: return [.canyon, .arch]
        case .volcano: return [.volcano]
        case .castle: return [.historicSite]
        case .bridge: return [.bridge]
        case .waterfall: return [.waterfall]
        case .hotSpring: return [.hotSpring]
        case .beach: return [.beach]
        case .forest: return [.trail, .nationalPark, .natureReserve, .park]
        case .trail: return [.trail]
        case .park: return [.park]
        case .run, .ride: return [.park, .trail, .view]
        case .anything: return [.view, .peak, .beach, .waterfall, .trail, .park]
        }
    }

    /// As far as an ask looks, in metres.
    static let farthest = 80_000.0

    /// How far to look: about 0.75 km per minute of driving, an hour for peaks when not said.
    func reach() -> Double {
        // "Near Tahoe" is a region, and "in Portugal" a whole country.
        if let spot { return min(250_000, max(Double(driveMinutes ?? 60) * 750, spot.wide)) }
        // What is rare is farther apart.
        let wide = [.peak, .view, .lighthouse, .cave, .island, .canyon, .volcano, .castle, .hotSpring].contains(want) || mood == .aboveClouds
        let minutes = Double(driveMinutes ?? (wide ? 60 : 30))
        return min(Self.farthest, max(2_000, minutes * 750))
    }

    /// The one short question Cursive may ask back, or nil.
    var followUp: FollowUp? {
        if [.peak, .view].contains(want), mood == .none { return FollowUp(text: tr("Sunrise or sunset?"), options: ["Sunrise", "Sunset", "Either"]) }
        return nil
    }
    mutating func answer(_ option: String) {
        switch option { case "Sunrise": mood = .sunrise; case "Sunset": mood = .sunset; default: mood = .quiet }
    }
}

/// The options are in English, as `Wish.answer` reads them; `word` shows them.
struct FollowUp: Equatable, Sendable {
    var text: String, options: [String]
    static func word(_ option: String) -> String { switch option { case "Sunrise": tr("Sunrise"); case "Sunset": tr("Sunset"); case "Either": tr("Either"); default: option } }
}

extension Wish {
    /// The fallback when the on-device model is off: plain keyword rules.
    static func template(_ sentence: String) -> Wish {
        let said = Heard.inEnglish(sentence).replacing("’", with: "'"), s = " " + said.lowercased() + " "
        // "Three miles" is "3 miles".
        let counted = " " + Request.digits(said) + " "
        func has(_ words: String...) -> Bool { words.contains { s.contains($0) } }
        var w = Wish()
        if has("above the clouds", "above the cloud", "sea of clouds", "cloud inversion", "over the clouds") {
            w.mood = .aboveClouds; w.want = .peak
            w.light = has("sunset", "golden hour", "dusk") ? .sunset : has("sunrise", "dawn") ? .sunrise : nil
        }
        else if has("sunset", "golden hour", "dusk") { w.mood = .sunset }
        else if has("sunrise", "dawn") { w.mood = .sunrise }
        else if has("snow") { w.mood = .snow }
        else if has("quiet", "nobody", "no one", "empty", "secret", "hidden", "alone", "crowd") { w.mood = .quiet }
        if w.want == .anything {
            w.want = has("hot spring") ? .hotSpring
                : has("waterfall", " falls") ? .waterfall
                : has("swim", "tide pool") ? .water
                : has("lighthouse") ? .lighthouse
                : has(" lake", "lakes") ? .lake
                : has(" river", " creek") ? .river
                : has(" cave", "cavern") ? .cave
                : has(" island") ? .island
                : has("canyon", "gorge") ? .canyon
                : has("volcano") ? .volcano
                : has(" castle", " fort ", "historic") ? .castle
                : has("beach", "coast", "ocean", " sea ") ? .beach
                : has("peak", "summit", "mountain", "climb") ? .peak
                : has("botanical", " garden") ? .garden
                : has("view", "lookout", "overlook", "vista") ? .view
                : has("forest", "woods", "redwood", "trees") ? .forest
                : has(" run ", " run,", " run.", "jog", "running") ? .run
                : has(" ride", "bike", "cycl") ? .ride
                : has("trail", "hike", "walk") ? .trail
                : has(" bridge") ? .bridge
                : has(" park") ? .park : .anything
        }
        w.effort = has("easy", "chill", "short", "flat", "lazy", "not too hard") ? .easy : has("hard", "steep", "tough", "challenging", "big climb") ? .hard : .any
        (w.when, w.weekday) = day(s, counted)
        let hours = counted.firstMatch(of: /([0-9]+(?:\.[0-9]+)?)\s*(?:hours|hour|hrs|hr)\b/).flatMap { Double($0.1) }
        let minutes = counted.firstMatch(of: /([0-9]+)\s*(?:minutes|minute|mins|min)\b/).flatMap { Double($0.1) }
        if hours != nil || minutes != nil { w.driveMinutes = Int(min(1_440, (hours ?? 0) * 60 + (minutes ?? 0)).rounded()) }
        else if has("nearby", "close by", "near me", "close to me") { w.driveMinutes = 20 }
        if let m = counted.firstMatch(of: /([0-9]+(?:\.[0-9]+)?)\s*(mile|miles|mi|k|km|kilometers|kilometres)\b/), [.run, .ride, .trail].contains(w.want) || has("run", "ride", "hike") {
            let n = min(1_000, Double(m.1)!)
            w.miles = m.2.hasPrefix("mi") ? n : n / 1.609_344
        }
        if let m = counted.firstMatch(of: /with ([0-9]+|a few)(?: of)? (?:my )?(friends|people|others|mates)/) {
            w.people = min(50, m.1 == "a few" ? 3 : Int(m.1) ?? 50) + 1
        } else if has("with friends") { w.people = 4 }
        else if has("me and ", " and me", "with my girlfriend", "with my boyfriend", "with a friend", "with my friend ", "date") { w.people = 2 }
        else if has("my friends", "the group", "the crew", "squad") { w.people = 4 }
        if let place = place(in: sentence) {
            w.near = place.name; w.said = place.said
            // "강릉 근처": near there, not near here.
            if place.said, w.driveMinutes == 20, has("nearby") { w.driveMinutes = nil }
        }
        return w
    }

    /// "Sunday", "the day after tomorrow", "in 3 days": one day by its name; "today", "tomorrow" and "weekend" as such.
    private static func day(_ s: String, _ counted: String) -> (When, Int?) {
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].enumerated().filter { s.contains($1) }.map { $0.offset + 1 }
        if s.contains("weekend") || names == [1, 7] { return (.weekend, nil) }
        if let only = names.first { return (.week, names.count == 1 ? only : nil) }
        let ahead = s.contains("day after tomorrow") ? 2 : counted.firstMatch(of: /\bin ([1-6]) days?\b/).flatMap { Int($0.1) }
        if let ahead { return (.week, Calendar.current.component(.weekday, from: Clock.now + Double(ahead) * 86_400)) }
        if s.contains("tomorrow") { return (.tomorrow, nil) }
        return (["today", "tonight", "this evening", "this morning", " now "].contains { s.contains($0) } ? .today : .week, nil)
    }

    /// It says what to look for, or under which sky.
    var says: Bool { want != .anything || mood != .none }

    // MARK: Somewhere else

    /// Words that say something else than a name.
    private static let known: Set<String> = Set("""
        a an the my our your me us i we you it is are to of and or for with without some any no not one two three four five six seven eight nine ten few couple more less than
        find show take get give want need like love would could please go going somewhere anywhere someplace nowhere where place places spot spots thing things trip day days something nice good great best cool fun
        pretty beautiful scenic amazing big small high low short long far close nearby here there around about within under over up down out off from at in on by near next outside inside to
        peak peaks summit mountain mountains climb hill hills view views viewpoint viewpoints lookout lookouts overlook overlooks vista vistas water swim swimming swims lake lakes river rivers creek creeks tide pool pools hole holes
        waterfall waterfalls falls hot spring springs beach beaches coast ocean sea shore bay forest forests wood woods redwood redwoods tree trees trail trails hike hikes hiking walk walks walking stroll park parks garden gardens botanical
        run runs running jog ride rides riding bike bikes biking cycle cycling cave caves cavern island islands lighthouse lighthouses canyon canyons gorge volcano volcanoes castle castles fort historic bridge bridges
        cloud clouds above sunset sunrise golden hour dusk dawn snow snowy quiet nobody goes empty secret hidden alone crowd crowds crowded uncrowded away easy chill flat lazy hard steep tough challenging too gem gems nature outdoors
        today tonight tomorrow weekend saturday sunday monday tuesday wednesday thursday friday morning afternoon evening night noon now later week month early late this next before after min mins minute minutes hour hours hr hrs half
        be been am was do does did have has had let so but if then than can could just really very much many more most also only still maybe post posting insta instagram sit sitting relax relaxing read think breathe enjoy explore
        escape celebrate propose catch spend meet train training sleep sleeping camp camping tent stargaze stargazing stars exercise workout sweat fresh air fun beginner beginners
        i'm im i've ive i'd i'll isn't isnt don't dont doesn't can't cant won't it's its that's that this these those what when how why who which me house home work job school office class bored boring tired stressed
        cafe cafes café cafés coffee bakery bakeries food eat drink drinks breakfast brunch lunch dinner
        should help idea ideas new surprise romantic warm cold plunge loop decide stairs repeats while during until
        mile miles mi k km kilometer kilometers kilometre kilometres drive driving foot feet friend friends people others mates girlfriend boyfriend wife husband family kids dog dogs date group crew squad picnic photo photos see watch looking look
        """.split { $0.isWhitespace }.map(String.init))
    /// After these stands a place, as near as that ("near Tahoe"); after `inside`, in it: just that name, or "in peace" would be a town.
    private static let close: Set<String> = ["near", "around", "outside", "nearby"]
    private static let inside: Set<String> = ["in", "by", "at", "from", "to"]
    /// The same where other languages are typed: what `Heard` leaves as it is.
    private static let theirs: Set<String> = Set("in bei am im an um nahe nach en cerca de del près pres du des au aux dans à a al alla vicino di della presso em no na nos nas perto do da bij aan van naar i på pa vid ved nær naer nära nara till til w we nad koło kolo przy v u ve pri в во на у около возле біля near".split(separator: " ").map(String.init))
    /// Where the name ends.
    private static let ends: Set<String> = ["today", "tonight", "tomorrow", "this", "next", "weekend", "saturday", "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "with", "within", "without", "for", "that", "which",
        "where", "under", "before", "after", "early", "late", "now", "on"]
    private static let small: Set<String> = Set("the a of me to my de del della di da do dos das des du la le les el los las il lo l der die das den dem en".split(separator: " ").map(String.init))
    private static let articles: Set<String> = Set("un una uno une ein eine einen einem einer een het et en ett ei o os as els".split(separator: " ").map(String.init))
    /// Languages that say "near" after the name.
    private static let after: Set<String> = ["tr", "kk", "hu", "ko", "hi", "ur", "mr", "bn", "gu", "pa", "or", "ta", "te", "kn", "ml"]
    /// Right behind these a loose word is no name ("somewhere foggy", "a breeze", "my son"), nor right before those ("cozy place").
    private static let unnamed: Set<String> = ["a", "an", "my", "our", "your", "some", "something", "somewhere", "anywhere", "someplace", "nowhere", "with", "without", "for", "so", "too", "very", "really", "me", "us", "we", "i", "not", "no", "while", "during", "until", "can't", "don't"]
    private static let described: Set<String> = ["me", "us", "my", "place", "spot"]
    /// These may begin a name: "big sur", "high sierra".
    private static let loose: Set<String> = ["big", "small", "long", "high", "low", "golden", "great", "hidden", "hot", "cool", "beautiful", "best"]

    /// The place a sentence names: what stands after "near", else a name left over once every word that says something else is
    /// taken away ("waterfalls yosemite").
    static func place(in sentence: String) -> (name: String, said: Bool)? {
        let code = Tongue.code, own = code.hasPrefix("en")
        if ["ja", "zh", "th"].contains(where: { code.hasPrefix($0) }) { return unspaced(sentence, before: !code.hasPrefix("th"), near: Heard.near) }
        return place(in: own ? sentence : Heard.inEnglish(sentence), own: own)
    }
    static func place(in sentence: String, own: Bool) -> (name: String, said: Bool)? {
        let words = sentence.replacing("’", with: "'").split { $0.isWhitespace || ",;!?".contains($0) }.map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".\"“”'’")) }.filter { !$0.isEmpty }
        let low = words.map { $0.lowercased() }
        func plain(_ i: Int) -> Bool { known.contains(low[i]) || low[i].first?.isNumber == true }
        func leads(_ i: Int) -> Bool { close.contains(low[i]) || (own ? inside : theirs).contains(low[i]) }
        // Three times or more a word that is not known: told in prose, where a loose word is no name ("a terrible week at work").
        let prose = own && low.indices.filter { !plain($0) && ($0 == 0 || plain($0 - 1)) }.count > 2
        let follows = !own && after.contains(String(Tongue.code.prefix { $0 != "-" }))
        /// The words from one place on as a name, if any of them is one.
        func name(_ range: Range<Int>) -> String? {
            var r = range
            while let f = r.first, small.contains(low[f]) { r = (f + 1)..<r.upperBound }
            guard r.count <= 6, r.contains(where: { !plain($0) }) else { return nil }
            return words[r].joined(separator: " ")
        }
        // The last one counts most: "in the morning near Big Sur".
        for i in low.indices.reversed() where leads(i) {
            var end = low.indices.first { $0 > i && (ends.contains(low[$0]) || leads($0) && !small.contains(low[$0])) } ?? low.endIndex
            if !own {
                // Many plain words of other languages are not known here: a name stands right behind, up to the first word that is,
                // and after a small word it is written as one: "in Innsbruck", not "z ładnym widokiem".
                var j = i + 1
                while j < end, small.contains(low[j]) || articles.contains(low[j]) { j += 1 }
                end = low.indices.first { $0 >= j && $0 < end && plain($0) } ?? end
                let written = j < end && words[j].first?.isUppercase == true
                if written { end = (j..<end).first { words[$0].first?.isUppercase != true && !small.contains(low[$0]) } ?? end }
                if !follows, j < end, written || low[i] == "near", let n = name(j..<end) { return (n, close.contains(low[i])) }
            } else if i + 1 < end, !prose || close.contains(low[i]) || words[i + 1].first?.isUppercase == true, let n = name((i + 1)..<end) { return (n, close.contains(low[i])) }
            // Turkish, Hindi, Korean, Hungarian: "Tahoe yakınında".
            if follows, close.contains(low[i]) {
                let start = low.indices.last { $0 < i && plain($0) }.map { $0 + 1 } ?? 0
                if start < i, let n = name(start..<i) { return (n, true) }
            }
        }
        // A sentence without a word it knows is a name itself, and searched for as one. In other languages too many plain
        // words are not known here to call what is left a name.
        guard own, !prose, low.indices.contains(where: plain), let last = low.indices.last(where: { !plain($0) }) else { return nil }
        var first = last
        while first > 0, !plain(first - 1) || loose.contains(low[first - 1]) { first -= 1 }
        if first > 0 && unnamed.contains(low[first - 1]) || last + 1 < low.count && described.contains(low[last + 1]) { return nil }
        return name(first..<(last + 1)).map { ($0, false) }
    }
    /// Chinese, Japanese and Thai write no spaces: the name stands right before their "near" (in Thai after it).
    static func unspaced(_ sentence: String, before: Bool, near: [String]) -> (name: String, said: Bool)? {
        for word in near.sorted(by: { $0.count > $1.count }) where !word.isEmpty {
            guard let r = sentence.range(of: word) else { continue }
            let n = (before ? sentence[..<r.lowerBound] : sentence[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: "のでにへと的在离離 、，,.。"))
            // Here itself is no name: "附近" alone, "この近く".
            let rest = Heard.inEnglish(n).split(separator: " ").filter { !known.contains($0.lowercased()) && $0.first?.isNumber != true }.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: "のでにへと的在离離去 、，,.。"))
            if rest.count > 1, !["この", "ここ", "我", "这里", "這裡", "这", "這", "ฉัน", "นี้", "บ้าน"].contains(rest) { return (rest, true) }
        }
        return nil
    }
    /// Whether every word is one that says what to look for, how or when: then it is a wish and no name.
    static func plain(_ sentence: String) -> Bool {
        template(sentence).says && !Heard.inEnglish(sentence).split { !$0.isLetter && !$0.isNumber }.contains { !known.contains($0.lowercased()) && $0.first?.isNumber != true }
    }
    /// The name as it is looked for, and without a word that may only have been meant as "big" or "hidden".
    var names: [String] {
        guard let near else { return [] }
        let w = near.split(separator: " ")
        return w.count > 1 && Self.loose.contains(w[0].lowercased()) ? [near, w.dropFirst().joined(separator: " ")] : [near]
    }

    /// What was understood, a word or two each: "Lakes", "quiet", "near Tahoe".
    var parts: [String] {
        var p: [String] = []
        switch want {
        case .anything: p.append(mood == .aboveClouds ? "" : tr("Places"))
        case .water: p.append(tr("Places to swim"))
        case .forest: p.append(tr("Forests"))
        case .castle: p.append(tr("Castles"))
        case .run: p.append(tr("Run"))
        case .ride: p.append(tr("Ride"))
        default: p.append(mood == .aboveClouds ? "" : kinds[0].title)
        }
        switch mood {
        case .aboveClouds:
            p.append(tr("Above the clouds"))
            if light == .sunrise { p.append(tr("at sunrise")) } else if light == .sunset { p.append(tr("at sunset")) }
        case .sunset: p.append(tr("at sunset"))
        case .sunrise: p.append(tr("at sunrise"))
        case .quiet: p.append(tr("quiet"))
        case .snow: p.append(tr("snow"))
        case .none: break
        }
        switch effort { case .easy: p.append(tr("easy")); case .hard: p.append(tr("hard")); default: break }
        if let place = spot?.name ?? near.map({ $0.capitalized(with: Tongue.locale) }) { p.append(spot.map { $0.wide > 60_000 } == true ? tr("in \(place)") : tr("near \(place)")) }
        switch when { case .today: p.append(tr("today")); case .tomorrow: p.append(tr("tomorrow")); case .weekend: p.append(tr("this weekend")); case .week: break }
        if let weekday { var c = Calendar(identifier: .gregorian); c.locale = Tongue.locale; p.append(c.standaloneWeekdaySymbols[weekday - 1]) }
        return p.filter { !$0.isEmpty }
    }
}
