import SwiftUI
import XCTest
@testable import Cursive

/// The week round a face.
final class RingsTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; c.firstWeekday = 1; return c }
    private func at(_ day: Int, _ hour: Int = 8) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour))! }

    /// 10 January 2027 is a Sunday.
    func testAFriendsWeek() {
        let week = [at(11), at(13, 6), at(13, 18), at(5), at(17)].ring(now: at(14), calendar: cal)
        XCTAssertEqual(week.map(\.out), [false, true, false, true, false, false, false], "Monday and Wednesday, once each, and no other week")
        XCTAssertEqual(week.first?.date, at(10, 0))
        var monday = cal; monday.firstWeekday = 2
        XCTAssertEqual([at(11), at(13)].ring(now: at(14), calendar: monday).map(\.out), [true, false, true, false, false, false, false], "the week begins where the calendar says")
        XCTAssertEqual([Date]().ring(now: at(14), calendar: cal).count, 7)
    }
    /// The week the clocks change has seven days as well.
    func testTheWeekTheClocksChange() {
        let march = cal.date(from: DateComponents(year: 2027, month: 3, day: 17, hour: 12))!, week = [march].ring(now: march, calendar: cal)
        XCTAssertEqual(Set(week.map(\.date)).count, 7); XCTAssertEqual(week.filter(\.out).count, 1)
        XCTAssertTrue(week.allSatisfy { cal.component(.hour, from: $0.date) == 0 })
    }
    @MainActor func testYourOwnWeek() {
        let run = Effort(id: UUID(), start: at(12), end: at(12, 9), kind: .run, moving: 1_800, metres: 5_000)
        let week = [OutDay(date: at(11, 0), efforts: []), OutDay(date: at(12, 0), efforts: [run])]
        XCTAssertEqual(week.ring.map(\.out), [false, true])
    }

    /// The designer's three sizes, and everything between them in between.
    func testTheMeasures() {
        for (size, line, radius, face, span) in [(120.0, 6.0, 56.0, 96.0, 41.43), (64, 4.27, 29.87, 49, 38.43), (40, 2.67, 18.67, 31, 36.43)] {
            let m = RingMeasure(size: size)
            XCTAssertEqual(m.line, line, accuracy: 0.01, "\(size)"); XCTAssertEqual(m.radius, radius, accuracy: 0.01, "\(size)"); XCTAssertEqual(m.face, face, accuracy: 0.01, "\(size)"); XCTAssertEqual(m.span, span, accuracy: 0.01, "\(size)")
        }
        for size in stride(from: 40.0, through: 204, by: 4) {
            let m = RingMeasure(size: size)
            XCTAssertLessThanOrEqual(m.radius + m.line / 2, size / 2 + 0.01, "inside its box at \(size)")
            XCTAssertGreaterThan(m.radius - m.line / 2 - m.face / 2, size * 0.02, "room between the face and the ring at \(size)")
            let gap = (360 / 7 - m.span) * .pi / 180 * m.radius - m.line
            XCTAssertGreaterThan(gap, 1.5, "two arcs do not touch at \(size)")
        }
        XCTAssertEqual(RingMeasure.middle(0), 0); XCTAssertEqual(RingMeasure.middle(7), 360)
    }

    @MainActor func testInWords() {
        let before = Tongue.code; defer { Tongue.use(before) }
        Tongue.use("en")
        let week = [at(11), at(13)].ring(now: at(14), calendar: cal)
        let names = week.filter(\.out).map { $0.date.formatted(.dateTime.weekday(.wide).locale(Tongue.locale)) }
        XCTAssertEqual(FaceRings<EmptyView>.said(week), names.listed)
        XCTAssertEqual(FaceRings<EmptyView>.said(week, goal: 4), "2 of 4 days. " + names.listed)
        XCTAssertEqual(FaceRings<EmptyView>.said([Date]().ring(now: at(14), calendar: cal)), "No outings this week"); XCTAssertEqual(FaceRings<EmptyView>.said([]), "")
        for code in Tongue.all { Tongue.use(code); let said = FaceRings<EmptyView>.said(week, goal: 4); XCTAssertFalse(said.isEmpty || said.contains("%"), "\(code): \(said)") }
    }
}
