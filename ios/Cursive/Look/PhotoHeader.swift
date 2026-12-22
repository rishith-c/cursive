import SwiftUI

/// The photo at the top of a page, as picked (A21; recipe in prototypes/gems/TOKENS.md "Photo headers and You"): sharp
/// first, then the cards' own frost (`CardPhoto`), whole before the first line of the title, then paper. The title block
/// ends 12 pt above the photo's edge, and the photo grows with it, so no text size or long name reaches the sharp part.
/// Every colour in it is the photo's. With no photo it is paper.
struct PhotoHeader<Block: View>: View {
    var shot: Shot?
    /// The height drawn on a 393 pt wide screen; the crop keeps its shape on wider ones.
    var height: CGFloat
    /// Without a photo the block starts here, just under Back.
    var bare: CGFloat = 0
    /// Without a photo, the hour's own sky, zenith first (the Sky screen).
    var sky: [SIMD3<Double>] = []
    /// A line of type on the sharp part, in the header's own frame: a veil of paper no stronger than it needs is behind it.
    var line: CGRect?
    @ViewBuilder var block: Block
    @State private var text: CGFloat?
    @State private var width: CGFloat = 393

    private var tall: CGFloat { shot == nil && sky.isEmpty ? bare + (text ?? 0) + HeaderMath.foot
        : max(HeaderMath.height(drawn: height, width: width, text: text ?? 0), (line?.maxY ?? 0) + Spacing.x24 + (text ?? 0) + HeaderMath.foot) }

    var body: some View {
        block
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { text = $0 }
            .padding(.horizontal, Spacing.margin).padding(.bottom, HeaderMath.foot)
            .frame(maxWidth: .infinity, minHeight: tall, alignment: .bottom)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background {
                if shot != nil || !sky.isEmpty { HeaderPhoto(shot: shot, sky: sky, textTop: text.map { HeaderMath.frosted(height: tall, text: $0) }, line: line) }
            }
    }
}

/// The picture alone: the frosted crop, a paper veil under the clock, and its foot dissolving into the page. Pulled down
/// at the top of a scroll view it stretches from its foot, so the frost stays on the title.
struct HeaderPhoto: View {
    var shot: Shot?
    var sky: [SIMD3<Double>] = []
    var textTop: CGFloat?
    var line: CGRect?
    @State private var frost: Frost?
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityReduceTransparency) private var reduce
    var body: some View {
        ZStack {
            Kit.paper
            if let shot { CardPhoto(shot: shot, textTop: textTop).id(Photos.base(shot.file)).transition(.opacity) }
            else if !sky.isEmpty { drawn.transition(.opacity) }
        }
            .animation(still ? nil : .easeOut(duration: 0.25), value: shot?.file)
            .task(id: shot?.file) { frost = await Frost.load(shot)?.glass }
            .overlay {
                GeometryReader { g in
                    if let line { Kit.paper.opacity(OnPhoto.veil(grounds(line, g.size))).mask(HeaderMath.fall(from: line.maxY, length: Spacing.x64, g.size.height)) }
                }
            }
            .overlay {
                VStack(spacing: 0) {
                    LinearGradient(colors: [Kit.paper.opacity(0.87), Kit.paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: HeaderMath.veil)
                    Spacer(minLength: 0)
                    LinearGradient(colors: [Kit.paper.opacity(0), Kit.paper], startPoint: .top, endPoint: .bottom).frame(height: HeaderMath.dissolve)
                }
            }
            .visualEffect { view, g in
                view.scaleEffect(1 + max(0, g.frame(in: .scrollView(axis: .vertical)).minY) / max(1, g.size.height), anchor: .bottom)
            }
            .accessibilityHidden(true)
    }

    /// The darkest and the lightest of what is behind a line.
    private func grounds(_ line: CGRect, _ size: CGSize) -> [Double] {
        if shot != nil { return frost?.extremes(line, in: CGSize(width: size.width, height: min(size.height, max(1, textTop ?? size.height)))) ?? [] }
        let end = max(1, (textTop ?? size.height) - CardFrost.large)
        return sky.isEmpty ? [] : [line.minY, line.maxY].map { Frost.luminance(sky[Int(min(1, max(0, $0 / end)) * Double(sky.count - 1))]) }
    }

    /// The sky as a photo of it would look here: whole at the top, its horizon lifted like the frost under the text.
    private var drawn: some View {
        GeometryReader { g in
            let h = max(1, g.size.height), text = textTop ?? h, end = max(1, text - CardFrost.large)
            let foot = reduce ? Frost.paper : CardFrost.lifted(sky[sky.count - 1])
            LinearGradient(stops: sky.indices.map { .init(color: SkyScreen.colour(sky[$0]), location: end / h * Double($0) / Double(sky.count - 1)) }
                           + [.init(color: SkyScreen.colour(foot), location: text / h)], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The header's measures, in points.
enum HeaderMath {
    /// Sharp photo at the least; full frost above the first line; from the block to the photo's edge.
    static let sharp: CGFloat = 138, lead: CGFloat = 6, foot: CGFloat = 12
    /// The veil under the clock, and the foot's dissolve into paper.
    static let veil: CGFloat = 78, dissolve: CGFloat = 68

    static func height(drawn: CGFloat, width: CGFloat, text: CGFloat) -> CGFloat {
        max(drawn * width / 393, sharp + CardFrost.style(CGSize(width: width, height: drawn)).ramp + lead + text + foot).rounded(.up)
    }
    /// Whole down to `from`, then eased away over `length`.
    static func fall(from: CGFloat, length: CGFloat, _ height: CGFloat) -> LinearGradient {
        let n = 24, h = max(1, height)
        return LinearGradient(stops: (0...n).map { i in let t = Double(i) / Double(n); return .init(color: .black.opacity(1 - CardFrost.smooth(t)), location: (from + length * t) / h) },
                              startPoint: .top, endPoint: .bottom)
    }
    /// Where the frost is whole.
    static func frosted(height: CGFloat, text: CGFloat) -> CGFloat { height - foot - text - lead }
}
