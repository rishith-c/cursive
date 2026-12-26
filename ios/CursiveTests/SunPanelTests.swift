import simd
import XCTest
@testable import Cursive

/// The sun-path panel against Astra's final picture (.concepts/gems/A17-final.png, right side) and the sky's own rules.
final class SunPanelTests: XCTestCase {
    /// Colours read off the picture (3 x 3 pixel means, clear of the curve): the sun's height, the cover, how far down.
    func testMatchesTheFinalPicture() {
        let picture: [(e: Double, cover: Double, v: Double, hex: String)] = [
            (-7.25, 0.295, 0.072, "2f4c68"), (-7.25, 0.295, 0.360, "44556b"), (-7.25, 0.295, 0.937, "9d7878"),
            (-3.31, 0.255, 0.072, "3b5e7d"), (-3.31, 0.255, 0.360, "59687d"), (-3.31, 0.255, 0.937, "cf8a71"),
            (0.51, 0.230, 0.072, "466f91"), (0.51, 0.230, 0.360, "66798e"), (0.51, 0.230, 0.937, "e89e6e"),
            (6.36, 0.234, 0.072, "5184a9"), (6.36, 0.234, 0.360, "6f93aa"), (6.36, 0.234, 0.631, "b4b5a6"),
            (6.36, 0.234, 0.937, "efd19e"), (13.09, 0.089, 0.072, "3c7eac"), (13.09, 0.089, 0.631, "adc1c7"),
            (13.09, 0.089, 0.937, "f1ebd5"), (21.53, 0.055, 0.072, "2970a5"), (21.53, 0.055, 0.360, "4b86b4"),
            (21.53, 0.055, 0.631, "93bad6"), (21.53, 0.055, 0.937, "d2e8f3"), (29.46, 0.036, 0.360, "3e7bae"),
            (29.46, 0.036, 0.631, "81b1d4"), (29.46, 0.036, 0.937, "bce2f4"), (14.34, 0.066, 0.072, "387cab"),
            (14.34, 0.066, 0.631, "aac2cb"), (14.34, 0.066, 0.937, "eeecdc"), (0.51, 0.080, 0.072, "39688d"),
            (0.51, 0.080, 0.360, "607389"), (0.51, 0.080, 0.937, "f49c61"), (-7.25, 0.090, 0.072, "254666"),
            (-7.25, 0.090, 0.360, "40516a"), (-7.25, 0.090, 0.937, "ad7c79"),
        ]
        var worst = 0.0
        for p in picture {
            let d = 100 * OKLab.distance(SunPanel.colour(.init(elevation: p.e, cover: p.cover), at: p.v), SkyScreen.rgb(p.hex))
            worst = max(worst, d)
            XCTAssertLessThan(d, 2, "\(p)")
        }
        print("sun panel: worst delta E against the picture \(worst)")
    }

    /// No step across the day: neighbouring columns of a whole day at a phone's width differ by less than can be seen.
    func testNoStepAcrossTheDay() {
        let n = 1035
        for cover in [0.0, 0.3, 1.0] {
            let day = (0..<n).map { x in SunPanel.Moment(elevation: -20 + 52 * sin(.pi * Double(x) / Double(n - 1)), cover: cover) }
            for v in [0.0, 0.5, 1.0] {
                let c = day.map { SunPanel.colour($0, at: v) }
                XCTAssertLessThan(zip(c, c.dropFirst()).map { OKLab.distance($0, $1) }.max()!, 0.02, "cover \(cover), \(v) down")
            }
        }
    }

    /// A forecast that jumps 0, 90, 10, 80 per cent from hour to hour leaves no upright edge: neither a step between
    /// neighbouring columns nor a sudden change of slope (what the eye reads as a line).
    func testJumpyCloudLeavesNoStripes() {
        let n = 1035, first = 5.5 * 60, last = 18.0 * 60
        let hourly = (1...22).map { (minute: Double($0) * 60, cover: [0, 0.9, 0.1, 0.8][$0 % 4]) }
        func hard(_ m: Double) -> Double { let a = hourly.last { $0.minute <= m }!, b = hourly.first { $0.minute > m }!; return a.cover + (b.cover - a.cover) * (m - a.minute) / 60 }
        func worst(_ cover: (Double) -> Double) -> (step: Double, bend: Double) {
            var step = 0.0, bend = 0.0
            for v in [0.0, 0.5, 1.0] {
                let c = (0..<n).map { x in
                    let m = first + (last - first) * Double(x) / Double(n - 1)
                    return OKLab.from(SunPanel.colour(.init(elevation: -8 + 38 * sin(.pi * Double(x) / Double(n - 1)), cover: cover(m)), at: v))
                }
                for i in 1..<n { step = max(step, 100 * simd_length(c[i] - c[i - 1])) }
                // Over 10 minutes, the width of an edge on the phone.
                for i in stride(from: 14, to: n - 14, by: 1) { bend = max(bend, 100 * simd_length(c[i + 14] - 2 * c[i] + c[i - 14])) }
            }
            return (step, bend)
        }
        let before = worst(hard), after = worst { SunPanel.spread(hourly, at: $0) }, clear = worst { _ in 0 }
        print("sun panel jumpy day: hourly \(before), spread \(after), clear day \(clear)")
        XCTAssertLessThan(after.step, clear.step + 0.1, "a column step the sun does not make")
        XCTAssertLessThan(after.bend, clear.bend + 0.5, "an upright edge")
        XCTAssertGreaterThan(before.bend, after.bend * 2, "the test cannot tell stripes")
        // A long overcast stays overcast and a clear day clear: only the change is softened.
        let front = (0...23).map { (minute: Double($0) * 60, cover: $0 < 12 ? 0.0 : 1.0) }
        XCTAssertLessThan(SunPanel.spread(front, at: 8 * 60), 0.01); XCTAssertGreaterThan(SunPanel.spread(front, at: 16 * 60), 0.99)
    }

    /// Night is dark, sunrise is warm at the horizon only, and thick cloud takes the colour out at every hour.
    func testReadsAsASky() {
        XCTAssertLessThan(SkyColour.lch(SunPanel.colour(.init(elevation: -18, cover: 0), at: 0)).l, 0.3)
        XCTAssertTrue((35...85).contains(SkyColour.lch(SunPanel.colour(.init(elevation: 0, cover: 0), at: 1)).h))
        XCTAssertTrue((220...270).contains(SkyColour.lch(SunPanel.colour(.init(elevation: 0, cover: 0), at: 0)).h))
        for e in stride(from: -18.0, through: 40, by: 2) {
            let clear = SkyColour.lch(SunPanel.colour(.init(elevation: e, cover: 0), at: 1)), grey = SkyColour.lch(SunPanel.colour(.init(elevation: e, cover: 1), at: 1))
            XCTAssertLessThan(grey.c, max(0.045, clear.c * 0.5), "overcast at \(e)° keeps colour")
        }
    }

    func testPictureSizeAndGrain() throws {
        let m = SunPanel.Moment(elevation: 30, cover: 0), image = try XCTUnwrap(SunPanel.image(Array(repeating: m, count: 90), height: 60))
        XCTAssertEqual(image.width, 90); XCTAssertEqual(image.height, 60)
        let data = try XCTUnwrap(image.dataProvider?.data as Data?), row = (0..<90).map { Int(data[30 * 90 * 4 + $0 * 4]) }
        XCTAssertGreaterThan(Set(row).count, 1, "no grain"); XCTAssertLessThanOrEqual(row.max()! - row.min()!, 4)
    }
}
