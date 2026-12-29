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

/// The picture behind the whole way in: a mountain at first light, or their own place, going into paper where the words
/// begin. Every number of it glides.
struct FirstLand: View, @preconcurrency Animatable {
    var mountain: Mountain?
    /// Instead of the land, where the ground is too flat to show.
    var photo: Shot?
    /// Minutes from sunrise.
    var minute: Double
    /// How far up the cloud reaches, as in `CloudSea`; at 0 there is none.
    var cloud = 0.0
    var turn: Double
    /// 1 with the picture in the upper third of the screen, over the prices; 0 with it full and tall.
    var lift = 0.0
    /// Where the words begin, as a part of the screen. Past its foot nothing goes into paper.
    var words = 2.0
    /// The cloud's own time, as in `CloudSea`.
    var drift: Double?
    /// The sun comes up beside the summit: over the app's own mountain only, whose picture was made for it.
    var sun = true
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { .init(.init(minute, cloud), .init(turn, .init(lift, words))) }
        set { minute = newValue.first.first; cloud = newValue.first.second; turn = newValue.second.first; lift = newValue.second.second.first; words = newValue.second.second.second }
    }
    /// How the land goes into paper: slowly under a tall picture; over the prices, where words stand on it at once, as fast
    /// as a photo does (`Melt`).
    private var mist: [Gradient.Stop] {
        let tall = [(0, 0), (0.21, 0.08), (0.39, 0.45), (0.57, 0.83), (0.74, 0.93), (0.9, 1)], low = [(0, 0), (0.1, 0.07), (0.23, 0.38), (0.36, 0.76), (0.52, 0.9), (0.8, 1)]
        return zip(tall, low).map { a, b in .init(color: Kit.paper.opacity(a.1 + (b.1 - a.1) * lift), location: a.0 + (b.0 - a.0) * lift) }
    }
    /// The cloud's level when words begin at `top`, a part of the screen: whole behind them, at every text size.
    static func cloud(under top: Double) -> Double { min(1.25, max(0.3, (1.30 - top) / 1.35)) }

    var body: some View {
        GeometryReader { g in
            // How far down the land reaches, and the stretch over which it goes into paper.
            let foot = 0.62 - 0.26 * lift, from = g.size.height * words - 152 + 108 * lift, to = g.size.height * words + 112 + 36 * lift
            ZStack(alignment: .top) {
                Kit.paper
                // Stands until the land is whole in front of it: nothing is ever blank.
                if photo == nil { SkyGround().frame(height: g.size.height * 0.6) }
                if let photo { Melt(from: max(0, from / max(1, to))) { Photo(shot: photo) }.frame(height: max(0, to)) }
                else if let mountain, let land = mountain.land {
                    // It comes as one picture. Each layer by itself would show the land through its paper, and the page would turn grey.
                    ZStack(alignment: .top) {
                        let camera = LandCamera.fit(mountain.held, yaw: Float(0.6 + turn), pitch: 0.16, aspect: Float(g.size.width / max(1, g.size.height)),
                                                    room: .init(x: -0.25...1.25, y: Float(0.21 - 0.09 * lift)...Float(foot)), nearest: 1)
                        let light = mountain.day.light(mountain.day.opening + Int(minute.rounded()))
                        LinearGradient(stops: light.sky.map { .init(color: Color($0.colour), location: CGFloat($0.at) * foot) }, startPoint: .top, endPoint: .bottom)
                        if sun {
                            // Half an hour after sunrise it stands beside the summit; at sunrise it is still behind the hills.
                            Circle().fill(LinearGradient(colors: [Color(hex: "#fffdf1"), Color(hex: "#fff1cc")], startPoint: .top, endPoint: .bottom)).opacity(0.94).frame(width: 64, height: 64)
                                .position(x: g.size.width * 0.76, y: g.size.height * (0.237 - 0.11 * lift + max(0, 30 - minute) * 0.011))
                        }
                        LandSurface(land: land, camera: camera, light: light, edge: mountain.held.map { simd_dot($0, camera.away) }.max() ?? 0, quiet: false, together: true)
                        LinearGradient(stops: mist, startPoint: .top, endPoint: .bottom).frame(height: to - from).offset(y: from)
                        Kit.paper.offset(y: to)
                    }
                    .compositingGroup().transition(.opacity)
                }
                if cloud > 0 { CloudSea(level: cloud, drift: drift) }
            }
        }
        .accessibilityHidden(true)
    }
}
