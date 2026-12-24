#if DEBUG
import CoreLocation
import simd
import SwiftUI

/// Three openings for the first run, to choose from: `-opening 1…3`, `-at 0…1` holds the gesture at a point,
/// `-peak lat,lon` stands on another mountain. Not in the released app.
struct Openings: View {
    static var asked: Int? { value("-opening").flatMap(Int.init) }
    static func value(_ name: String) -> String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: name).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    var kind: Int
    @State private var at = Openings.value("-at").flatMap(Double.init) ?? 0
    @State private var from: Double?
    @State private var land: Land?
    /// The summit and the ground each side of it, which the camera keeps in view.
    @State private var held: [SIMD3<Float>] = []
    private let day: DayLand.Day, place: Point

    init(kind: Int) {
        self.kind = kind
        let p = (Self.value("-peak") ?? "50.8697,-115.6510").split(separator: ",").compactMap { Double($0) }
        place = Point(lat: p[0], lon: p[1])
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_790_000_000))!
        // The mountain's own sunrise, read on this phone's clock.
        let rise = Sun.crossings(-0.833, on: noon, lat: place.lat, lon: place.lon, calendar: .current).rise ?? noon
        day = DayLand.Day(place: place, opens: rise, hours: [])
    }

    private func ease(_ a: Double, _ b: Double) -> Double { let t = min(max((at - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
    private var minute: Int {
        let rise = day.opening
        return switch kind { case 1: rise - 46 + Int(at * 130); case 2: rise - 4 + Int(at * 34); default: rise + 2 + Int(at * 24) }
    }
    private var cloud: Double { switch kind { case 1: 0.47; case 2: 1.25 - 0.80 * ease(0, 0.8); default: 1.2 - 0.70 * ease(0.25, 0.8) } }

    var body: some View {
        GeometryReader { g in
            let light = day.light(minute)
            ZStack(alignment: .bottomLeading) {
                Kit.paper
                if let land, !held.isEmpty {
                    let camera = camera(g.size)
                    LinearGradient(stops: light.sky.map { .init(color: Color($0.colour), location: CGFloat($0.at) * 0.62) }, startPoint: .top, endPoint: .bottom)
                    LandSurface(land: land, camera: camera, light: light, edge: held.map { simd_dot($0, camera.away) }.max() ?? 0, quiet: false, together: true)
                }
                CloudSea(level: cloud)
                // Under the cloud the light is grey; it whitens on the way up.
                if kind == 2 {
                    LinearGradient(colors: [Color(hex: "#aab4bc"), Color(hex: "#dfe3e4")], startPoint: .top, endPoint: .bottom).opacity(1 - ease(0, 0.45))
                }
                words.padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x48)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2).onChanged { d in
                if from == nil { from = at }
                let new = min(max((from ?? 0) - d.translation.height / (g.size.height * 0.55), 0), 1)
                if (new >= 0.36) != (at >= 0.36), kind == 1 { Haptics.play(.thud) }
                at = new
            }.onEnded { d in
                from = nil
                if kind != 3 { withAnimation(.spring(response: 0.9, dampingFraction: 0.9)) { at = at > 0.45 ? 1 : 0 } }
            })
        }
        .ignoresSafeArea()
        .task {
            let span = number("-span", 6_000)
            for patient in [false, true] {
                let sides = (0..<8).map { k in place.moved(east: cos(Double(k) * .pi / 4) * span * 0.32, north: sin(Double(k) * .pi / 4) * span * 0.32) }
                guard let made = try? await Land.load(around: place.coordinate, span: span, route: [], patient: patient) else { continue }
                held = ([place] + sides).compactMap(made.point); land = made
            }
            guard kind == 3, Openings.value("-at") == nil else { return }
            while at < 1 { try? await Task.sleep(for: .milliseconds(33)); at = min(1, at + 0.0065) }
        }
    }

    private func number(_ name: String, _ usual: Double) -> Double { Openings.value(name).flatMap(Double.init) ?? usual }
    private func camera(_ size: CGSize) -> LandCamera {
        LandCamera.fit(held, yaw: Float(number("-yaw", 0.6) + at * 0.22), pitch: Float(number("-pitch", 0.16)), aspect: Float(size.width / max(1, size.height)), room: .init(x: -0.25...1.25, y: 0.24...0.62), nearest: 1)
    }

    @ViewBuilder private var words: some View {
        switch kind {
        case 1: one
        case 2: two
        default: three
        }
    }

    private var one: some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            swap(at < 0.8, title("Pull up\nthe sun."), title("Know which morning is worth it."))
            Text(at < 0.8 ? time(minute) + (abs(minute - day.opening) < 4 ? " · Sunrise" : "") : "Cursive watches the sky and tells you the evening before.").kitType(.text).monospacedDigit().foregroundStyle(Kit.ink).frame(minHeight: 48, alignment: .top)
            KitButton(text: "Find my morning") {}.opacity(ease(0.8, 1))
        }
    }
    private var two: some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            swap(at < 0.5, title("Down here,\nit’s grey."), title("Up there,\nit isn’t."))
            Text(at < 0.5 ? "Swipe up to climb." : "Cursive finds the peaks above the cloud, and the morning to go.").kitType(.text).foregroundStyle(Kit.ink).frame(minHeight: 48, alignment: .top)
            KitButton(text: "Take me up") {}.opacity(ease(0.8, 1))
        }
        .padding(.bottom, 260 * (1 - ease(0, 0.6)))
    }
    private var three: some View {
        let wish = "A peak above the clouds", shown = String(wish.prefix(Int(Double(wish.count) * min(1, at / 0.3))))
        return VStack(alignment: .leading, spacing: Spacing.x16) {
            title(shown + (at < 0.32 ? "|" : ".")).frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text("Tomorrow, \(time(day.opening))").kitType(.heading).foregroundStyle(Kit.ink)
                Text("Fog below, clear above. We tell you when to leave.").kitType(.text).foregroundStyle(Kit.ink)
            }
            .opacity(ease(0.72, 0.86))
            KitButton(text: "Try yours") {}.opacity(ease(0.88, 1))
        }
        .padding(.bottom, 300 * (1 - ease(0.35, 0.75)))
    }
    /// On the mountain's own clock.
    private func time(_ m: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "h:mm a"; f.timeZone = TimeZone(identifier: "America/Edmonton")
        return f.string(from: day.date(m))
    }
    private func title(_ s: String) -> some View { Text(s).kitTitle(44).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true) }
    private func swap(_ first: Bool, _ a: some View, _ b: some View) -> some View {
        ZStack(alignment: .bottomLeading) { a.opacity(first ? 1 : 0); b.opacity(first ? 0 : 1) }.animation(.easeOut(duration: 0.25), value: first)
    }
}
#endif
