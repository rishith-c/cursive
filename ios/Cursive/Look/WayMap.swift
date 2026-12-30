import MapKit
import SwiftUI

/// A workout with no place on Apple's map, quiet: the streets and paths around the person, the way ahead dotted, the way
/// done in blue. Streets say where you are in a town, where the bare land says nothing. While nobody
/// knows where the person is, there is only paper.
struct WayMap: View {
    /// Where the person is, or stood last.
    var here: Point?
    var planned: [Point] = []
    var walked: [Point] = []
    /// Follows the person from close by; false: all of the way is in view.
    var follows = false
    /// How much of the map lies under words at its foot, and under the clock.
    var foot: CGFloat = 0, top: CGFloat = 0
    var touch = true
    /// Each new way ahead is drawn from where it begins.
    var draws = false

    @Environment(\.accessibilityReduceMotion) private var still

    private var known: Bool { here != nil || planned.count > 1 || !walked.isEmpty }
    var body: some View {
        ZStack {
            Kit.paper.accessibilityHidden(true)
            if known { Streets(map: self).transition(.opacity) }
        }
        .animation(.easeOut(duration: still ? 0.12 : 0.25), value: known)
    }

    /// Where the person stands.
    fileprivate var stands: Point? { walked.last ?? here }
    /// All of the way is in view. Without a way the map stands around the person.
    fileprivate var fits: Bool { (planned.count > 1 || walked.count > 1) && (!follows || stands == nil) }
    /// The person, as on the land.
    static var dot: some View { Circle().fill(.white).frame(width: 27, height: 27).shadow(color: .black.opacity(0.2), radius: 3, y: 1).overlay { Circle().fill(Kit.accent).frame(width: 20, height: 20) } }
}

/// The map itself, once there is something to show: it opens where it should be, and does not fly there first.
private struct Streets: View {
    let map: WayMap
    @State private var camera: MapCameraPosition
    /// Where the person stood when the camera last moved with them.
    @State private var centre: Point?
    /// The way ahead that is drawn, and how much of it, 0 to 1.
    @State private var drawn: (way: [Point], part: Double) = ([], 0)
    @Environment(\.accessibilityReduceMotion) private var still

    init(map: WayMap) {
        self.map = map
        _camera = State(initialValue: Self.place(map)); _centre = State(initialValue: map.stands)
    }

    var body: some View {
        Map(position: $camera, interactionModes: map.touch ? [.pan, .zoom, .rotate] : []) {
            let ahead = ahead
            if ahead.count > 1 {
                MapPolyline(coordinates: ahead).stroke(.white, style: Self.line(9))
                MapPolyline(coordinates: ahead).stroke(Kit.accent, style: Self.line(5, [1, 9]))
            }
            if map.walked.count > 1 {
                let way = map.walked.map(\.coordinate)
                MapPolyline(coordinates: way).stroke(.white, style: Self.line(9))
                MapPolyline(coordinates: way).stroke(Kit.accent, style: Self.line(5))
            }
            if let p = map.stands {
                Annotation("", coordinate: p.coordinate) { WayMap.dot.accessibilityHidden(true) }.annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {}
        .safeAreaPadding(.bottom, map.foot).safeAreaPadding(.top, map.top)
        // What only shows a way leaves every touch to the page it is on.
        .allowsHitTesting(map.touch)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(map.planned.count > 1 || map.walked.count > 1 ? tr("Your route on the map") : tr("The map around you")).accessibilityIdentifier("wayMap")
        .overlay(alignment: .bottomTrailing) { back.animation(.easeOut(duration: 0.2), value: moved) }
        .onChange(of: aim) { was, now in
            // The person has moved the map: it stays where they put it.
            guard !moved else { return }
            if case .person(let p?) = now, case .person = was, let centre, p.distance(to: centre) < 10 { return }
            look()
        }
        .task(id: map.draws ? map.planned : []) { await draw() }
    }

    // MARK: The camera

    /// What the camera looks at. When it is another way, or the person has gone ten metres, it goes along.
    private enum Aim: Equatable { case way([Point], [Point]), person(Point?) }
    private var aim: Aim { map.fits ? .way(map.planned, map.walked) : .person(map.stands) }
    private var moved: Bool { camera.positionedByUser }

    private func look() {
        centre = map.stands
        withAnimation(still ? nil : .timingCurve(0.22, 0.65, 0.3, 1, duration: map.fits ? 0.36 : 0.6)) { camera = Self.place(map) }
    }
    private static func place(_ map: WayMap) -> MapCameraPosition {
        if !map.fits, let p = map.stands { return .camera(MapCamera(centerCoordinate: p.coordinate, distance: 1_400, heading: 0, pitch: 40)) }
        let way = map.planned + map.walked
        guard let first = way.first else { return .automatic }
        let box = way.map { MKMapPoint($0.coordinate) }.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 1, height: 1))) }
        // Air round it, and never closer than the streets nearby: twenty metres of standing about are not a way.
        let least = 500 * MKMapPointsPerMeterAtLatitude(first.lat)
        func air(_ side: Double) -> Double { max(side * 0.14, (least - side) / 2) }
        return .rect(box.insetBy(dx: -air(box.width), dy: -air(box.height)))
    }
    /// Once the person has moved the map: the way back to where it was.
    @ViewBuilder private var back: some View {
        if map.touch, moved {
            Button { Haptics.play(.tick); look() } label: { Image(systemName: map.fits ? "arrow.down.left.and.arrow.up.right" : "location") }
                .buttonStyle(Circled()).accessibilityLabel(map.fits ? tr("Show all of the route") : tr("Back to where you are")).accessibilityIdentifier("mapBack")
                .padding(.trailing, Kit.margin).padding(.bottom, Spacing.x8).padding(.bottom, map.foot)
                .transition(.opacity)
        }
    }

    // MARK: The way ahead

    /// The way ahead as far as it is drawn. The one before it is gone at once.
    private var ahead: [CLLocationCoordinate2D] {
        let way = !map.draws || still ? map.planned : drawn.way == map.planned ? Measured(map.planned).first(drawn.part) : []
        return way.map(\.coordinate)
    }
    private func draw() async {
        guard map.draws, !still else { return }
        let from = ContinuousClock.now
        while !Task.isCancelled {
            let t = min(1, (ContinuousClock.now - from) / .milliseconds(400))
            drawn = (map.planned, t * (2 - t))
            if t >= 1 { return }
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
    private static func line(_ w: CGFloat, _ dash: [CGFloat] = []) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash) }
}
