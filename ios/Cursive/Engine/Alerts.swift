import Foundation

/// Where the person sets off from: the last place Cursive was open. Kept on this phone only while a place is watched or
/// a plan is coming, rounded to about 100 m.
struct Home: Codable, Equatable, Sendable {
    var lat: Double, lon: Double
    /// Metres above the sea, 0 when not known: a summit is judged by its height above here, as in an answer.
    var ground = 0.0
    init(lat: Double, lon: Double, ground: Double = 0) {
        self.lat = (lat * 1_000).rounded() / 1_000; self.lon = (lon * 1_000).rounded() / 1_000; self.ground = ground.rounded()
    }
    func metres(lat: Double, lon: Double) -> Double {
        hypot(lat - self.lat, (lon - self.lon) * cos(lat * .pi / 180)) * 111_320
    }
}

/// A place whose sky is watched.
struct Watched: Codable, Equatable, Sendable, Identifiable {
    var id: String, name: String, kind: Kind
    var lat: Double, lon: Double
    var ele: Double?
    var area: String?
    var shot: Shot?
    /// The drive and walk, and where they were measured from.
    var legs: Legs?
    var from: Home?
    /// The name of its time zone, where a map said it.
    var zone: String? = nil

    init(_ gem: Gem) {
        id = gem.id; name = gem.name; kind = gem.kind; lat = gem.candidate.latitude; lon = gem.candidate.longitude
        ele = gem.candidate.ele; area = gem.area; shot = gem.shot; zone = gem.candidate.zone
    }
    /// What it is watched for: only above the clouds where it can stand well above them, else a colourful sunrise or
    /// sunset. Worked out each time, since it depends on how high the person's home is.
    func events(relief: Double?) -> [SkyEvent] { (relief ?? 0) >= Sky.goodRelief ? [.aboveClouds] : [.sunrise, .sunset] }
    func gem(from home: Home?) -> Gem {
        Gem(candidate: Candidate(id: id, name: name, kind: kind, metres: home?.metres(lat: lat, lon: lon) ?? 0, latitude: lat, longitude: lon, ele: ele, zone: zone), area: area, shot: shot)
    }
    /// The measured drive, while the person is still about where it was measured from.
    func legs(from home: Home?) -> Legs? {
        guard let home, let from, from.metres(lat: home.lat, lon: home.lon) < 2_000 else { return nil }
        return legs
    }
    /// The place's own day, for finding its sunrise and sunset. Where its clock is not known, the phone's serves nearby;
    /// far away, the clock that fits the longitude.
    func calendar(_ phone: Calendar, at t: Date) -> Calendar {
        if let there = Zones.sure(zone, lat: lat, lon: lon) { var c = phone; c.timeZone = there; return c }
        let solar = Int((lon / 15).rounded()) * 3600
        guard abs(phone.timeZone.secondsFromGMT(for: t) - solar) > 3 * 3600 else { return phone }
        var c = phone; c.timeZone = TimeZone(secondsFromGMT: solar) ?? phone.timeZone; return c
    }
}

/// One place at one time with a good sky, and the plan for it.
struct SkyPick: Codable, Equatable, Sendable, Identifiable {
    var event: SkyEvent
    /// What the forecast shows, "Fog below, clear above".
    var words: String
    /// The more above the clouds, or the more colour, the higher.
    var score: Double
    var plan: Plan
    var id: UUID { plan.id }
    /// For a Friday: told in Thursday's message, but not one of the weekend's three.
    var friday: Bool { Calendar(identifier: .gregorian).component(.weekday, from: plan.moment) == 6 }
    /// The same place and hour, whatever else changed.
    func same(_ o: SkyPick) -> Bool { plan.placeID == o.plan.placeID && event == o.event && abs(plan.moment.timeIntervalSince(o.plan.moment)) < 5400 }
}

/// One local notification.
struct SkyAlert: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var send: Date
    var title: String, body: String
    /// One for an evening's message. The weekend's: a good Friday first, if there is one, then up to three places, best first.
    var picks: [SkyPick]
    var weekend: Bool { id.hasPrefix("weekend") }
}

/// Decides which messages should be waiting. A pure function of what is passed in: no clock, network or settings.
enum AlertPlanner {
    struct Changes: Equatable, Sendable {
        var add: [SkyAlert] = [], replace: [SkyAlert] = [], remove: [String] = []
        /// The list after these changes.
        func applied(to list: [SkyAlert]) -> [SkyAlert] {
            let gone = Set(remove + replace.map(\.id))
            return (list.filter { !gone.contains($0.id) } + replace + add).sorted { $0.send < $1.send }
        }
    }

    /// 7 pm the evening before; and an hour before leaving when that is sooner. Good news after 7 is still sent until
    /// 9 pm, if leaving is at least a night's sleep away.
    static let evening = 19, latest = 21, sleep: TimeInterval = 8 * 3600, thursday = 18, notice: TimeInterval = 3600
    /// Rare, or people turn it off: at most two messages in any seven days, the weekend's among them.
    static let most = 2, span = 7

    /// The times of the messages of the last week, `before` and those of `alerts` since sent. Kept beside the alerts,
    /// which are dropped once their moment is over or their sky turns bad.
    static func sent(_ before: [Date], _ alerts: [SkyAlert], now: Date) -> [Date] {
        Set(before + alerts.map(\.send)).filter { $0 <= now && $0 > now - Double(span + 1) * 86_400 }.sorted()
    }

    /// Whether a message may go on the day of `t`: none goes that day yet, and no seven days in a row would hold more
    /// than `most`.
    private static func room(_ t: Date, among others: [Date], _ cal: Calendar) -> Bool {
        let taken = Set(others.map(cal.startOfDay)), day = cal.startOfDay(for: t)
        guard !taken.contains(day) else { return false }
        let days = (taken + [day]).sorted()
        return days.indices.dropLast(most).allSatisfy { cal.dateComponents([.day], from: days[$0], to: days[$0 + most]).day! >= span }
    }

    /// `watched` are the places this account may watch. A place with no entry in `forecasts` could not be checked this
    /// time: what is already scheduled for it stays. `nearby` are more places for the weekend only. `sent` are the times
    /// of the last week's messages (`sent(_:_:now:)`).
    static func changes(watched: [Watched], nearby: [Watched] = [], forecasts: [String: [SkyHour]], now: Date, zone: TimeZone, home: Home?, scheduled: [SkyAlert], sent: [Date] = []) -> Changes {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        let all = watched + nearby.filter { n in !watched.contains { $0.id == n.id } }
        let unchecked = Set(all.map(\.id).filter { forecasts[$0] == nil })
        let fresh = all.flatMap { p in picks(p, hours: forecasts[p.id] ?? [], now: now, calendar: cal, home: home) }
        func good(_ p: SkyPick) -> Bool { unchecked.contains(p.plan.placeID) || fresh.contains { $0.same(p) } }

        var wanted: [String: SkyAlert] = [:]
        // The evenings: the best pick of each, among the watched places.
        let mine = Set(watched.map(\.id))
        let kept = scheduled.filter { $0.send > now }.flatMap(\.picks).filter { unchecked.contains($0.plan.placeID) }
        var evenings: [String: (send: Date, pick: SkyPick)] = [:]
        for p in fresh + kept where mine.contains(p.plan.placeID) {
            guard let send = send(for: p, home: home, now: now, calendar: cal) else { continue }
            let id = "sky-" + day(send, cal)
            if let have = evenings[id], !better(p, have.pick) { continue }
            evenings[id] = (send, p)
        }
        var taken = Self.sent(sent, scheduled, now: now)
        // Thursday: the best three places of Saturday and Sunday, each at its best hour. It is that day's only message,
        // so a good Friday at a watched place is named first in it. It takes its room before the evenings do, or a week
        // of good mornings would use both messages up before every Thursday.
        if let six = nextThursday(now, cal) {
            let pool = (fresh + kept).sorted(by: better)
            func on(_ days: Int, _ p: SkyPick) -> Bool { cal.isDate(p.plan.moment, inSameDayAs: cal.date(byAdding: .day, value: days, to: six)!) }
            var three: [SkyPick] = []
            for p in pool where (on(2, p) || on(3, p)) && leave(p, home: home) > six + notice {
                if !three.contains(where: { $0.plan.placeID == p.plan.placeID }), three.count < 3 { three.append(p) }
            }
            let friday = pool.first { on(1, $0) && mine.contains($0.plan.placeID) && leave($0, home: home) - notice > now }
            let send = friday.map { min(six, leave($0, home: home) - notice) } ?? six, id = "weekend-" + day(six, cal)
            if !three.isEmpty, room(send, among: taken, cal) {
                wanted[id] = message(id, send: send, picks: (friday.map { [$0] } ?? []) + three, calendar: cal); taken.append(send)
            }
        }
        // The better evening first, and between equals the sooner.
        for (id, e) in evenings.sorted(by: { a, b in better(a.value.pick, b.value.pick) }) where room(e.send, among: taken, cal) {
            wanted[id] = message(id, send: e.send, picks: [e.pick], calendar: cal); taken.append(e.send)
        }

        var out = Changes()
        for old in scheduled {
            if old.send <= now {
                // Already sent: it stays in Notification Centre while a pick of it is ahead and still good.
                if !old.picks.contains(where: { $0.plan.moment > now && good($0) }) { out.remove.append(old.id) }
            } else if let new = wanted[old.id] {
                if new.title != old.title || new.body != old.body || new.send != old.send || !zip(new.picks, old.picks).allSatisfy({ $0.same($1) && $0.plan.leave == $1.plan.leave }) || new.picks.count != old.picks.count { out.replace.append(new) }
            } else { out.remove.append(old.id) }
        }
        out.add = wanted.values.filter { w in !scheduled.contains { $0.id == w.id } }.sorted { $0.send < $1.send }
        return out
    }

    /// Every good moment of a place in the days its forecast covers.
    static func picks(_ place: Watched, hours: [SkyHour], now: Date, calendar phone: Calendar, home: Home?) -> [SkyPick] {
        guard !hours.isEmpty else { return [] }
        let cal = place.calendar(phone, at: now), gem = place.gem(from: home), legs = place.legs(from: home)
        let relief = place.ele.map { $0 - (home?.ground ?? 0) }
        return (0..<8).flatMap { d -> [SkyPick] in
            let start = cal.date(byAdding: .day, value: d, to: cal.startOfDay(for: now))!
            return place.events(relief: relief).compactMap { event in
                let day = SkyDay(start: start, lat: place.lat, lon: place.lon, relief: event == .aboveClouds ? relief : nil, hours: hours, calendar: cal)
                guard let m = day.moment(event), m.good, m.date > now else { return nil }
                let sky = event == .aboveClouds ? relief.map { Sky.aboveClouds([m.hour], relief: $0, lat: place.lat, lon: place.lon, now: .distantPast) } : nil
                let name = PlanMath.name(for: m.date, gem: gem, sky: sky, hours: hours, lat: place.lat, lon: place.lon, calendar: cal)
                let plan = PlanMath.make(place: gem, wish: Wish(), moment: m.date, momentName: name, legs: legs ?? Legs(), sky: sky, hours: hours)
                let words = event == .aboveClouds ? tr("Fog below, clear above") : tr("Some cloud to catch the light, clear horizon")
                let score = event == .aboveClouds ? Sky.clouds(m.hour) : SkyColour.broken(low: m.hour.low, mid: m.hour.mid, high: m.hour.high) - m.hour.rain
                return SkyPick(event: event, words: words, score: score, plan: plan)
            }
        }
    }

    /// Above the clouds is the rarest sight and wins; then the better sky, the shorter drive, and the name, so the same
    /// forecast always gives the same answer.
    static func better(_ a: SkyPick, _ b: SkyPick) -> Bool {
        if (a.event == .aboveClouds) != (b.event == .aboveClouds) { return a.event == .aboveClouds }
        if abs(a.score - b.score) > 0.001 { return a.score > b.score }
        let x = a.plan.driveMinutes ?? .max, y = b.plan.driveMinutes ?? .max
        if x != y { return x < y }
        return (a.plan.placeName, a.plan.placeID, a.plan.moment) < (b.plan.placeName, b.plan.placeID, b.plan.moment)
    }

    /// When to leave: the plan's own time, or by the distance until the drive is known.
    static func leave(_ p: SkyPick, home: Home?) -> Date {
        p.plan.leave ?? p.plan.moment - PlanMath.lead(nil, metres: home?.metres(lat: p.plan.lat, lon: p.plan.lon) ?? 0)
    }

    /// When its message goes; nil when it is too late for one.
    private static func send(for p: SkyPick, home: Home?, now: Date, calendar cal: Calendar) -> Date? {
        let before = cal.date(byAdding: .day, value: -1, to: p.plan.moment)!, leave = leave(p, home: home)
        let seven = cal.date(bySettingHour: evening, minute: 0, second: 0, of: before)!, nine = cal.date(bySettingHour: latest, minute: 0, second: 0, of: before)!
        let send = min(seven, leave - notice)
        if send > now { return send }
        return now >= seven && now <= nine && leave.timeIntervalSince(now) >= sleep ? now : nil
    }

    /// The coming Thursday at 6 pm.
    private static func nextThursday(_ now: Date, _ cal: Calendar) -> Date? {
        cal.nextDate(after: now, matching: DateComponents(hour: thursday, minute: 0, second: 0, weekday: 5), matchingPolicy: .nextTime)
    }

    private static func day(_ t: Date, _ cal: Calendar) -> String {
        let d = cal.dateComponents([.year, .month, .day], from: t)
        return String(format: "%04d-%02d-%02d", d.year!, d.month!, d.day!)
    }

    static func clock(_ t: Date, _ zone: TimeZone) -> String {
        var f = Date.FormatStyle(date: .omitted, time: .shortened); f.timeZone = zone
        return t.formatted(f)
    }

    /// "East Peak, tomorrow 7:22 AM" and "Fog below, clear above. Leave by 5:50 AM.", and when a Friday leads the
    /// weekend's: "Then Rodeo Beach, Saturday 4:58 PM."
    private static func message(_ id: String, send: Date, picks: [SkyPick], calendar cal: Calendar) -> SkyAlert {
        let first = picks[0], zone = cal.timeZone
        func weekday(_ t: Date, _ zone: TimeZone) -> String { t.formatted(Date.FormatStyle().weekday(.wide).at(zone)) }
        // The time there on the place's own clock; when to leave, on the phone's.
        func there(_ p: SkyPick) -> TimeZone { Zones.sure(p.plan.zone, lat: p.plan.lat, lon: p.plan.lon) ?? zone }
        func title(_ p: SkyPick) -> String {
            var cal = cal; cal.timeZone = there(p)
            let days = cal.days(from: send, to: p.plan.moment), name = p.plan.placeName, time = clock(p.plan.moment, there(p))
            return days == 0 ? tr("\(name), today \(time)") : days == 1 ? tr("\(name), tomorrow \(time)") : "\(name)\(Tongue.comma)\(weekday(p.plan.moment, there(p))) \(time)"
        }
        var body = [first.event == .aboveClouds ? tr("Fog below, clear above.") : tr("Some cloud to catch the light, clear horizon.")]
        if let leave = first.plan.leave {
            let time = clock(leave, zone)
            body.append(cal.isDate(leave, inSameDayAs: first.plan.moment) ? tr("Leave by \(time).") : cal.isDate(leave, inSameDayAs: send) ? tr("Leave by today \(time).") : tr("Leave by \(weekday(leave, zone)) \(time)."))
        }
        // The next one is on the weekend, two days or more after the message.
        if picks.count > 1, cal.component(.weekday, from: first.plan.moment) == 6 { let p = picks[1].plan, z = there(picks[1]); body.append(tr("Then \(p.placeName), \(weekday(p.moment, z)) \(clock(p.moment, z)).")) }
        return SkyAlert(id: id, send: send, title: title(first), body: body.joined(separator: " "), picks: picks)
    }
}

/// The plan of a message, judged again by a newer forecast: a good sky at 7 pm can be gone by the time it is tapped.
extension Plan {
    func checked(_ hours: [SkyHour]) -> Plan {
        guard let hour = Sky.hour(near: moment, in: hours) else { return self }
        var p = self
        p.chance = PlanMath.verdict(at: moment, sky: sky, hours: hours, ele: ele, lat: lat, lon: lon)
        p.weather = PlanMath.weather(hour)
        // Above the clouds has its verdict; a sunrise or sunset is judged on its colour, as it was for the message.
        if sky != nil ? p.chance != .good : !Sky.colourful(hour, lat: lat, lon: lon) {
            p.weather = tr("The forecast has changed.") + " " + PlanMath.weather(hour)
            p.sky?.reason = tr("The forecast has changed since the message.")
        }
        return p
    }
}
