import CoreLocation
import XCTest
@testable import Cursive

/// docs/brief-v1.md 5B: which messages wait for the evening. Fixed forecasts only, on a fixed clock in Marin.
@MainActor final class SkyAlertTests: XCTestCase {
    let la = TimeZone(identifier: "America/Los_Angeles")!
    let home = Home(lat: 37.779, lon: -122.419, ground: 20)
    func cal(_ z: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = z; return c }
    func at(_ day: Int, _ h: Int, _ m: Int = 0, month: Int = 12, year: Int = 2026, in z: TimeZone? = nil) -> Date {
        cal(z ?? la).date(from: DateComponents(year: year, month: month, day: day, hour: h, minute: m))!
    }
    /// Monday 21 December 2026, 3 pm. Sunrise the next days is at 7:23.
    var now: Date { at(21, 15) }

    enum Air { case fog, thinFog, clear, colour, cloud, grey }
    func hour(_ d: Date, _ air: Air) -> SkyHour {
        let (l, m, h) = switch air { case .fog: (0.95, 0.05, 0.1); case .thinFog: (0.7, 0.2, 0.3); case .clear: (0.05, 0.05, 0.05); case .colour: (0.05, 0.4, 0.3); case .cloud: (0.3, 0.5, 0.3); case .grey: (0.9, 0.95, 0.9) }
        return SkyHour(date: d, low: l, mid: m, high: h, rain: 0, wind: 3, daylight: true)
    }
    /// A week of hours from `from`, grey but for the hours named.
    func week(from: Date, _ special: [Date: Air]) -> [SkyHour] {
        (0..<168).map { i in let d = from + Double(i) * 3600; return hour(d, special[d] ?? .grey) }
    }
    func place(_ name: String, drive: Double? = 60, ele: Double? = 784, lat: Double = 37.929, lon: Double = -122.578) -> Watched {
        var w = Watched(Gem(candidate: Candidate(id: name, name: name, kind: ele == nil ? .beach : .peak, metres: 0, latitude: lat, longitude: lon, ele: ele)))
        w.legs = drive.map { Legs(driveSeconds: $0 * 60, driveMetres: $0 * 1_000) }; w.from = home
        return w
    }
    func run(_ places: [Watched], _ f: [String: [SkyHour]], now: Date? = nil, zone: TimeZone? = nil, scheduled: [SkyAlert] = [], nearby: [Watched] = [], sent: [Date] = []) -> AlertPlanner.Changes {
        AlertPlanner.changes(watched: places, nearby: nearby, forecasts: f, now: now ?? self.now, zone: zone ?? la, home: home, scheduled: scheduled, sent: sent)
    }
    func evenings(_ c: AlertPlanner.Changes) -> [SkyAlert] { c.add.filter { !$0.weekend } }
    func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{202F}", with: " ") }
    /// Fog at 7 and 8 on a morning.
    func fog(_ day: Int) -> [SkyHour] { week(from: at(21, 0), [at(day, 7): .fog, at(day, 8): .fog]) }

    func testGoodSkyIsToldTheEveningBefore() throws {
        let a = try XCTUnwrap(evenings(run([place("Mount Tam")], ["Mount Tam": fog(22)])).first)
        XCTAssertEqual(a.send, at(21, 19))
        XCTAssertEqual(plain(a.title), "Mount Tam, tomorrow 7:23 AM")
        // 7:23 less 60 min of driving, 10 to park and 10 to set up.
        XCTAssertEqual(plain(a.body), "Fog below, clear above. Leave by 6:03 AM.")
        XCTAssertEqual(a.picks[0].plan.leave, at(22, 6, 3), "the message and the ticket give the same time")
        XCTAssertEqual(a.picks[0].plan.chance, .good)
    }

    func testFairSkyIsNotTold() {
        XCTAssertEqual(run([place("Mount Tam")], ["Mount Tam": week(from: at(21, 0), [at(22, 7): .thinFog, at(22, 8): .thinFog])]), .init())
        XCTAssertEqual(run([place("Beach", ele: nil)], ["Beach": week(from: at(21, 0), [at(22, 7): .cloud, at(22, 17): .cloud])]), .init())
    }

    // MARK: Rare.

    /// A sunrise or sunset is told for its colour: cloud above to catch the light, and a clear low horizon.
    func testOnlyAColourfulSunsetIsTold() throws {
        func sunset(_ a: Air) -> [SkyAlert] { run([place("Beach", ele: nil)], ["Beach": week(from: at(21, 0), [at(22, 17): a])]).add }
        XCTAssertEqual(sunset(.clear), [], "a plain clear sky is common"); XCTAssertEqual(sunset(.grey), [])
        let a = try XCTUnwrap(sunset(.colour).first)
        XCTAssertEqual(plain(a.title), "Beach, tomorrow 4:55 PM"); XCTAssertEqual(plain(a.body), "Some cloud to catch the light, clear horizon. Leave by 3:35 PM.")
        func told(_ l: Double, _ m: Double, _ h: Double, rain: Double = 0) -> Bool { Sky.colourful(SkyHour(date: at(22, 17), low: l, mid: m, high: h, rain: rain, wind: 3, daylight: true), lat: 37.929, lon: -122.578) }
        XCTAssertTrue(told(0, 0.4, 0)); XCTAssertTrue(told(0, 0, 0.5)); XCTAssertTrue(told(0.1, 0.1, 0.3))
        XCTAssertFalse(told(0.1, 0.1, 0.1), "nearly clear"); XCTAssertFalse(told(0.3, 0.4, 0.3), "low cloud on the horizon")
        XCTAssertFalse(told(0, 0.95, 0.9), "covered"); XCTAssertFalse(told(0, 0.4, 0.3, rain: 0.2), "wet")
        // The ticket of a colourful sunset does not say the forecast changed; a plain clear one does.
        let plan = a.picks[0].plan
        XCTAssertFalse(plan.checked([hour(at(22, 17), .colour)]).weather!.contains("changed")); XCTAssertTrue(plan.checked([hour(at(22, 17), .clear)]).weather!.contains("changed"))
    }

    /// A place well above home is watched for fog below it and nothing else; a hill that can never be, for its colour.
    func testAHighPlaceIsWatchedForFogOnly() {
        let colour = week(from: at(21, 0), [at(22, 7): .colour, at(22, 17): .colour])
        XCTAssertEqual(run([place("Mount Tam")], ["Mount Tam": colour]).add, [])
        XCTAssertEqual(evenings(run([place("Hill", ele: 300)], ["Hill": colour])).count, 1)
    }

    /// At most two in seven days: the two best, wherever they fall; what has been sent counts; equals go in order.
    func testTwoInSevenDays() {
        func thin(_ days: [Int: Double]) -> [SkyHour] {
            week(from: at(21, 0), [:]).map { h in
                let c = cal(la).dateComponents([.day, .hour], from: h.date)
                guard let low = days[c.day!], [7, 8].contains(c.hour!) else { return h }
                var g = hour(h.date, .fog); g.low = low; return g
            }
        }
        let p = place("Mount Tam")
        XCTAssertEqual(evenings(run([p], ["Mount Tam": thin([22: 0.82, 23: 0.95, 24: 0.9])])).map(\.send), [at(22, 19), at(23, 19)], "the best two")
        XCTAssertEqual(evenings(run([p], ["Mount Tam": thin([22: 0.9, 23: 0.9, 24: 0.9])])).map(\.send), [at(21, 19), at(22, 19)], "equals: first come")
        // One sent on Saturday the 19th leaves room for one; two leave none; those of a week ago are over.
        XCTAssertEqual(evenings(run([p], ["Mount Tam": thin([22: 0.82, 23: 0.95])], sent: [at(19, 19)])).map(\.send), [at(22, 19)])
        XCTAssertEqual(run([p], ["Mount Tam": thin([22: 0.95])], sent: [at(17, 19), at(19, 19)]), .init())
        XCTAssertEqual(evenings(run([p], ["Mount Tam": thin([22: 0.95])], sent: [at(14, 19), at(19, 19)])).count, 1)
    }

    /// Thirty days, looked at as the phone does, in the morning, at 5 pm and at 7:30 pm: what was sent, and when.
    func month(_ places: [Watched], _ air: @escaping (Int) -> Air) -> [SkyAlert] {
        let start = at(21, 0); var list: [SkyAlert] = [], sent: [Date] = [], seen: [String: SkyAlert] = [:]
        for d in 0..<30 {
            let midnight = cal(la).date(byAdding: .day, value: d, to: start)!
            let hours = (0..<168).map { i in hour(midnight + Double(i) * 3600, air(i % 24)) }
            for look in [9.0, 17, 19.5] {
                let t = midnight + look * 3600
                sent = AlertPlanner.sent(sent, list, now: t)
                for a in list where a.send <= t { seen[a.id] = a }
                list = AlertPlanner.changes(watched: places, forecasts: Dictionary(uniqueKeysWithValues: places.map { ($0.id, hours) }), now: t, zone: la, home: home, scheduled: list, sent: sent).applied(to: list)
            }
        }
        let end = cal(la).date(byAdding: .day, value: 30, to: start)!
        for a in list where a.send < end { seen[a.id] = a }
        let all = seen.values.sorted { $0.send < $1.send }
        for i in all.indices.dropLast(2) { XCTAssertGreaterThanOrEqual(all[i + 2].send.timeIntervalSince(all[i].send), 6.9 * 86_400, "three in seven days from \(all[i].id)") }
        print("month: \(all.filter { !$0.weekend }.count) evening, \(all.filter(\.weekend).count) weekend: \(all.map(\.id))")
        return all
    }
    func testADryMonth() {
        let both = [place("Mount Tam"), place("Beach", ele: nil)]
        XCTAssertEqual(month(both) { _ in .clear }.count, 0, "thirty plain clear days")
        // The most there can be: a good morning every day, and colour every evening.
        let most = month(both) { [7, 8].contains($0) ? .fog : .colour }
        XCTAssertEqual(most.filter(\.weekend).count, 4); XCTAssertEqual(most.filter { !$0.weekend }.count, 5)
    }

    func testAForecastThatTurnsBadRemovesIt() {
        let p = place("Mount Tam"), first = run([p], ["Mount Tam": fog(22)]), list = first.applied(to: [])
        XCTAssertEqual(list.count, 1)
        let bad = run([p], ["Mount Tam": week(from: at(21, 0), [:])], scheduled: list)
        XCTAssertEqual(bad, .init(remove: ["sky-2026-12-21"]))
        XCTAssertEqual(bad.applied(to: list), [])
        // Also after it was sent: it leaves Notification Centre.
        XCTAssertEqual(run([p], ["Mount Tam": week(from: at(21, 0), [:])], now: at(21, 21), scheduled: list).remove, ["sky-2026-12-21"])
        XCTAssertEqual(run([p], ["Mount Tam": fog(22)], now: at(21, 21), scheduled: list), .init(), "sent and still good: it stays")
        XCTAssertEqual(run([p], ["Mount Tam": fog(22)], scheduled: list), .init(), "the same forecast changes nothing")
        // No answer from the forecast is not a bad sky.
        XCTAssertEqual(run([p], [:], scheduled: list), .init())
    }

    func testBestOfTwoGoodPlacesWinsTheEvening() {
        let far = place("Far", drive: 90), near = place("Near", drive: 30), beach = place("Beach", drive: 5, ele: nil)
        let clear = week(from: at(21, 0), [at(22, 7): .colour, at(22, 17): .colour])
        XCTAssertEqual(evenings(run([beach, far, near], ["Far": fog(22), "Near": fog(22), "Beach": clear])).map { $0.picks[0].plan.placeName }, ["Near"], "fog below beats a colourful beach; the shorter drive decides between two")
        // The other becomes better: the one message is replaced, never a second one.
        let first = run([far], ["Far": fog(22)]).applied(to: [])
        let c = run([far, near], ["Far": fog(22), "Near": fog(22)], scheduled: first)
        XCTAssertEqual(c.replace.map { $0.picks[0].plan.placeName }, ["Near"]); XCTAssertEqual(c.add, []); XCTAssertEqual(c.applied(to: first).count, 1)
        // Two good mornings: one message each evening.
        XCTAssertEqual(evenings(run([far, near], ["Far": fog(22), "Near": fog(23)])).map(\.send), [at(21, 19), at(22, 19)])
    }

    /// 14 hours of driving to a 7:23 sunrise: leaving at 5:03 pm the day before, so the message comes at 4:03 pm.
    func testLeavingBeforeSevenTheEveningBefore() throws {
        let p = place("Far", drive: 14 * 60)
        let a = try XCTUnwrap(evenings(run([p], ["Far": fog(23)])).first)
        XCTAssertEqual(a.picks[0].plan.leave, at(22, 17, 3)); XCTAssertEqual(a.send, at(22, 16, 3))
        XCTAssertEqual(plain(a.body), "Fog below, clear above. Leave by 5:03 PM today.")
        // Once that time has passed there is no message at all, not a late one.
        XCTAssertEqual(evenings(run([p], ["Far": fog(23)], now: at(22, 16, 30))), [])
        for a in run([p, place("Near")], ["Far": fog(23), "Near": fog(22)]).add { XCTAssertLessThan(a.send, a.picks[0].plan.leave!) }
    }

    /// Leaving at 6:03: good news goes at once until 9 pm, once, and never later.
    func testGoodNewsAfterSeven() {
        let p = place("Mount Tam"), f = ["Mount Tam": fog(22)], late = at(21, 19, 30)
        let c = evenings(run([p], f, now: late))
        XCTAssertEqual(c.map(\.send), [late])
        XCTAssertEqual(run([p], f, now: late + 60, scheduled: c, sent: [late]), .init(), "once")
        XCTAssertEqual(run([p], f, now: late + 3600, sent: [at(21, 19)]), .init(), "one went at 7 and was taken back: no second one that evening")
        XCTAssertEqual(evenings(run([p], f, now: at(21, 21))).count, 1); XCTAssertEqual(run([p], f, now: at(21, 21, 1)), .init())
        // Leaving at 4:33, 8 hours after 8:33 pm.
        let far = place("Far", drive: 150)
        XCTAssertEqual(evenings(run([far], ["Far": fog(22)], now: at(21, 20, 33))).count, 1); XCTAssertEqual(run([far], ["Far": fog(22)], now: at(21, 20, 34)), .init())
    }

    /// Clocks go forward on 14 March 2027 and back on 7 November 2027, both on a Sunday at 2 am.
    func testClockChanges() throws {
        for (day, month) in [(14, 3), (7, 11)] {
            let midnight = at(day, 0, month: month, year: 2027), eve = at(day - 1, 0, month: month, year: 2027)
            let rise = try XCTUnwrap(Sun.rise(on: midnight, lat: 37.929, lon: -122.578, calendar: cal(la)))
            let h = Date(timeIntervalSinceReferenceDate: (rise.timeIntervalSinceReferenceDate / 3600).rounded() * 3600)
            let c = run([place("Mount Tam")], ["Mount Tam": week(from: eve, [h - 3600: .fog, h: .fog, h + 3600: .fog])], now: eve + 12 * 3600)
            let a = try XCTUnwrap(evenings(c).first)
            XCTAssertEqual(a.send, at(day - 1, 19, month: month, year: 2027))
            XCTAssertEqual(a.picks[0].plan.moment.timeIntervalSince(rise), 0, accuracy: 60, "month \(month)")
            XCTAssertEqual(plain(a.title), "Mount Tam, tomorrow " + plain(AlertPlanner.clock(rise, la)))
        }
    }

    /// The phone's own evening counts, wherever it is: in Tokyo with a place there; and at home with a place in Tokyo.
    func testAnotherTimeZone() throws {
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        var p = place("Takao", drive: 60, lat: 35.625, lon: 139.243); let there = Home(lat: 35.68, lon: 139.76, ground: 20); p.from = there
        let rise = try XCTUnwrap(Sun.rise(on: at(23, 0, in: tokyo), lat: 35.625, lon: 139.243, calendar: cal(tokyo)))
        let h = at(23, 7, in: tokyo), sky = week(from: at(22, 0, in: tokyo), [h - 3600: .fog, h: .fog])
        let c = AlertPlanner.changes(watched: [p], forecasts: ["Takao": sky], now: at(22, 12, in: tokyo), zone: tokyo, home: there, scheduled: [])
        let a = try XCTUnwrap(evenings(c).first)
        XCTAssertEqual(a.send, at(22, 19, in: tokyo)); XCTAssertEqual(a.picks[0].plan.moment.timeIntervalSince(rise), 0, accuracy: 60)
        XCTAssertTrue(plain(a.title).hasPrefix("Takao, tomorrow 6:4"), a.title)
        // The same sunrise with the phone in California: 1:45 pm the day before there, shown on the phone's clock.
        let b = try XCTUnwrap(evenings(AlertPlanner.changes(watched: [p], forecasts: ["Takao": sky], now: at(20, 12), zone: la, home: nil, scheduled: [])).first)
        XCTAssertEqual(b.picks[0].plan.moment, a.picks[0].plan.moment); XCTAssertEqual(b.picks[0].plan.leave, nil)
        XCTAssertEqual(plain(b.body), "Fog below, clear above.", "no drive is known, so none is told")
        XCTAssertEqual(b.send, at(21, 19))
        // From home the drive would be days: no message for a time nobody can make.
        XCTAssertEqual(evenings(run([p], ["Takao": sky], now: at(20, 12))), [])
    }

    func testNothingWatched() {
        XCTAssertEqual(run([], [:]), .init())
        let list = run([place("Mount Tam")], ["Mount Tam": fog(22)]).applied(to: [])
        XCTAssertEqual(run([], [:], scheduled: list).remove, list.map(\.id))
    }

    // MARK: The weekend.

    /// Saturday 26 and Sunday 27 December: three different places, each at its best hour.
    func testWeekendPicks() throws {
        let colour = week(from: at(21, 0), [at(26, 17): .colour, at(27, 7): .colour, at(27, 17): .colour])
        let both = week(from: at(21, 0), [at(26, 7): .fog, at(26, 8): .fog, at(27, 7): .fog, at(27, 8): .fog])
        let near = [place("Beach", ele: nil), place("Cove", drive: 90, ele: nil), place("Point", drive: 120, ele: nil)]
        let c = run([place("Mount Tam")], ["Mount Tam": both, "Beach": colour, "Cove": colour, "Point": colour], nearby: near)
        let w = try XCTUnwrap(c.add.first(where: \.weekend))
        XCTAssertEqual(w.send, at(24, 18)); XCTAssertEqual(w.picks.map(\.plan.placeName), ["Mount Tam", "Beach", "Cove"])
        XCTAssertEqual(plain(w.title), "Mount Tam, Saturday 7:24 AM")
        XCTAssertEqual(FreeTier.picks(w.picks, pro: false), [w.picks[0]]); XCTAssertEqual(FreeTier.picks(w.picks, pro: true), w.picks)
        XCTAssertEqual(Set(evenings(c).map { $0.picks[0].plan.placeName }), ["Mount Tam"], "nearby places are for the weekend only")
        XCTAssertEqual(run([place("Mount Tam")], ["Mount Tam": both]).add.first(where: \.weekend)?.picks.count, 1, "one good place is one pick")
        XCTAssertNil(run([place("Mount Tam")], ["Mount Tam": fog(22)]).add.first(where: \.weekend), "no good weekend, no message")
    }

    /// A good Friday is named first in Thursday's message, and no other goes that day.
    func testThursdayIsOneMessage() throws {
        let p = place("Mount Tam"), sky = week(from: at(21, 0), [at(25, 7): .fog, at(25, 8): .fog, at(26, 7): .fog, at(26, 8): .fog])
        let c = run([p], ["Mount Tam": sky]), w = try XCTUnwrap(c.add.first(where: \.weekend))
        XCTAssertEqual(c.add.filter { cal(la).isDate($0.send, inSameDayAs: at(24, 12)) }, [w]); XCTAssertEqual(w.send, at(24, 18))
        XCTAssertEqual(plain(w.title), "Mount Tam, tomorrow 7:24 AM")
        XCTAssertEqual(plain(w.body), "Fog below, clear above. Leave by 6:04 AM. Then Mount Tam, Saturday 7:24 AM.")
        XCTAssertEqual(FreeTier.picks(w.picks, pro: false).count, 2, "Friday and the first of the weekend")
        // Sent, and Friday over: it stays for the Saturday still ahead.
        XCTAssertFalse(run([p], ["Mount Tam": sky], now: at(25, 12), scheduled: [w], sent: [w.send]).remove.contains(w.id))
        // Friday learned of after 6 pm: Thursday has had its message.
        XCTAssertEqual(evenings(run([p], ["Mount Tam": sky], now: at(24, 18, 30), sent: [at(24, 18)])).filter { $0.send < at(25, 0) }, [])
        // Friday alone is an ordinary evening.
        XCTAssertEqual(run([p], ["Mount Tam": fog(25)]).add.map(\.id), ["sky-2026-12-24"])
        // A drive through the night: the message comes an hour before it.
        let far = place("Far", drive: 14 * 60)
        XCTAssertEqual(run([far, p], ["Far": fog(25), "Mount Tam": fog(26)]).add.map(\.send), [at(24, 16, 4)] + [at(25, 19)])
    }

    // MARK: The limits and the phone.

    final class FakeMessages: Messages {
        var answer: Bool?; var willSay = true; var asked = 0; var waiting: [String: SkyAlert] = [:]
        init(_ a: Bool?) { answer = a }
        func allowed() async -> Bool? { answer }
        func ask() async -> Bool { asked += 1; answer = willSay; return willSay }
        func present() async -> Set<String> { Set(waiting.keys) }
        func add(_ alert: SkyAlert, zone: TimeZone) { waiting[alert.id] = alert }
        func remove(_ ids: [String]) { ids.forEach { waiting[$0] = nil } }
    }
    actor CountingSky: SkySource {
        var list: [SkyHour]; var calls = 0
        init(_ l: [SkyHour]) { list = l }
        func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { calls += 1; return list }
        func set(_ l: [SkyHour]) { list = l }
    }
    /// Two days from the real clock: always a coming evening.
    var goodSoon: [SkyHour] {
        let start = Calendar.current.startOfDay(for: .now)
        return (0..<96).map { hour(start + Double($0) * 3600, $0 >= 48 && $0 < 72 ? .fog : .grey) }
    }
    func alerts(_ m: FakeMessages, _ sky: SkySource, file: URL? = nil, nearby: NearbyPlaces? = nil) -> SkyAlerts {
        SkyAlerts(file: file, messages: m, sky: sky, nearby: nearby, home: { [home] in home }, travel: { _, _ in Legs(driveSeconds: 3600) })
    }
    func gem(_ id: String) -> Gem { Gem(candidate: Candidate(id: id, name: id, kind: .peak, metres: 0, latitude: 37.929, longitude: -122.578, ele: 784)) }

    func testPermissionRefused() async {
        let m = FakeMessages(nil); m.willSay = false; let sky = CountingSky(goodSoon), a = alerts(m, sky)
        let first = await a.watch(gem("A"), pro: false)
        XCTAssertEqual(first, .refused); XCTAssertEqual(m.asked, 1); XCTAssertTrue(a.watched.isEmpty); XCTAssertTrue(a.refused)
        let second = await a.watch(gem("A"), pro: false)
        XCTAssertEqual(second, .refused); XCTAssertEqual(m.asked, 1, "iOS is asked once")
        // Turned off in Settings later: nothing is fetched or scheduled, and what waited goes.
        let n = FakeMessages(true), b = alerts(n, sky)
        _ = await b.watch(gem("A"), pro: false); await b.refresh(pro: false)
        XCTAssertFalse(n.waiting.isEmpty)
        let calls = await sky.calls; n.answer = false
        await b.refresh(pro: false)
        let after = await sky.calls
        XCTAssertEqual(after, calls); XCTAssertTrue(n.waiting.isEmpty); XCTAssertTrue(b.refused)
    }

    /// Discover's kept feed gives the weekend more places: wide views, within reach, of this town, and few.
    func testNearbyPlacesComeFromDiscover() async {
        func card(_ id: String, _ kind: Kind = .peak, lat: Double = 37.9) -> Gem { Gem(candidate: Candidate(id: id, name: id, kind: kind, metres: 0, latitude: lat, longitude: -122.5, ele: 800)) }
        func feed(_ cards: [Gem], lat: Double) -> DiscoverPlaces { let s = Feed.Saved(cards: cards, rows: [], city: nil, lat: lat, lon: home.lon); return DiscoverPlaces { s } }
        let cards = [card("park", .park), card("far", lat: 40.5)] + (0..<9).map { card("p\($0)") }
        let here = await feed(cards, lat: home.lat).places(near: home), away = await feed(cards, lat: home.lat + 1).places(near: home)
        let none = await DiscoverPlaces { nil }.places(near: home)
        XCTAssertEqual(here.map(\.id), (0..<6).map { "p\($0)" }); XCTAssertEqual(away, []); XCTAssertEqual(none, [])
    }

    /// A nearby pick is in the weekend's message with its drive measured once, stays when another place is switched off,
    /// and nothing nearby is looked at once nothing is watched.
    func testNearbyPicksInTheWeekend() async throws {
        actor Near: NearbyPlaces {
            var calls = 0; let list: [Watched]
            init(_ l: [Watched]) { list = l }
            func places(near home: Home) async -> [Watched] { calls += 1; return list }
        }
        // Fog every morning for ten days, so the coming weekend is always good.
        let start = Calendar.current.startOfDay(for: .now)
        let sky = CountingSky((0..<240).map { hour(start + Double($0) * 3600, .fog) })
        let near = Near(["N1", "N2"].map { Watched(gem($0)) }), m = FakeMessages(true); var drives: [String] = []
        let a = SkyAlerts(file: nil, messages: m, sky: sky, nearby: near, home: { [home] in home }, travel: { g, _ in drives.append(g.id); return Legs(driveSeconds: 3600) })
        _ = await a.watch(gem("A"), pro: true); _ = await a.watch(gem("B"), pro: true); await a.refresh(pro: true)
        a.unwatch("B", pro: true)
        // Before the next check, and after it.
        for _ in 0..<2 {
            let w = try XCTUnwrap(a.alerts.first(where: \.weekend))
            XCTAssertEqual(Set(w.picks.filter { !$0.friday }.map(\.plan.placeID)).subtracting(["A"]), w.picks.contains { $0.plan.placeID == "N2" } ? ["N1", "N2"] : ["N1"])
            await a.refresh(pro: true)
        }
        let w = try XCTUnwrap(a.alerts.first(where: \.weekend))
        XCTAssertEqual(Set(w.picks.map(\.plan.placeID)), ["A", "N1", "N2"]); XCTAssertTrue(w.picks.allSatisfy { $0.plan.leave != nil }, "a pick does not say when to leave")
        XCTAssertEqual(drives.filter { $0 == "N1" }.count, 1); XCTAssertFalse(a.alerts.filter { !$0.weekend }.flatMap(\.picks).contains { $0.plan.placeID != "A" })
        a.unwatch("A", pro: true); let calls = await near.calls
        await a.refresh(pro: true); let after = await near.calls
        XCTAssertEqual(after, calls); XCTAssertTrue(m.waiting.isEmpty)
    }

    func testNothingWatchedDoesNoWork() async {
        let m = FakeMessages(true), sky = CountingSky(goodSoon), a = alerts(m, sky)
        await a.refresh(pro: true)
        let calls = await sky.calls
        XCTAssertEqual(calls, 0); XCTAssertEqual(m.asked, 0); XCTAssertTrue(m.waiting.isEmpty)
    }

    func testFreeWatchesOneAndProAll() async {
        let m = FakeMessages(true), a = alerts(m, CountingSky(goodSoon))
        let one = await a.watch(gem("A"), pro: false), two = await a.watch(gem("B"), pro: false)
        XCTAssertEqual(one, .on); XCTAssertEqual(two, .needsPro); XCTAssertEqual(a.watched.map(\.id), ["A"])
        let bought = await a.watch(gem("B"), pro: true)
        XCTAssertEqual(bought, .on); XCTAssertEqual(a.watched.map(\.id), ["A", "B"])
    }

    /// Pro ends: the first place goes on, the others wait and are not lost; Pro again brings them back.
    func testProExpired() async {
        let m = FakeMessages(true), a = alerts(m, CountingSky(goodSoon))
        for id in ["A", "B", "C"] { _ = await a.watch(gem(id), pro: true) }
        a.unwatch("A", pro: true); _ = await a.watch(gem("A"), pro: true)   // B is now the first
        await a.refresh(pro: true)
        XCTAssertEqual(m.waiting.values.first?.picks[0].plan.placeID, "A", "same sky and drive: by name")
        await a.refresh(pro: false)
        XCTAssertEqual(Set(m.waiting.values.map { $0.picks[0].plan.placeID }), ["B"])
        XCTAssertEqual(a.watched.count, 3); XCTAssertTrue(a.isOn("B", pro: false)); XCTAssertFalse(a.isOn("A", pro: false)); XCTAssertTrue(a.isOn("A", pro: true))
    }

    /// Kept over a restart, taps find their plan, a bad forecast takes the message back, and switching off needs no network.
    func testKeptAndTakenBack() async throws {
        let file = URL.temporaryDirectory.appending(path: "alerts-\(UUID().uuidString).json"); defer { try? FileManager.default.removeItem(at: file) }
        let m = FakeMessages(true), sky = CountingSky(goodSoon), a = alerts(m, sky, file: file)
        _ = await a.watch(gem("A"), pro: false); await a.refresh(pro: false)
        let id = try XCTUnwrap(m.waiting.keys.first)
        let again = alerts(m, sky, file: file); again.tap(id)
        XCTAssertEqual(again.tapped?.picks[0].plan.placeID, "A"); XCTAssertEqual(again.alerts, a.alerts)
        await sky.set(goodSoon.map { hour($0.date, .grey) })
        let plan = await again.check(try XCTUnwrap(again.tapped?.picks[0].plan))
        XCTAssertEqual(plan.chance, .poor); XCTAssertTrue(plan.weather!.hasPrefix("The forecast has changed."))
        await again.refresh(pro: false)
        XCTAssertTrue(m.waiting.isEmpty)
        await sky.set(goodSoon); await again.refresh(pro: false); XCTAssertFalse(m.waiting.isEmpty)
        again.unwatch("A", pro: false)
        XCTAssertTrue(m.waiting.isEmpty); XCTAssertTrue(again.watched.isEmpty)
    }

    /// A file kept by the version before, with the events in it and no times sent, still opens.
    func testOpensTheFirstVersionsFile() async throws {
        let file = URL.temporaryDirectory.appending(path: "alerts-\(UUID().uuidString).json"); defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{"watched":[{"id":"A","name":"A","kind":"peak","lat":37.929,"lon":-122.578,"ele":784,"events":["aboveClouds","sunrise","sunset"]}],"alerts":[]}"#.utf8).write(to: file)
        XCTAssertEqual(alerts(FakeMessages(true), CountingSky(goodSoon), file: file).watched.map(\.id), ["A"])
    }

    /// Taking the message back does not make room for another: what was sent is remembered.
    func testRemembersWhatWasSent() async throws {
        let file = URL.temporaryDirectory.appending(path: "alerts-\(UUID().uuidString).json"); defer { try? FileManager.default.removeItem(at: file) }
        let days = [2.0, 3].map { Date.now.timeIntervalSinceReferenceDate - $0 * 86_400 }
        try Data(#"{"watched":[{"id":"A","name":"A","kind":"peak","lat":37.929,"lon":-122.578,"ele":784}],"alerts":[],"sent":[\#(days[1]),\#(days[0])]}"#.utf8).write(to: file)
        let m = FakeMessages(true), a = alerts(m, CountingSky(goodSoon), file: file)
        await a.refresh(pro: false)
        XCTAssertEqual(a.watched.count, 1); XCTAssertTrue(m.waiting.isEmpty, "a third in seven days")
    }

    func testNextBackgroundCheck() {
        XCTAssertEqual(SkyAlerts.nextCheck(after: at(21, 9), calendar: cal(la)), at(21, 13))
        XCTAssertEqual(SkyAlerts.nextCheck(after: at(21, 15), calendar: cal(la)), at(21, 17), "a late look before 7 pm")
        XCTAssertEqual(SkyAlerts.nextCheck(after: at(21, 17), calendar: cal(la)), at(21, 19, 30), "and one after it, for late good news")
    }

    /// The message goes by the same rule as the sky screen: its hour is the day's best time there.
    func testSameRuleAsTheSkyScreen() throws {
        let hours = fog(22), day = SkyDay(start: at(22, 0), lat: 37.929, lon: -122.578, relief: 764, hours: hours, calendar: cal(la))
        let a = try XCTUnwrap(evenings(run([place("Mount Tam")], ["Mount Tam": hours])).first)
        XCTAssertEqual(a.picks[0].plan.moment, day.date(day.best)); XCTAssertEqual(day.window?.word, "Good")
        XCTAssertEqual(SkyMoment.at(a.picks[0].plan.moment, lat: 37.929, lon: -122.578, hours: hours, relief: 764).verdict, .good)
    }

    /// Whoever makes or joins a plan is asked about notifications, once.
    func testAskedOnceForAPlan() async {
        let m = FakeMessages(nil), a = alerts(m, CountingSky([]))
        await a.askOnce(); await a.askOnce(); XCTAssertEqual(m.asked, 1); XCTAssertFalse(a.refused)
        let n = FakeMessages(false); await alerts(n, CountingSky([])).askOnce(); XCTAssertEqual(n.asked, 0, "asked after a no")
    }
}
