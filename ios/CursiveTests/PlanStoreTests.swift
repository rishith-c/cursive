import XCTest
@testable import Cursive

/// The Plans tab showed six copies of one plan: every "Plan it" makes a new id, and the store kept each one. The same
/// place at the same minute replaces the stored plan; another place, or another time, is added.
final class PlanStoreTests: XCTestCase {
    func testTheSamePlanTwiceIsKeptOnce() {
        let t = Date(timeIntervalSinceReferenceDate: 819_999_960)   // on a whole minute
        func plan(_ place: String, _ moment: Date) -> Plan {
            Plan(placeID: place, placeName: place, kind: .peak, lat: 37.9, lon: -122.6, moment: moment, momentName: "Sunrise")
        }
        var plans: [Plan] = []
        for _ in 0..<6 { plans = PlanStore.merged(plans, plan("east-peak", t)) }
        XCTAssertEqual(plans.count, 1, "the same place and time made six times is kept once")
        plans = PlanStore.merged(plans, plan("east-peak", t + 86_400))
        plans = PlanStore.merged(plans, plan("davidson", t))
        XCTAssertEqual(plans.count, 3, "another day, or another place, is a plan of its own")
        let again = plan("davidson", t + 20)
        plans = PlanStore.merged(plans, again)
        XCTAssertEqual(plans.count, 3)
        XCTAssertEqual(plans.last?.id, again.id, "the newer plan replaces the older one")
    }

    /// Minutes are enough; seconds only in the last minute.
    func testCountdownSaysSecondsOnlyInTheLastMinute() {
        let now = Date(timeIntervalSinceReferenceDate: 820_000_000)
        let cases: [(Double, String)] = [(1_071, "In 17 min"), (11_109, "In 3 hr, 5 min"), (187_259, "In 2 days, 4 hr"), (51, "In 51 sec"), (-5, "In 0 sec")]
        for (left, words) in cases {
            XCTAssertEqual(Plan.countdown(to: now + left, now: now), words)
        }
        // The next tick is when the minute changes, then every second.
        let ticks = Array(Countdown(moment: now + 130).entries(from: now, mode: .normal).prefix(5)).map { (now + 130).timeIntervalSince($0).rounded() }
        XCTAssertEqual(ticks, [130, 120, 60, 59, 58])
    }
}
