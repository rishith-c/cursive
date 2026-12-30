import Foundation
import Synchronization

/// One outing, ready to send to friends. Every time and number in it came from a tool or the sun maths.
struct Person: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    var phone: String?
    var initials: String { name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased(with: Tongue.locale) }
}

struct Plan: Codable, Sendable, Identifiable, Hashable {
    /// The title is kept in English, as `momentName`, `bring` and `notes` are: code compares them. `Plan.shown` says them.
    struct Step: Codable, Sendable, Hashable { var time: Date; var title: String; var detail: String }
    var id = UUID()
    var placeID: String
    @Bare var placeName: String
    var kind: Kind
    var lat: Double, lon: Double
    var ele: Double?
    var shot: Shot?
    var moment: Date
    var momentName: String
    /// The name of the place's time zone, where it is known.
    var zone: String? = nil
    var steps: [Step] = []
    var driveMinutes: Int?, driveMetres: Double?
    var walkMinutes: Int?, walkMetres: Double?
    var coffee: String?
    var parking: String?
    /// The car park's name alone: what is said of it is put in the reader's language when it is shown.
    var park: String? = nil
    var bring: [String] = []
    var weather: String?
    var sky: SkyCall?
    /// The drive and the walk as [lat, lon] pairs, for the map.
    var drive: [[Double]] = []
    var walk: [[Double]] = []
    var people = 1
    /// Friends asked along, from contacts until accounts exist.
    var crew: [Person] = []
    /// Where the group meets: nil is "from where each of us is".
    var meet: String?
    /// The sky chance at the chosen hour, from the Sky Dial.
    var chance: SkyCall.Chance?
    var notes: [String] = []
    /// nil when the drive is not known: the first step is then the arrival.
    var leave: Date? { steps.first.flatMap { $0.title == "Leave" ? $0.time : nil } }

    /// "East Peak on Saturday": a plan's name where it is cancelled or gone; from a week ahead with its date, as in `Aim`.
    static func called(_ place: String, on moment: Date, calendar: Calendar = .current) -> String { tr("\(place) on \(day(moment, calendar: calendar))") }
    /// "Saturday", from a week ahead "Saturday, Jan 9".
    static func day(_ moment: Date, calendar cal: Calendar = .current) -> String {
        let ahead = cal.days(from: Clock.now, to: moment)
        let near = Date.FormatStyle.dateTime.weekday(.wide)
        return moment.formatted((ahead < 7 ? near : near.month(.abbreviated).day()).at(cal.timeZone))
    }
    var called: String { Self.called(placeName, on: moment, calendar: calendar) }
    /// What the others are sent once it is cancelled: "East Peak on Saturday, December 31 is off."
    var offMessage: String { tr("\(placeName) on \(moment.formatted(.dateTime.weekday(.wide).month(.wide).day().at(clock))) is off.") }

    /// "In 2 days, 4 hr", "In 17 min"; seconds only in the last minute, "In 51 sec".
    static func countdown(to moment: Date, now: Date = .now) -> String {
        left(to: moment, now: now).map { tr("In \($0)") } ?? tr("Started")
    }
    /// "2 days, 4 hr"; nil once it has begun.
    static func left(to moment: Date, now: Date) -> String? {
        let left = moment.timeIntervalSince(now)
        if left <= 0 { return nil }
        let units: Set<Duration.UnitsFormatStyle.Unit> = left < 60 ? [.seconds] : left < 86_400 ? [.hours, .minutes] : [.days, .hours]
        return Duration.seconds(left.rounded(.down)).formatted(.units(allowed: units, width: .abbreviated, maximumUnitCount: 2, fractionalPart: .hide(rounded: .down)))
    }

    /// The words a plan keeps in English, in the language of now.
    static func shown(_ english: String) -> String {
        switch english {
        case "Leave": tr("Leave")
        case "Arrive": tr("Arrive")
        case "Walk": tr("Walk##the way on foot")
        case "Set up": tr("Set up")
        case "Coffee": tr("Coffee")
        case "Sunrise": tr("Sunrise")
        case "Sunset": tr("Sunset")
        case "Golden hour": tr("Golden hour")
        case "Clouds below": tr("Clouds below")
        case "Clouds below, best chance": tr("Clouds below, best chance")
        case "Morning": tr("Morning")
        case "Afternoon": tr("Afternoon")
        case "Evening": tr("Evening")
        case "Water": tr("Water")
        case "A warm layer": tr("A warm layer")
        case "A headlamp": tr("A headlamp")
        case "A rain jacket": tr("A rain jacket")
        case "Sunscreen": tr("Sunscreen")
        case "Traction for snow": tr("Traction for snow")
        case "Shoes with good grip": tr("Shoes with good grip")
        case "Swimwear and a towel": tr("Swimwear and a towel")
        case "The driving time could not be found.": tr("The driving time could not be found.")
        case "The weather for that hour could not be checked.": tr("The weather for that hour could not be checked.")
        case "This one can be steep or far from help. Tell someone where you are going.": tr("This one can be steep or far from help. Tell someone where you are going.")
        default: Tongue.known(english)
        }
    }
}

/// What the plan needs to know about getting there, from Apple Maps.
struct Legs: Codable, Equatable, Sendable {
    var driveSeconds: Double?, driveMetres: Double?
    var walkSeconds: Double?, walkMetres: Double?
    var parkingName: String?
    var drive: [[Double]] = [], walk: [[Double]] = []
    /// What Apple Maps says about the way, in its words: an official weather warning, a toll, an unpaved road.
    var notices: [String]?
    /// How far the place is in a straight line from where this was asked: a saved place comes without its distance.
    var away: Double?
}

/// The time now. Debug: `-clock 8:53` starts it there today, `-clockspeed 60` runs it a minute a second.
enum Clock {
    #if DEBUG
    private static let started = Date.now
    private static func value(_ name: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: name).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil }
    }
    private static let from: Date = {
        guard let p = value("-clock")?.split(separator: ":").compactMap({ Int($0) }), p.count == 2 else { return started }
        return Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: started)!
    }()
    private static let speed = value("-clockspeed").flatMap(Double.init) ?? 1
    static var now: Date { from + Date.now.timeIntervalSince(started) * speed }
    #else
    static var now: Date { .now }
    #endif
}

/// A morning to be somewhere for: the one someone has just paid for, or one picked in Best mornings.
struct Aim: Hashable, Sendable {
    var date: Date
    /// "Sunrise", in English when it comes from a plan.
    var name: String
    /// The clock at its place.
    var zone = TimeZone.current
    /// "Sunrise tomorrow at 7:25 AM"; from a week ahead with its date, since ten days hold two Saturdays.
    var title: String {
        let cal = Zones.calendar(zone), ahead = cal.days(from: Clock.now, to: date)
        let name = Plan.shown(name), time = AlertPlanner.clock(date, zone)
        return ahead == 0 ? tr("\(name) today at \(time)") : ahead == 1 ? tr("\(name) tomorrow at \(time)") : tr("\(name) \(Plan.day(date, calendar: cal)) at \(time)")
    }
}

enum PlanMath {
    /// Parking, and setting up once there.
    static let park: TimeInterval = 10 * 60, setUp: TimeInterval = 10 * 60

    /// How long before the moment you must leave: the drive, parking, the walk and setting up. Until the drive is known,
    /// or when it cannot be found, it is taken from the distance as `Wish.reach` does, 0.75 km a minute.
    static func lead(_ legs: Legs?, metres: Double) -> TimeInterval {
        let minutes = { (s: Double) in (s / 60).rounded(.up) * 60 }
        return minutes(legs?.driveSeconds ?? (legs?.away ?? metres) / 750 * 60) + park + minutes(legs?.walkSeconds ?? 0) + setUp
    }

    /// When the car is parked: before the walk and the setting up.
    static func arrive(_ legs: Legs?, for moment: Date) -> Date { moment - setUp - ((legs?.walkSeconds ?? 0) / 60).rounded(.up) * 60 - park }

    /// The first time you can be there and set up, leaving now: rounded up to five minutes.
    static func earliest(now: Date, lead: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: ((now + lead).timeIntervalSinceReferenceDate / 300).rounded(.up) * 300)
    }

    /// The first time you can be there with light to see by: after last light it is the next first light.
    static func reachable(now: Date, lead: TimeInterval, lat: Double, lon: Double, calendar: Calendar = .current) -> Date {
        let first = earliest(now: now, lead: lead)
        guard Sun.altitude(at: first, lat: lat, lon: lon) < -6 else { return first }
        for d in 0..<2 {
            let day = calendar.date(byAdding: .day, value: d, to: first)!
            if let dawn = Sun.crossings(-6, on: day, lat: lat, lon: lon, calendar: calendar).rise, dawn >= first { return earliest(now: dawn, lead: 0) }
        }
        return first
    }

    /// Where a default time goes: the best moment that still fits the wish and can be reached, as `moment(for:)` picks
    /// it; only when none is left, the first time you can be there with light.
    static func fitting(_ wish: Wish, sky: SkyCall?, hours: [SkyHour], lat: Double, lon: Double, now: Date, lead: TimeInterval, calendar: Calendar = .current) -> Date {
        moment(for: wish, sky: sky, hours: hours, lat: lat, lon: lon, now: now, ready: lead, calendar: calendar)?.0 ?? reachable(now: now, lead: lead, lat: lat, lon: lon, calendar: calendar)
    }

    /// "10:25 AM", with the weekday when it is not today.
    static func say(_ t: Date, now: Date, calendar: Calendar = .current) -> String {
        let clock = AlertPlanner.clock(t, calendar.timeZone)
        return calendar.isDate(t, inSameDayAs: now) ? clock : "\(t.formatted(.dateTime.weekday(.wide).at(calendar.timeZone))) \(clock)"
    }

    /// When to leave, on the phone's clock: "5:50 AM", and "Fri, 11:30 PM" where that is another day than the moment's there.
    static func leaving(_ t: Date, for moment: Date, there: TimeZone) -> String {
        let day: Set<Calendar.Component> = [.year, .month, .day]
        let same = Calendar.current.dateComponents(day, from: t) == Zones.calendar(there).dateComponents(day, from: moment)
        return same ? AlertPlanner.clock(t, .current) : BestMornings.brief(t, now: Clock.now, zone: .current)
    }

    /// Said when the time someone chose can no longer be made.
    static func lateLine(_ t: Date, next: Date, legs: Legs?, now: Date, calendar: Calendar = .current) -> String {
        let drive = legs?.driveSeconds.map { tr("The drive is \(Int(($0 / 60).rounded(.up))) min.") }
        return [tr("You can’t get there by \(say(t, now: now, calendar: calendar))."), drive, tr("The next time you can make is \(say(next, now: now, calendar: calendar)).")].compactMap { $0 }.joined(separator: " ")
    }

    /// The days a wish allows, from `now`.
    static func days(_ when: Wish.When, now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let week = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: today)! }
        switch when {
        case .today: return [today]
        case .tomorrow: return [week[1]]
        case .weekend: return week.filter { calendar.isDateInWeekend($0) }
        case .week: return week
        }
    }

    /// The same for a whole wish: a day by its name is today or up to a week from today, and what comes first is meant.
    static func days(_ wish: Wish, now: Date, calendar: Calendar = .current) -> [Date] {
        guard let named = wish.weekday else { return days(wish.when, now: now, calendar: calendar) }
        let today = calendar.startOfDay(for: now)
        return (0...7).map { calendar.date(byAdding: .day, value: $0, to: today)! }.filter { calendar.component(.weekday, from: $0) == named }
    }
    /// Whether a time is on a day the wish allows.
    static func allows(_ wish: Wish, _ t: Date, now: Date, calendar: Calendar = .current) -> Bool {
        !wish.dated || days(wish, now: now, calendar: calendar).contains { calendar.isDate(t, inSameDayAs: $0) }
    }

    /// The moment the outing is for, and its name: sunrise, sunset, golden hour or the best hour for clouds below.
    /// Picks the day with the least rain and wind when hours are known, else the first day there is time for.
    static func moment(for wish: Wish, sky: SkyCall?, hours: [SkyHour], lat: Double, lon: Double, now: Date, ready: TimeInterval, calendar: Calendar = .current) -> (Date, String)? {
        if wish.mood == .aboveClouds, let hour = sky?.hour, hour > now + ready, allows(wish, hour, now: now, calendar: calendar) { return (hour, "Clouds below, best chance") }
        let options: [(Date, String)] = days(wish, now: now, calendar: calendar).compactMap { day in
            switch wish.light ?? wish.mood {
            case .sunrise, .aboveClouds: Sun.rise(on: day, lat: lat, lon: lon, calendar: calendar).map { ($0, "Sunrise") }
            case .sunset: Sun.set(on: day, lat: lat, lon: lon, calendar: calendar).map { ($0, "Sunset") }
            default: Sun.golden(on: day, lat: lat, lon: lon, calendar: calendar).evening.map { ($0.lowerBound, "Golden hour") }
            }
        }.filter { $0.0 > now + ready }
        guard !hours.isEmpty, wish.weekday == nil else { return options.first }
        func cost(_ t: Date) -> Double {
            guard let h = hours.min(by: { abs($0.date.timeIntervalSince(t)) < abs($1.date.timeIntervalSince(t)) }),
                  abs(h.date.timeIntervalSince(t)) < 3 * 3600 else { return 9 }
            // A day nobody knows yet is better than one with lightning or ice.
            if h.danger != nil { return 10 }
            return h.rain * 3 + min(h.wind, 15) / 15 + (wish.mood == .aboveClouds ? 0 : h.low * 0.5)
        }
        return options.min { cost($0.0) < cost($1.0) }
    }

    /// What to bring, from the place, the light and the weather.
    static func bring(kind: Kind, ele: Double?, sunAtMoment: Double, darkWalk: Bool, rain: Double?, mood: Wish.Mood, effort: Wish.Effort) -> [String] {
        var list = ["Water"]
        if (ele ?? 0) >= 300 || sunAtMoment < 10 || [.peak, .view].contains(kind) { list.append("A warm layer") }
        if darkWalk { list.append("A headlamp") }
        if (rain ?? 0) >= 0.3 { list.append("A rain jacket") }
        if sunAtMoment > 30 { list.append("Sunscreen") }
        if mood == .snow { list.append("Traction for snow") } else if effort == .hard { list.append("Shoes with good grip") }
        if [.swim, .hotSpring].contains(kind) { list.append("Swimwear and a towel") }
        return list
    }

    /// Builds the timeline backwards from the moment. Nothing is guessed: a missing leg is left out and said in notes.
    /// What to call an hour someone picked on the Sky Dial.
    static func name(for t: Date, gem: Gem, sky: SkyCall?, hours: [SkyHour], lat: Double, lon: Double, calendar: Calendar = .current) -> String {
        // The sun is named only for its own minutes: golden hour begins up to 41 minutes before the sunset.
        let off = { (s: Date?) in s.map { abs($0.timeIntervalSince(t)) } ?? .infinity }
        let rise = off(Sun.rise(on: t, lat: lat, lon: lon, calendar: calendar)), set = off(Sun.set(on: t, lat: lat, lon: lon, calendar: calendar))
        if rise < 150 { return "Sunrise" }
        if set < 150 { return "Sunset" }
        if let sky, let v = verdict(at: t, sky: sky, hours: hours, ele: gem.candidate.ele, lat: lat, lon: lon), v != .poor { return "Clouds below" }
        // Half a degree more than `Sun.golden` has: a time is chosen by the whole minute.
        if min(rise, set) <= 45 * 60, (-4.5...6.5).contains(Sun.altitude(at: t, lat: lat, lon: lon)) { return "Golden hour" }
        switch calendar.component(.hour, from: t) {
        case ..<12: return "Morning"
        case 12..<17: return "Afternoon"
        default: return "Evening"
        }
    }

    /// The one verdict for an hour at a place: above the clouds with the answer's relief when there is an answer,
    /// else how open the sky is. Nil when the forecast does not reach the hour.
    static func verdict(at t: Date, sky: SkyCall?, hours: [SkyHour], ele: Double?, lat: Double, lon: Double) -> SkyCall.Chance? {
        guard let h = Sky.hour(near: t, in: hours) else { return nil }
        guard let sky else { return Sky.open(h, at: t, lat: lat, lon: lon) }
        return Sky.chance(h, at: t, relief: sky.relief ?? ele ?? 0, lat: lat, lon: lon)
    }

    static func weather(_ hour: SkyHour) -> String {
        let rain = Int((hour.rain * 100).rounded()), wind = Measurement(value: hour.wind, unit: UnitSpeed.metersPerSecond).converted(to: Locale.current.measurementSystem == .metric ? .kilometersPerHour : .milesPerHour).formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
        return hour.low > 0.6 ? tr("Rain \(rain)%, wind \(wind), low cloud") : tr("Rain \(rain)%, wind \(wind)")
    }

    static func make(place: Gem, wish: Wish, moment: Date, momentName: String, legs: Legs, sky: SkyCall?, hours: [SkyHour]) -> Plan {
        var plan = Plan(placeID: place.id, placeName: place.name, kind: place.kind, lat: place.candidate.latitude, lon: place.candidate.longitude,
                        ele: place.candidate.ele, shot: place.shot, moment: moment, momentName: momentName, zone: place.candidate.zone ?? Zones.sure(nil, lat: place.candidate.latitude, lon: place.candidate.longitude)?.identifier,
                        sky: sky, people: wish.people)
        // The verdict for the planned hour, judged as the sky screen judges it (audit 1).
        plan.chance = verdict(at: moment, sky: sky, hours: hours, ele: place.candidate.ele, lat: place.candidate.latitude, lon: place.candidate.longitude)
        let drive = legs.driveSeconds.map { ($0 / 60).rounded(.up) }, walk = legs.walkSeconds.map { ($0 / 60).rounded(.up) }
        plan.driveMinutes = drive.map(Int.init); plan.driveMetres = legs.driveMetres
        plan.walkMinutes = walk.map(Int.init); plan.walkMetres = legs.walkMetres
        plan.drive = legs.drive; plan.walk = legs.walk; plan.park = legs.parkingName
        plan.parking = legs.parkingName.map { tr("Parking: \($0). Check signs for fees and hours.") }
        let miles = Gem.distance
        let walkStart = moment - setUp - (walk ?? 0) * 60
        let arrive = walkStart - park
        if let drive {
            plan.steps.append(.init(time: arrive - drive * 60, title: "Leave", detail: tr("\(Int(drive)) min drive") + (legs.driveMetres.map { ", \(miles($0))" } ?? "")))
        } else { plan.notes.append("The driving time could not be found.") }
        plan.steps.append(.init(time: arrive, title: "Arrive", detail: legs.parkingName.map { tr("Park at \($0)") } ?? tr("Look for parking near \(place.name)")))
        if let walk, let metres = legs.walkMetres, metres > 80 {
            plan.steps.append(.init(time: walkStart, title: "Walk", detail: tr("\(miles(metres)), about \(Int(walk)) min")))
        }
        plan.steps.append(.init(time: moment - setUp, title: "Set up", detail: [.peak, .view].contains(place.kind) ? tr("At \(place.name), facing the light") : tr("At \(place.name)")))
        plan.steps.append(.init(time: moment, title: momentName, detail: place.name))
        let sunNow = Sun.altitude(at: moment, lat: plan.lat, lon: plan.lon)
        let darkWalk = Sun.altitude(at: walkStart, lat: plan.lat, lon: plan.lon) < -4 || Sun.altitude(at: moment + 3600, lat: plan.lat, lon: plan.lon) < -4
        let hour = hours.min { abs($0.date.timeIntervalSince(moment)) < abs($1.date.timeIntervalSince(moment)) }.flatMap { abs($0.date.timeIntervalSince(moment)) < 5400 ? $0 : nil }
        if let hour { plan.weather = weather(hour) }
        else { plan.notes.append("The weather for that hour could not be checked.") }
        plan.bring = bring(kind: place.kind, ele: place.candidate.ele, sunAtMoment: sunNow, darkWalk: darkWalk, rain: hour?.rain, mood: wish.mood, effort: wish.effort)
        if (place.candidate.ele ?? 0) > 1_500 || wish.effort == .hard { plan.notes.append("This one can be steep or far from help. Tell someone where you are going.") }
        return plan
    }
}

/// What a plan from outside may be. The server keeps what it is sent, and anybody can send it something by hand.
extension Plan {
    /// The place and every point of its ways are on the map. With any other number the app would stop at each start.
    var onEarth: Bool {
        let there = { (lat: Double, lon: Double) in abs(lat) <= 85 && abs(lon) <= 180 }
        return there(lat, lon) && (drive + walk).allSatisfy { $0.count == 2 && there($0[0], $0[1]) }
    }
    /// Somebody else's plan as this phone takes it in: under the id the server knows it by, or it could take the place of
    /// one of your own, and without people, a photo or a drive of the sender's choosing. Nil when it cannot be a plan.
    func received(as id: UUID, now: Date = .now) -> Plan? {
        let day = 86_400.0, path = walk.points, words = [placeID, placeName, momentName, zone, coffee, parking, park, weather, meet, sky?.reason].compactMap { $0 } + bring + notes + steps.flatMap { [$0.title, $0.detail] }
        guard onEarth, abs(moment.timeIntervalSince(now)) < 800 * day, steps.allSatisfy({ abs($0.time.timeIntervalSince(moment)) < 7 * day }), sky?.hour.map({ abs($0.timeIntervalSince(now)) < 800 * day }) ?? true,
              (-500...9_000).contains(ele ?? 0), (-9_500...9_500).contains(sky?.relief ?? 0), (0...1_000_000).contains(walkMetres ?? 0), (0...20_000).contains(walkMinutes ?? 0), (0...1_000).contains(people),
              // A path that jumps round the earth would keep its page busy for half an hour.
              walk.count <= 20_000, zip(path, path.dropFirst()).reduce(0, { $0 + $1.0.distance(to: $1.1) }) <= 200_000, words.count <= 200, words.allSatisfy({ $0.utf8.count <= 2_000 }) else { return nil }
        var p = forFriends
        p.id = id; p.placeName = placeName.plain; p.momentName = momentName.plain
        p.coffee = coffee?.plain; p.parking = parking?.plain; p.park = park?.plain; p.weather = weather?.plain; p.meet = meet?.plain; p.sky?.reason = sky?.reason.plain ?? ""
        p.bring = bring.map(\.plain); p.notes = notes.map(\.plain)
        p.steps = p.steps.map { .init(time: $0.time, title: $0.title.plain, detail: $0.detail.plain) }
        // Again, now that the titles are clean: when to leave is worked out on this phone.
        p.steps.removeAll { $0.title == "Leave" }
        return p
    }
}

/// Plans made on this phone, kept as one JSON file in Application Support, so the Plans tab can show them.
enum PlanStore {
    static var url: URL { URL.applicationSupportDirectory.appending(path: "plans.json") }
    /// Plans removed since the app started.
    private static let gone = Mutex<Set<UUID>>([])
    private static func isGone(_ id: UUID) -> Bool { gone.withLock { $0.contains(id) } }
    static func all() -> [Plan] {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-noplans") { return [] }
        if ProcessInfo.processInfo.arguments.contains("-planfixture") { return fixture().filter { !isGone($0.id) } }
        if ProcessInfo.processInfo.arguments.contains("-tripfixture") { return [tripFixture()].filter { !isGone($0.id) } }
        #endif
        return (try? read(Data(contentsOf: url))) ?? []
    }
    static func read(_ data: Data) throws -> [Plan] {
        try JSONDecoder().decode([Plan].self, from: data).filter(\.onEarth).map { p in var p = p; p.shot = p.shot?.own; return p }
    }
    /// Plans still ahead, soonest first.
    static func upcoming(_ now: Date = .now) -> [Plan] { all().filter { $0.moment > now }.sorted { $0.moment < $1.moment } }
    /// A friend's plan never takes the place of your own for the same sunrise. False when it could not be written, as on a
    /// full phone.
    @discardableResult static func save(_ plan: Plan, fromFriend: Bool = false) -> Bool {
        // SkyMessage saves its plan again once the forecast is there, also when its page has closed. Cancelled on that
        // page, the plan would be back.
        if Task.isCancelled, isGone(plan.id) { return true }
        gone.withLock { _ = $0.remove(plan.id) }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do { try JSONEncoder().encode(fromFriend ? all().filter { $0.id != plan.id } + [plan] : merged(all(), plan)).write(to: url, options: .atomic); Glances.soon(); return true }
        catch { return false }
    }
    static func remove(_ id: UUID) {
        gone.withLock { _ = $0.insert(id) }
        #if DEBUG
        // The fixtures are not the phone's plans: nothing of them is written.
        if ProcessInfo.processInfo.arguments.contains(where: ["-planfixture", "-tripfixture"].contains) { return }
        #endif
        try? JSONEncoder().encode(all().filter { $0.id != id }).write(to: url, options: .atomic)
        Glances.soon()
    }
    /// The stored plans with this one in: a plan for the same place at the same minute replaces the old one, never a
    /// second copy (each "Plan it" makes a new id, so the same plan made twice was kept twice).
    static func merged(_ plans: [Plan], _ plan: Plan) -> [Plan] { plans.filter { $0.id != plan.id && !same($0, plan) } + [plan] }
    private static func same(_ a: Plan, _ b: Plan) -> Bool {
        let minute = { (d: Date) in Int(d.timeIntervalSinceReferenceDate / 60) }
        return a.placeID == b.placeID && minute(a.moment) == minute(b.moment)
    }
    /// The plan already made for a message's morning, with its friends, its drive and where to meet: that one opens, and
    /// the message's own never takes its place.
    static func kept(for plan: Plan, in plans: [Plan] = all()) -> Plan? { plans.first { same($0, plan) } }
    #if DEBUG
    /// -tripfixture, with `-skyfixture trip`: a summit plan two days out that was good when made, and no longer is. It
    /// has the first screenshot plan's id, so `-social` shares it.
    static func tripFixture(_ now: Date = .now) -> Plan {
        let moment = Calendar.current.date(bySettingHour: 7, minute: 20, second: 0, of: now + 2 * 86_400)!
        var plan = fixture(now)[0]
        plan.ele = 784; plan.moment = moment; plan.momentName = "Clouds below"; plan.chance = .good
        plan.sky = SkyCall(chance: .good, hour: moment, reason: "Fog below, clear above", relief: 764)
        plan.driveMinutes = 45; plan.bring = ["Water", "A warm layer"]
        plan.steps = [.init(time: moment - 65 * 60, title: "Leave", detail: "45 min drive"), .init(time: moment - 20 * 60, title: "Arrive", detail: "Look for parking near East Peak"), .init(time: moment, title: "Clouds below", detail: "East Peak")]
        return plan
    }
    /// Three different plans for screenshots: other places, days and countdowns.
    static func fixture(_ now: Date = .now) -> [Plan] {
        let cal = Calendar.current
        func at(_ days: Int, _ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: days, to: now)!)! }
        return [
            Plan(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, placeID: "fixture-east-peak", placeName: "East Peak", kind: .peak, lat: 37.9235, lon: -122.5965, moment: at(1, 7, 22), momentName: "Sunrise"),
            Plan(id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!, placeID: "fixture-davidson", placeName: "Mount Davidson", kind: .peak, lat: 37.7381, lon: -122.4528, moment: at(3, 16, 58), momentName: "Sunset"),
            Plan(id: UUID(uuidString: "00000000-0000-4000-8000-000000000003")!, placeID: "fixture-rodeo", placeName: "Rodeo Beach", kind: .beach, lat: 37.8324, lon: -122.5383, moment: at(6, 16, 20), momentName: "Golden hour"),
        ]
    }
    #endif
}

enum Planned {
    static func thisWeek(_ now: Date = .now) -> Int { UserDefaults.standard.integer(forKey: "plans " + FreeTier.week(now)) }
    static func add(_ now: Date = .now) { UserDefaults.standard.set(thisWeek(now) + 1, forKey: "plans " + FreeTier.week(now)) }
}
