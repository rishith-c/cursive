import SwiftData
import XCTest
@testable import Cursive

/// What the finished screen and History say about an outing.
@MainActor final class MemoryTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000), a = Point(lat: 10, lon: 20)
    /// 100 readings, 10 s and 20 m apart, going north.
    private var walk: Run { Run(start: start, mode: "hike", name: "Hill", samples: (0..<100).map { Sample(t: Double($0) * 10, d: Double($0) * 20, point: a.moved(east: 0, north: Double($0) * 20), at: Double($0) * 10) }) }

    func testAPhotoIsPinnedWhereItWasTaken() throws {
        let r = walk
        let there = try XCTUnwrap(r.photo(taken: start + 500, at: a.moved(east: 15, north: 1000)))
        XCTAssertEqual(there.index, 50); XCTAssertTrue(there.pinned)
        // Its position counts more than its clock, a little either side.
        XCTAssertEqual(try XCTUnwrap(r.photo(taken: start + 560, at: a.moved(east: 0, north: 1000))).index, 50)
        // Without a position only the time is known: in the row, not on the land.
        let when = try XCTUnwrap(r.photo(taken: start + 500, at: nil))
        XCTAssertEqual(when.index, 50); XCTAssertFalse(when.pinned)
    }
    func testAPhotoFromElsewhereIsLeftOut() {
        let r = walk
        XCTAssertNil(r.photo(taken: start + 500, at: a.moved(east: 20_000, north: 0)), "sent by someone who was elsewhere")
        XCTAssertNil(r.photo(taken: start + 500, at: a), "at the start, eight minutes after leaving it")
        XCTAssertNil(r.photo(taken: start - 1, at: a)); XCTAssertNil(r.photo(taken: start + 991, at: a))
    }
    func testAPhotoWithoutATrack() {
        let r = Run(start: start, mode: "hike", name: "", samples: [Sample(t: 0, d: 0, at: 0), Sample(t: 600, d: 0, at: 600)])
        XCTAssertEqual(r.photo(taken: start + 400, at: a)?.pinned, false)
    }

    func testDeletingSaysWhatStaysInHealth() {
        XCTAssertTrue(SummaryView.deletes(inHealth: true, visit: true).contains("stays in Apple Health"))
        XCTAssertFalse(SummaryView.deletes(inHealth: false, visit: true).contains("Health"))
        XCTAssertFalse(SummaryView.deletes(inHealth: false, visit: false).contains("visit"))
    }

    func testAPeriodWithNothingInItIsEmpty() throws {
        let store = Outings(ModelContext(try .cursive(at: URL.temporaryDirectory.appending(path: UUID().uuidString))))
        var r = walk; r.id = UUID()
        try store.save(r, plan: Plan(placeID: "p", placeName: "Hill", kind: .peak, lat: 10, lon: 20, moment: start, momentName: "Sunrise"))
        XCTAssertEqual(store.total(.weekOfYear, now: start).count, 1)
        XCTAssertEqual(store.total(.weekOfYear, now: start).elapsed, 990)
        XCTAssertEqual(store.total(.weekOfYear, now: start + 8 * 86_400).count, 0)
        XCTAssertEqual(HistoryView.sums(store.total(.year, now: start)), "1 outing", "climb was not measured, so nothing is said")
    }

    func testOnlyAWholeMileIsAMile() {
        let m = Say.units.metres
        XCTAssertFalse(Say.split(0, Split(metres: m, seconds: 1)).hasPrefix("Last"))
        XCTAssertTrue(Say.split(1, Split(metres: m / 2, seconds: 1)).hasPrefix("Last 0.50"))
        XCTAssertTrue(Say.split(1, Split(metres: m + 9.9, seconds: 1)).hasPrefix("Last 1.01"))
    }
}
