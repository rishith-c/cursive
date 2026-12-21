import CoreLocation
import XCTest
@testable import Cursive

/// Audit finding 6, and the ticket made at 8:53 that said "Leave 7:27 AM" (68 min drive): no plan for a time you cannot
/// get there by, leaving now.
@MainActor final class PastTimeTests: XCTestCase {
    let gem = Gem(candidate: Candidate(id: "p", name: "East Peak", kind: .peak, metres: 25_000, latitude: 37.929, longitude: -122.578, ele: 784))
    let here = CLLocation(latitude: 37.7793, longitude: -122.4193)
    let drive = Legs(driveSeconds: 68 * 60)
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }
    func at(_ day: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m, second: s))! }
    func reachable(_ now: Date) -> Date { PlanMath.reachable(now: now, lead: PlanMath.lead(drive, metres: 25_000), lat: 37.929, lon: -122.578, calendar: cal) }

    func isLate(_ t: Date, now: Date) async -> Bool {
        if case .late = await Planner.build(gem, wish: Wish(), sky: nil, from: here, weather: FixedSky(list: []), at: t, now: now, legs: drive) { true } else { false }
    }

    func testNoPlanForATimeYouCannotMake() async {
        let past = await isLate(at(20, 7, 20), now: at(20, 22, 0)); XCTAssertTrue(past, "a plan was made for a time already gone")
        let soon = await isLate(at(21, 8, 55), now: at(21, 8, 53)); XCTAssertTrue(soon, "a 68 min drive made in 2 min")
        let short = await isLate(at(21, 10, 20), now: at(21, 8, 53)); XCTAssertTrue(short, "10:20 is 87 min away; the drive, parking and setting up take 88")
        let fits = await isLate(at(21, 10, 25), now: at(21, 8, 53)); XCTAssertFalse(fits, "10:25 can be made")
    }

    /// 8:53, 68 min drive, 10 to park, 10 to set up: 10:21, so 10:25; and the ticket leaves after now.
    func testFirstTimeAndItsLeave() {
        XCTAssertEqual(reachable(at(21, 8, 53)), at(21, 10, 25))
        let plan = PlanMath.make(place: gem, wish: Wish(), moment: at(21, 10, 25), momentName: "Morning", legs: drive, sky: nil, hours: [])
        XCTAssertEqual(plan.leave, at(21, 8, 57))
    }

    /// The page left open: the first time moves on with the clock, and the plan made then still leaves after now.
    func testPageLeftOpen() {
        for minutes in stride(from: 0, through: 240, by: 7) {
            let now = at(21, 8, 53) + Double(minutes) * 60 + 30
            let plan = PlanMath.make(place: gem, wish: Wish(), moment: reachable(now), momentName: "Morning", legs: drive, sky: nil, hours: [])
            XCTAssertGreaterThanOrEqual(plan.leave!, now)
            XCTAssertLessThan(plan.leave!.timeIntervalSince(now), 300)
        }
    }

    /// 21:00: there would be no light left, so the next time is tomorrow's first light.
    func testLateEveningRollsToTheNextDay() {
        let t = reachable(at(21, 21, 0))
        XCTAssertGreaterThan(t, at(22, 6, 30)); XCTAssertLessThan(t, at(22, 7, 15))
        let overMidnight = reachable(at(21, 23, 30))
        XCTAssertEqual(overMidnight, t)
    }

    /// Before Apple Maps answers, the distance stands in for the drive: never none at all.
    func testDriveUnknown() { XCTAssertGreaterThanOrEqual(PlanMath.lead(nil, metres: 25_000), 50 * 60) }
}
