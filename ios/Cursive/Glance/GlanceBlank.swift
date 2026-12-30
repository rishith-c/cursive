import SwiftUI
import WidgetKit

/// A face without facts: two short lines on the ground, and a tap that leads somewhere. The same for every widget, also for
/// somebody who has not paid.
struct GlanceBlank: View {
    var kind: Glances.Kind, why: Glances.Blank, size: Glances.Size
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type

    private var words: (title: String, line: String, blue: Bool) { Glances.blank(kind, why, small: !size.home) }
    private var sign: String { switch kind { case .morning: "sunrise.fill"; case .plan: "calendar"; default: "figure.walk" } }

    var body: some View {
        let said = Glances.blank(kind, why), whole = why == .closed || why == .first ? "\(said.title) \(said.line)" : Glances.said([said.title, said.line])
        if size == .line { Label { Text(verbatim: why == .none ? words.line : words.title) } icon: { Image(systemName: sign) }.accessibilityLabel(whole) }
        else { GeometryReader { g in face(g.size) }.accessibilityElement(children: .ignore).accessibilityLabel(whole) }
    }

    /// The largest letters have room for one word where there is one: "Open".
    private var short: String { why == .closed || why == .first ? tr("Open##an invitation") : words.title }

    @ViewBuilder private func face(_ s: CGSize) -> some View {
        let ink = GlanceInk(look, way), big = type.isAccessibilitySize
        switch size {
        case .disc: disc(ink, s)
        case .bar:
            GlanceSpots {
                Text(verbatim: big ? short : words.title).glanceNumber(big ? 24 : 19, 750).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).put(1, big ? s.height / 2 : 24, room: s.width - 2)
                if !big { Text(verbatim: words.line).glanceText(14, 550).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.7).put(1, 49, room: s.width - 2) }
            }
        default:
            if big { Text(verbatim: short).glanceNumber(size == .small && short == words.title ? 32 : 40, 750).foregroundStyle(ink.ink).lineLimit(3).minimumScaleFactor(0.5).multilineTextAlignment(.center).padding(16).frame(width: s.width, height: s.height) }
            else { home(ink, s) }
        }
    }
    private func home(_ ink: GlanceInk, _ s: CGSize) -> some View {
        // The heading, the second line, and how high they stand over the foot.
        let (large, line, up, under): (CGFloat, CGFloat, CGFloat, CGFloat) = switch size { case .medium: (26, 16, 66, 33); case .large: (34, 18, 82, 43); default: (19, 14, 70, 44) }
        return GlanceSpots {
            Text(verbatim: words.title).glanceNumber(large, 750).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable().put(16, s.height - up, room: s.width - 32)
            // The first line of it stands at its height, whether there is a second or not.
            Text(verbatim: words.line).glanceText(line, 550).foregroundStyle(words.blue ? ink.blue : ink.soft).lineSpacing(2).lineLimit(size == .small ? 2 : 1).minimumScaleFactor(0.75)
                .widgetAccentable(words.blue).put(16, s.height - under - line * 0.61, .topLeading, room: s.width - 32)
        }
    }
    private func disc(_ ink: GlanceInk, _ s: CGSize) -> some View {
        GlanceSpots {
            Image(systemName: sign).glanceSign(23).foregroundStyle(ink.ink).put(s.width / 2, 27, .center)
            Text(tr("Open##an invitation")).glanceText(12, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).put(s.width / 2, 49, .center, room: 54)
        }
    }
}
