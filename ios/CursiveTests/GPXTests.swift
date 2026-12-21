import XCTest
@testable import Cursive

final class GPXTests: XCTestCase {
    /// Reads the file back with a real XML reader.
    private final class Reader: NSObject, XMLParserDelegate {
        var name = "", segments: [[(lat: Double, lon: Double, ele: Double?, time: Date?)]] = [], text = ""
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            text = ""
            if e == "trkseg" { segments.append([]) }
            if e == "trkpt" { segments[segments.count - 1].append((Double(a["lat"]!)!, Double(a["lon"]!)!, nil, nil)) }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { text += s }
        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            guard let s = segments.indices.last, let p = segments[s].indices.last else { if e == "name" { name = text }; return }
            if e == "ele" { segments[s][p].ele = Double(text) }
            if e == "time" { segments[s][p].time = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) }
        }
    }
    private func read(_ run: Run) -> Reader {
        let r = Reader(), p = XMLParser(data: Data(run.gpx.utf8))
        p.delegate = r
        XCTAssertTrue(p.parse(), "not valid XML: \(String(describing: p.parserError))")
        return r
    }

    func testTheWholeWayComesBack() {
        var run = Fake.run(); run.aboveSea = true; run.name = "Tom & Jerry's <Hill>"
        let r = read(run)
        XCTAssertEqual(r.name, run.name); XCTAssertEqual(r.segments.map(\.count), [run.route.count])
        let last = r.segments[0].last!
        XCTAssertEqual(last.lat, 10, accuracy: 1e-6); XCTAssertEqual(last.lon, -150, accuracy: 1e-6); XCTAssertEqual(last.ele!, 180, accuracy: 0.1)
        XCTAssertEqual(last.time!.timeIntervalSince(run.start), run.elapsed, accuracy: 0.01)
    }
    func testAPauseIsNotALine() {
        var run = Fake.run()
        for i in run.samples.indices where i > 75 { run.samples[i].at! += 300 }
        XCTAssertEqual(read(run).segments.map(\.count), [76, run.route.count - 76])
    }
    func testNoHeightIsInvented() { XCTAssertTrue(read(Fake.run()).segments[0].allSatisfy { $0.ele == nil }) }

    @MainActor func testTheFile() throws {
        let o = try Outing(Fake.run(), plan: Fake.plan(name: "Up/Down: Hill"), reached: true)
        let url = try XCTUnwrap(o.gpxFile())
        XCTAssertEqual(url.lastPathComponent, "Up-Down- Hill 2027-01-15.gpx"); XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), o.run!.gpx)
        XCTAssertNil(try Outing(Run(start: .now, name: "", samples: [Sample(t: 0, d: 0, at: 0)]), plan: Fake.plan(), reached: false).gpxFile())
    }
}
