import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main struct CursiveWidgets: WidgetBundle { var body: some Widget { OutingCard() } }

/// The outing on the Lock Screen and in the Dynamic Island (A20, option 1).
struct OutingCard: Widget {
    /// iOS keeps a black border around the open Island: the land fades out before it.
    private static func edge(_ from: UnitPoint, _ to: UnitPoint, _ at: CGFloat) -> LinearGradient { LinearGradient(stops: [.init(color: .black, location: at), .init(color: .clear, location: 1)], startPoint: from, endPoint: to) }
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OutingActivity.self) { c in
            let _ = Tongue.use(c.attributes.tongue)
            let look = Card(place: c.attributes.place, kind: c.attributes.kind, state: c.state, over: c.isStale)
            ZStack(alignment: .topLeading) {
                look.land().frame(width: 226, height: 142).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) { look.icon.foregroundStyle(Color.deep); look.name; Spacer(minLength: 8); look.word }
                    look.numbers.padding(.top, 5)
                }
                .padding(.horizontal, 18).padding(.vertical, 14)
                look.buttons(dark: false).padding(.trailing, 14).padding(.bottom, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .frame(height: 160).foregroundStyle(Color.ink).background(Color.paper)
            .activityBackgroundTint(.white).activitySystemActionForegroundColor(.ink)
            // The land is a picture made for words on its left, in every language.
            .environment(\.colorScheme, .light).environment(\.layoutDirection, .leftToRight)
            .widgetURL(Card.link)
        } dynamicIsland: { c in
            let _ = Tongue.use(c.attributes.tongue)
            let look = Card(place: c.attributes.place, kind: c.attributes.kind, state: c.state, over: c.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { let _ = Tongue.use(c.attributes.tongue); HStack(spacing: 6) { look.icon.foregroundStyle(Color.sea); look.name }.padding(.leading, 4) }
                DynamicIslandExpandedRegion(.trailing) { let _ = Tongue.use(c.attributes.tongue); look.word.foregroundStyle(Color.sea).padding(.trailing, 4) }
                DynamicIslandExpandedRegion(.bottom) {
                    let _ = Tongue.use(c.attributes.tongue)
                    ZStack(alignment: .topLeading) {
                        look.land().mask { Self.edge(.leading, .trailing, 0.9) }.mask { Self.edge(.top, .bottom, 0.8) }.frame(width: 214, height: 112).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        look.numbers.padding(.leading, 4)
                        look.buttons(dark: true).padding(.trailing, 8).padding(.bottom, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    }
                    .frame(height: 94).environment(\.layoutDirection, .leftToRight)
                }
            } compactLeading: { let _ = Tongue.use(c.attributes.tongue); look.icon.foregroundStyle(Color.sea).padding(.leading, 4) }
              compactTrailing: { let _ = Tongue.use(c.attributes.tongue); look.short.padding(.trailing, 2) }
              minimal: { let _ = Tongue.use(c.attributes.tongue); look.icon.foregroundStyle(Color.sea) }
            .widgetURL(Card.link).keylineTint(.sea)
        }
    }
}

/// The parts of the card, in the state the outing is in.
@MainActor struct Card {
    var place: String, kind: String, state: OutingActivity.ContentState
    /// No news from the app for a minute: it was closed, so nothing is being recorded.
    var over: Bool
    static let link = URL(string: "cursive://outing")!

    private var quiet: Bool { over || state.mode == .paused || state.mode == .resting }

    private var mark: Mark.Kind? {
        if over { return nil }
        return switch state.mode { case .paused, .resting: .bars; case .arrived, .done: .flag; case .lost: nil; case .going: .mountain }
    }
    private var said: String {
        if over { return tr("Paused") }
        return switch state.mode { case .paused, .resting: tr("Paused"); case .arrived: tr("You are there"); case .done: tr("Done"); case .lost: tr("GPS lost"); case .going: state.next.map { tr("Next \($0)") } ?? kind }
    }
    var icon: some View {
        Group {
            if let mark { Mark(kind: mark).stroke(style: StrokeStyle(lineWidth: mark == .bars ? 3.7 : 1.9, lineCap: .round, lineJoin: .round)).frame(width: 22, height: 22) }
            else { Image(systemName: over ? "exclamationmark.circle" : "location.slash").font(.system(size: 17, weight: .semibold)).frame(width: 22) }
        }
        .accessibilityHidden(true)
    }
    var name: some View { Text(place).font(.inter(17, 650)).lineLimit(1).minimumScaleFactor(0.7) }
    var word: some View {
        Text(said).font(.inter(17, 650)).lineLimit(1).minimumScaleFactor(0.7)
    }

    /// The clock runs by itself only while the outing is known to go on, and never a minute past the last news.
    private var time: Text {
        if !over, [.going, .arrived, .done].contains(state.mode) { return Text(timerInterval: (state.read - state.moving)...(state.read + OutingActivity.silence), countsDown: false, showsHours: true) }
        let s = Int(state.moving)
        return Text(verbatim: s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60))
    }
    /// What is left of the step of a workout: it counts down by itself while the step runs.
    private var left: Text? {
        if let ends = state.ends, !over { return Text(timerInterval: state.read...max(state.read, ends), countsDown: true, showsHours: false) }
        return state.left.map { Text(verbatim: $0) }
    }
    @ViewBuilder var numbers: some View { if let step = state.step, let left, state.mode != .lost, !over { steps(step, left) } else { totals } }
    /// In a workout with steps the step leads: how much of it is left, and which it is.
    private func steps(_ step: String, _ left: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            left.font(.manrope(52, 750)).monospacedDigit().tracking(-2.6).lineLimit(1).minimumScaleFactor(0.6).frame(height: 60)
            Text(step).font(.inter(17, 650)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 6) { if let d = state.distance { Text(verbatim: "\(d) \(state.unit)") }; time }.font(.inter(15, 500)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
    /// A sentence with the running clock in it: the words before and after are the language's own.
    private func around(_ time: Text, _ words: (String) -> String) -> Text {
        let part = words("\u{FFFC}").components(separatedBy: "\u{FFFC}")
        return Text("\(Text(verbatim: part[0]))\(time)\(Text(verbatim: part.count > 1 ? part[1] : ""))")
    }
    private var totals: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let d = state.distance { Text(d).font(.manrope(52, 750)).monospacedDigit().tracking(-2.6); Text(state.unit).font(.inter(24, 650)).tracking(-0.8) }
                else { time.font(.manrope(52, 750)).monospacedDigit().tracking(-2.6) }
            }
            .lineLimit(1).minimumScaleFactor(0.6).frame(height: 60)
            Group {
                if over { Text(tr("Open Cursive")) }
                else if state.mode == .lost { Text("\(time) \(Text(tr("at last GPS")))") }
                // Beside Finish there is room for the clock alone.
                else if state.distance != nil, [.paused, .arrived, .done].contains(state.mode) { time }
                else if state.distance != nil { around(time) { tr("\($0) moving") } }
                else { Text(tr("Finding GPS")) }
            }
            .font(.inter(17, 600)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
    var short: some View {
        Group { if let left, state.step != nil, state.mode != .lost, !over { left.frame(maxWidth: 64) } else if let d = state.distance { Text(verbatim: "\(d) \(state.unit)") } else { time.frame(maxWidth: 52) } }
            .font(.inter(15, 700)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    /// Pause or Resume, as drawn. Finish stands beside Resume and at the place, never on a moving outing, and wants a second
    /// tap: in a pocket that takes three touches on three spots in a few seconds.
    @ViewBuilder func buttons(dark: Bool) -> some View {
        let front = dark ? Color.ink : .white, back = dark ? Color.white : .ink
        if !over {
            HStack(spacing: 8) {
                if [.paused, .arrived, .done].contains(state.mode) {
                    Button(intent: FinishOuting(sure: state.sure)) {
                        Text(state.sure ? tr("Finish the outing") : tr("Finish")).font(.inter(17, 600)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 16).frame(height: 48)
                            .foregroundStyle(state.sure ? front : back).background(state.sure ? back : dark ? Color.black : .paper, in: .capsule).overlay { Capsule().strokeBorder(back.opacity(0.45)) }
                    }
                    .accessibilityLabel(state.sure ? tr("Finish the outing") : tr("Finish"))
                }
                if ![.arrived, .done].contains(state.mode), !state.sure {
                    let on = quiet
                    Button(intent: PauseOuting(on: !on)) {
                        Image(systemName: on ? "play.fill" : "pause.fill").font(.system(size: 19, weight: .semibold)).frame(width: 48, height: 48).foregroundStyle(front).background(back, in: .circle)
                    }
                    .accessibilityLabel(on ? tr("Resume") : tr("Pause"))
                }
            }
            .buttonStyle(.plain)
        }
    }

    /// The land as the app drew it, fading into the card, with the way over it. Without a picture only the way.
    func land() -> some View {
        GeometryReader { g in
            let way = points(state.way, g.size), planned = points(state.planned, g.size), ink = Color(red: 0.078, green: 0.169, blue: 0.282)
            ZStack {
                if let data = state.land, let image = UIImage(data: data) { Image(uiImage: image).resizable().interpolation(.high) }
                smooth(planned).stroke(ink, style: line(5)); smooth(planned).stroke(.white, style: line(2.5, [1, 4]))
                smooth(way).stroke(ink, style: line(5)); smooth(way).stroke(Color.sea, style: line(3))
                if let p = way.last { Circle().fill(.white).stroke(ink, lineWidth: 2).frame(width: 10, height: 10).position(p) }
            }
        }
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0.1), .init(color: .black.opacity(0.27), location: 0.17), .init(color: .black.opacity(0.87), location: 0.25), .init(color: .black, location: 0.31)], startPoint: .top, endPoint: .bottom) }
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0.06), .init(color: .black.opacity(0.13), location: 0.15), .init(color: .black.opacity(0.73), location: 0.32), .init(color: .black, location: 0.46)], startPoint: .leading, endPoint: .trailing) }
        .compositingGroup().grayscale(quiet ? 1 : 0).opacity(quiet ? 0.44 : 1)
        .accessibilityHidden(true)
    }
    private func line(_ w: CGFloat, _ dash: [CGFloat] = []) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash) }
    /// Through the middles between the points, which are whole steps of a byte apart.
    private func smooth(_ p: [CGPoint]) -> Path {
        Path { path in
            guard let first = p.first, let last = p.last else { return }
            path.move(to: first)
            for (a, b) in zip(p, p.dropFirst()).dropFirst() { path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a) }
            path.addLine(to: last)
        }
    }
    private func points(_ d: Data, _ size: CGSize) -> [CGPoint] {
        let b = [UInt8](d)
        return stride(from: 0, to: b.count - 1, by: 2).map { CGPoint(x: CGFloat(b[$0]) / 255 * size.width, y: CGFloat(b[$0 + 1]) / 255 * size.height) }
    }
}

/// The three drawn icons (a20.js), on a square of 24.
private struct Mark: Shape {
    enum Kind { case mountain, bars, flag }
    var kind: Kind
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        var path = Path()
        switch kind {
        case .mountain: path.addLines([p(1, 19), p(9, 5), p(14, 14), p(17, 9), p(23, 19)]); path.closeSubpath(); path.addLines([p(6, 11), p(9, 13), p(12, 11)])
        case .bars: path.addLines([p(8, 5), p(8, 19)]); path.addLines([p(16, 5), p(16, 19)])
        case .flag:
            path.addLines([p(5, 21), p(5, 4)]); path.addQuadCurve(to: p(12, 4), control: p(9, 2)); path.addQuadCurve(to: p(20, 4), control: p(15, 6))
            path.addLine(to: p(20, 14)); path.addQuadCurve(to: p(12, 14), control: p(16, 16)); path.addQuadCurve(to: p(5, 14), control: p(8, 12))
        }
        return path.applying(CGAffineTransform(scaleX: r.width / 24, y: r.height / 24))
    }
}

extension Color {
    static let paper = Color(red: 1, green: 0.996, blue: 0.980), ink = Color(red: 0.043, green: 0.047, blue: 0.055)
    /// The app's one accent: in words and signs on paper, and on black and on the land.
    static let deep = Color(red: 0, green: 0.408, blue: 0.345), sea = Color(red: 0.525, green: 0.894, blue: 0.835)
}

/// The app's two fonts. The card has one height, so they grow with the text size only as far as they fit.
extension Font {
    static func manrope(_ size: CGFloat, _ weight: CGFloat) -> Font { made("Manrope", size, weight) }
    static func inter(_ size: CGFloat, _ weight: CGFloat) -> Font { made("Inter", size, weight) }
    private static func made(_ family: String, _ size: CGFloat, _ weight: CGFloat) -> Font {
        let d = UIFontDescriptor(fontAttributes: [.family: family]).addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [NSNumber(value: 0x77676874): NSNumber(value: Double(weight))]])
        return Font(UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(descriptor: d, size: size), maximumPointSize: size * (size > 40 ? 1 : 1.2)))
    }
}
