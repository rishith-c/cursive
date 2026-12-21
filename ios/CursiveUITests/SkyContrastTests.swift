import XCTest

/// The Sky screen's place line and time read at 7:1 at sunrise, noon, sunset, overcast and night at the default text,
/// and never under the 4.5:1 floor at the largest text (where a photo may stop at its 0.10 overlay cap short of 7:1), on whatever the top shows (the place photo, a sky photo or the computed sky): in each element's whole
/// frame (every wrapped line) the type (the brightest or darkest 3 %) against the worst of the ground (the 30th
/// percentile from the type's side, so a second line over land counts).
@MainActor final class SkyContrastTests: XCTestCase {
    func testPlaceAndTimeReadAtEveryHour() throws {
        let hours = [("sunrise", "good", 446), ("noon", "good", 720), ("sunset", "good", 1025), ("overcast", "overcast", 600), ("night", "good", 1080)]
        for (size, extra) in [("", [String]()), (" largest", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])] {
        for (hour, fixture, minute) in hours {
            let name = hour + size
            let app = XCUIApplication()
            app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "sky", "-skyfixture", fixture, "-minute", "\(minute)"] + extra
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
                // Light type is the pixels above the median; its worst ground is the 30th percentile from the top.
                let lightType = (light + 0.05) / (ground + 0.05) > (ground + 0.05) / (dark + 0.05)
                let ratio = lightType ? (light + 0.05) / (l[l.count * 70 / 100] + 0.05) : (l[l.count * 30 / 100] + 0.05) / (dark + 0.05)
                print("sky \(name) \(label): \(String(format: "%.1f", ratio)):1")
                XCTAssertGreaterThanOrEqual(ratio, size.isEmpty ? 7 : 4.5, "\(name): the \(label) reads at \(ratio)")
            }
            app.terminate()
        }
        }
    }
}
