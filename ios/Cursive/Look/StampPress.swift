import SwiftUI

/// Where the printing is at a moment: everything on the page is drawn from this one time, so a tap can go to the end
/// and Reduce Motion starts there.
struct StampMoment: Equatable {
    static let arrive = 0.5, plate = 0.85, punch = 1.6, tear = 0.55, lift = 1.0
    static let inked = arrive + 4 * plate + 0.15, holed = inked + punch, loose = holed + tear, end = loose + lift
    var sheet = 1.0, ink = 1.0, punched = 1.0, torn = 1.0, lifted = 1.0
    /// 0 to 3 the plates, 4 the edge, 5 done.
    var step = 5

    init(_ t: Double) {
        func part(_ from: Double, _ long: Double) -> Double { min(1, max(0, (t - from) / long)) }
        let s = part(0, Self.arrive)
        sheet = 1 - pow(1 - s, 3)
        ink = part(Self.arrive, 4 * Self.plate)
        punched = part(Self.inked, Self.punch)
        torn = part(Self.holed, Self.tear)
        let l = part(Self.loose, Self.lift)
        lifted = l >= 1 ? 1 : 1 - exp(-6 * l) * cos(7 * l)
        step = t < Self.arrive + 4 * Self.plate ? min(3, Int(max(0, t - Self.arrive) / Self.plate)) : t < Self.holed ? 4 : 5
    }
}

/// A stamp that can be turned over in the fingers. Its own view, so the side that shows is asked for on every frame of a turn.
struct TurningStamp<Front: View, Back: View>: View, Animatable {
    var yaw: Double, pitch: Double, roll: Double
    /// 0 flat on the page, 1 in the air: what its shadow is drawn from.
    var lifted: Double
    @ViewBuilder var front: Front
    @ViewBuilder var back: Back
    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { .init(.init(yaw, pitch), .init(roll, lifted)) }
        set { yaw = newValue.first.first; pitch = newValue.first.second; roll = newValue.second.first; lifted = newValue.second.second }
    }
    var body: some View {
        let shows = cos(yaw * .pi / 180) >= 0, lean = sin(yaw * .pi / 180)
        ZStack {
            front.overlay { light(lean) }.opacity(shows ? 1 : 0).accessibilityHidden(!shows)
            back.overlay { light(-lean) }.rotation3DEffect(.degrees(180), axis: (0, 1, 0)).opacity(shows ? 0 : 1).accessibilityHidden(shows)
        }
        .rotation3DEffect(.degrees(yaw), axis: (0, 1, 0), perspective: 0.55)
        .rotation3DEffect(.degrees(pitch), axis: (1, 0, 0), perspective: 0.55)
        .rotationEffect(.degrees(roll))
        .background {
            // The shadow stays on the page and slides away from the light as the stamp leaves it.
            StampEdge().fill(.black.opacity(0.20 * lifted)).aspectRatio(StampMath.ratio, contentMode: .fit)
                .scaleEffect(x: max(0.12, abs(cos(yaw * .pi / 180))) * 0.95, y: 0.95)
                .rotationEffect(.degrees(roll)).blur(radius: 18).offset(x: -lean * 14, y: 26 * lifted)
        }
    }
    /// Paper is matt: a broad soft band of daylight that moves as it turns, and a little shade on the side turned away.
    private func light(_ lean: Double) -> some View {
        ZStack {
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.18), .init(color: .white.opacity(0.16), location: 0.5), .init(color: .white.opacity(0), location: 0.82)],
                           startPoint: UnitPoint(x: -0.5 - lean * 2.2, y: 0), endPoint: UnitPoint(x: 0.7 - lean * 2.2, y: 0.75))
            Color.black.opacity(0.16 * abs(lean) * abs(lean))
        }
        .clipShape(StampEdge()).allowsHitTesting(false)
    }
}

/// The back of a stamp: what was measured on the way there, on its gummed paper, with the picture just showing through.
struct StampBack: View {
    var shot: Shot?
    var land: UIImage?
    var facts: [(name: String, value: String)]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, full: CGFloat = 340, p = full / CGFloat(StampMath.across), box = StampMath.picture(g.size), print = StampPrint.Source(shot: shot, land: land).flatMap { StampPrint.kept($0, large: true) }
            ZStack(alignment: .topLeading) {
                StampEdge().fill(Color(hex: "#f7f3e9"))
                if let print {
                    Image(uiImage: print.picture).resizable().frame(width: box.width, height: box.height).scaleEffect(x: -1).opacity(0.06).offset(x: box.minX, y: box.minY)
                }
                if let grain = StampNoise.grain { Image(uiImage: UIImage(cgImage: grain)).resizable(resizingMode: .tile).blendMode(.multiply).clipShape(StampEdge()) }
                VStack(alignment: .leading, spacing: Spacing.x16) {
                    ForEach(facts, id: \.name) { f in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(f.name).kitType(.secondary).foregroundStyle(Color(hex: "#5c5f57"))
                            Text(f.value).kitType(.text, 600).monospacedDigit().foregroundStyle(Kit.ink)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .dynamicTypeSize(.large)
                .frame(width: full - 4 * p, height: full / StampMath.ratio - 3 * p, alignment: .leading)
                .offset(x: 2 * p, y: 1.5 * p)
                .frame(width: full, height: full / StampMath.ratio, alignment: .topLeading)
                .scaleEffect(w / full, anchor: .topLeading).frame(width: w, height: g.size.height, alignment: .topLeading)
            }
        }
        .aspectRatio(StampMath.ratio, contentMode: .fit)
        .accessibilityElement(children: .ignore).accessibilityLabel("Back of the stamp")
        .accessibilityValue(facts.map { "\($0.name), \($0.value)" }.joined(separator: ". "))
    }
}

/// The round control that marks the stamp: held for 0.7 s while the ring round it fills. VoiceOver activates it directly.
struct PostmarkButton: View {
    /// How far the hold is, for the mark coming down.
    @Binding var held: Double
    var action: () -> Void
    static let seconds = 0.7
    @State private var pressing = false
    @State private var hint = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))
        row {
            ZStack {
                Circle().fill(.white).shadow(color: .black.opacity(0.14), radius: pressing ? 4 : 10, y: pressing ? 1 : 5)
                Circle().strokeBorder(Kit.line, lineWidth: 3)
                Circle().inset(by: 1.5).trim(from: 0, to: held).stroke(Kit.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                HandStamp().fill(Kit.ink).frame(width: 26, height: 28).offset(y: pressing ? 2 : 0)
            }
            .frame(width: 76, height: 76).scaleEffect(pressing ? 0.94 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: pressing)
            Text(hint ? "Keep holding" : "Hold to postmark").kitType(.text, 550).foregroundStyle(Kit.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        .onLongPressGesture(minimumDuration: Self.seconds) {
            Haptics.stopRise(); pressing = false; Haptics.play(.thud); action()
        } onPressingChanged: { down in
            if down {
                pressing = true; hint = false; Haptics.startRise(seconds: Self.seconds)
                withAnimation(.linear(duration: Self.seconds)) { held = 1 }
            } else if pressing {
                pressing = false; hint = true; Haptics.stopRise()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { held = 0 }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel("Postmark the stamp").accessibilityHint("Press and hold")
        .accessibilityAction { action() }.accessibilityIdentifier("postmark")
    }
}

/// A rubber stamp's handle, neck and foot over the line it leaves.
private struct HandStamp: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        var p = Path(ellipseIn: CGRect(origin: at(0.29, 0), size: CGSize(width: 0.42 * w, height: 0.36 * h)))
        p.move(to: at(0.40, 0.28)); p.addLine(to: at(0.60, 0.28)); p.addQuadCurve(to: at(0.68, 0.56), control: at(0.58, 0.46)); p.addLine(to: at(0.32, 0.56)); p.addQuadCurve(to: at(0.40, 0.28), control: at(0.42, 0.46))
        p.addRoundedRect(in: CGRect(origin: at(0.08, 0.54), size: CGSize(width: 0.84 * w, height: 0.24 * h)), cornerSize: CGSize(width: 3, height: 3))
        p.addRect(CGRect(origin: at(0, 0.9), size: CGSize(width: w, height: 0.08 * h)))
        return p
    }
}

/// The hole that goes round the edge while it is punched.
struct StampPunch: View {
    var punched: Double
    var body: some View {
        GeometryReader { g in
            if punched > 0, punched < 1 {
                let x = punched * Double(StampMath.holes), i = Int(x), f = CGFloat(x - Double(i)), a = StampMath.hole(i, g.size), b = StampMath.hole(i + 1, g.size), side = g.size.width / CGFloat(StampMath.across) * 1.25
                Circle().fill(Kit.ink).overlay { Circle().inset(by: side * 0.2).stroke(.white.opacity(0.28), lineWidth: 1) }
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 3).frame(width: side, height: side)
                    .position(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
            }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}
