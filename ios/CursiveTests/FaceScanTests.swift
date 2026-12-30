import UIKit
import XCTest
@testable import Cursive

/// The scan of a face for the avatar: its steps, its one line of words, and which picture it keeps. No camera and no face
/// of anybody: only where a face would be.
final class FaceScanTests: XCTestCase {
    private func face(_ turn: Double = 0, wide: Double = 0.42, x: Double = 0.5, y: Double = 0.5, dark: Bool = false, quality: Double = 0.5) -> FaceSeen {
        FaceSeen(box: CGRect(x: x - wide / 2, y: y - wide / 2, width: wide, height: wide), turn: turn, dark: dark, quality: quality)
    }
    /// Thirty looks a second, for so long.
    private func look(_ s: inout FaceScan, _ faces: [FaceSeen], from start: Double, for seconds: Double) -> Double {
        let n = Int(seconds * 30)
        for i in 0...n { s.look(faces, at: start + Double(i) / 30) }
        return start + Double(n + 1) / 30
    }

    func testTheFourSteps() {
        var s = FaceScan()
        XCTAssertEqual(s.hint, .ahead); XCTAssertEqual(s.filled, 0)
        var t = look(&s, [face()], from: 0, for: 0.5)
        XCTAssertEqual(s.step, .ahead); XCTAssertTrue((10...22).contains(s.filled), "\(s.filled)")
        t = look(&s, [face()], from: t, for: 0.7)
        XCTAssertEqual(s.step, .left); XCTAssertEqual(s.hint, .left, "the next thing to do is said at once"); XCTAssertEqual(s.filled, 32)
        // Half a turn is half a third, and it stays when the head goes back.
        t = look(&s, [face(-7)], from: t, for: 0.2); XCTAssertEqual(s.filled, 48)
        t = look(&s, [face(0)], from: t, for: 0.3); XCTAssertEqual(s.filled, 48)
        t = look(&s, [face(12)], from: t, for: 0.3); XCTAssertEqual(s.filled, 48, "the wrong way does not count")
        t = look(&s, [face(-15)], from: t, for: 0.1); XCTAssertEqual(s.step, .right); XCTAssertEqual(s.filled, 64)
        t = look(&s, [face(15)], from: t, for: 0.1); XCTAssertEqual(s.step, .still); XCTAssertEqual(s.hint, .still); XCTAssertEqual(s.filled, 96)
        XCTAssertFalse(s.finished)
        _ = look(&s, [face(2)], from: t, for: 1); XCTAssertTrue(s.finished)
    }
    func testTheMarksNeverGoBack() {
        var s = FaceScan(), last = 0, t = 0.0
        for i in 0..<400 {
            let turn = 16 * sin(Double(i) / 20)
            s.look(i % 17 == 0 ? [] : [face(turn)], at: t); t += 1 / 30
            XCTAssertGreaterThanOrEqual(s.filled, last); last = s.filled
        }
        XCTAssertLessThanOrEqual(last, FaceScan.ticks)
    }
    /// What is wrong stops the scan and is said, one thing at a time.
    func testWhatIsInTheWay() {
        let cases: [([FaceSeen], FaceScan.Hint)] = [([], .centre), ([face(x: 0.8)], .centre), ([face(wide: 0.15)], .closer), ([face(wide: 0.9)], .back), ([face(dark: true)], .light), ([face(wide: 0.4, x: 0.35), face(wide: 0.35, x: 0.75)], .alone)]
        for (seen, hint) in cases {
            var s = FaceScan(); _ = look(&s, seen, from: 0, for: 2)
            XCTAssertEqual(s.hint, hint); XCTAssertEqual(s.filled, 0, "\(hint)")
        }
        var s = FaceScan(); _ = look(&s, [face(), face(wide: 0.1, x: 0.9)], from: 0, for: 1.2)
        XCTAssertEqual(s.step, .left, "somebody far behind is nobody's business")
    }
    /// One missed look does not change the words.
    func testTheLineDoesNotFlicker() {
        var s = FaceScan(), said: [FaceScan.Hint] = [s.hint]
        for i in 0..<25 { s.look(i % 4 == 0 ? [] : [face()], at: Double(i) / 30); if s.hint != said.last { said.append(s.hint) } }
        XCTAssertEqual(said, [.ahead])
        var t = look(&s, [], from: 1, for: 1); XCTAssertEqual(s.hint, .centre)
        t = look(&s, [face()], from: t, for: 0.4); XCTAssertNotEqual(s.hint, .centre)
    }
    /// Somebody who cannot turn their head, or look straight ahead, gets there as well.
    func testNobodyIsKeptWaiting() {
        var s = FaceScan(), t = look(&s, [face()], from: 0, for: 1.2)
        XCTAssertEqual(s.step, .left)
        t = look(&s, [face()], from: t, for: 9.3); XCTAssertEqual(s.step, .right)
        t = look(&s, [face()], from: t, for: 9.3); XCTAssertEqual(s.step, .still)
        t = look(&s, [face()], from: t, for: 1); XCTAssertTrue(s.finished)
        var side = FaceScan(); t = look(&side, [face(18)], from: 0, for: 9.3); XCTAssertEqual(side.step, .left)
        var gone = FaceScan(); t = look(&gone, [face()], from: 0, for: 1.2); t = look(&gone, [face(-15)], from: t, for: 0.1); t = look(&gone, [face(15)], from: t, for: 0.1)
        _ = look(&gone, [], from: t, for: 3.2); XCTAssertTrue(gone.finished, "the picture is there already")
    }
    func testACameraThatStoodStill() {
        var s = FaceScan(); s.look([face()], at: 0); s.look([face()], at: 60)
        XCTAssertEqual(s.step, .ahead); XCTAssertLessThan(s.filled, 12)
    }

    func testTheBestPicture() {
        var b = BestFace()
        XCTAssertFalse(b.takes(face(dark: true))); XCTAssertFalse(b.takes(face(x: 0.9)))
        XCTAssertTrue(b.takes(face(quality: 0.4)))
        XCTAssertFalse(b.takes(face(quality: 0.41)), "a hair better is not worth the work")
        XCTAssertTrue(b.takes(face(quality: 0.6)))
        XCTAssertFalse(b.takes(face(15, quality: 0.8)), "a turned one is not better for being sharp")
        XCTAssertFalse(b.takes(face(quality: 0.5)))
    }

    /// Vision counts from the foot of the whole frame, the round window from the top of the square in its middle.
    func testWhereAFaceIsInTheWindow() {
        let w = FaceSeen.window(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25), in: CGSize(width: 1080, height: 1920))
        XCTAssertEqual(w.minX, 0.25, accuracy: 0.001); XCTAssertEqual(w.width, 0.5, accuracy: 0.001)
        XCTAssertEqual(w.minY, (480 - 420) / 1080, accuracy: 0.001); XCTAssertEqual(w.height, 480 / 1080, accuracy: 0.001)
        XCTAssertEqual(FaceCamera.square(CGSize(width: 1080, height: 1920)), CGRect(x: 0, y: 420, width: 1080, height: 1080))
        XCTAssertEqual(FaceCamera.square(CGSize(width: 1920, height: 1080)), CGRect(x: 420, y: 0, width: 1080, height: 1080))
    }
    func testWhichWayAHeadIsTurned() {
        let l = CGPoint(x: 100, y: 200), r = CGPoint(x: 200, y: 200)
        XCTAssertEqual(FaceSeen.turn(eyes: l, r, nose: CGPoint(x: 150, y: 140)), 0, accuracy: 0.01)
        XCTAssertEqual(FaceSeen.turn(eyes: r, l, nose: CGPoint(x: 135, y: 140)), -18.4, accuracy: 0.2, "in a mirror your own left is on the left")
        XCTAssertGreaterThan(FaceSeen.turn(eyes: l, r, nose: CGPoint(x: 165, y: 140)), FaceScan.turned)
        // The same head, tilted by 20 degrees.
        func tilted(_ p: CGPoint) -> CGPoint { p.applying(CGAffineTransform(translationX: 150, y: 200).rotated(by: .pi / 9).translatedBy(x: -150, y: -200)) }
        XCTAssertEqual(FaceSeen.turn(eyes: tilted(l), tilted(r), nose: tilted(CGPoint(x: 165, y: 140))), 18.4, accuracy: 0.2)
        XCTAssertEqual(FaceSeen.turn(eyes: l, l, nose: r), 0)
    }

    // MARK: From the picture to the avatar

    func testTheSquareRoundAHead() {
        let size = CGSize(width: 900, height: 1200), all = CGRect(origin: .zero, size: size)
        for face in [CGRect(x: 300, y: 300, width: 200, height: 240), CGRect(x: 0, y: 0, width: 150, height: 150), CGRect(x: 760, y: 1000, width: 140, height: 190), CGRect(x: 100, y: 100, width: 800, height: 800)] {
            let s = FaceCut.square(round: face, in: size)
            XCTAssertEqual(s.width, s.height, accuracy: 0.01); XCTAssertTrue(all.insetBy(dx: -0.01, dy: -0.01).contains(s), "\(s)")
            XCTAssertTrue(s.insetBy(dx: -0.01, dy: -0.01).contains(face), "the whole face is in it: \(s)")
        }
        XCTAssertEqual(FaceCut.square(round: nil, in: size), CGRect(x: 0, y: 150, width: 900, height: 900))
    }
    func testAPhotoIsUprightAndNoLargerThanNeeded() async throws {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 4_000, height: 2_000), format: f).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 2_000, height: 2_000)) }
        // As a phone held upright writes it: the picture lies on its side, and a note says so.
        let turned = try XCTUnwrap(UIImage(cgImage: try XCTUnwrap(wide.cgImage), scale: 1, orientation: .right).jpegData(compressionQuality: 0.8))
        let found = await FaceCut.photo(turned), p = try XCTUnwrap(found)
        XCTAssertEqual(p.size, CGSize(width: 1_536, height: 3_072)); XCTAssertNil(p.face)
        XCTAssertEqual(try XCTUnwrap(FaceCut.plain(p)).size.width, FaceCut.side, accuracy: 1)
        let kept = try XCTUnwrap(UIImage(data: Social.square(try XCTUnwrap(FaceCut.plain(p))))); XCTAssertEqual(kept.size, CGSize(width: 512, height: 512))
        let none = await FaceCut.photo(Data("no picture".utf8)); XCTAssertNil(none)
    }
    /// A finger moves the photo, not the window, and nothing beyond its edge is ever shown.
    func testMovingAPhotoInItsRound() throws {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1_000, height: 1_600), format: f).image { _ in }, all = CGRect(x: 0, y: 0, width: 1_000, height: 1_600)
        var c = FaceCrop(FacePicture(image: try XCTUnwrap(image.cgImage), face: CGRect(x: 400, y: 600, width: 200, height: 200)))
        let first = c.square; XCTAssertEqual(first.width, 440, accuracy: 0.01)
        c.move(by: CGSize(width: 22, height: 0), shown: 220); XCTAssertEqual(c.square.minX, first.minX - 44, accuracy: 0.01, "to the right: more of the left is seen")
        c.move(by: CGSize(width: 9_000, height: -9_000), shown: 220); XCTAssertEqual(c.square.origin, CGPoint(x: 0, y: 1_160)); XCTAssertEqual(c.square.width, 440, accuracy: 0.01)
        c.zoom(by: 0.01); XCTAssertEqual(c.square.width, 1_000, accuracy: 0.01); XCTAssertTrue(all.contains(c.square))
        c.zoom(by: 100); XCTAssertEqual(c.square.width, 256, accuracy: 0.01); c.zoom(by: 0); XCTAssertEqual(c.square.width, 256, accuracy: 0.01)
        XCTAssertTrue(all.contains(c.square))
    }
    func testOneOrTwoLetters() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(LetterFace.clean(" sam o", in: us), "SA"); XCTAssertEqual(LetterFace.clean("é1!👍z", in: us), "ÉZ"); XCTAssertEqual(LetterFace.clean("", in: us), "")
        XCTAssertEqual(LetterFace.clean("i", in: Locale(identifier: "tr_TR")), "İ"); XCTAssertEqual(LetterFace.clean("क्षमा", in: Locale(identifier: "hi_IN")).count, 2)
        XCTAssertEqual(LetterFace.picture("WM", on: .sky).size, CGSize(width: 512, height: 512))
    }

    // MARK: Without an account

    @MainActor func testThePictureOnThisPhone() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "face.jpg"); defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let own = OwnFace(file: file); XCTAssertNil(own.image)
        try own.keep(LetterFace.picture("SO", on: .sky, side: 700)); XCTAssertEqual(own.image?.size, CGSize(width: 512, height: 512))
        XCTAssertNotNil(OwnFace(file: file).image, "still there after the app was closed")
        own.forget(); XCTAssertNil(own.image); XCTAssertNil(OwnFace(file: file).image)
    }
}
