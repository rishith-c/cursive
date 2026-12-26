import CoreLocation
import simd
import SwiftUI

/// A real mountain, held for the first run: its ground, the points the camera keeps in view, and its day.
@MainActor @Observable final class Mountain {
    private(set) var land: Land?
    private(set) var held: [SIMD3<Float>] = []
    private(set) var day: DayLand.Day
    let place: Point
    /// Metres the summit stands over the ground around it.
    private(set) var rise: Float = 0
    static let span = 6_000.0

    init(_ place: Point, sunrise: Date? = nil) {
        self.place = place
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        day = DayLand.Day(place: place, opens: sunrise ?? Sun.crossings(-0.833, on: noon, lat: place.lat, lon: place.lon, calendar: .current).rise ?? noon, hours: [])
    }
    /// Mount Assiniboine; its elevation is in the app, so the first screen needs no network.
    static let first = Point(lat: 50.8697, lon: -115.6510)

    /// The ground at once, then finer when it has come.
    func load(finer: Bool = true) async {
        for patient in finer ? [false, true] : [false] {
            guard let made = try? await Land.load(around: place.coordinate, span: Self.span, route: [], patient: patient), !Task.isCancelled, let top = made.point(place) else { continue }
            let ring = (0..<8).compactMap { k in made.point(place.moved(east: cos(Double(k) * .pi / 4) * Self.span * 0.32, north: sin(Double(k) * .pi / 4) * Self.span * 0.32)) }
            guard !ring.isEmpty else { return }
            held = [top] + ring; land = made
            rise = (top.y - ring.map(\.y).reduce(0, +) / Float(ring.count)) * made.grain
            if made.ground.fine != nil { return }
        }
    }
}

/// The scene behind the whole first run: the land, its sky and the cloud the words stand on. Every number of it glides.
struct FirstLand: View, @preconcurrency Animatable {
    var mountain: Mountain?
    /// Instead of the land, where the ground is too flat to show.
    var photo: Shot?
    /// Minutes from sunrise.
    var minute: Double
    /// How far up the cloud reaches, as in `CloudSea`.
    var cloud: Double
    /// 0 above the cloud, 1 under it, in its grey light.
    var under: Double
    var turn: Double
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { .init(.init(minute, cloud), .init(under, turn)) }
        set { minute = newValue.first.first; cloud = newValue.first.second; under = newValue.second.first; turn = newValue.second.second }
    }

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                Kit.paper
                if let photo {
                    Photo(shot: photo).frame(width: g.size.width, height: g.size.height * 0.62).clipped()
                    // The clock, Back and Skip stay readable on any photo.
                    LinearGradient(stops: [.init(color: Kit.paper.opacity(0.82), location: 0), .init(color: Kit.paper.opacity(0.6), location: 0.6), .init(color: Kit.paper.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: g.size.height * 0.17)
                } else if let mountain, let land = mountain.land {
                    let camera = LandCamera.fit(mountain.held, yaw: Float(0.6 + turn), pitch: 0.16, aspect: Float(g.size.width / max(1, g.size.height)),
                                                room: .init(x: -0.25...1.25, y: 0.24...0.62), nearest: 1)
                    let light = mountain.day.light(mountain.day.opening + Int(minute.rounded()))
                    LinearGradient(stops: light.sky.map { .init(color: Color($0.colour), location: CGFloat($0.at) * 0.62) }, startPoint: .top, endPoint: .bottom)
                    LandSurface(land: land, camera: camera, light: light, edge: mountain.held.map { simd_dot($0, camera.away) }.max() ?? 0, quiet: false, together: true)
                }
                CloudSea(level: cloud)
                LinearGradient(colors: [Color(hex: "#aab4bc"), Color(hex: "#dfe3e4")], startPoint: .top, endPoint: .bottom).opacity(under)
            }
        }
        .accessibilityHidden(true)
    }
}
