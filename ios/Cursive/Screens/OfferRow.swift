import SwiftUI

/// The three ways to pay: Monthly and Yearly side by side, Lifetime under them across the page, right over the button. The
/// chosen one lies on paper with a check. Choosing another changes only what it lies on, and nothing moves.
struct Offers: View {
    var plans: [Offer.Plan]
    var chosen: Offer.Plan?
    /// On a white page the chosen one lies on the palest blue instead.
    var paper = false
    /// On a small phone they are a size smaller.
    var small = false
    var choose: (Offer.Plan) -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(spacing: Spacing.x12) {
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) { ForEach(plans.filter { $0 != .lifetime }, id: \.self) { row($0) } }
                .fixedSize(horizontal: false, vertical: true)
            if plans.contains(.lifetime) { row(.lifetime) }
        }
    }
    private func row(_ p: Offer.Plan) -> some View {
        OfferRow(plan: p, on: chosen == p, paper: paper, small: small) { if chosen != p { choose(p); Haptics.play(.tick) } }
    }
}

/// A plan and its price, as plainly as it can be said (Astra's design, 2026-12-29). What is charged is the largest number of
/// each (Apple guideline 3.1.2); what Lifetime will cost later stands small under it. Every number is the App Store's own or
/// worked out from it.
struct OfferRow: View {
    /// As they stand on the page: Lifetime last, right over the button, and chosen from the start.
    static let order: [Offer.Plan] = [.monthly, .yearly, .lifetime]
    var plan: Offer.Plan
    var on: Bool
    var paper = false, small = false
    var action: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    private var offer: Offer? { store.offers[plan] }
    private var large: Bool { type.isAccessibilitySize }
    private var star: Bool { plan == .lifetime }
    /// The launch price, while it is one: the percent off, what it becomes, and the day.
    private var sale: (percent: Int, regular: String, day: String)? {
        guard LaunchSale.live.on(store.offers), let s = offer.flatMap(LaunchSale.live.saving), let day = LaunchSale.live.date() else { return nil }
        return (s.percent, s.regular, day.formatted(.dateTime.month(.wide).day()))
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Text(plan.name).font(Kit.font("Manrope", star ? small ? 21 : 23 : 18, 670, star ? .title2 : .body)).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.trailing, Spacing.x32)
                price.frame(minHeight: star ? small ? 60 : 76 : 28, alignment: .leading).padding(.top, star || small ? Spacing.x4 : Spacing.x8)
                if star { note.kitType(.secondary, 550).foregroundStyle(on ? Kit.accent : Kit.muted).lineLimit(large ? 3 : 1).minimumScaleFactor(0.7).frame(minHeight: 20, alignment: .leading).padding(.top, Spacing.x4) }
            }
            .foregroundStyle(star && !on ? Kit.muted : Kit.ink).multilineTextAlignment(.leading)
            .padding(small ? Spacing.x16 : Spacing.x24)
            .frame(maxWidth: .infinity, maxHeight: star ? nil : .infinity, alignment: .topLeading)
            .overlay(alignment: .topTrailing) {
                if on {
                    Image(systemName: "checkmark").font(.system(size: star ? 13 : 11, weight: .bold)).foregroundStyle(Kit.paper)
                        .frame(width: star ? 28 : 22, height: star ? 28 : 22).background(Kit.accent, in: .circle).padding(small ? Spacing.x16 : Spacing.x24)
                }
            }
            .background(ground, in: .rect(cornerRadius: 28, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(on ? Kit.accent : .clear, lineWidth: 2) }
            .contentShape(.rect)
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("plan.\(plan.rawValue)")
    }

    private var ground: Color {
        if paper { on ? Kit.selection : Kit.track } else { on ? Kit.paper : Kit.paper.opacity(0.5) }
    }

    /// The amount and what it is for, on one line where they fit whole: a price is never cut off. Until the prices have come
    /// its place is kept, so nothing moves when they do.
    private var price: some View {
        let size: CGFloat = star ? small ? 52 : 64 : small ? 22 : 24
        return ZStack(alignment: .leading) {
            Text(verbatim: "0").font(Kit.font("Manrope", size, 760, star ? .largeTitle : .title3)).hidden().accessibilityHidden(true)
            if let offer { amount(offer, size) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
    private func amount(_ offer: Offer, _ size: CGFloat) -> some View {
        let amount = Text(star ? offer.display(size) : AttributedString(offer.shown)).font(Kit.font("Manrope", size, 760, star ? .largeTitle : .title3)).tracking(star ? size * -0.06 : -1.2)
        let per = Text(plan.per).font(star ? Kit.inter(20, 470) : Kit.inter(15, 470)).foregroundStyle(star && on ? Kit.ink : Kit.muted)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: star ? Spacing.x8 : Spacing.x4) { amount; per }.fixedSize()
            VStack(alignment: .leading, spacing: 0) { amount; per }.lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    /// What it becomes and when, while it is on sale; after that, what a day of it comes to.
    private var note: Text {
        if let sale { return Text(tr("\(sale.percent)% off")) + Text(verbatim: Self.comma) + Text(tr("\(sale.regular) from \(sale.day)")) }
        return Text(offer?.day.map { tr("\($0) a day over five years") } ?? " ")
    }

    private static var comma: String {
        switch TongueNow.shared.code.prefix(2) { case "ar", "ur": "، "; case "ja": "、"; case "zh": "，"; default: ", " }
    }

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
