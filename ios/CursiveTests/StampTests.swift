import SwiftUI
import XCTest
@testable import Cursive

/// The stamp's edge, its four inks and where the stamps lie in the book.
final class StampTests: XCTestCase {
    // MARK: Edge

    /// Whole half-round bites on all four sides and a quarter out of each corner, at any size.
    func testEdgeClosesWithWholeBites() {
        for w in [38.0, 60, 83, 150, 300, 340] {
            let size = CGSize(width: w, height: w / StampMath.ratio), path = StampEdge().path(in: CGRect(origin: .zero, size: size))
            var closed = 0; path.forEach { if case .closeSubpath = $0 { closed += 1 } }
            XCTAssertEqual(closed, 1)
            XCTAssertEqual(path.boundingRect.width, w, accuracy: 0.01); XCTAssertEqual(path.boundingRect.height, size.height, accuracy: 0.01)
            // The path itself, looked at 20 times larger: `contains` flattens curves of a point or two into straight lines.
            let near = path.applying(CGAffineTransform(scaleX: 20, y: 20))
            func inside(_ q: CGPoint) -> Bool { near.contains(CGPoint(x: q.x * 20, y: q.y * 20)) }
            let p = w / Double(StampMath.across), r = p * StampMath.bite, mid = CGPoint(x: w / 2, y: size.height / 2)
            XCTAssertEqual(size.height / p, Double(StampMath.down), accuracy: 1e-9, "a pitch does not fit the height whole")
            for i in 0..<StampMath.holes {
                let c = StampMath.hole(i, size), corner = i == 0 || i == 14 || i == 30 || i == 44
                let dx = c.x == 0 ? 1.0 : c.x > w - 0.01 ? -1 : 0, dy = c.y == 0 ? 1.0 : c.y > size.height - 0.01 ? -1 : 0
                let long = (dx * dx + dy * dy).squareRoot(); XCTAssertGreaterThan(long, 0, "hole \(i) is not on the edge")
                func at(_ d: Double) -> CGPoint { CGPoint(x: c.x + dx / long * d, y: c.y + dy / long * d) }
                XCTAssertFalse(inside(at(r * 0.93)), "hole \(i) of \(w) is not whole"); XCTAssertTrue(inside(at(r * 1.07)), "hole \(i) of \(w) is too deep")
                // Paper stands between this bite and the next.
                let n = StampMath.hole(i + 1, size), m = CGPoint(x: (c.x + n.x) / 2, y: (c.y + n.y) / 2)
                let inward = CGPoint(x: m.x + (abs(m.x - mid.x) > w / 2 - 0.01 ? (mid.x - m.x).sign == .minus ? -0.3 : 0.3 : 0), y: m.y + (abs(m.y - mid.y) > size.height / 2 - 0.01 ? (mid.y - m.y).sign == .minus ? -0.3 : 0.3 : 0))
                XCTAssertTrue(inside(inward), "no tooth after hole \(i) of \(w)")
                if corner { XCTAssertFalse(inside(at(0.3))) }
            }
        }
    }
    func testUnpunchedIsARectangleAndHolesComeInOrder() {
        let r = CGRect(x: 0, y: 0, width: 140, height: 160)
        XCTAssertTrue(StampEdge(punched: 0).path(in: r).contains(CGPoint(x: 1, y: 1)))
        let half = StampEdge(punched: 0.5).path(in: r)
        XCTAssertFalse(half.contains(CGPoint(x: 70, y: 1)), "the top is punched first"); XCTAssertTrue(half.contains(CGPoint(x: 1, y: 80)), "the left is punched last")
    }

    // MARK: Inks

    func testPlatesMultiplyBackToThePhoto() {
        var worst = 0.0, sum = 0.0, n = 0.0
        for r in stride(from: 0.0, through: 1, by: 0.125) { for g in stride(from: 0.0, through: 1, by: 0.125) { for b in stride(from: 0.0, through: 1, by: 0.125) {
            // Colours of photos: no ink on paper is a pure light green or blue.
            let c = SIMD3(r, g, b); guard c.max() - c.min() <= 0.5 else { continue }
            let p = Separation.plates(c), back = p[0] * p[1] * p[2] * p[3], off = abs(back.x - r) + abs(back.y - g) + abs(back.z - b)
            worst = max(worst, off / 3); sum += off / 3; n += 1
        } } }
        XCTAssertLessThan(sum / n, 0.02); XCTAssertLessThan(worst, 0.12)
    }
    func testEachPlateIsItsOwnInk() {
        let p = Separation.plates(SIMD3(0.35, 0.30, 0.25))
        XCTAssertLessThan(p[0].z, p[0].x, "yellow holds back blue"); XCTAssertLessThan(p[1].y, p[1].x, "magenta holds back green"); XCTAssertLessThan(p[2].x, p[2].z, "cyan holds back red")
        XCTAssertEqual(p[3].x, p[3].z, accuracy: 1e-9)
        for w in Separation.plates(SIMD3(1, 1, 1)) { XCTAssertGreaterThan(w.min(), 0.99, "ink on bare paper") }
    }

    // MARK: Book

    func testHueOrder() {
        let all: [(hue: Double, chroma: Double)] = [(0.7, 0.1), (0.2, 0.001), (0.1, 0.1), (0.4, 0.1), (0.9, 0)]
        XCTAssertEqual(BookLayout.byHue(all), [2, 3, 0, 1, 4], "round the wheel, greys last")
    }
    func testEveryStampStaysOnThePage() {
        for width in [272.0, 327, 345, 354, 392] {
            for n in 1...60 {
                let tilt = (0..<n).map { BookLayout.tilt("place \($0)") }
                for large in [false, true] {
                    let c = BookLayout.columns(n, width: width, large: large)
                    if n >= 7 { XCTAssertEqual(c, large ? 2 : width < 340 ? 3 : 4) }
                    let grid = BookLayout.grid(tilt, width: width, columns: c)
                    check(grid, n, width, "grid")
                    for i in 0..<n { for j in i + 1..<n where j <= i + c { XCTAssertFalse(grid.spots[i].box.insetBy(dx: 0.5, dy: 0.5).intersects(grid.spots[j].box), "grid \(n): \(i) lies on \(j)") } }
                    // 60 stamps over one, two and five years.
                    for years in [1, 2, 5] {
                        let by = (0..<years).map { y in (year: 2026 - y, tilt: tilt.enumerated().filter { $0.offset % years == y }.map(\.element)) }
                        let page = BookLayout.years(by, width: width, large: large, head: 56)
                        check(page, n, width, "years"); XCTAssertEqual(page.heads.map(\.count).reduce(0, +), n)
                        for h in page.heads { XCTAssertLessThanOrEqual(h.x + h.width, width + 0.5) }
                    }
                }
                let ring = BookLayout.ring(tilt, width: width)
                check(ring, n, width, "ring")
                XCTAssertGreaterThanOrEqual(ring.clear, 40, "no room for the count with \(n)")
                if n > 2 { for s in ring.spots { XCTAssertGreaterThan(hypot(s.x - ring.middle.x, s.y - ring.middle.y) - s.width * 0.8, 38, "a stamp lies on the count with \(n)") } }
            }
        }
    }
    private func check(_ page: BookLayout.Page, _ n: Int, _ width: Double, _ what: String) {
        XCTAssertEqual(page.spots.count, n)
        for s in page.spots {
            XCTAssertGreaterThanOrEqual(s.box.minX, -1, "\(what) \(n) at \(width)"); XCTAssertLessThanOrEqual(s.box.maxX, width + 1, "\(what) \(n) at \(width)")
            XCTAssertGreaterThanOrEqual(s.box.minY, -2, "\(what) \(n) at \(width)"); XCTAssertLessThanOrEqual(s.box.maxY, page.height + 2, "\(what) \(n) at \(width)")
            XCTAssertGreaterThan(s.width, 24, "\(what) \(n) at \(width) is too small to see")
        }
    }
    func testTiltIsItsOwnAndStays() {
        let t = (0..<60).map { BookLayout.tilt("seed\($0)") }
        XCTAssertEqual(t, (0..<60).map { BookLayout.tilt("seed\($0)") }); XCTAssertGreaterThan(Set(t).count, 55)
        XCTAssertTrue(t.allSatisfy { abs($0) <= 1 })
    }

    // MARK: Card and time

    @MainActor func testLookAroundIsNeverShared() {
        XCTAssertFalse(StoryCard.mayShare(Shot(file: "x.jpg", source: .lookAround, credit: "", colours: [], quality: 1)))
        XCTAssertFalse(StoryCard.mayShare(nil)); XCTAssertTrue(StoryCard.mayShare(Shot(file: "x.jpg", source: .commons, credit: "", colours: [], quality: 1)))
    }
    /// The card itself, with the longest kind of name and with none: its size, and paper left empty where Stories has its controls.
    @MainActor func testStoryCard() async throws {
        let plan = Plan(placeID: "p", placeName: "Rancho Corral de Tierra Overlook at Montara Mountain", kind: .peak, lat: 37.9, lon: -122.5, shot: Shot(file: "never.jpg", source: .lookAround, credit: "Look Around", colours: [], quality: 1), moment: .now, momentName: "Sunrise")
        let run = Run(start: Date(timeIntervalSince1970: 1_790_000_000), name: "Hill", samples: (0..<100).map { Sample(t: Double($0) * 10, d: Double($0) * 20) })
        for name in [plan.placeName, nil] {
            let made = await StoryCard(plan: plan, run: run, units: .miles, name: name, land: UIImage(cgImage: TestPhotos.made("bright"))).image(), card = try XCTUnwrap(made?.cgImage)
            let a = XCTAttachment(image: UIImage(cgImage: card)); a.name = name == nil ? "card hidden" : "card long"; a.lifetime = .keepAlways; add(a)
            XCTAssertEqual(card.width, 1080); XCTAssertEqual(card.height, 1920)
            var px = [UInt8](repeating: 0, count: 1080 * 1920 * 4)
            px.withUnsafeMutableBytes { b in CGContext(data: b.baseAddress, width: 1080, height: 1920, bitsPerComponent: 8, bytesPerRow: 4320, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(card, in: CGRect(x: 0, y: 0, width: 1080, height: 1920)) }
            for y in stride(from: 1590, to: 1915, by: 5) { for x in stride(from: 5, to: 1075, by: 5) { XCTAssertGreaterThan(px[(y * 1080 + x) * 4], 235, "something at \(x), \(y), under the controls of Stories"); if px[(y * 1080 + x) * 4] <= 235 { return } } }
        }
    }
    func testPrintingRunsInOrder() {
        XCTAssertEqual(StampMoment(0).ink, 0); XCTAssertEqual(StampMoment(0).step, 0)
        XCTAssertEqual(StampMoment(StampMoment.inked).ink, 1); XCTAssertEqual(StampMoment(StampMoment.inked).punched, 0); XCTAssertEqual(StampMoment(StampMoment.inked).step, 4)
        XCTAssertEqual(StampMoment(StampMoment.holed + 0.01).step, 5); XCTAssertEqual(StampMoment(.infinity), StampMoment(StampMoment.end + 1)); XCTAssertEqual(StampMoment(.infinity).lifted, 1)
    }
}
