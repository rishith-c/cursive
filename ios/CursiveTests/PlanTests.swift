import XCTest
@testable import Cursive

final class PlanTests: XCTestCase {
    let sf = (lat: 37.7749, lon: -122.4194)
    var la: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }
    func local(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date { la.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }

    func testSunriseAndSunsetInSanFrancisco() {
        // Published times (NOAA): 2026-06-21 rise 5:48, set 20:35 PDT; 2026-12-21 rise 7:21, set 16:54 PST.
        for (day, rise, set) in [(local(2026, 6, 21), local(2026, 6, 21, 5, 48), local(2026, 6, 21, 20, 35)),
                                 (local(2026, 12, 21), local(2026, 12, 21, 7, 21), local(2026, 12, 21, 16, 54))] {
            XCTAssertEqual(Sun.rise(on: day, lat: sf.lat, lon: sf.lon, calendar: la)!.timeIntervalSince(rise), 0, accuracy: 150)
            XCTAssertEqual(Sun.set(on: day, lat: sf.lat, lon: sf.lon, calendar: la)!.timeIntervalSince(set), 0, accuracy: 150)
        }
        // Midsummer noon: 90 - 37.77 + 23.44 = 75.7 degrees.
        XCTAssertEqual(Sun.altitude(at: local(2026, 6, 21, 13, 12), lat: sf.lat, lon: sf.lon), 75.7, accuracy: 0.3)
        let g = Sun.golden(on: local(2026, 12, 21), lat: sf.lat, lon: sf.lon, calendar: la)
        XCTAssertTrue(g.evening!.contains(local(2026, 12, 21, 16, 54)), "sunset is inside evening golden hour")
        XCTAssertTrue(g.morning!.contains(local(2026, 12, 21, 7, 21)))
    }

    func testDays() {
        let saturday = local(2026, 12, 19, 9) // a Saturday
        XCTAssertEqual(PlanMath.days(.weekend, now: saturday, calendar: la).count, 2)
        XCTAssertEqual(PlanMath.days(.tomorrow, now: saturday, calendar: la), [local(2026, 12, 20)])
        XCTAssertEqual(PlanMath.days(.week, now: saturday, calendar: la).count, 7)
        // Named on a Saturday, "Saturday" is that day, and the next one once it is over.
        var named = Wish(); named.weekday = 7
        XCTAssertEqual(PlanMath.days(named, now: saturday, calendar: la), [local(2026, 12, 19), local(2026, 12, 26)])
        named.weekday = 1
        XCTAssertEqual(PlanMath.days(named, now: saturday, calendar: la), [local(2026, 12, 20)])
        XCTAssertTrue(PlanMath.allows(named, local(2026, 12, 20, 7), now: saturday, calendar: la)); XCTAssertFalse(PlanMath.allows(named, local(2026, 12, 21, 7), now: saturday, calendar: la))
        XCTAssertTrue(PlanMath.allows(Wish(), local(2026, 12, 28), now: saturday, calendar: la))
    }

    func testMomentSkipsWhatIsTooSoonAndPicksTheDryDay() {
        var wish = Wish(); wish.mood = .sunrise; wish.when = .week
        let now = local(2026, 12, 21, 6, 30)   // too late for today's 7:21 sunrise with a 1 h drive
        let first = PlanMath.moment(for: wish, sky: nil, hours: [], lat: sf.lat, lon: sf.lon, now: now, ready: 3600, calendar: la)!
        XCTAssertEqual(la.component(.day, from: first.0), 22); XCTAssertEqual(first.1, "Sunrise")
        // Rain on the 22nd, dry on the 23rd: the 23rd wins.
        let rise22 = Sun.rise(on: local(2026, 12, 22), lat: sf.lat, lon: sf.lon, calendar: la)!, rise23 = Sun.rise(on: local(2026, 12, 23), lat: sf.lat, lon: sf.lon, calendar: la)!
        let hours = [SkyHour(date: rise22, low: 0.2, mid: 0.2, high: 0.2, rain: 0.8, wind: 5, daylight: true),
                     SkyHour(date: rise23, low: 0.2, mid: 0.2, high: 0.2, rain: 0.0, wind: 3, daylight: true)]
        XCTAssertEqual(la.component(.day, from: PlanMath.moment(for: wish, sky: nil, hours: hours, lat: sf.lat, lon: sf.lon, now: now, ready: 3600, calendar: la)!.0), 23)
        // The driest day of all, and freezing rain on the way: never that one.
        var icy = hours; icy[1].danger = .ice
        XCTAssertEqual(la.component(.day, from: PlanMath.moment(for: wish, sky: nil, hours: icy, lat: sf.lat, lon: sf.lon, now: now, ready: 3600, calendar: la)!.0), 22)
        // Above the clouds uses the sky's best hour.
        wish.mood = .aboveClouds
        let call = SkyCall(chance: .good, hour: local(2026, 12, 24, 8), reason: "")
        XCTAssertEqual(PlanMath.moment(for: wish, sky: call, hours: [], lat: sf.lat, lon: sf.lon, now: now, ready: 3600, calendar: la)!.1, "Clouds below, best chance")
    }

    func testTimelineWorksBackFromTheMoment() {
        let gem = Gem(candidate: Candidate(id: "p", name: "East Peak", kind: .peak, metres: 25_000, latitude: 37.929, longitude: -122.578, ele: 784))
        var wish = Wish(); wish.mood = .sunrise; wish.people = 3
        let moment = local(2026, 12, 22, 7, 21)
        let legs = Legs(driveSeconds: 50 * 60, driveMetres: 30_000, walkSeconds: 15 * 60, walkMetres: 500, parkingName: "East Peak lot")
        let plan = PlanMath.make(place: gem, wish: wish, moment: moment, momentName: "Sunrise", legs: legs, sky: nil, hours: [])
        XCTAssertEqual(plan.steps.map(\.title), ["Leave", "Arrive", "Walk", "Set up", "Sunrise"])
        // 7:21 - 10 set up - 15 walk - 10 park - 50 drive = 5:56.
        XCTAssertEqual(plan.leave, local(2026, 12, 22, 5, 56))
        XCTAssertEqual(plan.steps[2].time, local(2026, 12, 22, 6, 56))
        XCTAssertTrue(plan.bring.contains("A headlamp"), "walking before sunrise")
        XCTAssertTrue(plan.bring.contains("A warm layer"))
        XCTAssertEqual(plan.people, 3)
        XCTAssertTrue(plan.notes.contains("The weather for that hour could not be checked."))
        XCTAssertEqual(plan.parking, "Parking: East Peak lot. Check signs for fees and hours.")
        // Without directions, nothing is made up.
        let bare = PlanMath.make(place: gem, wish: wish, moment: moment, momentName: "Sunrise", legs: Legs(), sky: nil, hours: [])
        XCTAssertEqual(bare.steps.map(\.title), ["Arrive", "Set up", "Sunrise"])
        XCTAssertTrue(bare.notes.contains("The driving time could not be found."))
        XCTAssertNil(bare.driveMinutes)
    }

    func testBring() {
        XCTAssertEqual(PlanMath.bring(kind: .swim, ele: 0, sunAtMoment: 45, darkWalk: false, rain: 0.4, mood: .none, effort: .any),
                       ["Water", "A rain jacket", "Sunscreen", "Swimwear and a towel"])
        XCTAssertFalse(PlanMath.bring(kind: .beach, ele: 0, sunAtMoment: 5, darkWalk: true, rain: 0, mood: .sunset, effort: .any).contains("Swimwear and a towel"))
        XCTAssertTrue(PlanMath.bring(kind: .trail, ele: 100, sunAtMoment: 40, darkWalk: false, rain: 0, mood: .snow, effort: .any).contains("Traction for snow"))
    }
}
