import XCTest
import simd
@testable import Cursive

/// Beach at sunset: the computed top went from slate blue (258°) to coral (31°) through a grey mauve (318° at 60 pt,
/// measured on the screen). No step of the top's ramp has a hue from 280° to 340° unless it is near grey (chroma
/// under 0.005), and the ends are the zenith and the horizon.
final class SkyRampTests: XCTestCase {
    func testNoPurpleBetweenBlueAndCoral() {
        let zenith = SIMD3<Double>(147, 167, 196) / 255, horizon = SIMD3<Double>(206, 150, 139) / 255
        let ramp = SkyColour.ramp(zenith, horizon)
        XCTAssertLessThan(simd_length(ramp.first! - zenith), 0.002)
        XCTAssertLessThan(simd_length(ramp.last! - horizon), 0.002)
        for c in ramp {
            let l = OKLab.from(c), chroma = (l.y * l.y + l.z * l.z).squareRoot()
            var hue = atan2(l.z, l.y) * 180 / .pi
            if hue < 0 { hue += 360 }
            XCTAssertFalse(chroma >= 0.005 && (280...340).contains(hue), "a purple step: hue \(hue), chroma \(chroma)")
        }
    }
}
