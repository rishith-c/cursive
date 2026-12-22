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

    enum Air { case fog, thinFog, clear, cloud, grey }
    func hour(_ d: Date, _ air: Air) -> SkyHour {
        let (l, m, h) = switch air { case .fog: (0.95, 0.05, 0.1); case .thinFog: (0.7, 0.2, 0.3); case .clear: (0.05, 0.05, 0.05); case .cloud: (0.3, 0.5, 0.3); case .grey: (0.9, 0.95, 0.9) }
        return SkyHour(date: d, low: l, mid: m, high: h, rain: 0, wind: 3, daylight: true)
    }
    /// A week of hours from `from`, grey but for the hours named.
    func week(from: Date, _ special: [Date: Air]) -> [SkyHour] {
        (0..<168).map { i in let d = from + Double(i) * 3600; return hour(d, special[d] ?? .grey) }
    }
    func place(_ name: String, drive: Double? = 60, ele: Double? = 784, events: [SkyEvent]? = nil, lat: Double = 37.929, lon: Double = -122.578) -> Watched {
        var w = Watched(Gem(candidate: Candidate(id: name, name: name, kind: ele == nil ? .beach : .peak, metres: 0, latitude: lat, longitude: lon, ele: ele)), events: events)
        w.legs = drive.map { Legs(driveSeconds: $0 * 60, driveMetres: $0 * 1_000) }; w.from = home
        return w
    }
    func run(_ places: [Watched], _ f: [String: [SkyHour]], now: Date? = nil, zone: TimeZone? = nil, scheduled: [SkyAlert] = [], nearby: [Watched] = []) -> AlertPlanner.Changes {
        AlertPlanner.changes(watched: places, nearby: nearby, forecasts: f, now: now ?? self.now, zone: zone ?? la, home: home, scheduled: scheduled)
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
        let clear = week(from: at(21, 0), [at(22, 7): .clear, at(22, 17): .clear])
        XCTAssertEqual(evenings(run([beach, far, near], ["Far": fog(22), "Near": fog(22), "Beach": clear])).map { $0.picks[0].plan.placeName }, ["Near"], "fog below beats a clear beach; the shorter drive decides between two")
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
        XCTAssertEqual(plain(a.body), "Fog below, clear above. Leave by today 5:03 PM.")
        // Once that time has passed there is no message at all, not a late one.
        XCTAssertEqual(evenings(run([p], ["Far": fog(23)], now: at(22, 16, 30))), [])
        for a in run([p, place("Near")], ["Far": fog(23), "Near": fog(24)]).add { XCTAssertLessThan(a.send, a.picks[0].plan.leave!) }
    }

    func testAfterSevenNothingIsSentLate() {
        XCTAssertEqual(evenings(run([place("Mount Tam")], ["Mount Tam": fog(22)], now: at(21, 19, 30))), [])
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

    func testWeekendPicks() throws {
        // Saturday 26 and Sunday 27 December.
        let clear = week(from: at(21, 0), [at(26, 17): .clear, at(27, 7): .clear, at(27, 17): .clear])
        let far = AlertPlanner.changes(watched: [place("Mount Tam")], nearby: [place("Beach", ele: nil)], forecasts: ["Mount Tam": fog(26), "Beach": clear], now: now, zone: la, home: home, scheduled: [])
        let w = try XCTUnwrap(far.add.first(where: \.weekend))
        XCTAssertEqual(w.send, at(24, 18)); XCTAssertEqual(w.picks.count, 3)
        XCTAssertEqual(plain(w.title), "Mount Tam, Saturday 7:24 AM")
        XCTAssertEqual(Set(w.picks.map { "\($0.plan.placeID)\($0.plan.moment)" }).count, 3, "three different pairs")
        XCTAssertEqual(FreeTier.picks(w.picks, pro: false), [w.picks[0]]); XCTAssertEqual(FreeTier.picks(w.picks, pro: true), w.picks)
        XCTAssertFalse(evenings(far).contains { $0.picks[0].plan.placeName == "Beach" }, "nearby places are for the weekend only")
        XCTAssertNil(run([place("Mount Tam")], ["Mount Tam": fog(22)]).add.first(where: \.weekend), "no good weekend, no message")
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
    func alerts(_ m: FakeMessages, _ sky: SkySource, file: URL? = nil) -> SkyAlerts {
        SkyAlerts(file: file, messages: m, sky: sky, home: { [home] in home }, travel: { _, _ in Legs(driveSeconds: 3600) })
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
        XCTAssertEqual(n.waiting.count, 1)
        let calls = await sky.calls; n.answer = false
        await b.refresh(pro: false)
        let after = await sky.calls
        XCTAssertEqual(after, calls); XCTAssertTrue(n.waiting.isEmpty); XCTAssertTrue(b.refused)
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
        await sky.set(goodSoon); await again.refresh(pro: false); XCTAssertEqual(m.waiting.count, 1)
        again.unwatch("A", pro: false)
        XCTAssertTrue(m.waiting.isEmpty); XCTAssertTrue(again.watched.isEmpty)
    }

    func testNextBackgroundCheck() {
        XCTAssertEqual(SkyAlerts.nextCheck(after: at(21, 9), calendar: cal(la)), at(21, 13))
        XCTAssertEqual(SkyAlerts.nextCheck(after: at(21, 15), calendar: cal(la)), at(21, 17), "a late look before 7 pm")
        XCTAssertEqual(SkyAlerts.nextCheck(after: at(21, 17), calendar: cal(la)), at(21, 21))
    }

    /// The message goes by the same rule as the sky screen: its hour is the day's best time there.
    func testSameRuleAsTheSkyScreen() throws {
        let hours = fog(22), day = SkyDay(start: at(22, 0), lat: 37.929, lon: -122.578, relief: 764, hours: hours, calendar: cal(la))
        let a = try XCTUnwrap(evenings(run([place("Mount Tam")], ["Mount Tam": hours])).first)
        XCTAssertEqual(a.picks[0].plan.moment, day.date(day.best)); XCTAssertEqual(day.window?.word, "Good")
        XCTAssertEqual(SkyMoment.at(a.picks[0].plan.moment, lat: 37.929, lon: -122.578, hours: hours, relief: 764).verdict, .good)
    }
}
