import Foundation

/// A coming plan's forecast, looked at again: what changed, what would be better, and which message should wait.
/// Pure, like `AlertPlanner`: no clock, network, settings or UI.
///
/// **The threshold.** A plan is watched when its hour was judged good when it was made. It has turned bad only when the
/// same hour is now judged poor, and good again only when it is judged good: the fair band in between moves nothing.
/// That is a swing of at least 20 points of low cloud above the clouds (80% to under 60%), and of at least 40 points of
/// cover under an open sky (under 40% to 80%, or rain 20% to 40%), so a forecast that wobbles from run to run says
/// nothing. At most two messages a plan: it turned bad, and it turned good again.
enum TripWatch {
    static let most = 2
    /// No messages from 9 pm to 7 am, unless leaving is within 12 hours.
    static let quietFrom = 21, quietTo = 7, soon: TimeInterval = 12 * 3600
    static let prefix = "trip-"
    static func id(_ plan: UUID) -> String { prefix + plan.uuidString }
    static func plan(of id: String) -> UUID? { id.hasPrefix(prefix) ? UUID(uuidString: String(id.dropFirst(prefix.count))) : nil }

    /// Another place the app already knows about, with its forecast.
    struct Near: Sendable { var place: Watched; var hours: [SkyHour] }

    struct News: Equatable, Sendable {
        /// What changed, in plain words.
        var words: String
        var weather: String
        /// A better time at the same place, and the plan moved to it.
        var time: Date?
        var moved: Plan?
        /// Else a better place at the same time.
        var place: String?
    }

    /// What is remembered of one plan.
    struct Note: Codable, Equatable, Sendable {
        struct Waiting: Codable, Equatable, Sendable { var send: Date; var bad: Bool; var title: String; var body: String }
        var plan: UUID
        var moment: Date
        /// The place's id: once the plan is gone, this and the moment are all that is left of it.
        var place: String?
        /// The verdict when it was planned.
        var baseline: SkyCall.Chance?
        /// Messages that have gone, and whether the last said it was bad.
        var sent = 0, toldBad = false
        var waiting: Waiting?
    }

    /// The verdict for the plan's hour; nil when the forecast does not reach it: nothing is ever made up.
    static func verdict(_ plan: Plan, hours: [SkyHour]) -> SkyCall.Chance? {
        PlanMath.verdict(at: plan.moment, sky: plan.sky, hours: hours, ele: plan.ele, lat: plan.lat, lon: plan.lon)
    }

    /// Which of the things a good hour needs has gone.
    static func why(_ plan: Plan, _ h: SkyHour) -> String {
        let rain = tr("Rain is now forecast.")
        // It ends as this language ends a sentence.
        if let danger = h.danger { return danger.expected + (rain.last.flatMap { $0.isPunctuation ? String($0) : nil } ?? "") }
        if h.rain >= (plan.sky == nil ? 0.4 : 0.2) { return rain }
        if plan.sky == nil { return tr("Cloud is now forecast to cover the sky.") }
        return h.low < 0.6 ? tr("The clouds below are no longer forecast.") : tr("Higher cloud is now forecast over the top.")
    }

    /// Nil unless it was good when planned and is now poor. `baseline` is the verdict when planned.
    static func news(_ plan: Plan, baseline: SkyCall.Chance?, hours: [SkyHour], near: [Near] = [], home: Home?, now: Date, calendar: Calendar) -> News? {
        guard plan.moment > now, baseline == .good, let h = Sky.hour(near: plan.moment, in: hours), verdict(plan, hours: hours) == .poor else { return nil }
        var news = News(words: why(plan, h), weather: PlanMath.weather(h))
        if let t = betterTime(plan, hours: hours, home: home, now: now, calendar: calendar) {
            news.time = t; news.moved = plan.moved(to: t, hours: hours)
        } else {
            news.place = betterPlace(plan, near: near, home: home, now: now)
        }
        return news
    }

    /// The same place within two days either side, nearest first and later before earlier. A sunrise or sunset keeps
    /// its distance from the sun; another hour keeps the clock.
    static func betterTime(_ plan: Plan, hours: [SkyHour], home: Home?, now: Date, calendar cal: Calendar) -> Date? {
        let lead = plan.moment.timeIntervalSince(leave(plan, home: home))
        let sun: [(Date) -> Date?] = [{ Sun.rise(on: $0, lat: plan.lat, lon: plan.lon, calendar: cal) }, { Sun.set(on: $0, lat: plan.lat, lon: plan.lon, calendar: cal) }]
        let anchor = sun.first { event in event(plan.moment).map { abs($0.timeIntervalSince(plan.moment)) <= 45 * 60 } ?? false }
        for days in [1, -1, 2, -2] {
            guard let day = cal.date(byAdding: .day, value: days, to: plan.moment) else { continue }
            var t = day
            if let anchor, let was = anchor(plan.moment), let will = anchor(day) { t = will + plan.moment.timeIntervalSince(was) }
            t = Date(timeIntervalSinceReferenceDate: (t.timeIntervalSinceReferenceDate / 60).rounded() * 60)
            if t - lead > now, PlanMath.verdict(at: t, sky: plan.sky, hours: hours, ele: plan.ele, lat: plan.lat, lon: plan.lon) == .good { return t }
        }
        return nil
    }

    /// The nearest other place that is good at the planned hour and can still be reached. Above the clouds it must also
    /// stand high enough there.
    static func betterPlace(_ plan: Plan, near: [Near], home: Home?, now: Date) -> String? {
        let from = Home(lat: plan.lat, lon: plan.lon)
        return near.filter { n in
            let p = n.place
            guard p.id != plan.placeID, let h = Sky.hour(near: plan.moment, in: n.hours),
                  plan.moment - PlanMath.lead(p.legs(from: home), metres: home?.metres(lat: p.lat, lon: p.lon) ?? 0) > now else { return false }
            if plan.sky == nil { return Sky.open(h, lat: p.lat, lon: p.lon) == .good }
            return p.ele.map { Sky.chance(h, relief: $0 - (home?.ground ?? 0), lat: p.lat, lon: p.lon) == .good } ?? false
        }
        .min { from.metres(lat: $0.place.lat, lon: $0.place.lon) < from.metres(lat: $1.place.lat, lon: $1.place.lon) }?.place.name
    }

    /// When to leave: the plan's own time; a friend's plan has none, so by the distance, as for sky messages.
    static func leave(_ plan: Plan, home: Home?) -> Date {
        plan.leave ?? plan.moment - PlanMath.lead(nil, metres: home?.metres(lat: plan.lat, lon: plan.lon) ?? 0)
    }

    /// When a message made now may go; nil when that would be after leaving.
    static func send(leave: Date, now: Date, calendar cal: Calendar) -> Date? {
        guard leave > now else { return nil }
        let hour = cal.component(.hour, from: now)
        if (quietTo..<quietFrom).contains(hour) || leave.timeIntervalSince(now) <= soon { return now }
        return cal.nextDate(after: now, matching: DateComponents(hour: quietTo, minute: 0, second: 0), matchingPolicy: .nextTime).flatMap { $0 < leave ? $0 : nil }
    }

    /// "Sunday 6:50 AM"
    static func say(_ t: Date, zone: TimeZone) -> String {
        var f = Date.FormatStyle().weekday(.wide); f.timeZone = zone
        return "\(t.formatted(f)) \(AlertPlanner.clock(t, zone))"
    }

    struct Changes: Equatable, Sendable { var notes: [Note] = [], add: [SkyAlert] = [], remove: [String] = [] }

    /// Brings the waiting messages in step. `plans` are the coming ones; `forecasts` are by place id; `tell` is false
    /// without a membership or without notifications, and then nothing waits.
    static func changes(plans: [Plan], notes: [Note], forecasts: [String: [SkyHour]], near: [Near], home: Home?, now: Date, zone: TimeZone, tell: Bool) -> Changes {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        var out = Changes()
        out.remove = notes.filter { n in !plans.contains { $0.id == n.plan && $0.moment > now } }.map { id($0.plan) }
        for plan in plans where plan.moment > now {
            var note = notes.first { $0.plan == plan.id } ?? Note(plan: plan.id, moment: plan.moment, baseline: plan.chance)
            note.place = plan.placeID
            if let w = note.waiting, w.send <= now { note.sent += 1; note.toldBad = w.bad; note.waiting = nil }
            func drop() { if note.waiting != nil { note.waiting = nil; out.remove.append(id(plan.id)) } }
            // Moved: a new hour is judged afresh, and what was said of the old one goes. The count stays.
            if abs(note.moment.timeIntervalSince(plan.moment)) > 60 {
                note.moment = plan.moment; note.baseline = plan.chance; note.toldBad = false; note.waiting = nil; out.remove.append(id(plan.id))
            }
            defer { out.notes.append(note) }
            guard tell else { drop(); continue }
            guard let hours = forecasts[plan.placeID], let verdict = verdict(plan, hours: hours), note.baseline == .good, verdict != .fair else { continue }
            let bad = verdict == .poor
            let going = leave(plan, home: home)
            guard bad != note.toldBad, note.sent < most, let at = send(leave: going, now: now, calendar: cal) else { drop(); continue }
            let there = Zones.sure(plan.zone, lat: plan.lat, lon: plan.lon) ?? zone
            var body = tr("The forecast is good again.")
            if bad {
                guard let news = news(plan, baseline: note.baseline, hours: hours, near: near, home: home, now: now, calendar: cal) else { drop(); continue }
                body = news.words
                if let t = news.time { body += " " + tr("\(say(t, zone: there)) looks better.") }
                else if let place = news.place { body += " " + tr("\(place) looks better at the same time.") }
            }
            let title = plan.placeName + Tongue.comma + plan.moment.formatted(Date.FormatStyle().weekday(.wide).at(there))
            // Already waiting with the same words: left alone, so its time never slides.
            if let w = note.waiting, w.bad == bad, w.body == body, w.title == title, w.send < going { continue }
            note.waiting = .init(send: at, bad: bad, title: title, body: body)
            out.add.append(SkyAlert(id: id(plan.id), send: at, title: title, body: body, picks: []))
        }
        return out
    }
}

extension FreeTier {
    /// Trip watch is for members: the messages, and a better time or place. That the forecast changed is said to everyone.
    static func tripWatch(pro: Bool) -> Bool { pro }
}

extension Plan {
    /// The same outing at another time: every step moves with it, and it is judged by the forecast for the new hour.
    func moved(to t: Date, hours: [SkyHour]) -> Plan {
        var p = self
        let delta = t.timeIntervalSince(moment)
        p.moment = t; p.steps = steps.map { var s = $0; s.time += delta; return s }
        p.chance = PlanMath.verdict(at: t, sky: sky, hours: hours, ele: ele, lat: lat, lon: lon)
        p.weather = Sky.hour(near: t, in: hours).map(PlanMath.weather)
        return p
    }
}
