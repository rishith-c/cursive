import SwiftUI

/// A plan and its price. Monthly and Yearly are quiet lines, the chosen one outlined; Lifetime is a pass with a morning on
/// it. What is charged is the largest number of each (Apple guideline 3.1.2); a day's share and what it will cost later
/// stand small under it, and every number is the App Store's own or worked out from it.
struct OfferRow: View {
    /// As they stand on the page: Lifetime last, right over the button, and chosen from the start.
    static let order: [Offer.Plan] = [.monthly, .yearly, .lifetime]
    var plan: Offer.Plan
    var on: Bool
    var action: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var low: CGFloat = 46
    private var offer: Offer? { store.offers[plan] }
    private var large: Bool { type.isAccessibilitySize }
    /// The launch price, while it is one: the percent off, what it becomes, and the day.
    private var sale: (percent: Int, regular: String, day: String)? {
        guard LaunchSale.live.on(store.offers), let s = offer.flatMap(LaunchSale.live.saving), let day = LaunchSale.live.date() else { return nil }
        return (s.percent, s.regular, day.formatted(.dateTime.month(.wide).day()))
    }

    var body: some View {
        Button(action: action) { if plan == .lifetime { pass } else { line } }
            .buttonStyle(Pressed())
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("plan.\(plan.rawValue)")
    }

    private func mark(_ size: CGFloat, rest: Color) -> some View {
        Circle().strokeBorder(on ? Kit.ink : Kit.icon, lineWidth: 1.5).background(Circle().fill(on ? Kit.ink : rest)).frame(width: size, height: size)
            .overlay { if on { Image(systemName: "checkmark").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white) } }
    }

    /// The amount stands out, wherever a language puts it in the sentence.
    private func strong(_ part: String, in words: String, _ font: Font, _ color: Color) -> AttributedString {
        var s = AttributedString(words)
        if let r = s.range(of: part) { s[r].font = font; s[r].foregroundColor = color }
        return s
    }

    // MARK: Monthly, Yearly

    private var line: some View {
        HStack(alignment: large ? .top : .center, spacing: Spacing.x12) {
            mark(22, rest: .clear)
            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
                Text(plan.name).font(Kit.font("Manrope", 18, on ? 750 : 680, .body)).tracking(-0.54)
                if !large { Spacer(minLength: 0) }
                if let offer {
                    VStack(alignment: large ? .leading : .trailing, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.x4) {
                            Text(offer.shown).font(Kit.font("Manrope", on ? 29 : 20, 750, .title3)).tracking(on ? -1.16 : -0.72)
                            Text(plan.per).kitType(.secondary, 500).foregroundStyle(on ? Kit.ink : Kit.muted)
                        }
                        if let day = offer.day { Text(strong(day, in: tr("\(day) a day"), Kit.inter(15, 700), Kit.ink)).kitType(.secondary).foregroundStyle(Kit.muted) }
                    }
                    .layoutPriority(1)
                }
            }
            .lineLimit(large ? 2 : 1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading)
        .padding(.horizontal, Spacing.x16).padding(.vertical, large ? Spacing.x12 : 0)
        // As tall before the prices come as after, so nothing moves when they do.
        .frame(maxWidth: .infinity, minHeight: plan == .yearly ? 72 : 56, alignment: .leading)
        .overlay { if on { RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous).strokeBorder(Kit.ink, lineWidth: 2) } }
        .contentShape(.rect)
    }

    // MARK: Lifetime

    private var pass: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Spacing.x12) {
                (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
                    Text(plan.name).font(Kit.font("Manrope", 24, 750, .title2)).tracking(-1)
                    if let sale { Text(tr("\(sale.percent)% off")).kitType(.fine, 700).padding(.horizontal, Spacing.x8).padding(.vertical, Spacing.x4).background(Kit.paper.opacity(0.8), in: .capsule) }
                }
                Spacer(minLength: 0)
                mark(24, rest: Kit.paper.opacity(0.65))
            }
            .padding(.top, Spacing.x16)
            Group {
                if let offer {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                        if on { Text(offer.display(50)).tracking(-2.7) } else { Text(offer.shown).font(Kit.font("Manrope", 26, 750, .title)).tracking(-1) }
                        Text(plan.per).kitType(.text, 500)
                    }
                    .lineLimit(1).minimumScaleFactor(0.5).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                }
            }
            .frame(minHeight: 60, alignment: .leading)
            Spacer(minLength: Spacing.x12)
            // Side by side where both fit whole, else one under the other: a price is never cut off.
            ViewThatFits(in: .horizontal) {
                if !large { HStack(spacing: Spacing.x8) { share; Spacer(minLength: 0); later } }
                VStack(alignment: .leading, spacing: Spacing.x4) { share; later }
            }
            .foregroundStyle(.white).lineLimit(large ? 3 : 1).minimumScaleFactor(0.75)
            .padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .overlay(alignment: .top) { Tear().stroke(.white.opacity(0.42), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 5])).frame(height: 1) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { low = $0 }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).padding(.horizontal, Spacing.x16)
        .frame(maxWidth: .infinity, minHeight: 164, alignment: .leading)
        // At the largest text the white words under the torn line reach up to the pale hills: the stub is dark all over.
        .background(alignment: .bottom) { if large { Color(hex: "#0d3438").frame(height: low) } }
        .background { Image("Pass").resizable().scaledToFill().opacity(on ? 1 : 0.86).accessibilityHidden(true) }
        .clipShape(PassShape(low: low)).contentShape(.rect)
    }

    @ViewBuilder private var share: some View { if let day = offer?.day { Text(strong(day, in: tr("\(day) a day over five years"), Kit.inter(15, 720), .white)).kitType(.secondary, 550) } }
    @ViewBuilder private var later: some View { if let sale { Text(tr("\(sale.regular) from \(sale.day)")).kitType(.secondary, 550) } }

    /// The whole of it for VoiceOver, in one breath.
    private var spoken: String {
        guard let offer else { return plan.name }
        let words: [String?] = switch plan {
        case .monthly: [tr("Monthly. \(offer.shown) a month. Renews automatically.")]
        case .yearly: [tr("Yearly. \(offer.shown) a year. Renews automatically."), offer.day.map { tr("\($0) a day.") }]
        case .lifetime: [tr("Lifetime. \(offer.shown) once. No renewals."), offer.day.map { tr("\($0) a day over five years.") }, sale.map { tr("\($0.percent) percent off: \($0.regular) from \($0.day).") }]
        }
        return words.compactMap { $0 }.joined(separator: " ")
    }
}

/// A pass has a round bite on either side where it would be torn.
private struct PassShape: Shape {
    var low: CGFloat
    func path(in r: CGRect) -> Path {
        var bites = Path()
        for x in [r.minX, r.maxX] { bites.addEllipse(in: CGRect(x: x - 8, y: r.maxY - low - 8, width: 16, height: 16)) }
        return Path(roundedRect: r, cornerRadius: Kit.radius, style: .continuous).subtracting(bites)
    }
}
private struct Tear: Shape {
    func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
}
