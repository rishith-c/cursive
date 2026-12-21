import CoreLocation
import XCTest
@testable import Cursive

/// Audit finding 6: a plan could be made for a time already gone, and it used up the week's free plan.
@MainActor final class PastTimeTests: XCTestCase {
    func testNoPlanForAPastTime() async {
        let gem = Gem(candidate: Candidate(id: "p", name: "East Peak", kind: .peak, metres: 25_000, latitude: 37.929, longitude: -122.578, ele: 784))
        let here = CLLocation(latitude: 37.7793, longitude: -122.4193)
        // 22:00, and 07:20 the same day chosen.
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 22))!
        let morning = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 7, minute: 20))!
        let plan = await Planner.build(gem, wish: Wish(), sky: nil, from: here, at: morning, now: now)
        XCTAssertNil(plan, "a plan was made for a time already gone")
    }
}
