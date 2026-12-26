import SwiftUI

/// The places in the app. The bar shows three; Map opens from Discover and belongs to it.
enum Tab: String, CaseIterable {
    case discover = "Discover", map = "Map", plans = "Plans", you = "You"
    static let bar: [Tab] = [.discover, .plans, .you]
}

/// The floating bar (A18 option 3): an icon over each word, a grey pill on the selected one, 8 pt above the safe area.
/// Photos pass behind its frost; page text fades out above it (`fadesUnderBar`).
struct TabBar: View {
    @Binding var tab: Tab
    @Environment(\.accessibilityReduceTransparency) private var reduce
    /// How far the words and icons grow with the text size: up to 1.5 times, all three alike.
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    var body: some View {
        let k = min(1.5, max(1, scale))
        HStack(spacing: 0) {
            ForEach(Tab.bar, id: \.self) { t in
                let on = t == tab || (t == .discover && tab == .map)
                Button { tab = t } label: {
                    VStack(spacing: Spacing.tabGap * k) {
                        TabIcon(tab: t).stroke(style: StrokeStyle(lineWidth: (on ? 2.2 : 1.7) * k, lineCap: .round, lineJoin: .round))
                            .frame(width: 22 * k, height: 22 * k)
                        Text(t.rawValue).font(Font(Kit.uiFont("Inter", 13 * k, on ? 700 : 400))).lineLimit(1).frame(minHeight: 18 * k)
                    }
                    .foregroundStyle(Kit.ink)
                    .frame(maxWidth: .infinity, minHeight: 52).padding(.vertical, k > 1 ? Spacing.x4 : 0)
                    .background { if on { Capsule().fill(Kit.ink.opacity(0.07)) } }
                    .contentShape(.rect)
                }
                .buttonStyle(Pressed())
                // As the system tab bar: a long press shows the word large.
                .accessibilityShowsLargeContentViewer { Text(t.rawValue) }
                .accessibilityLabel(t.rawValue)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(Spacing.tabInset)
        .background(Kit.paper.opacity(reduce ? 1 : 0.86), in: .capsule)
        .background { if !reduce { Capsule().fill(.regularMaterial) } }
        .shadow(color: Kit.ink.opacity(0.08), radius: 8, y: 2)
        .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x8)
        .sensoryFeedback(.selection, trigger: tab)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabBar")
    }
}

/// The three icons as drawn in prototypes/gems/app.js and a18.html, on a 24-unit square.
private struct TabIcon: Shape {
    var tab: Tab
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func line(_ points: (CGFloat, CGFloat)..., close: Bool = false) {
            p.move(to: CGPoint(x: points[0].0, y: points[0].1))
            for q in points.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
            if close { p.closeSubpath() }
        }
        switch tab {
        case .discover, .map:
            p.addEllipse(in: CGRect(x: 2, y: 2, width: 20, height: 20))
            line((16, 8), (13.5, 13.5), (8, 16), (10.5, 10.5), close: true)
        case .plans:
            p.addRoundedRect(in: CGRect(x: 3, y: 5, width: 18, height: 16), cornerSize: CGSize(width: 2, height: 2))
            line((3, 10), (21, 10)); line((8, 3), (8, 7)); line((16, 3), (16, 7))
            line((8, 14), (9, 14)); line((12, 14), (13, 14)); line((8, 17), (9, 17))
        case .you:
            p.addEllipse(in: CGRect(x: 8, y: 3, width: 8, height: 8))
            // The shoulders: the top half of an ellipse 16 by 14.
            p.addPath(Path { $0.addArc(center: .zero, radius: 1, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false); $0.closeSubpath() },
                      transform: CGAffineTransform(translationX: 12, y: 21).scaledBy(x: 8, y: 7))
        }
        return p.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}
