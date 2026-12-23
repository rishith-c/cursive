import simd
import SwiftUI

/// An outing's route on its land, or on plain paper where the land is not known. Drag the line to look back along it, drag
/// the land to turn it.
struct LandView: View {
    struct Pin: Identifiable { var id: Int { index }; var index: Int, image: UIImage? }
    var place: Point
    var light: LandLight
    /// The way planned, drawn dashed, and the way recorded.
    var planned: [Point] = []
    var walked: [Point] = []
    /// A place on `walked` the person is looking back at. Nil is the end of it.
    @Binding var picked: Int?
    var pins: [Pin] = []
    /// The part of `walked` in orange; the rest is dotted. Nil is all of it.
    var part: ClosedRange<Int>?
    var quiet = false
    var room = LandCamera.Room()
    var touch = true
    /// A finger on the line looks back along it; false: it only turns the land.
    var slides = true
    /// For VoiceOver: what is at the picked place.
    var words = ""
    /// How far below the top the sky covers the land, for the words up there.
    var veil: CGFloat = 0
    @State private var land: Land?
    @State private var turned: Float = 0
    @State private var drag: Drag?
    @Environment(\.accessibilityReduceMotion) private var still
    private enum Drag { case turn(from: Float), slide }

    /// The view's points for this size: from the land, or north up on paper.
    private struct Shown { var camera: LandCamera?, edge: Float = 0, planned: [CGPoint], walked: [CGPoint], place: CGPoint }
    private func shown(_ size: CGSize) -> Shown {
        let aspect = Float(size.width / max(1, size.height))
        if let land, let top = land.point(place) {
            let plan = planned.compactMap(land.point), way = walked.compactMap(land.point)
            if plan.count == planned.count, way.count == walked.count {
                let all = plan + way + [top], from = (way.first ?? plan.first) ?? top
                let far = all.max { simd_distance($0, from) < simd_distance($1, from) } ?? top
                let c = LandCamera.fit(all, yaw: LandCamera.yaw(from: from, to: far) + turned, aspect: aspect, room: room, nearest: 110)
                func on(_ p: SIMD3<Float>) -> CGPoint { let q = c.project(p, aspect: aspect) ?? [0, 0]; return CGPoint(x: CGFloat(q.x) * size.width, y: CGFloat(q.y) * size.height) }
                let edge = all.map { simd_dot($0, c.away) }.max() ?? 0
                return Shown(camera: c, edge: edge, planned: plan.map(on), walked: way.map(on), place: on(top))
            }
        }
        let on = Self.flat(planned + walked + [place], from: place, room: room, size: size)
        return Shown(camera: nil, planned: Array(on.prefix(planned.count)), walked: Array(on.dropFirst(planned.count).prefix(walked.count)), place: on.last!)
    }
    /// North up on paper.
    static func flat(_ points: [Point], from place: Point, room: LandCamera.Room, size: CGSize) -> [CGPoint] {
        let all = points.map { let o = $0.offset(from: place); return CGPoint(x: o.x, y: -o.y) }
        let x = all.map(\.x), y = all.map(\.y), w = max(60, x.max()! - x.min()!), h = max(60, y.max()! - y.min()!)
        let box = CGRect(x: CGFloat(room.x.lowerBound) * size.width, y: CGFloat(room.y.lowerBound) * size.height,
                         width: CGFloat(room.x.upperBound - room.x.lowerBound) * size.width, height: CGFloat(room.y.upperBound - room.y.lowerBound) * size.height)
        let k = min(box.width / w, box.height / h), cx = (x.max()! + x.min()!) / 2, cy = (y.max()! + y.min()!) / 2
        return all.map { CGPoint(x: box.midX + ($0.x - cx) * k, y: box.midY + ($0.y - cy) * k) }
    }

    var body: some View {
        GeometryReader { g in
            let s = shown(g.size)
            ZStack {
                if let land, let camera = s.camera {
                    let sky = light.sky.map { (at: $0.at, colour: quiet ? LandLight.quiet($0.colour) : $0.colour) }
                    LinearGradient(stops: sky.map { .init(color: Color($0.colour), location: CGFloat($0.at)) }, startPoint: .top, endPoint: .bottom)
                    LandSurface(land: land, camera: camera, light: light, edge: s.edge, quiet: quiet).allowsHitTesting(false)
                    if veil > 0 {
                        LinearGradient(stops: Self.veil.map { .init(color: Color(sky[0].colour).opacity($0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom)
                            .frame(height: veil).frame(maxHeight: .infinity, alignment: .top)
                    }
                } else { Kit.paper }
                line(s)
                ForEach(apart(s)) { pin in photo(pin, at: s.walked[pin.index], size: g.size).opacity(under(s, s.walked[pin.index]) ? 0 : 1) }
                    .animation(still ? nil : .easeOut(duration: 0.15), value: picked)
                marker(s)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2).onChanged { move($0, s) }.onEnded { _ in drag = nil }, isEnabled: touch)
        }
        .clipped()
        .task(id: "\(place) \(Land.span(of: planned + walked + [place]))") {
            do {
                let made = try await Land.load(around: place.coordinate, span: Land.span(of: planned + walked + [place]), route: planned.isEmpty ? walked : planned)
                withAnimation(still ? nil : .easeOut(duration: 0.35)) { land = made }
            } catch { land = nil }
        }
        .accessibilityElement()
        .accessibilityLabel(land == nil ? "Your route" : "Your route on the land")
        .accessibilityValue(words)
        .accessibilityAdjustableAction { direction in
            guard touch, slides, walked.count > 1 else { return }
            let step = max(1, walked.count / 20), now = picked ?? walked.count - 1
            pick(direction == .increment ? now + step : now - step)
        }
        .accessibilityIdentifier("land")
    }

    /// How strongly the sky covers the land behind the words at the top, from the top down.
    static let veil: [(Double, Double)] = [(0, 1), (0.6, 0.8), (1, 0)]

    private func pick(_ i: Int) {
        let i = min(max(i, 0), walked.count - 1)
        picked = i == walked.count - 1 ? nil : i
    }
    private func move(_ v: DragGesture.Value, _ s: Shown) {
        func gap(_ p: CGPoint, _ q: CGPoint) -> CGFloat { hypot(p.x - q.x, p.y - q.y) }
        if drag == nil {
            let near = slides && s.walked.count > 1 && s.walked.contains { gap($0, v.startLocation) < 36 }
            drag = near || s.camera == nil ? .slide : .turn(from: turned)
        }
        switch drag! {
        case .turn(let from): turned = from - Float(v.translation.width) * 0.006
        case .slide:
            guard s.walked.count > 1 else { return }
            // On the way back along the same line, stay on the leg the finger is on: the nearest place by position, then by time.
            let now = picked ?? s.walked.count - 1
            let best = s.walked.indices.min { gap(s.walked[$0], v.location) + CGFloat(abs($0 - now)) * 0.05 < gap(s.walked[$1], v.location) + CGFloat(abs($1 - now)) * 0.05 }!
            pick(best)
        }
    }

    // MARK: Drawn over the land

    private func line(_ s: Shown) -> some View {
        Canvas { ctx, _ in
            func path(_ p: [CGPoint]) -> Path { Path { $0.addLines(p) } }
            let round = { (w: CGFloat, dash: [CGFloat]) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash) }
            if s.planned.count > 1 {
                ctx.stroke(path(s.planned), with: .color(Kit.accent), style: round(6, []))
                ctx.stroke(path(s.planned), with: .color(.white), style: round(3, [1, 7]))
            }
            if s.walked.count > 1 {
                ctx.stroke(path(s.walked), with: .color(Kit.accent), style: round(6, []))
                if let part {
                    ctx.stroke(path(s.walked), with: .color(.white), style: round(3, [1, 7]))
                    let p = Array(s.walked[part.clamped(to: 0...(s.walked.count - 1))])
                    ctx.stroke(path(p), with: .color(Kit.accent), style: round(6, [])); ctx.stroke(path(p), with: .color(Self.route), style: round(3.5, []))
                } else { ctx.stroke(path(s.walked), with: .color(Self.route), style: round(3.5, [])) }
            }
            var flag = Path()
            flag.move(to: s.place); flag.addLine(to: CGPoint(x: s.place.x, y: s.place.y - 22))
            flag.addLine(to: CGPoint(x: s.place.x + 15, y: s.place.y - 16)); flag.addLine(to: CGPoint(x: s.place.x, y: s.place.y - 10))
            ctx.fill(flag, with: .color(.white)); ctx.stroke(flag, with: .color(Kit.accent), style: round(2, []))
        }
        .allowsHitTesting(false)
    }
    /// The orange of every route on the land (TOKENS.md).
    static let route = Color(hex: "#FF8F4D")

    @ViewBuilder private func marker(_ s: Shown) -> some View {
        if let last = s.walked.last {
            if let picked, s.walked.indices.contains(picked) {
                Circle().fill(Kit.accent).stroke(.white, lineWidth: 2).frame(width: 10, height: 10).position(last)
                let p = s.walked[picked]
                Circle().fill(.white.opacity(0.4)).stroke(.white, lineWidth: 1.5).frame(width: 38, height: 38).position(x: p.x, y: p.y + 10)
                Rectangle().fill(.white).frame(width: 2, height: 26).position(x: p.x, y: p.y - 13)
                dot.position(x: p.x, y: p.y - 26)
            } else { dot.position(last) }
        }
    }
    private var dot: some View { Circle().fill(.white).stroke(Kit.accent, lineWidth: 2).frame(width: 20, height: 20).overlay { Circle().fill(Kit.accent).frame(width: 12, height: 12) } }

    /// The photos with room between them; the strip under the land has them all.
    private func apart(_ s: Shown) -> [Pin] {
        pins.reduce(into: []) { kept, pin in
            guard s.walked.indices.contains(pin.index) else { return }
            let p = s.walked[pin.index]
            if !kept.contains(where: { hypot(s.walked[$0.index].x - p.x, s.walked[$0.index].y - p.y) < 34 }) { kept.append(pin) }
        }
    }
    /// Is the marker on top of the photo pinned at `p`? The strip shows which one that is.
    private func under(_ s: Shown, _ p: CGPoint) -> Bool {
        guard let picked, s.walked.indices.contains(picked) else { return false }
        let m = s.walked[picked]
        return CGRect(x: m.x - 17, y: m.y - 36, width: 34, height: 63).intersects(CGRect(x: p.x - 14, y: p.y - 38, width: 28, height: 28))
    }
    private func photo(_ pin: Pin, at p: CGPoint, size: CGSize) -> some View {
        ZStack {
            Circle().fill(.white).stroke(Kit.accent, lineWidth: 2).frame(width: 10, height: 10).position(p)
            if let image = pin.image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white, lineWidth: 2) }
                    .position(x: min(max(p.x, 18), size.width - 18), y: p.y - 24)
            }
        }
        .allowsHitTesting(false)
    }
}

extension Color { init(_ c: SIMD3<Float>) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) } }
