import Vision
import XCTest

/// The floating bar (A18 option 3): icon over word, a grey pill on the selected one. Photos pass behind it, page text
/// does not; its words read at 4.5:1 whatever passes; and at rest the last thing on a page clears it by 24 pt.
@MainActor final class FloatingBarTests: XCTestCase {
    func testBarAsDrawn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-osmfixture"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        sleep(4)
        let bar = app.otherElements["tabBar"].firstMatch.frame, window = app.windows.firstMatch.frame
        XCTAssertEqual(bar.height, 64, accuracy: 1)
        XCTAssertEqual(bar.minX, 24, accuracy: 1); XCTAssertEqual(bar.maxX, window.width - 24, accuracy: 1)
        XCTAssertEqual(window.height - bar.maxY, 42, accuracy: 2, "8 pt above the 34 pt safe area")
        for name in ["Discover", "Plans", "You"] {
            let b = app.buttons[name].firstMatch
            XCTAssertGreaterThanOrEqual(min(b.frame.width, b.frame.height), 44, name)
            XCTAssertEqual(b.isSelected, name == "Discover", "VoiceOver selection of \(name)")
        }
        let scroll = app.scrollViews.firstMatch
        for step in 0..<9 {
            let shot = XCUIScreen.main.screenshot(), cg = shot.image.cgImage!, k = CGFloat(cg.width) / window.width
            let a = XCTAttachment(screenshot: shot); a.name = "bar \(step)"; a.lifetime = .keepAlways; add(a)
            let strip = cg.cropping(to: CGRect(x: bar.minX * k, y: bar.minY * k, width: bar.width * k, height: bar.height * k))!
            let read = VNRecognizeTextRequest(); read.recognitionLevel = .accurate; read.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: strip).perform([read])
            let words = (read.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence >= 0.5 && $0.string.filter(\.isLetter).count >= 3 }.map(\.string)
            for w in words { XCTAssertTrue(["Discover", "Plans", "You"].contains { w.contains($0) }, "view \(step): '\(w)' shows through the bar") }
            for name in ["Discover", "Plans", "You"] {
                let f = app.buttons[name].firstMatch.frame
                let c = Self.contrast(cg, CGRect(x: f.midX - 20, y: f.maxY - 22, width: 40, height: 14), k)
                XCTAssertGreaterThanOrEqual(c, 4.5, "view \(step): \(name) reads at \(c):1")
            }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -170)))
            sleep(1)
        }
        sleep(1)
        let last = scroll.descendants(matching: .any).allElementsBoundByIndex.filter { [.button, .staticText].contains($0.elementType) && $0.frame.height > 0 }.map(\.frame.maxY).max() ?? 0
        XCTAssertLessThanOrEqual(last, bar.minY - 24, "the last thing at rest ends at \(last), the bar starts at \(bar.minY)")
        app.buttons["You"].firstMatch.tap(); sleep(1)
        XCTAssertTrue(app.buttons["You"].firstMatch.isSelected); XCTAssertFalse(app.buttons["Discover"].firstMatch.isSelected)
    }

    /// Darkest against median: a word on its ground.
    static func contrast(_ cg: CGImage, _ r: CGRect, _ k: CGFloat) -> Double {
        let part = cg.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k))!
        var bytes = [UInt8](repeating: 0, count: part.width * part.height * 4)
        CGContext(data: &bytes, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        func linear(_ c: UInt8) -> Double { let v = Double(c) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let l = stride(from: 0, to: bytes.count, by: 4).map { 0.2126 * linear(bytes[$0]) + 0.7152 * linear(bytes[$0 + 1]) + 0.0722 * linear(bytes[$0 + 2]) }.sorted()
        return (l[l.count * 3 / 4] + 0.05) / (l[l.count / 50] + 0.05)
    }

    /// The search capsule is one target at least 44 pt tall, and the navy town line reads at 4.5:1 on the sky behind it
    /// (the darkest third of the pixels in its frame is the type; the brightest half is the photo).
    func testSearchTargetAndTownContrast() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        sleep(3)
        let field = app.otherElements["field"].firstMatch
        XCTAssertTrue(field.exists, "no search capsule")
        print("search capsule \(Int(field.frame.width))x\(Int(field.frame.height))")
        XCTAssertGreaterThanOrEqual(field.frame.height, 44)
        let town = app.descendants(matching: .any)["town"].firstMatch
        XCTAssertTrue(town.exists, "no town line")
        let cg = XCUIScreen.main.screenshot().image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let f = town.frame
        var l: [Double] = []
        for y in stride(from: f.minY, to: f.maxY, by: 1) {
            for x in stride(from: f.minX, to: f.maxX, by: 1) {
                let o = (Int(y * k) * cg.width + Int(x * k)) * 4
                l.append(0.2126 * linear(Double(bytes[o]) / 255) + 0.7152 * linear(Double(bytes[o + 1]) / 255) + 0.0722 * linear(Double(bytes[o + 2]) / 255))
            }
        }
        l.sort()
        let navy = 0.2126 * linear(0x14 / 255.0) + 0.7152 * linear(0x2b / 255.0) + 0.0722 * linear(0x48 / 255.0)
        let ground = l[l.count / 2]
        let ratio = (ground + 0.05) / (navy + 0.05)
        print("town line: navy on the sky at \(String(format: "%.1f", ratio)):1 (darkest ground pixel)")
        XCTAssertGreaterThanOrEqual(ratio, 4.5)
        app.terminate()
    }
}
