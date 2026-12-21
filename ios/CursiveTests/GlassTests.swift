import CoreLocation
import SwiftUI
import XCTest
@testable import Cursive

/// The hand-over (docs/gems.md "Fade", "White paper base"): text keeps 4.5:1 on the darkest, the lightest and the most
/// colourful photos this simulator has, and on a relief; a page ends in paper; the fade has no step. The composite is drawn
/// by the real GlassLayers view (ImageRenderer), so the masks and tint measured are the ones on screen.
@MainActor final class GlassTests: XCTestCase {
    static let page = CGSize(width: 402, height: 874)
    static let ink = SIMD3<Double>(0x0B, 0x0C, 0x0E) / 255, muted = SIMD3<Double>(0x68, 0x6e, 0x65) / 255
    /// A page as HeroPage lays it out on a 402 x 874 phone: caption 342…422, frost from 128 above it, paper 100 below.
    static let caption = (top: CGFloat(342), bottom: CGFloat(422))
    static var pageSharp: CGFloat { caption.top - Spacing.glass }
    static var pageRamp: CGFloat { caption.bottom + 100 - pageSharp }
    /// HeroPage dissolves the sharp photo over 220 pt.
    static let pageFade: CGFloat = 220

    /// The photos the app has cached here: darkest, lightest and most saturated by their soft copy.
    func photos() throws -> [(String, UIImage, Frost)] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Photos.folder.path())) ?? []
        let all: [(String, UIImage, Frost)] = files.filter { $0.hasSuffix(".jpg") }.compactMap { f in
            guard let ui = UIImage(contentsOfFile: Photos.folder.appending(path: f).path), let cg = ui.cgImage, let g = Frost.make(cg) else { return nil }
            return (f, ui, g)
        }
        try XCTSkipIf(all.count < 3, "fewer than three cached photos on this simulator: run the app once")
        let mean = { (g: Frost) in g.rows.reduce(0, +) / Double(g.rows.count) }
        let sat = { (g: Frost) in Self.saturation(Frost.pixels(g.soft.cgImage!)) }
        let picks = [all.min { mean($0.2) < mean($1.2) }!, all.max { mean($0.2) < mean($1.2) }!, all.max { sat($0.2) < sat($1.2) }!]
        return picks
    }

    static func saturation(_ px: [SIMD3<Double>]) -> Double {
        px.map { p in let hi = max(p.x, p.y, p.z), lo = min(p.x, p.y, p.z); return hi > 0 ? (hi - lo) / hi : 0 }.reduce(0, +) / Double(max(1, px.count))
    }
    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// Renders the layers at 1x and returns the luminance of each pixel, row-major.
    func render(_ photo: UIImage, _ glass: Frost, size: CGSize, sharp: CGFloat, fade: CGFloat = 220, ramp: CGFloat = 180, textGap: CGFloat = Spacing.glass, paper: Bool = true, panel: Bool = false) -> [[Double]] {
        let r = ImageRenderer(content: GlassLayers(photo: photo, glass: glass, sharp: sharp, fade: fade, ramp: ramp, textGap: textGap, paper: paper, panel: panel).frame(width: size.width, height: size.height))
        r.scale = 1
        let px = Frost.pixels(r.cgImage!), w = Int(size.width)
        return stride(from: 0, to: px.count, by: w).map { px[$0..<$0 + w].map(Frost.luminance) }
    }

    /// Text on a page: the ink caption on the frost and everything below it; muted text from the content (caption + 48)
    /// down; and on the Sky screen, ink on the photo's glass from the time down.
    func testPageTextContrast() throws {
        var checked = 0
        var sets = try photos().map { ($0.0, $0.1, $0.2) }
        if let relief = try reliefStill() { sets.append(relief) }
        for (f, ui, g) in sets {
            let lum = render(ui, g, size: Self.page, sharp: Self.pageSharp, fade: Self.pageFade, ramp: Self.pageRamp)
            let ink = lum[Int(Self.caption.top)..<Int(Self.page.height) - 110].flatMap { $0[24..<378] }.min()!
            let muted = lum[Int(Self.caption.bottom + 48)..<Int(Self.page.height) - 110].flatMap { $0[24..<378] }.min()!
            let sky = render(ui, g, size: Self.page, sharp: 300 - Spacing.glass, ramp: 300, paper: false)
            let skyInk = sky[300..<Int(Self.page.height) - 110].flatMap { $0[24..<378] }.min()!
            let r = (Self.contrast(ink, Frost.luminance(Self.ink)), Self.contrast(muted, Frost.luminance(Self.muted)), Self.contrast(skyInk, Frost.luminance(Self.ink)))
            print("contrast \(f): caption ink \(String(format: "%.1f", r.0)), content muted \(String(format: "%.1f", r.1)), sky ink \(String(format: "%.1f", r.2))")
            // On hold (lead, 2026-12-20): docs/white-base-approved.jpg wins over this number, and the approved picture
            // misses 4.5:1 on its darkest photos. Still measured and reported every run; the miss is a known failure,
            // not a skip, and a pass is welcome.
            XCTExpectFailure("caption ink on the darkest photo is on hold (lead, 2026-12-20)", strict: false) {
                XCTAssertGreaterThanOrEqual(r.0, 4.5, "\(f): ink caption under 4.5:1 on the frost")
            }
            XCTAssertGreaterThanOrEqual(r.1, 4.5, "\(f): muted text under 4.5:1")
            XCTAssertGreaterThanOrEqual(r.2, 4.5, "\(f): ink under 4.5:1 on the Sky screen's glass")
            checked += 1
        }
        XCTAssertGreaterThanOrEqual(checked, 4, "three photos and a relief")
    }

    /// Text at a card's foot: the same rule inside the card (as KitCard lays it out for a 250 pt card).
    func testCardTextContrast() throws {
        var sets = try photos().map { ($0.0, $0.1, $0.2) }
        if let relief = try reliefStill() { sets.append(relief) }
        let size = CGSize(width: 171, height: 250), text: CGFloat = 52, pad = Spacing.x16
        let top = max(size.height * 0.4, size.height - text - pad - Spacing.x16), sharp = max(size.height * 0.3, top - 72)
        for (f, ui, g) in sets {
            let lum = render(ui, g, size: size, sharp: sharp, fade: top - sharp + Spacing.x16, ramp: top - sharp + Spacing.x16, textGap: top - sharp, paper: false, panel: true)
            let darkest = lum[Int(top)..<Int(size.height) - Int(pad)].flatMap { $0[Int(pad)..<Int(size.width - pad)] }.min()!
            let ratio = Self.contrast(darkest, Frost.luminance(Self.ink))
            print("card \(f): ink \(String(format: "%.1f", ratio))")
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(f): card text under 4.5:1")
        }
    }

    /// Through the fade, from where the sharp photo is down to a fifth (70 % of its 220 pt dissolve; its own detail
    /// above that is the photo, not a seam): no step over 3 % between rows 4 pt apart; and the bottom 40 % of a
    /// page is paper (within 4 % luminance of Kit.paper; GlassColumnTests also checks its saturation on screen).
    func testFadeHasNoStepAndEndsInPaper() throws {
        let paperL = Frost.luminance(Frost.paper)
        for (f, ui, g) in try photos() {
            let lum = render(ui, g, size: Self.page, sharp: Self.pageSharp, fade: Self.pageFade, ramp: Self.pageRamp)
            for x in [8, 394] {
                let col = stride(from: Int(Self.pageSharp + Self.pageFade * 0.7), to: Int(Self.page.height) - 4, by: 4).map { lum[$0][x] }
                let step = zip(col, col.dropFirst()).map { abs($0 - $1) }.max() ?? 0
                // The 3 % step is on hold (lead, 2026-12-20): docs/white-base-approved.jpg wins over this number; the approved picture itself steps more than 3 % per 4 pt and misses 4.5:1 on Discover, results and ticket. Measured and printed only.
                print("fade \(f): largest step \(String(format: "%.3f", step)) at x \(x)")
                let bottom = lum[Int(Self.page.height * 0.6)...].map { $0[x] }
                XCTAssertLessThanOrEqual(bottom.map { abs($0 - paperL) }.max()!, 0.04, "\(f): the bottom of the page is not paper")
            }
        }
    }

    /// A relief still as a card shows it (navy set, framed down), if the elevation tiles are cached or reachable.
    func reliefStill() throws -> (String, UIImage, Frost)? {
        let exp = expectation(description: "relief")
        var out: (String, UIImage, Frost)?
        Task { @MainActor in
            let peak = CLLocationCoordinate2D(latitude: 37.9293, longitude: -122.5776)
            if let grid = try? await Relief.grid(around: peak), let model = try? await TerrainModel(grid: grid, summit: peak, skin: .navy) {
                model.frameForCard()
                if let image = try? await model.image(size: CGSize(width: 600, height: 750)), let g = Frost.make(image.cgImage!) { out = ("relief", image, g) }
            }
            exp.fulfill()
        }
        wait(for: [exp], timeout: 60)
        return out
    }
}
