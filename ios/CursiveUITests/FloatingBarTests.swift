import Vision
import XCTest

/// What is really on the screen: a picture of it, kept with the test and read in points.
@MainActor struct Drawn {
    let cg: CGImage, k: CGFloat
    private let bytes: [UInt8]

    init(_ app: XCUIApplication, _ name: String, in test: XCTestCase) {
        let shot = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: shot)
        a.name = name; a.lifetime = .keepAlways; test.add(a)
        let image = shot.image.cgImage!
        self.init(image, k: CGFloat(image.width) / app.windows.firstMatch.frame.width)
    }
    init(_ cg: CGImage, k: CGFloat) {
        var b = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        CGContext(data: &b, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        self.cg = cg; self.k = k; bytes = b
    }

    func colour(_ x: CGFloat, _ y: CGFloat) -> SIMD3<Int> {
        let o = (max(0, min(cg.height - 1, Int(y * k))) * cg.width + max(0, min(cg.width - 1, Int(x * k)))) * 4
        return SIMD3(Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]))
    }
    static func near(_ a: SIMD3<Int>, _ b: SIMD3<Int>, _ by: Int) -> Bool { let d = a &- b; return max(abs(d.x), abs(d.y), abs(d.z)) <= by }
    static let paper = SIMD3(0xFF, 0xFE, 0xFA), ink = SIMD3(0x0B, 0x0C, 0x0E)

    /// 0…255, as bright as the eye takes it.
    func light(_ x: CGFloat, _ y: CGFloat) -> Double { let c = colour(x, y); return 0.2126 * Double(c.x) + 0.7152 * Double(c.y) + 0.0722 * Double(c.z) }
    private func points(_ r: CGRect) -> [CGPoint] {
        stride(from: r.minY, to: r.maxY, by: 1 / k).flatMap { y in stride(from: r.minX, to: r.maxX, by: 1 / k).map { CGPoint(x: $0, y: y) } }
    }
    /// How well dark words read in a frame: the darkest hundredth, which is the type, against the darker part of its ground
    /// (the 30th percentile), so that a line over dark land counts.
    func reads(_ r: CGRect) -> Double {
        func linear(_ v: Int) -> Double { let c = Double(v) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let l = points(r).map { p in let c = colour(p.x, p.y); return 0.2126 * linear(c.x) + 0.7152 * linear(c.y) + 0.0722 * linear(c.z) }.sorted()
        return l.isEmpty ? 0 : (l[l.count * 3 / 10] + 0.05) / (l[l.count / 100] + 0.05)
    }
    /// How much of a frame is paper, leaving out what stands on it.
    func paper(_ r: CGRect, but things: [CGRect] = [], within by: Int = 6) -> Double {
        let all = points(r).filter { p in !things.contains { $0.contains(p) } }
        return all.isEmpty ? 0 : Double(all.count { Self.near(colour($0.x, $0.y), Self.paper, by) }) / Double(all.count)
    }
    /// How much a frame changes along its rows, 0…255: a photo does, a wash of colour changes only from top to bottom.
    func varies(_ r: CGRect) -> Double {
        let rows = stride(from: r.minY, to: r.maxY, by: 1).map { y -> Double in
            let row = stride(from: r.minX, to: r.maxX, by: 1).map { light($0, y) }, mean = row.reduce(0, +) / Double(row.count)
            return (row.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(row.count)).squareRoot()
        }
        return rows.reduce(0, +) / Double(max(1, rows.count))
    }
}

extension XCTestCase {
    /// A moment for what cannot be waited for by name: a picture that fades in, a map that settles.
    @MainActor func moment(_ seconds: Double = 1) { _ = XCTWaiter().wait(for: [XCTestExpectation()], timeout: seconds) }
    /// A picture of the screen, kept with the test.
    @MainActor func picture(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
}

/// The floating bar: the three pages in one pill, an icon over each word, and beside it the button that starts a workout.
/// Photos pass behind it, words of the page do not; its own words read at 4.5:1 whatever passes; at rest the last thing on a
/// page stands clear of it.
@MainActor final class FloatingBarTests: XCTestCase {
    /// Our own places, skies and drive in place of the network, and a member; Home with its mornings; and the ask whose best place is
    /// East Peak, tomorrow above the fog.
    static let set = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-trail", "good", "-drive", "18", "-pro"]
    static let home = set + ["-mornings", "near"], peak = set + ["-open", "A peak above the clouds"]
    static let names = ["Home", "Plans", "You"]
    /// The pill and the button beside it, as they stand on the screen.
    static func frame(_ app: XCUIApplication) -> CGRect {
        names.map { app.buttons[$0].firstMatch.frame }.reduce(app.buttons["startWorkout"].firstMatch.frame) { $0.union($1) }
    }
    private func launch() -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = Self.home; app.launch()
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 30), "no morning on Home")
        return app
    }

    func testBarAsDrawn() {
        let app = launch(), window = app.windows.firstMatch.frame, bar = Self.frame(app), start = app.buttons["startWorkout"].firstMatch
        for name in Self.names {
            let b = app.buttons[name].firstMatch
            XCTAssertGreaterThanOrEqual(min(b.frame.width, b.frame.height), 44, name)
            XCTAssertEqual(b.isSelected, name == "Home", "VoiceOver selection of \(name)")
        }
        XCTAssertGreaterThanOrEqual(min(start.frame.width, start.frame.height), 63.9, "the button that starts a workout")
        XCTAssertGreaterThanOrEqual(bar.minX, 23.5); XCTAssertEqual(bar.maxX, window.width - 24, accuracy: 1)
        XCTAssertLessThanOrEqual(bar.maxY, window.height - 34, "it reaches into the home indicator")
        app.buttons["You"].firstMatch.tap()
        expectation(for: NSPredicate(format: "selected == true"), evaluatedWith: app.buttons["You"].firstMatch); waitForExpectations(timeout: 5)
        XCTAssertFalse(app.buttons["Home"].firstMatch.isSelected)
    }

    /// Down the page in steps: what passes behind the bar is never read through it, and its own words stay readable.
    func testWordsDoNotShowThrough() throws {
        let app = launch(), bar = Self.frame(app)
        for step in 0..<6 {
            let d = Drawn(app, "bar \(step)", in: self), k = d.k
            let strip = d.cg.cropping(to: CGRect(x: bar.minX * k, y: bar.minY * k, width: bar.width * k, height: bar.height * k))!
            let read = VNRecognizeTextRequest(); read.recognitionLevel = .accurate; read.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: strip).perform([read])
            let words = (read.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence >= 0.5 && $0.string.filter(\.isLetter).count >= 3 }.map(\.string)
            for w in words { XCTAssertTrue((Self.names + ["Start"]).contains { w.contains($0) }, "view \(step): '\(w)' shows through the bar") }
            for name in Self.names {
                let f = app.buttons[name].firstMatch.frame, c = Self.contrast(d.cg, CGRect(x: f.midX - 20, y: f.maxY - 22, width: 40, height: 14), k)
                XCTAssertGreaterThanOrEqual(c, 4.5, "view \(step): \(name) reads at \(c):1")
            }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -170)), withVelocity: .default, thenHoldForDuration: 0.2)
        }
    }

    /// At the end of the page its last line stands above the bar, whole.
    func testLastThingClearsTheBar() throws {
        let app = launch(), bar = Self.frame(app), last = app.links["© OpenStreetMap"].firstMatch
        var before = CGFloat.infinity
        for _ in 0..<12 {
            app.swipeUp(velocity: .fast)
            let now = last.exists ? last.frame.maxY : .infinity
            if now < .infinity, abs(now - before) < 1 { break }
            before = now
        }
        _ = Drawn(app, "the end of Home", in: self)
        XCTAssertTrue(last.exists, "Home does not end with whose places these are")
        XCTAssertLessThanOrEqual(last.frame.maxY, bar.minY - 24, "the last line ends at \(last.frame.maxY), the bar starts at \(bar.minY)")
        XCTAssertTrue(last.isHittable)
    }

    /// Darkest against the brighter part: a word on its ground.
    static func contrast(_ cg: CGImage, _ r: CGRect, _ k: CGFloat) -> Double {
        let part = cg.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k))!
        var bytes = [UInt8](repeating: 0, count: part.width * part.height * 4)
        CGContext(data: &bytes, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        func linear(_ c: UInt8) -> Double { let v = Double(c) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let l = stride(from: 0, to: bytes.count, by: 4).map { 0.2126 * linear(bytes[$0]) + 0.7152 * linear(bytes[$0 + 1]) + 0.0722 * linear(bytes[$0 + 2]) }.sorted()
        return (l[l.count * 3 / 4] + 0.05) / (l[l.count / 50] + 0.05)
    }

    /// The wide "Search places" is one target at least 44 pt high, and its words read on the photo behind it.
    func testSearchTargetAndItsWords() {
        let app = launch(), search = app.buttons["search"].firstMatch
        XCTAssertTrue(search.exists, "no way to search on Home")
        XCTAssertGreaterThanOrEqual(search.frame.height, 43.9); XCTAssertGreaterThan(search.frame.width, 200)
        let ratio = Drawn(app, "search on Home", in: self).reads(search.frame)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, "Search places reads at \(ratio):1")
    }
}
