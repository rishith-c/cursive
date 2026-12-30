import SwiftUI
import WidgetKit

extension Glances {
    /// The sizes of a widget, by what they are: three on the Home Screen, and on the Lock Screen a bar, a disc and one line.
    enum Size: String, CaseIterable, Sendable {
        case small, medium, large, bar, disc, line
        init(_ family: WidgetFamily) {
            self = switch family { case .systemMedium: .medium; case .systemLarge: .large; case .accessoryRectangular: .bar; case .accessoryCircular: .disc; case .accessoryInline: .line; default: .small }
        }
        var home: Bool { [.small, .medium, .large].contains(self) }
    }
}

/// Puts each thing where the design has it: its leading edge, its middle or its end at `x`, and its middle at `y`. In a script
/// that runs from right to left all of it is turned round.
struct GlanceSpots: Layout {
    struct Spot: LayoutValueKey, Equatable { static let defaultValue = Spot(); var x = 0.0, y = 0.0, anchor = UnitPoint.leading, room: CGFloat? }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions(by: .zero) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            let s = view[Spot.self]
            view.place(at: CGPoint(x: bounds.minX + s.x, y: bounds.minY + s.y), anchor: s.anchor, proposal: ProposedViewSize(width: s.room, height: nil))
        }
    }
}
extension View {
    /// `room`: how wide it may get.
    func put(_ x: CGFloat, _ y: CGFloat, _ anchor: UnitPoint = .leading, room: CGFloat? = nil) -> some View { layoutValue(key: GlanceSpots.Spot.self, value: .init(x: x, y: y, anchor: anchor, room: room)) }
}

extension Image {
    /// A sign in a square of this size, as the design measures them: in one colour, never heavy, and the same way round in every
    /// language.
    func glanceSign(_ box: CGFloat) -> some View { symbolRenderingMode(.monochrome).font(.system(size: box * 0.8, weight: .regular)).environment(\.layoutDirection, .leftToRight) }
}

/// A time: the digits large, the half of the day small beside them, a little lower.
struct GlanceClock: View {
    var time: Glances.Time, size: CGFloat, half: CGFloat
    var gap = 5.0
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    var body: some View {
        HStack(alignment: .center, spacing: gap) {
            if time.first { small }
            Text(verbatim: time.digits).glanceNumber(size).foregroundStyle(way == .stand ? GlanceInk(look, way).blue : GlanceInk(look, way).ink).widgetAccentable()
            if !time.first { small }
        }
        .lineLimit(1).fixedSize()
    }
    @ViewBuilder private var small: some View {
        if let words = time.half { Text(verbatim: words).glanceText(half, 700).foregroundStyle(GlanceInk(look, way).ink).offset(y: 0.36 * (size - half)) }
    }
}

/// The first of some words that has room, else nothing. Those that say the same stand together: all of them are also tried a
/// little smaller before the next ones, which say less.
struct GlanceFit<Words: View>: View {
    var names: [[String]]
    @ViewBuilder var words: (String) -> Words
    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(tries.enumerated()), id: \.offset) { _, one in words(one.name).lineLimit(1).fixedSize().environment(\.glanceScale, one.scale) }
            Color.clear.frame(width: 0, height: 0)
        }
    }
    private var tries: [(name: String, scale: CGFloat)] { names.flatMap { same in same.map { ($0, 1) } + same.map { ($0, 0.88) } } }
}

// MARK: The photo

/// A photo of the place, small enough for a widget: iOS keeps every face as a picture.
struct GlancePicture: Equatable, Sendable {
    var image: UIImage
    /// Where its subject is, 0 to 1 from the top.
    var focus = 0.42
    /// How wide for its height, where that is known before the picture itself.
    var shape: CGFloat?
    var aspect: CGFloat { shape ?? (image.size.height > 0 ? image.size.width / image.size.height : 1.5) }
}

/// The photo above the words, or beside them, going over into the ground before they begin. Nothing lies between it and them.
struct GlancePhoto: View {
    enum About: Sendable { case morning, plan }
    var picture: GlancePicture, about: About, size: Glances.Size
    @Environment(\.glanceWay) private var way
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let turned = direction == .rightToLeft
        GeometryReader { g in
            let box = Self.box(g.size, picture, about, size), x = turned ? g.size.width - box.maxX : box.minX
            // Only as light and dark where the ground is glass.
            Image(uiImage: picture.image).resizable().interpolation(.high).widgetAccentedRenderingMode(.desaturated)
                .frame(width: box.width, height: box.height).offset(x: x, y: box.minY)
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading).clipped()
        }
        .mask { fade(turned) }
        // The picture itself is never turned round.
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func fade(_ turned: Bool) -> some View {
        let (a, b, c) = Self.stops(about, size, way == .tinted)
        let side = size == .medium
        let stops: [Gradient.Stop] = side ? [.init(color: .clear, location: a), .init(color: .black.opacity(0.267), location: b), .init(color: .black, location: c)]
            : [.init(color: .black, location: a), .init(color: .black.opacity(0.533), location: b), .init(color: .clear, location: c)]
        return LinearGradient(stops: stops, startPoint: side ? (turned ? .trailing : .leading) : .top, endPoint: side ? (turned ? .leading : .trailing) : .bottom)
    }
    /// Where it is whole, half and gone, from the top; beside words where it is gone, faint and whole, from the side they begin.
    nonisolated static func stops(_ about: About, _ size: Glances.Size, _ glass: Bool) -> (Double, Double, Double) {
        switch (size, about, glass) {
        case (.medium, _, true): (0.54, 0.635, 0.822)
        case (.medium, .morning, _): (0.43, 0.547, 0.74)
        case (.medium, .plan, _): (0.55, 0.655, 0.87)
        case (.large, .morning, true): (0.29, 0.38, 0.44)
        case (.large, .morning, _): (0.325, 0.434, 0.526)
        case (.large, .plan, true): (0.235, 0.318, 0.39)
        case (.large, .plan, _): (0.243, 0.352, 0.405)
        case (_, .morning, true): (0.27, 0.344, 0.42)
        case (_, .morning, _): (0.315, 0.422, 0.55)
        case (_, .plan, true): (0.21, 0.295, 0.385)
        case (_, .plan, _): (0.236, 0.34, 0.405)
        }
    }
    /// Its place on the face, reading from the left. It always reaches the edges and the end of its fade.
    nonisolated static func box(_ s: CGSize, _ picture: GlancePicture, _ about: About, _ size: Glances.Size) -> CGRect {
        let a = max(0.2, picture.aspect)
        if size == .medium {
            // Its middle stands where the fade is over: what matters in a photo is seldom at its edge.
            let w = max(0.91 * s.width, s.height * a), h = w / a, middle = about == .morning ? 0.8 : 0.74
            let x = min(stops(about, size, false).0 * s.width, max(s.width - w, middle * s.width - w / 2))
            return CGRect(x: x, y: min(0, max(s.height - h, 0.415 * s.height - picture.focus * h)), width: w, height: h)
        }
        let end = stops(about, size, false).2 * s.height, w = max(s.width, (about == .morning ? 0.63 : 0.455) * s.height * a), h = w / a
        return CGRect(x: (s.width - w) / 2, y: min(0, max(end - h, (size == .large ? 0.235 : 0.222) * s.height - picture.focus * h)), width: w, height: h)
    }
}
