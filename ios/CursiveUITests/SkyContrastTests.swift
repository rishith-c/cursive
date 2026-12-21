import XCTest

/// The Sky screen's place line and time read at 4.5:1 on the photo at night (6 am, deep twilight), noon and sunset:
/// in each element's frame the type (the brightest or darkest few per cent) against the photo (the median).
@MainActor final class SkyContrastTests: XCTestCase {
    func testPlaceAndTimeReadAtEveryHour() throws {
        for (name, minute) in [("night", 360), ("noon", 720), ("sunset", 1015)] {
            let app = XCUIApplication()
            app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "sky", "-skyfixture", "good", "-minute", "\(minute)"]
            app.launch()
            let place = app.descendants(matching: .any)["skyPlace"].firstMatch
            XCTAssertTrue(place.waitForExistence(timeout: 120), "no Sky screen")
            sleep(5)
            let time = app.descendants(matching: .any)["frostCaption"].firstMatch
            let shot = XCUIScreen.main.screenshot()
            let a = XCTAttachment(screenshot: shot); a.name = "sky \(name)"; a.lifetime = .keepAlways; add(a)
            let cg = shot.image.cgImage!
            let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
            var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            for (label, e) in [("place", place), ("time", time)] {
                let f = e.frame
                var l: [Double] = []
                for y in stride(from: f.minY, to: f.maxY, by: 1 / k) {
                    for x in stride(from: f.minX, to: f.maxX, by: 1 / k) {
                        let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                        l.append(0.2126 * linear(Double(bytes[o]) / 255) + 0.7152 * linear(Double(bytes[o + 1]) / 255) + 0.0722 * linear(Double(bytes[o + 2]) / 255))
                    }
                }
                l.sort()
                let ground = l[l.count / 2], light = l[l.count * 97 / 100], dark = l[l.count * 3 / 100]
                let ratio = max((light + 0.05) / (ground + 0.05), (ground + 0.05) / (dark + 0.05))
                print("sky \(name) \(label): \(String(format: "%.1f", ratio)):1")
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name): the \(label) reads at \(ratio)")
            }
            app.terminate()
        }
    }
}
