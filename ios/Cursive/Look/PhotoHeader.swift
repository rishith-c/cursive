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
    @ViewBuilder var block: Block
    @State private var text: CGFloat?
    @State private var width: CGFloat = 393

    private var tall: CGFloat { shot == nil ? bare + (text ?? 0) + HeaderMath.foot : HeaderMath.height(drawn: height, width: width, text: text ?? 0) }

    var body: some View {
        block
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { text = $0 }
            .padding(.horizontal, Spacing.margin).padding(.bottom, HeaderMath.foot)
            .frame(maxWidth: .infinity, minHeight: tall, alignment: .bottom)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background {
                if shot != nil { HeaderPhoto(shot: shot, textTop: text.map { HeaderMath.frosted(height: tall, text: $0) }) }
            }
    }
}

/// The picture alone: the frosted crop, a paper veil under the clock, and its foot dissolving into the page. Pulled down
/// at the top of a scroll view it stretches from its foot, so the frost stays on the title.
struct HeaderPhoto: View {
    var shot: Shot?
    var textTop: CGFloat?
    var body: some View {
        CardPhoto(shot: shot, textTop: textTop)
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
}

/// The header's measures, in points.
enum HeaderMath {
    /// Sharp photo at the least; full frost above the first line; from the block to the photo's edge.
    static let sharp: CGFloat = 84, lead: CGFloat = 6, foot: CGFloat = 12
    /// The veil under the clock, and the foot's dissolve into paper.
    static let veil: CGFloat = 78, dissolve: CGFloat = 68

    static func height(drawn: CGFloat, width: CGFloat, text: CGFloat) -> CGFloat {
        max(drawn * width / 393, sharp + CardFrost.style(CGSize(width: width, height: drawn)).ramp + lead + text + foot).rounded(.up)
    }
    /// Where the frost is whole.
    static func frosted(height: CGFloat, text: CGFloat) -> CGFloat { height - foot - text - lead }
}
