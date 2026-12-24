import Foundation

/// One outing, ready to send to friends. Every time and number in it came from a tool or the sun maths.
struct Person: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    var phone: String?
    var initials: String { name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased() }
}

struct Plan: Codable, Sendable, Identifiable, Hashable {
    struct Step: Codable, Sendable, Hashable { var time: Date; var title: String; var detail: String }
    var id = UUID()
    var placeID: String, placeName: String, kind: Kind
    var lat: Double, lon: Double
    var ele: Double?
    var shot: Shot?
    var moment: Date
    var momentName: String
    var steps: [Step] = []
    var driveMinutes: Int?, driveMetres: Double?
    var walkMinutes: Int?, walkMetres: Double?
    var coffee: String?
    var parking: String?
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

    /// "In 2 days, 4 hr", "In 17 min"; seconds only in the last minute, "In 51 sec".
    static func countdown(to moment: Date, now: Date = .now) -> String {
        let left = moment.timeIntervalSince(now)
        if left <= 0 { return "Started" }
        let units: Set<Duration.UnitsFormatStyle.Unit> = left < 60 ? [.seconds] : left < 86_400 ? [.hours, .minutes] : [.days, .hours]
        return "In " + Duration.seconds(left.rounded(.down)).formatted(.units(allowed: units, width: .abbreviated, maximumUnitCount: 2, fractionalPart: .hide(rounded: .down)))
    }
}

/// What the plan needs to know about getting there, from Apple Maps.
struct Legs: Codable, Equatable, Sendable {
    var driveSeconds: Double?, driveMetres: Double?
    var walkSeconds: Double?, walkMetres: Double?
    var parkingName: String?
    var coffeeName: String?, coffeeTown: String?
    var drive: [[Double]] = [], walk: [[Double]] = []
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

enum PlanMath {
    /// Parking, and setting up once there.
    static let park: TimeInterval = 10 * 60, setUp: TimeInterval = 10 * 60

    /// How long before the moment you must leave: the drive, parking, the walk and setting up. Until the drive is known,
    /// or when it cannot be found, it is taken from the distance as `Wish.reach` does, 0.75 km a minute.
    static func lead(_ legs: Legs?, metres: Double) -> TimeInterval {
        let minutes = { (s: Double) in (s / 60).rounded(.up) * 60 }
        return minutes(legs?.driveSeconds ?? metres / 750 * 60) + park + minutes(legs?.walkSeconds ?? 0) + setUp
    }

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
    static func fitting(_ wish: Wish, sky: SkyCall?, hours: [SkyHour], lat: Double, lon: Double, now: Date, lead: TimeInterval) -> Date {
        moment(for: wish, sky: sky, hours: hours, lat: lat, lon: lon, now: now, ready: lead)?.0 ?? reachable(now: now, lead: lead, lat: lat, lon: lon)
    }

    /// "10:25 AM", with the weekday when it is not today.
    static func say(_ t: Date, now: Date, calendar: Calendar = .current) -> String {
        let clock = t.formatted(date: .omitted, time: .shortened)
        return calendar.isDate(t, inSameDayAs: now) ? clock : "\(t.formatted(.dateTime.weekday(.wide))) \(clock)"
    }

    /// Said when the time someone chose can no longer be made.
    static func lateLine(_ t: Date, next: Date, legs: Legs?, now: Date) -> String {
        let drive = legs?.driveSeconds.map { " The drive is \(Int(($0 / 60).rounded(.up))) min." } ?? ""
        return "You can’t get there by \(say(t, now: now)).\(drive) The next time you can make is \(say(next, now: now))."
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

    /// The moment the outing is for, and its name: sunrise, sunset, golden hour or the best hour for clouds below.
    /// Picks the day with the least rain and wind when hours are known, else the first day there is time for.
    static func moment(for wish: Wish, sky: SkyCall?, hours: [SkyHour], lat: Double, lon: Double, now: Date, ready: TimeInterval, calendar: Calendar = .current) -> (Date, String)? {
        if wish.mood == .aboveClouds, let hour = sky?.hour, hour > now + ready { return (hour, "Clouds below, best chance") }
        let options: [(Date, String)] = days(wish.when, now: now, calendar: calendar).compactMap { day in
            switch wish.mood {
            case .sunrise, .aboveClouds: Sun.rise(on: day, lat: lat, lon: lon, calendar: calendar).map { ($0, "Sunrise") }
            case .sunset: Sun.set(on: day, lat: lat, lon: lon, calendar: calendar).map { ($0, "Sunset") }
            default: Sun.golden(on: day, lat: lat, lon: lon, calendar: calendar).evening.map { ($0.lowerBound, "Golden hour") }
            }
        }.filter { $0.0 > now + ready }
        guard !hours.isEmpty else { return options.first }
        func cost(_ t: Date) -> Double {
            guard let h = hours.min(by: { abs($0.date.timeIntervalSince(t)) < abs($1.date.timeIntervalSince(t)) }),
                  abs(h.date.timeIntervalSince(t)) < 3 * 3600 else { return 9 }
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
        let near = { (s: Date?) in s.map { abs($0.timeIntervalSince(t)) <= 45 * 60 } ?? false }
        if near(Sun.rise(on: t, lat: lat, lon: lon, calendar: calendar)) { return "Sunrise" }
        if near(Sun.set(on: t, lat: lat, lon: lon, calendar: calendar)) { return "Sunset" }
        if let ele = gem.candidate.ele, let h = Sky.hour(near: t, in: hours), sky != nil, Sky.chance(h, relief: ele) != .poor { return "Clouds below" }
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
        guard let sky else { return Sky.open(h, lat: lat, lon: lon) }
        return Sky.chance(h, relief: sky.relief ?? ele ?? 0)
    }

    static func weather(_ hour: SkyHour) -> String {
        "Rain \(Int((hour.rain * 100).rounded()))%, wind " + Measurement(value: hour.wind, unit: UnitSpeed.metersPerSecond).converted(to: Locale.current.measurementSystem == .us ? .milesPerHour : .kilometersPerHour).formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0)))) + (hour.low > 0.6 ? ", low cloud" : "")
    }

    static func make(place: Gem, wish: Wish, moment: Date, momentName: String, legs: Legs, sky: SkyCall?, hours: [SkyHour]) -> Plan {
        var plan = Plan(placeID: place.id, placeName: place.name, kind: place.kind, lat: place.candidate.latitude, lon: place.candidate.longitude,
                        ele: place.candidate.ele, shot: place.shot, moment: moment, momentName: momentName, sky: sky, people: wish.people)
        // The verdict for the planned hour, judged as the sky screen judges it (audit 1).
        plan.chance = verdict(at: moment, sky: sky, hours: hours, ele: place.candidate.ele, lat: place.candidate.latitude, lon: place.candidate.longitude)
        let drive = legs.driveSeconds.map { ($0 / 60).rounded(.up) }, walk = legs.walkSeconds.map { ($0 / 60).rounded(.up) }
        plan.driveMinutes = drive.map(Int.init); plan.driveMetres = legs.driveMetres
        plan.walkMinutes = walk.map(Int.init); plan.walkMetres = legs.walkMetres
        plan.drive = legs.drive; plan.walk = legs.walk
        plan.parking = legs.parkingName.map { "Parking: \($0). Check signs for fees and hours." }
        let miles = { (m: Double) in Measurement(value: m, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road)) }
        let walkStart = moment - setUp - (walk ?? 0) * 60
        let arrive = walkStart - park
        if let drive {
            plan.steps.append(.init(time: arrive - drive * 60, title: "Leave", detail: "\(Int(drive)) min drive" + (legs.driveMetres.map { ", \(miles($0))" } ?? "")))
        } else { plan.notes.append("The driving time could not be found.") }
        plan.steps.append(.init(time: arrive, title: "Arrive", detail: legs.parkingName.map { "Park at \($0)" } ?? "Look for parking near \(place.name)"))
        if let walk, let metres = legs.walkMetres, metres > 80 {
            plan.steps.append(.init(time: walkStart, title: "Walk", detail: "\(miles(metres)), about \(Int(walk)) min"))
        }
        plan.steps.append(.init(time: moment - setUp, title: "Set up", detail: "At \(place.name)" + ([.peak, .view].contains(place.kind) ? ", facing the light" : "")))
        plan.steps.append(.init(time: moment, title: momentName, detail: place.name))
        if let coffee = legs.coffeeName {
            plan.coffee = coffee
            plan.steps.append(.init(time: moment + 30 * 60 + (walk ?? 0) * 60, title: "Coffee", detail: "\(coffee)" + (legs.coffeeTown.map { " in \($0)" } ?? "") + ", on the way back. Check it is open."))
        }
        let sunNow = Sun.altitude(at: moment, lat: plan.lat, lon: plan.lon)
        let darkWalk = Sun.altitude(at: walkStart, lat: plan.lat, lon: plan.lon) < -4 || (momentName == "Sunset" || momentName == "Golden hour") && Sun.altitude(at: moment + 3600, lat: plan.lat, lon: plan.lon) < -4
        let hour = hours.min { abs($0.date.timeIntervalSince(moment)) < abs($1.date.timeIntervalSince(moment)) }.flatMap { abs($0.date.timeIntervalSince(moment)) < 5400 ? $0 : nil }
        if let hour { plan.weather = weather(hour) }
        else { plan.notes.append("The weather for that hour could not be checked.") }
        plan.bring = bring(kind: place.kind, ele: place.candidate.ele, sunAtMoment: sunNow, darkWalk: darkWalk, rain: hour?.rain, mood: wish.mood, effort: wish.effort)
        if (place.candidate.ele ?? 0) > 1_500 || wish.effort == .hard { plan.notes.append("This one can be steep or far from help. Tell someone where you are going.") }
        return plan
    }
}

/// Plans made on this phone, kept as one JSON file in Application Support, so the Plans tab can show them.
enum PlanStore {
    static var url: URL { URL.applicationSupportDirectory.appending(path: "plans.json") }
    static func all() -> [Plan] {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-noplans") { return [] }
        if ProcessInfo.processInfo.arguments.contains("-planfixture") { return fixture() }
        if ProcessInfo.processInfo.arguments.contains("-tripfixture") { return [tripFixture()] }
        #endif
        return (try? read(Data(contentsOf: url))) ?? []
    }
    static func read(_ data: Data) throws -> [Plan] {
        try JSONDecoder().decode([Plan].self, from: data).map { p in var p = p; p.shot = p.shot?.own; return p }
    }
    /// Plans still ahead, soonest first.
    static func upcoming(_ now: Date = .now) -> [Plan] { all().filter { $0.moment > now }.sorted { $0.moment < $1.moment } }
    /// A friend's plan never takes the place of your own for the same sunrise.
    static func save(_ plan: Plan, fromFriend: Bool = false) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(fromFriend ? all().filter { $0.id != plan.id } + [plan] : merged(all(), plan)).write(to: url, options: .atomic)
    }
    static func remove(_ id: UUID) { try? JSONEncoder().encode(all().filter { $0.id != id }).write(to: url, options: .atomic) }
    /// The stored plans with this one in: a plan for the same place at the same minute replaces the old one, never a
    /// second copy (each "Plan it" makes a new id, so the same plan made twice was kept twice).
    static func merged(_ plans: [Plan], _ plan: Plan) -> [Plan] {
        let minute = { (d: Date) in Int(d.timeIntervalSinceReferenceDate / 60) }
        return plans.filter { $0.id != plan.id && !($0.placeID == plan.placeID && minute($0.moment) == minute(plan.moment)) } + [plan]
    }
    #if DEBUG
    /// -tripfixture, with `-skyfixture trip`: a summit plan two days out that was good when made, and no longer is. It
    /// has the first screenshot plan's id, so `-social` shares it.
    static func tripFixture(_ now: Date = .now) -> Plan {
        let moment = Calendar.current.date(bySettingHour: 7, minute: 20, second: 0, of: now + 2 * 86_400)!
        var plan = fixture(now)[0]
        plan.ele = 784; plan.moment = moment; plan.momentName = "Clouds below"; plan.chance = .good
        plan.sky = SkyCall(chance: .good, hour: moment, reason: "Fog below, clear above", relief: 764)
        plan.driveMinutes = 45; plan.bring = ["Water", "A warm layer"]
        plan.steps = [.init(time: moment - 75 * 60, title: "Leave", detail: "45 min drive"), .init(time: moment - 20 * 60, title: "Arrive", detail: "Look for parking near East Peak"), .init(time: moment, title: "Clouds below", detail: "East Peak")]
        return plan
    }
    /// Three different plans for screenshots: other places, days and countdowns.
    static func fixture(_ now: Date = .now) -> [Plan] {
        let cal = Calendar.current
        func at(_ days: Int, _ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: days, to: now)!)! }
        return [
            Plan(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, placeID: "fixture-east-peak", placeName: "East Peak", kind: .peak, lat: 37.9235, lon: -122.5965, moment: at(1, 7, 22), momentName: "Sunrise"),
            Plan(placeID: "fixture-davidson", placeName: "Mount Davidson", kind: .peak, lat: 37.7381, lon: -122.4528, moment: at(3, 16, 58), momentName: "Sunset"),
            Plan(id: UUID(uuidString: "00000000-0000-4000-8000-000000000003")!, placeID: "fixture-rodeo", placeName: "Rodeo Beach", kind: .beach, lat: 37.8324, lon: -122.5383, moment: at(6, 16, 20), momentName: "Golden hour"),
        ]
    }
    #endif
}

enum Planned {
    static func thisWeek(_ now: Date = .now) -> Int { UserDefaults.standard.integer(forKey: "plans " + FreeTier.week(now)) }
    static func add(_ now: Date = .now) { UserDefaults.standard.set(thisWeek(now) + 1, forKey: "plans " + FreeTier.week(now)) }
}
