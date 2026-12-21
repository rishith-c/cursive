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
}
