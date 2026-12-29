import MapKit
import XCTest
@testable import Cursive

/// Where the camera stands so that a way is seen whole: worked out here, and held against Apple's own map.
final class GazeTests: XCTestCase {
    /// A way up a hill, `metres` long and `up` metres high, bending to the east on the way. An invented place.
    private func climb(_ metres: Double, up: Double) -> (way: [Point], heights: [Double]) {
        let from = Point(lat: 37.92, lon: -122.58), n = 60
        let way = (0...n).map { i in let s = Double(i) / Double(n); return from.moved(east: sin(s * .pi) * metres * 0.2, north: s * metres) }
        return (way, (0...n).map { 100 + up * Double($0) / Double(n) })
    }

    func testAWholeWayAndItsSummitAreInTheirRoom() {
        let room = CGRect(x: 0.14, y: 0.3, width: 0.72, height: 0.3)
        for size in [CGSize(width: 402, height: 306), CGSize(width: 402, height: 470), CGSize(width: 402, height: 874)] {
            for (metres, up) in [(900.0, 250.0), (3_000, 600), (20_000, 1_200)] {
                for turn in [0.0, 130] {
                    let (way, heights) = climb(metres, up: up), g = Gaze.whole(way, heights: heights, turn: turn, size: size, room: room)
                    let level = g.level(way, heights)!, on = way.indices.compactMap { g.sees(way[$0], up: heights[$0] - level, aspect: size.width / size.height) }
                    XCTAssertEqual(on.count, way.count)
                    for p in on { XCTAssert(room.insetBy(dx: -0.03, dy: -0.03).contains(p), "\(size.height) \(metres) \(turn): \(p)") }
                    XCTAssertLessThanOrEqual(g.tilt, Gaze.steepest(far: g.far, lat: g.at.lat, tall: size.height) + 0.01, "steeper than Apple's map allows")
                }
            }
        }
    }

    func testHowSteeply() {
        func at(_ far: Double, _ tall: Double = 470, _ lat: Double = 37.93) -> Double { Gaze.steepest(far: far, lat: lat, tall: tall) }
        XCTAssertEqual(at(600), 70); XCTAssertEqual(at(1_000), 60, accuracy: 0.01); XCTAssertEqual(at(1_700), 35); XCTAssertEqual(at(900_000), 35)
        // A taller view sees more of the land from as far away: its limit lies further out, and it lies nearer by the poles.
        XCTAssertEqual(at(2_400, 874), 60, accuracy: 0.01); XCTAssertEqual(at(3_200, 874), 35)
        XCTAssertEqual(at(1_100, 470, 59.98), 35)
        for far in stride(from: 200.0, to: 8_000, by: 40) { XCTAssertGreaterThanOrEqual(at(far), at(far + 40)) }
        XCTAssertEqual(at(Gaze.along(lat: 37.93, tall: 470)), 60, accuracy: 0.01)
    }

    /// What the map is told and what it gives: it never looks less steeply than it was asked to.
    @MainActor func testTheMapAgrees() {
        let m = MKMapView(frame: CGRect(x: 0, y: 0, width: 402, height: 470))
        m.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        for far in [400.0, 700, 900, 1_300, 1_450, 1_600, 1_800, 4_000, 20_000, 300_000] {
            let g = Gaze(at: Point(lat: 37.93, lon: -122.58), far: far, turn: 20, tilt: Gaze.steepest(far: far, lat: 37.93, tall: 470))
            m.camera = g.camera()
            XCTAssertEqual(m.camera.pitch, g.tilt, accuracy: 0.6, "from \(far) m")
        }
    }

    /// With words over the foot of the map, the place that is looked at is still in the middle of the whole view.
    @MainActor func testWordsOverItsFoot() {
        for tilt in [0.0, 35, 57] {
            let g = Gaze(at: Point(lat: 37.93, lon: -122.58), far: 2_000, turn: 70, tilt: tilt), told = Point(g.camera(foot: 0.3).centerCoordinate)
            XCTAssertEqual(g.sees(told, aspect: 1)!.y, 0.35, accuracy: 0.002); XCTAssertEqual(g.sees(told, aspect: 1)!.x, 0.5, accuracy: 0.002)
            XCTAssertEqual(Point(g.camera().centerCoordinate).distance(to: g.at), 0, accuracy: 0.1)
        }
    }

    /// The ground is higher or lower than the map takes it for. By how much is told from where the place is drawn; and the map,
    /// told a place further along the line of sight, shows this one in the middle and from as far away.
    @MainActor func testTheGroundIsNotAsHighAsTheMapTakesItFor() {
        let p = Point(lat: 37.93, lon: -122.58)
        for tilt in [20.0, 45, 64] {
            for up in [-150.0, 40, 300] {
                let g = Gaze(at: p, far: 900, turn: 70, tilt: tilt), off = (0.5 - g.sees(p, up: up, aspect: 0.46)!.y) * 874
                XCTAssertEqual(g.rise(off, tall: 874), up, accuracy: 0.5, "\(tilt) \(up)")
                let c = g.camera(over: up), told = Gaze(at: Point(c.centerCoordinate), far: c.centerCoordinateDistance, turn: 70, tilt: tilt)
                let on = told.sees(p, up: up, aspect: 0.46)!
                XCTAssertEqual(on.y, 0.5, accuracy: 0.002, "\(tilt) \(up)"); XCTAssertEqual(on.x, 0.5, accuracy: 0.002)
            }
        }
        XCTAssertEqual(Gaze(at: p, far: 900, turn: 0, tilt: 64).rise(0, tall: 874), 0)
    }

    func testTheHeightsOfAWalkLieUnderItsWay() {
        let (way, _) = climb(2_000, up: 0), hike = Hike(heights: (0...100).map { 100 + Double($0) * 5 }, metres: 2_000)!
        let t = Trace(points: way).over(hike)
        XCTAssertEqual(t.heights.count, way.count)
        XCTAssertEqual(t.heights.first!, hike.heights.first!, accuracy: 0.1); XCTAssertEqual(t.heights.last!, hike.heights.last!, accuracy: 0.1)
        XCTAssertEqual(t.heights[30], 350, accuracy: 12)
    }

    /// In GazeTests: words on the left, the person right of them; in Arabic the other way round.
    @MainActor func testThePersonStandsBesideTheWords() {
    let before = Tongue.code; defer { Tongue.use(before) }
    let here = Point(lat: 37.93, lon: -122.58)
    for (code, right) in [("en", true), ("ar", false), ("he", false), ("ur", false)] {
        Tongue.use(code)
        for kind in OutingKind.allCases {
            let x = World.behind(here, facing: 40, kind).sees(here, aspect: 402.0 / 874)!.x
            XCTAssertEqual(x, right ? 0.6 : 0.4, accuracy: 0.02, "\(code) \(kind)")
        }
    }
    }

    // In GazeTests
    /// Past the 180th meridian it goes on from the other side, and it stops short of the poles: Apple's map ends the app when it
    /// is told a place that is not on the earth.
    @MainActor func testTheEndsOfTheEarth() {
        let west = Point(lat: -16.83, lon: 179.999), east = Point(lat: -16.83, lon: -179.999), m = MKMapView(frame: CGRect(x: 0, y: 0, width: 402, height: 470))
        XCTAssertEqual(east.offset(from: west).x, west.distance(to: east), accuracy: 1)
        XCTAssertEqual(west.moved(east: 1_000, north: 0).lon, -179.9916, accuracy: 0.001)
        for (right, away) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
            var g = Gaze(at: Point(lat: 37.9, lon: -122.6), far: 9_000_000, tilt: 35)
            for _ in 0..<30 {
                g = g.moved(right: right * 1_500_000, away: away * 1_500_000)
                for foot in [0, 0.27] {
                    let c = g.camera(foot: foot)
                    XCTAssertTrue(CLLocationCoordinate2DIsValid(c.centerCoordinate)); m.camera = c
                }
            }
        }
    }

    // In GazeTests
    /// Looked at from straight above, the height of the ground does not show: a hair's breadth is not taken for a mountain.
    @MainActor func testFromStraightAbove() {
        let above = Gaze(at: Point(lat: 37.93, lon: -122.58), far: 900, tilt: 0), aslant = Gaze(at: above.at, far: 900, tilt: 55)
        XCTAssertGreaterThan(above.rise(3, tall: 874), 800, "that is why it is not asked there")
        XCTAssertLessThan(aslant.rise(3, tall: 874), 4)
    }

    /// Turned before Start, the land goes along with the person after it.
    @MainActor func testTurnedBeforeStartItStillFollows() {
        let eye = WorldEye()
        eye.look(Gaze(at: Point(lat: 37.93, lon: -122.58), far: 5_000)); eye.swing(); XCTAssertTrue(eye.held)
        eye.follows = true; XCTAssertFalse(eye.held)
        eye.touched(.turn(CGPoint(x: 20, y: 0)), height: 800); eye.follows = true; XCTAssertTrue(eye.held, "a hand during the outing still holds it")
    }
}
