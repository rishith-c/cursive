import Foundation

/// Where the person sets off from: the last place Cursive was open. Kept on this phone only while a place is watched,
/// rounded to about 100 m.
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
    var events: [SkyEvent]
    /// The drive and walk, and where they were measured from.
    var legs: Legs?
    var from: Home?

    init(_ gem: Gem, events: [SkyEvent]? = nil) {
        id = gem.id; name = gem.name; kind = gem.kind; lat = gem.candidate.latitude; lon = gem.candidate.longitude
        ele = gem.candidate.ele; area = gem.area; shot = gem.shot
        self.events = events ?? (gem.candidate.ele == nil ? [.sunrise, .sunset] : SkyEvent.allCases)
    }
    func gem(from home: Home?) -> Gem {
        Gem(candidate: Candidate(id: id, name: name, kind: kind, metres: home?.metres(lat: lat, lon: lon) ?? 0, latitude: lat, longitude: lon, ele: ele), area: area, shot: shot)
    }
    /// The measured drive, while the person is still about where it was measured from.
    func legs(from home: Home?) -> Legs? {
        guard let home, let from, from.metres(lat: home.lat, lon: home.lon) < 2_000 else { return nil }
        return legs
    }
    /// The place's own day, for finding its sunrise and sunset. The phone's clock serves nearby; far away, the clock
    /// that fits the longitude. Times are always shown on the phone's clock, as on every other screen.
    func calendar(_ phone: Calendar, at t: Date) -> Calendar {
        let solar = Int((lon / 15).rounded()) * 3600
        guard abs(phone.timeZone.secondsFromGMT(for: t) - solar) > 3 * 3600 else { return phone }
        var c = phone; c.timeZone = TimeZone(secondsFromGMT: solar)!; return c
    }
}

/// One place at one time with a good sky, and the plan for it.
struct SkyPick: Codable, Equatable, Sendable, Identifiable {
    var event: SkyEvent
    /// What the forecast shows, "Fog below, clear above".
    var words: String
    /// The clearer (or the more above the clouds), the higher.
    var score: Double
    var plan: Plan
    var id: UUID { plan.id }
    /// The same place and hour, whatever else changed.
    func same(_ o: SkyPick) -> Bool { plan.placeID == o.plan.placeID && event == o.event && abs(plan.moment.timeIntervalSince(o.plan.moment)) < 5400 }
}

/// One local notification.
struct SkyAlert: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var send: Date
    var title: String, body: String
    /// One for an evening's message; up to three, best first, for the weekend's.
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

    /// 7 pm the evening before; and an hour before leaving when that is sooner.
    static let evening = 19, thursday = 18, notice: TimeInterval = 3600

    /// `watched` are the places this account may watch. A place with no entry in `forecasts` could not be checked this
    /// time: what is already scheduled for it stays. `nearby` are more places for the weekend only.
    static func changes(watched: [Watched], nearby: [Watched] = [], forecasts: [String: [SkyHour]], now: Date, zone: TimeZone, home: Home?, scheduled: [SkyAlert]) -> Changes {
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
            let send = send(for: p, home: home, calendar: cal)
            guard send > now else { continue }
            let id = "sky-" + day(send, cal)
            if let have = evenings[id], !better(p, have.pick) { continue }
            evenings[id] = (send, p)
        }
        for (id, e) in evenings { wanted[id] = message(id, send: e.send, picks: [e.pick], calendar: cal) }
        // Thursday: the best three of Saturday and Sunday.
        if let send = nextThursday(now, cal) {
            let days = [2, 3].map { cal.date(byAdding: .day, value: $0, to: send)! }
            var three: [SkyPick] = []
            for p in (fresh + kept).sorted(by: better) where days.contains(where: { cal.isDate(p.plan.moment, inSameDayAs: $0) }) {
                if leave(p, home: home) > send + notice, !three.contains(where: { $0.same(p) }), three.count < 3 { three.append(p) }
            }
            let id = "weekend-" + day(send, cal)
            if !three.isEmpty { wanted[id] = message(id, send: send, picks: three, calendar: cal) }
        }

        var out = Changes()
        for old in scheduled {
            if old.send <= now {
                // Already sent: it stays in Notification Centre while its first pick is ahead and still good.
                if old.picks.first.map({ $0.plan.moment > now && good($0) }) != true { out.remove.append(old.id) }
            } else if let new = wanted[old.id] {
                if new.title != old.title || new.body != old.body || new.send != old.send || !zip(new.picks, old.picks).allSatisfy({ $0.same($1) }) || new.picks.count != old.picks.count { out.replace.append(new) }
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
            return place.events.compactMap { event in
                if event == .aboveClouds, relief == nil { return nil }
                let day = SkyDay(start: start, lat: place.lat, lon: place.lon, relief: event == .aboveClouds ? relief : nil, hours: hours, calendar: cal)
                guard let m = day.moment(event), m.chance == .good, m.date > now else { return nil }
                let sky = event == .aboveClouds ? relief.map { Sky.aboveClouds([m.hour], relief: $0, now: .distantPast) } : nil
                let name = PlanMath.name(for: m.date, gem: gem, sky: sky, hours: hours, lat: place.lat, lon: place.lon, calendar: cal)
                let plan = PlanMath.make(place: gem, wish: Wish(), moment: m.date, momentName: name, legs: legs ?? Legs(), sky: sky, hours: hours)
                let words = event == .aboveClouds ? "Fog below, clear above" : Sky.openVerdict(m.chance, m.hour, sunAltitude: Sun.altitude(at: m.date, lat: place.lat, lon: place.lon), morning: event == .sunrise, place: place.name)
                return SkyPick(event: event, words: words, score: event == .aboveClouds ? Sky.clouds(m.hour) : -m.hour.cover - m.hour.rain, plan: plan)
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

    private static func send(for p: SkyPick, home: Home?, calendar cal: Calendar) -> Date {
        let before = cal.date(byAdding: .day, value: -1, to: p.plan.moment)!
        return min(cal.date(bySettingHour: evening, minute: 0, second: 0, of: before)!, leave(p, home: home) - notice)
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

    /// "East Peak, tomorrow 7:22 AM" and "Fog below, clear above. Leave by 5:50 AM."
    private static func message(_ id: String, send: Date, picks: [SkyPick], calendar cal: Calendar) -> SkyAlert {
        let first = picks[0], zone = cal.timeZone
        func when(_ p: SkyPick) -> String {
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: send), to: cal.startOfDay(for: p.plan.moment)).day!
            var f = Date.FormatStyle().weekday(.wide); f.timeZone = zone
            return "\(days == 0 ? "today" : days == 1 ? "tomorrow" : p.plan.moment.formatted(f)) \(clock(p.plan.moment, zone))"
        }
        var body = first.words + "."
        if let leave = first.plan.leave {
            let sameDay = cal.isDate(leave, inSameDayAs: first.plan.moment)
            var f = Date.FormatStyle().weekday(.wide); f.timeZone = zone
            body += " Leave by \(sameDay ? "" : cal.isDate(leave, inSameDayAs: send) ? "today " : leave.formatted(f) + " ")\(clock(leave, zone))."
        }
        return SkyAlert(id: id, send: send, title: "\(first.plan.placeName), \(when(first))", body: body, picks: picks)
    }
}

/// The plan of a message, judged again by a newer forecast: a good sky at 7 pm can be gone by the time it is tapped.
extension Plan {
    func checked(_ hours: [SkyHour]) -> Plan {
        guard let hour = Sky.hour(near: moment, in: hours) else { return self }
        var p = self
        p.chance = PlanMath.verdict(at: moment, sky: sky, hours: hours, ele: ele, lat: lat, lon: lon)
        p.weather = PlanMath.weather(hour)
        if p.chance != .good {
            p.weather = "The forecast has changed. " + PlanMath.weather(hour)
            p.sky?.reason = "The forecast has changed since the message."
        }
        return p
    }
}
