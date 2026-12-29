import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

/// Trip watch: which message waits for a coming plan. Fixed forecasts, on a fixed clock in Marin.
@MainActor final class TripWatchTests: XCTestCase {
    let la = TimeZone(identifier: "America/Los_Angeles")!
    let home = Home(lat: 37.779, lon: -122.419, ground: 20)
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = la; return c }
    func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
    /// Monday 21 December 2026, 3 pm.
    var now: Date { at(21, 15) }
    func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{202F}", with: " ") }

    enum Air { case fog, thin, gone, high, rain }
    func hour(_ d: Date, _ air: Air) -> SkyHour {
        let (l, m, h, r) = switch air { case .fog: (0.95, 0.05, 0.1, 0.0); case .thin: (0.7, 0.2, 0.3, 0); case .gone: (0.1, 0.05, 0.05, 0); case .high: (0.95, 0.8, 0.5, 0); case .rain: (0.95, 0.05, 0.1, 0.6) }
        return SkyHour(date: d, low: l, mid: m, high: h, rain: r, wind: 3, daylight: true)
    }
    /// A week of hours, the clouds gone but for the hours named.
    func week(_ special: [Date: Air] = [:]) -> [SkyHour] { (0..<168).map { i in let d = at(21, 0) + Double(i) * 3600; return hour(d, special[d] ?? .gone) } }
    /// Saturday the 26th, 7 am, leaving at 6, good when made.
    func plan(_ moment: Date? = nil, chance: SkyCall.Chance? = .good, leaves: Bool = true) -> Plan {
        let t = moment ?? at(26, 7)
        var p = Plan(placeID: "tam", placeName: "Mount Tam", kind: .peak, lat: 37.929, lon: -122.578, ele: 784, moment: t, momentName: "Clouds below")
        p.sky = SkyCall(chance: .good, hour: t, reason: "", relief: 764); p.chance = chance
        if leaves { p.steps = [.init(time: t - 3600, title: "Leave", detail: ""), .init(time: t, title: "Clouds below", detail: "")] }
        return p
    }
    func run(_ plans: [Plan], _ hours: [SkyHour]?, notes: [TripWatch.Note] = [], now: Date? = nil, near: [TripWatch.Near] = [], tell: Bool = true) -> TripWatch.Changes {
        TripWatch.changes(plans: plans, notes: notes, forecasts: hours.map { ["tam": $0] } ?? [:], near: near, home: home, now: now ?? self.now, zone: la, tell: tell)
    }

    func testTurnsBad() throws {
        let p = plan(), c = run([p], week())
        let a = try XCTUnwrap(c.add.first)
        XCTAssertEqual(a.id, TripWatch.id(p.id)); XCTAssertEqual(a.send, now)
        XCTAssertEqual(a.title, "Mount Tam, Saturday"); XCTAssertEqual(a.body, "The clouds below are no longer forecast.")
        XCTAssertEqual(run([p], week([at(26, 7): .high])).add.first?.body, "Higher cloud is now forecast over the top.")
        XCTAssertEqual(run([p], week([at(26, 7): .rain])).add.first?.body, "Rain is now forecast.")
        // The clouds are still below, but there is lightning: that is what is said.
        var storm = week([at(26, 7): .fog]); storm[storm.firstIndex { $0.date == at(26, 7) }!].danger = .storm
        XCTAssertEqual(run([p], storm).add.first?.body, "Thunderstorms expected.")
    }

    func testStaysAndSmallChangesAreIgnored() {
        let p = plan()
        XCTAssertEqual(run([p], week([at(26, 7): .fog])).add, [])
        XCTAssertEqual(run([p], week([at(26, 7): .thin])).add, [], "good to fair is not a clear change")
        for chance: SkyCall.Chance? in [.fair, .poor, nil] { XCTAssertEqual(run([plan(chance: chance)], week()).add, [], "it was not good when planned") }
    }

    /// Bad, then good again, then nothing more: never a flip-flop.
    func testTwoMessagesAPlan() throws {
        let p = plan()
        var c = run([p], week())
        XCTAssertEqual(run([p], week(), notes: c.notes, now: now + 60).add, [], "said once")
        XCTAssertEqual(run([p], week([at(26, 7): .thin]), notes: c.notes, now: now + 60).add, [], "fair says nothing")
        c = run([p], week([at(26, 7): .fog]), notes: c.notes, now: now + 3600)
        XCTAssertEqual(c.add.map(\.body), ["The forecast is good again."])
        c = run([p], week(), notes: c.notes, now: now + 7200)
        XCTAssertEqual(c.add, []); XCTAssertEqual(c.notes.first?.sent, 2)
        XCTAssertEqual(run([p], week([at(26, 7): .fog]), notes: c.notes, now: now + 9000).add, [])
    }

    func testQuietHours() throws {
        let night = run([plan()], week(), now: at(22, 22))
        XCTAssertEqual(night.add.first?.send, at(23, 7))
        XCTAssertEqual(run([plan()], week(), now: at(23, 3)).add.first?.send, at(23, 7))
        // Good again before morning: the one waiting is taken back, and was never counted.
        let back = run([plan()], week([at(26, 7): .fog]), notes: night.notes, now: at(22, 23))
        XCTAssertEqual(back.add, []); XCTAssertEqual(back.remove, [TripWatch.id(night.notes[0].plan)]); XCTAssertEqual(back.notes[0].sent, 0)
    }

    func testTheSameNewsKeepsItsTime() {
        let p = plan(), night = run([p], week(), now: at(22, 22))
        XCTAssertEqual(run([p], week(), notes: night.notes, now: at(23, 1)), .init(notes: night.notes))
    }

    /// Leaving within 12 hours is told at once, also at night; after the time to leave, nothing.
    func testLeavingSoonAndPast() {
        XCTAssertEqual(run([plan()], week(), now: at(25, 23)).add.first?.send, at(25, 23))
        XCTAssertEqual(run([plan()], week(), now: at(26, 5, 59)).add.count, 1)
        XCTAssertEqual(run([plan()], week(), now: at(26, 6)).add, [])
        // Past: the note goes, and whatever is in Notification Centre.
        let p = plan(), c = run([p], week())
        let past = run([p], week(), notes: c.notes, now: at(26, 8))
        XCTAssertEqual(past.remove, [TripWatch.id(p.id)]); XCTAssertEqual(past.notes, [])
    }

    func testNoForecast() {
        XCTAssertEqual(run([plan()], nil).add, [])
        XCTAssertEqual(run([plan(at(31, 7))], week()).add, [], "beyond its reach")
        XCTAssertNil(TripWatch.news(plan(at(31, 7)), baseline: .good, hours: week(), home: home, now: now, calendar: cal))
        let p = plan(), night = run([p], week(), now: at(22, 22))
        XCTAssertEqual(run([p], nil, notes: night.notes, now: at(22, 23)), .init(notes: night.notes), "no answer changes nothing")
    }

    func testBetterTimeAtTheSamePlace() throws {
        let news = try XCTUnwrap(TripWatch.news(plan(), baseline: .good, hours: week([at(27, 7): .fog, at(25, 7): .fog]), home: home, now: now, calendar: cal))
        let t = try XCTUnwrap(news.time)
        XCTAssertTrue(cal.isDate(t, inSameDayAs: at(27, 7)), "the day after before the day before")
        XCTAssertEqual(t.timeIntervalSince(at(27, 7)), 0, accuracy: 120, "the same distance from sunrise")
        XCTAssertEqual(news.moved?.leave, t - 3600, "every step moves with it"); XCTAssertEqual(news.moved?.chance, .good)
        XCTAssertNil(news.place)
        let body = try XCTUnwrap(run([plan()], week([at(27, 7): .fog])).add.first?.body)
        XCTAssertEqual(plain(body), "The clouds below are no longer forecast. Sunday \(plain(AlertPlanner.clock(t, la))) looks better.")
        XCTAssertNil(TripWatch.news(plan(), baseline: .good, hours: week([at(29, 7): .fog]), home: home, now: now, calendar: cal)?.time, "three days off is too far")
    }

    func testABetterPlaceElseNothingMore() throws {
        func near(_ id: String, lat: Double, _ hours: [SkyHour]) -> TripWatch.Near {
            var w = Watched(Gem(candidate: Candidate(id: id, name: id, kind: .peak, metres: 0, latitude: lat, longitude: -122.578, ele: 800))); w.from = nil
            return .init(place: w, hours: hours)
        }
        let good = week([at(26, 7): .fog]), list = [near("Far Hill", lat: 38.1, good), near("Near Hill", lat: 37.95, good), near("Grey", lat: 37.93, week())]
        let news = try XCTUnwrap(TripWatch.news(plan(), baseline: .good, hours: week(), near: list, home: home, now: now, calendar: cal))
        XCTAssertEqual(news.place, "Near Hill"); XCTAssertNil(news.time)
        XCTAssertEqual(run([plan()], week(), near: list).add.first?.body, "The clouds below are no longer forecast. Near Hill looks better at the same time.")
        let none = TripWatch.news(plan(), baseline: .good, hours: week(), near: [list[2]], home: home, now: now, calendar: cal)
        XCTAssertNil(none?.place); XCTAssertNil(none?.time)
    }

    func testFreeAgainstPro() {
        XCTAssertFalse(FreeTier.tripWatch(pro: false)); XCTAssertTrue(FreeTier.tripWatch(pro: true))
        let p = plan(), night = run([p], week(), now: at(22, 22))
        let free = run([p], week(), notes: night.notes, now: at(22, 23), tell: false)
        XCTAssertEqual(free.add, []); XCTAssertEqual(free.remove, [TripWatch.id(p.id)])
        XCTAssertEqual(free.notes.first?.baseline, .good, "kept, for the page's honest line")
    }

    /// A friend's plan has no time to leave: it is taken from the distance.
    func testSharedGuest() throws {
        let p = plan(leaves: false)
        XCTAssertEqual(run([p], week()).add.count, 1)
        let leave = TripWatch.leave(p, home: home)
        XCTAssertLessThan(leave, p.moment)
        XCTAssertEqual(run([p], week(), now: leave).add, [])
    }

    func testMovedAndDeleted() throws {
        var p = plan()
        let night = run([p], week(), now: at(22, 22))
        XCTAssertEqual(night.notes.first?.place, "tam", "a plan that is gone could not be told from the place's own messages")
        XCTAssertEqual(run([], nil, notes: night.notes, now: at(22, 23)).remove, [TripWatch.id(p.id)])
        p.moment = at(27, 7); p.sky?.hour = p.moment
        let moved = run([p], nil, notes: night.notes, now: at(22, 23))
        XCTAssertEqual(moved.remove, [TripWatch.id(p.id)]); XCTAssertNil(moved.notes[0].waiting); XCTAssertEqual(moved.notes[0].moment, at(27, 7))
    }

    /// Finishing the outing of a plan ends its watch, and takes the waiting message.
    func testFinished() async throws {
        let folder = Fake.folder()
        let t = Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
        let day = Calendar.current.startOfDay(for: .now), p = plan(.now + 5 * 3600), m = SkyAlertTests.FakeMessages(true)
        let sky = SkyAlertTests.CountingSky((0..<72).map { hour(day + Double($0) * 3600, .gone) })
        let a = SkyAlerts(file: nil, messages: m, sky: sky, home: { [home] in home }, travel: { _, _ in Legs() }, coming: { [p].filter { !t.finished($0) } })
        await a.refresh(pro: true)
        XCTAssertNotNil(m.waiting[TripWatch.id(p.id)])
        await t.start(p)
        t.finish(at: try XCTUnwrap(t.live).start + 30)
        XCTAssertFalse(t.finished(p), "a slip of the finger")
        await t.start(p)
        t.finish(at: try XCTUnwrap(t.live).start + 120)
        XCTAssertTrue(t.finished(p))
        var far = p; far.moment = .now + 5 * 86_400
        XCTAssertFalse(t.finished(far), "a look round days ahead")
        a.tripsChanged()
        XCTAssertTrue(m.waiting.isEmpty)
    }

    // MARK: Through SkyAlerts.

    /// With nothing watched: Pro is told, free is not, nothing is ever asked, a tap finds the plan and a deleted plan
    /// takes its message with it.
    func testWithNothingWatched() async throws {
        final class Box { var plans: [Plan] = [] }
        let start = Calendar.current.startOfDay(for: .now), box = Box()
        let p = plan(start + 3 * 86_400 + 7 * 3600); box.plans = [p]
        let sky = SkyAlertTests.CountingSky((0..<168).map { hour(start + Double($0) * 3600, .gone) })
        func alerts(_ m: SkyAlertTests.FakeMessages) -> SkyAlerts {
            SkyAlerts(file: nil, messages: m, sky: sky, home: { [home] in home }, travel: { _, _ in Legs() }, coming: { box.plans })
        }
        let free = SkyAlertTests.FakeMessages(true)
        await alerts(free).refresh(pro: false)
        let calls = await sky.calls
        XCTAssertTrue(free.waiting.isEmpty); XCTAssertEqual(calls, 0)
        let unasked = SkyAlertTests.FakeMessages(nil)
        await alerts(unasked).refresh(pro: true)
        XCTAssertEqual(unasked.asked, 0); XCTAssertTrue(unasked.waiting.isEmpty)
        let m = SkyAlertTests.FakeMessages(true), a = alerts(m)
        await a.refresh(pro: true)
        let id = TripWatch.id(p.id)
        XCTAssertEqual(m.waiting[id]?.body, "The clouds below are no longer forecast."); XCTAssertTrue(a.alerts.isEmpty, "not one of the good-news messages")
        a.tap(id); XCTAssertEqual(a.tapped?.picks.first?.plan.id, p.id)
        let said = await a.news(p, pro: false)
        XCTAssertEqual(said.change?.words, "The clouds below are no longer forecast.")
        // A plan that was only fair says no change, but its page still gets the newest hour to judge it by.
        let fair = await a.news(plan(p.moment, chance: .fair), pro: false)
        XCTAssertNil(fair.change); XCTAssertEqual(fair.hour.flatMap { TripWatch.verdict(p, hours: [$0]) }, .poor)
        box.plans = []; a.tripsChanged()
        XCTAssertTrue(m.waiting.isEmpty)
    }

    /// A friend's plan can carry the number of a place that is watched here, and a position of its own choosing: the
    /// place stays where it is. Your own plan is believed.
    func testAFriendsPlanDoesNotMoveAPlace() async {
        actor Where: SkySource {
            var asked: Set<Double> = []
            func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { asked.insert(place.latitude); return [] }
            func new() -> Set<Double> { defer { asked = [] }; return asked }
        }
        var p = plan(Calendar.current.startOfDay(for: .now) + 3 * 86_400 + 7 * 3600); p.lat = 45
        let sky = Where(), box = [p], a = SkyAlerts(file: nil, messages: SkyAlertTests.FakeMessages(true), sky: sky, home: { [home] in home }, travel: { _, _ in Legs(driveSeconds: 3600) }, coming: { box })
        UserDefaults.standard.set(false, forKey: "host \(p.id)"); defer { UserDefaults.standard.removeObject(forKey: "host \(p.id)") }
        _ = await a.watch(Gem(candidate: Candidate(id: p.placeID, name: p.placeName, kind: .peak, metres: 0, latitude: 37.929, longitude: p.lon, ele: p.ele)), pro: true); _ = await sky.new()
        await a.refresh(pro: true); let friends = await sky.new(); XCTAssertEqual(friends, [37.929])
        UserDefaults.standard.set(true, forKey: "host \(p.id)"); await a.refresh(pro: true); let own = await sky.new(); XCTAssertEqual(own, [45])
    }

    // MARK: A plan that is off.

    /// Two plans have turned bad and one is cancelled: its message goes, the other's stays, and no later check brings it
    /// back.
    func testACancelledPlanTakesOnlyItsOwnMessage() async {
        final class Box { var plans: [Plan] = [] }
        let start = Calendar.current.startOfDay(for: .now), box = Box(), m = SkyAlertTests.FakeMessages(true)
        let p = plan(start + 3 * 86_400 + 7 * 3600), other = plan(start + 4 * 86_400 + 7 * 3600); box.plans = [p, other]
        let sky = SkyAlertTests.CountingSky((0..<168).map { hour(start + Double($0) * 3600, .gone) })
        let a = SkyAlerts(file: nil, messages: m, sky: sky, home: { [home] in home }, travel: { _, _ in Legs() }, coming: { box.plans })
        await a.refresh(pro: true)
        XCTAssertEqual(Set(m.waiting.keys), [TripWatch.id(p.id), TripWatch.id(other.id)])
        box.plans = [other]; a.tripsChanged(p)
        XCTAssertEqual(Set(m.waiting.keys), [TripWatch.id(other.id)])
        await a.refresh(pro: true)
        XCTAssertEqual(Set(m.waiting.keys), [TripWatch.id(other.id)], "the next check brought it back")
    }

    /// The place is watched too and its sky is good, so an evening message waits for the very day that was cancelled. It
    /// goes, and stays away until that day is planned again: also for a plan too new to have been looked at, and for a
    /// friend's that was called off while the app was closed.
    func testACancelledDayIsNotTold() async {
        final class Box { var plans: [Plan] = [] }
        let file = URL.temporaryDirectory.appending(path: "alerts-\(UUID().uuidString).json"); defer { try? FileManager.default.removeItem(at: file) }
        let start = Calendar.current.startOfDay(for: .now), box = Box(), m = SkyAlertTests.FakeMessages(true)
        let p = plan(start + 2 * 86_400 + 7 * 3600)
        // Fog below the top that whole day, and on no other.
        let sky = SkyAlertTests.CountingSky((0..<96).map { hour(start + Double($0) * 3600, $0 >= 48 && $0 < 72 ? .fog : .gone) })
        func alerts() -> SkyAlerts { SkyAlerts(file: file, messages: m, sky: sky, home: { [home] in home }, travel: { _, _ in Legs(driveSeconds: 3600) }, coming: { box.plans }) }
        let a = alerts()
        _ = await a.watch(Gem(candidate: Candidate(id: p.placeID, name: p.placeName, kind: .peak, metres: 0, latitude: p.lat, longitude: p.lon, ele: p.ele)), pro: true)
        await a.refresh(pro: true); XCTAssertFalse(m.waiting.isEmpty)

        a.tripsChanged(p); XCTAssertTrue(m.waiting.isEmpty); XCTAssertTrue(a.alerts.isEmpty)
        await a.refresh(pro: true); XCTAssertTrue(m.waiting.isEmpty, "the next check brought it back"); XCTAssertEqual(a.watched.map(\.id), [p.placeID])
        box.plans = [p]; await a.refresh(pro: true); XCTAssertFalse(m.waiting.isEmpty, "planned again, and not told")

        box.plans = []; let again = alerts(); again.tripsChanged()
        XCTAssertTrue(m.waiting.isEmpty)
        await again.refresh(pro: true); XCTAssertTrue(m.waiting.isEmpty)
    }
}
