import XCTest
@testable import Cursive

/// Who took a photo, read from the one line kept with it, and where its licence is. Names stand behind the small mark on a
/// photo and in About, never on a page (the owner, 2026-12-28).
final class CreditTests: XCTestCase {
    private func read(_ line: String?, _ source: Shot.Source = .commons) -> Credit? {
        Credit(Shot(file: "a.jpg", source: source, credit: line, page: URL(string: "https://commons.wikimedia.org/wiki/File:A.jpg"), colours: [], quality: 1))
    }

    func testTheNameTheLicenceAndTheOriginal() {
        let c = read("Photo: Jane Doe, CC BY-SA 4.0, Wikimedia Commons")
        XCTAssertEqual(c?.author, "Jane Doe"); XCTAssertEqual(c?.licence, "CC BY-SA 4.0")
        XCTAssertEqual(c?.terms?.absoluteString, "https://creativecommons.org/licenses/by-sa/4.0/")
        XCTAssertEqual(c?.original?.absoluteString, "https://commons.wikimedia.org/wiki/File:A.jpg")
        // The line as the app itself writes it.
        let image = CommonsImage(title: "A", url: URL(string: "https://example.com/a.jpg")!, thumb: nil, page: nil, width: 1, height: 1, mime: "image/jpeg", author: "Jane Doe", licence: "CC BY 2.0")
        XCTAssertEqual(read(image.credit)?.author, "Jane Doe"); XCTAssertEqual(read(image.credit)?.licence, "CC BY 2.0")
    }

    func testANameWithCommas() {
        for name in ["Doe, Jane", "National Park Service, Yosemite, U.S.", "Photo by CEphoto, Uwe Aranas or alternatively © CEphoto, Uwe Aranas"] {
            let c = read("Photo: \(name), CC BY-SA 3.0, Wikimedia Commons"), alone = read("Photo: \(name), Wikimedia Commons")
            XCTAssertEqual(c?.author, name); XCTAssertEqual(c?.licence, "CC BY-SA 3.0", name)
            XCTAssertEqual(alone?.author, name); XCTAssertNil(alone?.licence, name)
        }
    }

    func testWhatIsMissing() {
        // No name: where the photo is from stands in its place, and its licence and page are still there.
        for line in ["Photo: CC BY 2.0, Wikimedia Commons", "Photo: Unknown, CC BY 2.0, Wikimedia Commons", "Photo: Unknown author, CC BY 2.0, Wikimedia Commons",
                     "Photo: Unknown authorUnknown author, CC BY 2.0, Wikimedia Commons", "Photo: Unknown authorUnknown author or not provided, CC BY 2.0, Wikimedia Commons",
                     "Photo: Own work, CC BY 2.0, Wikimedia Commons"] {
            XCTAssertEqual(read(line)?.author, "Wikimedia Commons", line); XCTAssertEqual(read(line)?.licence, "CC BY 2.0", line); XCTAssertNotNil(read(line)?.original, line)
        }
        for name in ["Unknown Pleasures", "Own Work Studio"] { XCTAssertEqual(read("Photo: \(name), CC0, Wikimedia Commons")?.author, name) }
        // A name Commons only takes for the author's, as our database keeps it: whole, or cut after 80 letters.
        for line in ["No machine-readable author provided. Mav assumed (based on copyright claims).", "No machine-readable author provided. Gvh~commonswiki assumed (based on copyright"] {
            XCTAssertEqual(read("Photo: \(line), CC BY-SA 3.0, Wikimedia Commons")?.author, line.contains("Mav") ? "Mav" : "Gvh~commonswiki")
        }
        // No licence: the name alone. Neither: as Feed and CommonsImage write it.
        XCTAssertEqual(read("Photo: Jane Doe, Wikimedia Commons")?.author, "Jane Doe"); XCTAssertNil(read("Photo: Jane Doe, Wikimedia Commons")?.licence)
        for line in ["Photo: , Wikimedia Commons", "Photo: Wikimedia Commons"] { XCTAssertEqual(read(line)?.author, "Wikimedia Commons", line); XCTAssertNil(read(line)?.licence, line) }
    }

    /// Every licence before 4.0 wants the photo's title named too: it is the name of the file on Commons.
    func testTheTitle() {
        for (file, title) in [("View from Mount Davidson (4426561600).jpg", "View from Mount Davidson"), ("Rodeo Beach, Marin Headlands (October 2026).jpg", "Rodeo Beach, Marin Headlands (October 2026)"),
                              ("Mt. Hood - panoramio.JPG", "Mt. Hood - panoramio"), ("100% view? No. 1.jpeg", "100% view? No. 1"), ("جبل طارق.jpg", "جبل طارق")] {
            // The page as Feed writes it.
            let page = URL(string: "https://commons.wikimedia.org/wiki/File:" + file.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)
            XCTAssertEqual(Credit(Shot(file: "a.jpg", source: .commons, credit: "Photo: Jane Doe, CC BY 2.0, Wikimedia Commons", page: page, colours: [], quality: 1))?.title, title)
        }
        for sky in SkyPhotos.all { XCTAssertNil(Credit(sky)?.title) }
        XCTAssertNil(Credit(Shot(file: "a.jpg", source: .lookAround, credit: "Apple Look Around", page: nil, colours: [], quality: 1))?.title)
    }

    func testPicturesFromElsewhere() {
        let look = Credit(Shot(file: "a.jpg", source: .lookAround, credit: "Apple Look Around", page: nil, colours: [], quality: 1))
        XCTAssertEqual(look?.author, "Apple Look Around"); XCTAssertNil(look?.licence); XCTAssertNil(look?.original)
        for sky in SkyPhotos.all {
            let c = Credit(sky)
            XCTAssertEqual(sky.credit, c.map { "Photo: \($0.author), Unsplash" }); XCTAssertEqual(c?.licence, "Unsplash License")
            XCTAssertEqual(c?.terms?.absoluteString, "https://unsplash.com/license"); XCTAssertEqual(c?.original?.host(), "unsplash.com")
        }
        // A photo an old plan borrowed from a place nearby.
        XCTAssertEqual(read("Nearby: Battery Spencer. Photo: Jane Doe, CC BY 4.0, Wikimedia Commons")?.author, "Jane Doe")
        // Nobody to name: no picture, one with no line, and the land the app draws itself (credited in About).
        XCTAssertNil(Credit(nil)); XCTAssertNil(read(nil)); XCTAssertNil(read(""))
        XCTAssertNil(read(Relief.credit, .terrain))
    }

    func testWhereALicenceIs() {
        let cc = "https://creativecommons.org/"
        for (name, path) in [("CC BY 2.0", "licenses/by/2.0/"), ("CC BY 4.0", "licenses/by/4.0/"), ("CC BY-SA 3.0", "licenses/by-sa/3.0/"), ("CC BY-SA 4.0", "licenses/by-sa/4.0/"),
                             ("CC BY-SA 2.5", "licenses/by-sa/2.5/"), ("cc-by-sa-3.0", "licenses/by-sa/3.0/"), ("CC-BY-3.0", "licenses/by/3.0/"),
                             ("CC BY-SA 3.0 de", "licenses/by-sa/3.0/de/"), ("CC BY 3.0 us", "licenses/by/3.0/us/"), ("CC BY-SA 3.0 igo", "licenses/by-sa/3.0/igo/"),
                             ("CC BY 4.0 International", "licenses/by/4.0/"), ("CC BY-SA 2.5-2.0-1.0", "licenses/by-sa/2.5/"),
                             ("CC0", "publicdomain/zero/1.0/"), ("CC0 1.0", "publicdomain/zero/1.0/"), ("Public domain", "publicdomain/mark/1.0/"), ("PD-USGov", "publicdomain/mark/1.0/")] {
            XCTAssertEqual(Credit.terms(name)?.absoluteString, cc + path, name)
        }
        // Not to be worked out: the name is shown without a link.
        for name in ["", "CC BY", "CC BY-NC 2.0", "GFDL", "Attribution", "All rights reserved", "Pdx Photo"] { XCTAssertNil(Credit.terms(name), name) }
        for name in ["GFDL", "Attribution", "Public domain", "CC0", "PD"] { XCTAssertEqual(read("Photo: Jane Doe, \(name), Wikimedia Commons")?.licence, name) }
        XCTAssertEqual(read("Photo: Jane Doe, Pdx Photo, Wikimedia Commons")?.author, "Jane Doe, Pdx Photo")
    }

    func testWhereToReportAMistake() {
        var gem = Gem(candidate: Candidate(id: "a", name: "East Peak", kind: .peak, metres: 0, latitude: 37.9, longitude: -122.5))
        XCTAssertEqual(gem.report, gem.mapsLink)
        let note = "https://www.openstreetmap.org/note/new#map=17/37.9/-122.5"
        gem.candidate.osm = true
        XCTAssertEqual(gem.report.absoluteString, note)
        // Kept as a saved place, whose id still says where it is from: both kinds our database has.
        for id in ["osm:node/358772160", "wd:Q123"] {
            gem.candidate.id = id
            XCTAssertEqual(Place(gem).gem.report.absoluteString, note, id)
        }
    }

    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive")

    /// Reads the source of the screens: no page prints a photographer, a licence or a source. They are behind the mark
    /// (Credit.swift, which also has the one small line that names OpenStreetMap at a page's foot) and in About. A film and a
    /// Story card leave the app, so they keep theirs in the picture; the app's own sky photos keep theirs with the file.
    func testNoPagePrintsACredit() throws {
        let words = try NSRegularExpression(pattern: #"\.credit\b|shortCredit|"Photo: |CC BY|© OpenStreetMap|Wikimedia|Unsplash"#)
        let files = ["Credit.swift", "About.swift", "ReplayFilm.swift"], types = ["struct StoryCard", "enum SkyPhotos"]
        var bad: [String] = [], read = 0
        for folder in ["Screens", "Look"].map({ root.appending(path: $0) }) {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path()) where name.hasSuffix(".swift") && !files.contains(name) {
                var apart = false
                for (i, line) in try String(contentsOf: folder.appending(path: name), encoding: .utf8).components(separatedBy: "\n").enumerated() {
                    if types.contains(where: line.hasPrefix) { apart = true } else if line == "}" { apart = false }
                    if apart || line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                    read += 1
                    if words.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil { bad.append("\(name):\(i + 1)") }
                }
            }
        }
        XCTAssertGreaterThan(read, 1_000, "the lint found the source")
        XCTAssertEqual(bad, [], "a credit printed on a page: put a CreditMark on the photo instead")
    }

    /// Every page that shows a place's photo carries the mark, and About still names everyone else.
    func testTheMarkAndAboutStay() throws {
        // The way in and the prices show a drawn land and a sky, no photo.
        for f in ["Home", "PlaceView", "PlanView", "PlanBuilder", "PlansHome", "BestMorningsPage", "SkyMessage", "SocialViews"] {
            XCTAssertTrue(try String(contentsOf: root.appending(path: "Screens/\(f).swift"), encoding: .utf8).contains("CreditMark(shot:"), "\(f) shows a photo without its mark")
        }
        let about = try String(contentsOf: root.appending(path: "Screens/About.swift"), encoding: .utf8)
        for s in ["© OpenStreetMap contributors", "Relief.credit", "Apple Weather", "Wikimedia Commons", "Aerial.credit", "Inter and Manrope"] { XCTAssertTrue(about.contains(s), "About lost \(s)") }
    }
}
