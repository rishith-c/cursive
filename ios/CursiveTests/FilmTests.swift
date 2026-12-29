import AVFoundation
import CoreLocation
import XCTest
@testable import Cursive

/// The film of an outing: whole or not there, upright, silent, and quiet about where it began. Invented land and route.
@MainActor final class FilmTests: XCTestCase {
    private let c = CLLocationCoordinate2D(latitude: 10, longitude: -150)
    private func land() async throws -> Land {
        let n = 281, step = 10.0, m = Double(n - 1) / 2, p = Relief.pixel(c, zoom: 14), s = step / Relief.metresPerPixel(lat: 10, zoom: 14)
        let z = (0..<(n * n)).map { i in Float(60 * sin(Double(i % n) / 19) + 50 * cos(Double(i / n) / 23) + Double(i % n)) }
        return try await Land(ground: LandGround(wide: HeightGrid(width: n, height: n, spacing: step, values: z, originX: p.x - m * s, originY: p.y - m * s, step: s, zoom: 14), fine: nil), span: 1000, place: c, route: [])
    }
    private func outing(_ metres: Double = 1_200) -> Run {
        var r = Run(start: Date(timeIntervalSinceReferenceDate: 780_000_000), mode: "hike", name: "Fake", target: nil, samples: [])
        let home = Point(lat: c.latitude, lon: c.longitude)
        for d in stride(from: 0.0, through: metres, by: 10) { r.samples.append(Sample(t: d, d: d, climb: 0, height: 100, point: home.moved(east: d - metres, north: 0), at: d)) }
        return r
    }
    private func film(_ r: Run, ends: Bool = false, mark: Bool = true, name: String = "A/B: hill") async throws -> ReplayFilm? {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 60)).image { c in UIColor.systemTeal.setFill(); c.fill(CGRect(x: 0, y: 0, width: 90, height: 60)) }
        return ReplayFilm(run: r, way: r.way(), photos: [(2, photo), (60, photo)], place: Point(lat: c.latitude, lon: c.longitude), name: name, facts: "Monday · 1.2 km", land: try await land(), ends: ends, mark: mark)
    }
    private var folder: [String] { (try? FileManager.default.contentsOfDirectory(atPath: URL.temporaryDirectory.appending(path: "films").path)) ?? [] }

    func testTheEndsAreLeftOut() async throws {
        let r = outing(), way = r.way(), part = ReplayFilm.part(r, way, ends: false)
        XCTAssertGreaterThanOrEqual(r.samples[part.first!].d, 200); XCTAssertLessThanOrEqual(r.samples[part.last!].d, 1_000)
        XCTAssertEqual(ReplayFilm.part(r, way, ends: true), way)
        XCTAssertTrue(ReplayFilm.part(outing(390), outing(390).way(), ends: false).isEmpty)
        let none = try await film(outing(390)), whole = try await film(outing(390), ends: true)
        XCTAssertNil(none, "a short route is not shown by accident"); XCTAssertNotNil(whole)
    }

    func testAWholeFilm() async throws {
        let made = try await film(outing()), film = try XCTUnwrap(made); var parts: [Double] = []
        let from = ContinuousClock.now, url = try await film.make { parts.append($0) }
        print("the film took \(from.duration(to: .now)) on this machine")
        XCTAssertEqual(url.lastPathComponent, "A B  hill.mp4"); XCTAssertEqual(folder, ["A B  hill.mp4"]); XCTAssertEqual(parts.last, 1); XCTAssertEqual(parts, parts.sorted())
        let a = AVURLAsset(url: url), long = try await a.load(.duration).seconds, tracks = try await a.load(.tracks)
        XCTAssertEqual(long, 12.4, accuracy: 0.05); XCTAssertEqual(tracks.count, 1, "no sound")
        let (size, formats) = try await tracks[0].load(.naturalSize, .formatDescriptions)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920)); XCTAssertEqual(formats.first?.mediaSubType, .h264)
        // Read to the very end: every picture is there.
        let reader = try AVAssetReader(asset: a), out = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(out); XCTAssertTrue(reader.startReading()); var n = 0; while let b = out.copyNextSampleBuffer() { if CMSampleBufferGetNumSamples(b) > 0 { n += 1 } }
        XCTAssertEqual(reader.status, .completed); XCTAssertEqual(n, ReplayFilm.frames)
        if let to = ProcessInfo.processInfo.environment["FILM"] { try? FileManager.default.removeItem(atPath: to); try FileManager.default.copyItem(at: url, to: URL(filePath: to)) }
    }

    func testCancelledLeavesNothing() async throws {
        for after in [0.0, 0.3] {
            let made = try await film(outing()), film = try XCTUnwrap(made); var work: Task<URL, any Error>?
            work = Task { try await film.make { if $0 > after { work?.cancel() } } }
            do { _ = try await work!.value; XCTFail("it went on") } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
            XCTAssertEqual(folder, [], "a broken film was left")
        }
    }

    func testTheMark() async throws {
        let a = try await film(outing(), mark: true), b = try await film(outing(), mark: false), c = try await film(outing(), mark: true)
        let with = try await a?.still().pngData(), without = try await b?.still().pngData(), again = try await c?.still().pngData()
        XCTAssertNotNil(with); XCTAssertNotEqual(with, without); XCTAssertEqual(with, again)
    }

    // In FilmTests
    /// Once round the block and past the door again before leaving: the film begins further on.
    func testAFilmDoesNotBeginAtTheDoor() {
        let home = Point(lat: c.latitude, lon: c.longitude), corners = [(0.0, 0.0), (80, 0), (80, 50), (0, 50), (0, 0), (0, 1_000), (0, 0)]
        var r = Run(start: Date(timeIntervalSinceReferenceDate: 780_000_000), mode: "run", name: "Fake", target: nil, samples: []), d = 0.0
        for (a, b) in zip(corners, corners.dropFirst()) {
            let long = hypot(b.0 - a.0, b.1 - a.1)
            for m in stride(from: 0.0, to: long, by: 10) { r.samples.append(Sample(t: d, d: d, point: home.moved(east: a.0 + (b.0 - a.0) * m / long, north: a.1 + (b.1 - a.1) * m / long), at: d)); d += 10 }
        }
        let part = ReplayFilm.part(r, r.way(), ends: false)
        XCTAssertGreaterThan(part.count, 100)
        for i in part { XCTAssertGreaterThanOrEqual(r.samples[i].point!.distance(to: home), 99) }
    }
}
