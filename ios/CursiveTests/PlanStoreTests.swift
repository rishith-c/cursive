import CoreLocation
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

    /// What a question, a line and a message call a plan: its day, and from a week ahead its date too, since ten days
    /// hold two Saturdays. The message always has the date: it is read in another app.
    func testAPlansNameAndDay() {
        for (days, dated) in [(0, false), (3, false), (6, false), (7, true), (30, true)] {
            let t = Calendar.current.date(byAdding: .day, value: days, to: Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!)!
            let plan = Plan(placeID: "x", placeName: "East Peak", kind: .peak, lat: 37.9, lon: -122.6, moment: t, momentName: "Sunrise")
            let day = t.formatted(.dateTime.weekday(.wide)), date = t.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
            XCTAssertEqual(plan.called, "East Peak on \(dated ? date : day)")
            XCTAssertEqual(plan.offMessage, "East Peak on \(t.formatted(.dateTime.weekday(.wide).month(.wide).day())) is off.")
            XCTAssertEqual(FriendPlan(id: plan.id, account: UUID(), place: "East Peak", moment: t).words, plan.called + " is off.")
        }
    }

    /// SkyMessage saves its plan again once the forecast is there, also after its page has closed: a plan cancelled there
    /// stays gone, any other is kept, and one planned again is a plan again.
    func testALateSaveDoesNotBringAPlanBack() async {
        let plan = PlanStore.fixture()[0]; defer { PlanStore.remove(plan.id) }
        func isThere() -> Bool { PlanStore.all().contains { $0.id == plan.id } }
        func saveFromAClosedPage(at t: Date) async {
            var p = plan; p.moment = t; let late = p
            let page = Task { try? await Task.sleep(for: .seconds(60)); PlanStore.save(late) }; page.cancel(); await page.value
        }
        PlanStore.save(plan); PlanStore.remove(plan.id)
        await saveFromAClosedPage(at: plan.moment); XCTAssertFalse(isThere())
        PlanStore.save(plan); XCTAssertTrue(isThere())
        await saveFromAClosedPage(at: plan.moment + 60); XCTAssertEqual(PlanStore.all().first { $0.id == plan.id }?.moment, plan.moment + 60, "a plan that is not cancelled was not kept")
    }

    /// Minutes are enough; seconds only in the last minute.
    func testCountdownSaysSecondsOnlyInTheLastMinute() {
        let now = Date(timeIntervalSinceReferenceDate: 820_000_000)
        let cases: [(Double, String)] = [(1_071, "In 17 min"), (11_109, "In 3 hr, 5 min"), (187_259, "In 2 days, 4 hr"), (51, "In 51 sec"), (-5, "Started")]
        for (left, words) in cases {
            XCTAssertEqual(Plan.countdown(to: now + left, now: now), words)
        }
    }

    /// A place or a plan kept with a borrowed photo of somewhere near it comes back with none; its own photo stays.
    func testBorrowedPhotosAreDroppedOnLoad() throws {
        let own = Shot(file: "a.jpg", source: .commons, credit: "Photo: A, CC BY 4.0, Wikimedia Commons", page: nil, colours: [], quality: 1)
        var near = own; near.credit = "Nearby: Battery Spencer. " + own.credit!
        for (shot, kept) in [(own, Shot?.some(own)), (near, nil)] {
            let gem = Gem(candidate: Candidate(id: "x", name: "X", kind: .view, metres: 0, latitude: 37, longitude: -122), area: nil, shot: shot)
            XCTAssertEqual(Place(gem).gem.shot, kept)
            var plan = Plan(placeID: "x", placeName: "X", kind: .view, lat: 37, lon: -122, moment: .now, momentName: "Sunrise"); plan.shot = shot
            XCTAssertEqual(try PlanStore.read(JSONEncoder().encode([plan])).first?.shot, kept)
        }
    }

    /// A message about a morning that is planned already opens that plan, with its friends and where to meet.
    func testAMessageOpensThePlanThatIsThere() {
        let t = Date(timeIntervalSinceReferenceDate: 819_999_960)
        func plan(_ place: String, _ moment: Date) -> Plan { Plan(placeID: place, placeName: place, kind: .peak, lat: 37.9, lon: -122.6, moment: moment, momentName: "Sunrise") }
        var mine = plan("east-peak", t); mine.meet = "12 Oak St"
        XCTAssertEqual(PlanStore.kept(for: plan("east-peak", t), in: [mine])?.meet, "12 Oak St")
        XCTAssertNil(PlanStore.kept(for: plan("east-peak", t + 86_400), in: [mine])); XCTAssertNil(PlanStore.kept(for: plan("davidson", t), in: [mine]))
    }

    // In CursiveTests/PlanStoreTests.swift (PlanStoreTests)
    /// "Meet here first" names a street only where the phone stands: not from an approximate place, a typed town or an old fix.
    @MainActor func testAStreetIsNamedOnlyWhereThePhoneStands() {
        let now = Date.now
        func fix(_ accuracy: Double, age: Double = 0) -> CLLocation { CLLocation(coordinate: .init(latitude: 37.9, longitude: -122.6), altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1, timestamp: now - age) }
        XCTAssertTrue(Here.exact(fix(20), precise: true, now: now))
        XCTAssertFalse(Here.exact(fix(20), precise: false, now: now)); XCTAssertFalse(Here.exact(fix(3_000), precise: true, now: now)); XCTAssertFalse(Here.exact(fix(20, age: 900), precise: true, now: now))
        XCTAssertFalse(Here.exact(CLLocation(latitude: 37.9, longitude: -122.6), precise: true), "a typed town has a street")
    }

    // In CursiveTests/PlanStoreTests.swift (PlanStoreTests)
    /// A phone that cannot write, as with a full disk: said, and never a plan that only looks made. A folder in the file's
    /// place refuses the write just the same.
    @MainActor func testAPlanThatIsNotWrittenSaysSo() async throws {
        let files = FileManager.default, url = PlanStore.url, aside = url.appendingPathExtension("aside"), plan = PlanStore.fixture()[0]
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: aside); try? files.moveItem(at: url, to: aside)
        defer { try? files.removeItem(at: url); try? files.moveItem(at: aside, to: url) }
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        XCTAssertFalse(PlanStore.save(plan))
        do { try await Social(api: SocialAPI(vault: UUID().uuidString), defaults: UserDefaults(suiteName: "test " + UUID().uuidString)!).move(plan); XCTFail("a plan that is not kept looks made") }
        catch { XCTAssertEqual(error as? SocialError, .server) }
        try files.removeItem(at: url)
        XCTAssertTrue(PlanStore.save(plan)); XCTAssertTrue(PlanStore.all().contains { $0.id == plan.id })
    }
}
