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
}
