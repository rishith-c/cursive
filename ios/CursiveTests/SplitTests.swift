import XCTest
@testable import Cursive
final class SplitTests: XCTestCase {
    /// The splits add up to the total shown, whatever is left over and however long someone stands at the end.
    func testSplitsAddUp() {
        for end in [900.0, 1609.344, 1615, 3218.7, 3225, 5000] {
            for rest in [0.0, 41.3] {
                var r = Run(start: .now, name: "", samples: stride(from: 0.0, through: end, by: 3.7).map { Sample(t: $0 / 1.31, d: $0) })
                r.samples.append(Sample(t: end / 1.31, d: end)); r.samples.append(Sample(t: end / 1.31 + rest, d: end))
                for unit in [1609.344, 1000] {
                    let s = r.splits(unit)
                    XCTAssertEqual(clock(Double(s.map(\.seconds).reduce(0, +))), clock(r.seconds), "\(end) m, \(rest) s standing")
                    XCTAssertEqual(s.map(\.metres).reduce(0, +), r.metres, accuracy: 0.001, "\(end) m")
                }
            }
        }
    }

    /// Without GPS the distance stands still and then arrives all at once: the miles in between still get the time they took,
    /// not nine minutes for one and a second for the next.
    func testMilesInsideAGapGetTheirOwnTime() {
        let speed = 3.0, from = 500.0, to = 5600.0, whole = 6000.0
        let r = Run(start: .now, name: "", samples: stride(from: 0.0, through: whole / speed, by: 1).map { t in
            let d = t * speed; return Sample(t: t, d: d > from && d < to ? from : d)
        })
        for unit in [1609.344, 1000] {
            for s in r.splits(unit) { XCTAssertEqual(Double(s.seconds), s.metres / speed, accuracy: 2, "\(Int(s.metres)) m") }
        }
        // Standing before a road is no gap: that time stays with the mile it was spent in.
        var rest = Run(start: .now, name: "", samples: stride(from: 0.0, through: 300, by: 1).map { Sample(t: $0, d: $0 * speed) })
        rest.samples += stride(from: 1.0, through: 120, by: 1).map { Sample(t: 300 + $0, d: 900) } + stride(from: 1.0, through: 700, by: 1).map { Sample(t: 420 + $0, d: 900 + $0 * speed) }
        XCTAssertEqual(Double(rest.splits(1000)[0].seconds), 1000 / speed + 120, accuracy: 2)
        XCTAssertEqual(Double(rest.splits(1000)[1].seconds), 1000 / speed, accuracy: 2)
    }

    @MainActor func testASplitIsHeardWithItsNames() {
        let heads: [String?] = ["Distance", "Moving", "Pace /mi", "Climb"]
        XCTAssertEqual(SplitLine(heads: heads, cells: ["1", "8:32", "8:32", "120 ft"]).said, "1, Moving 8:32, Pace /mi 8:32, Climb 120 ft")
        XCTAssertEqual(SplitLine(heads: ["Distance", "Moving", "Pace /mi", nil], cells: ["Total", "17:04", "", nil]).said, "Total, Moving 17:04")
    }
}
