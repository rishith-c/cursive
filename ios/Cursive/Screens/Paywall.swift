import StoreKit
import SwiftUI

/// The prices on their own, under the picture of the place they were opened from. The way in shows the same `Prices` under
/// the person's own morning (`FirstRun`).
struct Paywall: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The place it was opened from; without one, the first screen's mountain, whose land is in the app.
    var shot: Shot?
    /// The way out without paying.
    var leave = tr("Not now")
    /// Whose picture it is, and when to be there.
    var morning: Prices.Morning?
    @State private var land = Mountain(Mountain.first)
    @State private var top = 0.2
    @State private var height = 812.0
    @State private var scrolled = false
    @State private var demo: Demo.Opening?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack(alignment: .top) {
            FirstLand(mountain: shot == nil ? land : nil, photo: shot, minute: 30, turn: 0.22, lift: 1, words: top)
                .animation(still ? nil : .easeOut(duration: 0.4), value: land.land != nil)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }.ignoresSafeArea()
            GeometryReader { g in
                ScrollView {
                    Prices(morning: morning, shot: shot) { dismiss() }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("paywall")).minY } action: { top = max(0.1, Double($0 / max(1, height))) }
                        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x64).padding(.bottom, Spacing.x8)
                        .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .bottom)
                }
                .scrollBounceBehavior(.basedOnSize).scrollEdgeEffectHidden(true, for: .top)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { scrolled = $1 }
                .clearOfTopBar(scrolled)
            }
            HStack {
                if !store.pro { SeeDemo(pill: true) { atOnce { demo = .init(lift: shot == nil && land.land != nil ? 1 : nil, next: tr("See prices")) } } }
                Spacer(minLength: 0)
                NotNow(text: store.pro ? tr("Done") : leave) { dismiss() }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            // Clear of the sheet's top edge and its handle.
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x16)
        }
        // The page is a sheet and starts under the clock: the paper comes up to the words as they stand on it.
        .coordinateSpace(.named("paywall"))
        .background(Kit.paper)
        .demo($demo)
        .task { if shot == nil { await land.load() } }
    }
}

/// The way out of the prices, there from the first frame: a round cross that says where it leads.
struct NotNow: View {
    var text = tr("Not now")
    var action: () -> Void
    var body: some View { RoundSign("xmark", text, action: action).accessibilityIdentifier("notNow") }
}

extension View {
    /// Scrolled, nothing runs under the clock and the 44 pt bar.
    func clearOfTopBar(_ scrolled: Bool) -> some View {
        mask {
            VStack(spacing: 0) {
                Color.black.opacity(scrolled ? 0 : 1).frame(height: 52)
                LinearGradient(colors: [.black.opacity(scrolled ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16)
                Color.black
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

/// A sign on a small round sky.
struct SkySign: View {
    var icon: String, fill: LinearGradient
    var size: CGFloat = 48
    var body: some View {
        Circle().fill(fill).frame(width: size, height: size)
            .overlay { Image(systemName: icon).font(.system(size: size * 0.42, weight: .regular)).foregroundStyle(.white) }
            .accessibilityHidden(true)
    }
}

/// What there is to pay for as three small skies, then the three ways to pay: monthly, yearly, and Lifetime as a pass over
/// the button, chosen from the start. A launch price says what it becomes and when. Nothing is free first: the demo shows what is paid for. Every number is the
/// App Store's own or worked out from it, and what will be charged stands right by the button (Apple guideline 3.1.2).
struct Prices: View {
    /// The morning they would wake up for, once it is known.
    struct Morning { var name: String, when: String?, look: SkyLook?, line: String? }
    var morning: Morning?
    /// The photo behind it, for who took it.
    var shot: Shot?
    /// Paid for, and nothing left to say.
    var paid: () -> Void
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.guest) private var guest
    @State private var choice = Offer.Plan.lifetime
    /// The plan being bought; still set once it is, while what comes next is decided.
    @State private var buying: Offer.Plan?
    @State private var privacy = false
    @State private var leaving = false
    @State private var twice = false

    private var large: Bool { type.isAccessibilitySize }
    /// All of them while the prices load, then those the App Store sells.
    private var plans: [Offer.Plan] { OfferRow.order.filter { store.offers.isEmpty || store.offers[$0] != nil } }
    /// The plan the button is about.
    private var chosen: Offer.Plan { plans.contains(choice) ? choice : plans.first ?? choice }
    private var offer: Offer? { store.offers[chosen] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let morning { wake(morning).padding(.trailing, Spacing.x32).padding(.bottom, Spacing.x24) }
            PageTitle(store.pro ? tr("You’re in.") : tr("Join Cursive")).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("prices")
            // Nobody has to pay to stay in a friend's plan.
            if guest { Text(tr("Your invitation works without paying.")).kitType(.text).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x4) }
            if !store.pro {
                gifts.padding(.top, Spacing.x16)
                VStack(spacing: Spacing.x4) { ForEach(plans, id: \.self) { p in OfferRow(plan: p, on: chosen == p) { if chosen != p { choice = p; Haptics.play(.tick) } } } }.padding(.top, Spacing.x24)
            }
            main.padding(.top, Spacing.x24)
            if !store.pro { foot.padding(.top, Spacing.x12) }
            links
        }
        .buttonStyle(Pressed()).foregroundStyle(Kit.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) { CreditMark(shot: shot).aside(CreditMark.room) }
        // An old error (a failed Restore last time) is not this opening's; prices are fetched again if missing.
        .task { store.problem = nil; await store.freshen() }
        // Restored, paid for elsewhere, or a parent said yes.
        .onChange(of: store.arrived) { if buying == nil { paid() } }
        .kitSheet(isPresented: $privacy) { WordsPage(page: .privacy) }
        .kitSheet(isPresented: $leaving) { NavigationStack { SecurityPage() } }
        // The account is gone, or signed out of: nothing on that page is true any more.
        .onChange(of: social.signedIn) { if !social.signedIn { leaving = false } }
        .kitSheet(isPresented: $twice, onDismiss: paid) { StillRenewing() }
    }

    // MARK: What it is

    private func wake(_ m: Morning) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(m.name).kitType(.heading, 760).lineLimit(large ? 3 : 1).minimumScaleFactor(0.8)
            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
                if let when = m.when { Text(when).kitType(.secondary, 650) }
                if let line = m.line {
                    HStack(spacing: Spacing.x4) {
                        if let look = m.look { Image(systemName: look.icon).font(.system(size: 15, weight: .medium)).accessibilityHidden(true) }
                        Text(line).kitType(.secondary, 500)
                    }
                    .foregroundStyle(Kit.soft)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private static let fern = LinearGradient(colors: [Color(hex: "#315b61"), Color(hex: "#5f8f8b"), Color(hex: "#9eb7a4")], startPoint: UnitPoint(x: 0.38, y: 0), endPoint: UnitPoint(x: 0.62, y: 1))
    private var gifts: some View {
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))) {
            gift(tr("Best mornings"), "sunrise", SkyLook.fog.gradient)
            if !large { Spacer(minLength: Spacing.x4) }
            gift(tr("Plans with friends"), "person.2", SkyLook.clear.gradient)
            if !large { Spacer(minLength: Spacing.x4) }
            gift(tr("Every workout"), "figure.run", Self.fern)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func gift(_ name: String, _ icon: String, _ fill: LinearGradient) -> some View {
        (large ? AnyLayout(HStackLayout(spacing: Spacing.x16)) : AnyLayout(VStackLayout(spacing: Spacing.x8))) {
            SkySign(icon: icon, fill: fill)
            // Never wider than the page: a long name goes on two lines.
            Text(name).kitType(.fine, 600).multilineTextAlignment(large ? .leading : .center).lineLimit(large ? nil : 2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Paying

    /// What is charged and when, as tall for every plan, so choosing one moves nothing.
    private var foot: some View {
        VStack(spacing: Spacing.x4) {
            ZStack(alignment: .top) {
                ForEach(store.offers) { Text($0.terms.first).hidden().accessibilityHidden(true) }
                if let offer { Text(offer.terms.first) }
            }
            .kitType(.secondary, 500)
            // Keeps its place under Lifetime, which has nothing to cancel.
            if let stop = store.offers.compactMap(\.terms.second).first {
                let renews = offer?.terms.second != nil
                Text(stop).kitType(.fine).foregroundStyle(Kit.muted).opacity(renews ? 1 : 0).accessibilityHidden(!renews)
            }
            if let problem = store.problem { Text(problem).kitType(.secondary, 600).accessibilityIdentifier("storeProblem") }
            #if DEBUG
            if store.pretending { Text(verbatim: "Test build. Nothing is charged.").kitType(.fine).foregroundStyle(Kit.muted).accessibilityIdentifier("pretending") }
            #endif
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var main: some View {
        if store.pro, buying == nil { KitButton(text: tr("Done"), action: paid) }
        else if store.busy || (offer == nil && store.problem == nil) { KitWaiting(text: store.offers.isEmpty ? tr("Getting the prices") : buying != nil ? tr("Confirming your purchase") : tr("Looking for your purchase")) }
        else if let offer { KitButton(text: offer.action) { Task { await buy(offer) } } }
        else { KitButton(text: tr("Try again")) { Task { await store.load() } } }
    }

    private func buy(_ offer: Offer) async {
        buying = offer.plan; store.problem = nil
        await store.buy(offer)
        // Bought, `buying` stays set: what comes next is decided here, not by the plan having changed.
        guard store.plan == offer.plan else { buying = nil; return }
        Haptics.play(.rise)
        if store.payingTwice { twice = true } else { paid() }
    }

    private var links: some View {
        (large ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.x24))) {
            if !store.pro { Button { Task { await store.restore() } } label: { link(tr("Restore")) } }
            Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) { link(tr("Terms")) }
            Button { privacy = true } label: { link(tr("Privacy")) }
            // Reachable without paying (Apple guideline 5.1.1).
            if social.signedIn, !store.pro { Button { leaving = true } label: { link(tr("Delete account")) } }
        }
        .frame(maxWidth: .infinity)
    }
    private func link(_ text: String) -> some View {
        Text(text).kitType(.secondary, 550).foregroundStyle(Kit.muted).frame(minWidth: 44, minHeight: 44).contentShape([.interaction, .accessibility], .rect)
    }
}

/// Lifetime was bought while a subscription still renews: only the person can stop that one, and nobody should pay twice.
private struct StillRenewing: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var manage = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkySign(icon: "ticket", fill: SkyLook.fog.gradient, size: 56)
                PageTitle(tr("Lifetime is yours.")).accessibilityAddTraits(.isHeader).padding(.top, Spacing.x16)
                Text(tr("Your Cursive subscription will still renew. Cancel it to avoid another charge. You’ll keep Lifetime.")).kitType(.text).lineHeight(.text).padding(.top, Spacing.x8)
                KitButton(text: tr("Manage subscriptions")) { manage = true }.padding(.top, Spacing.x32)
            }
            .fixedSize(horizontal: false, vertical: true).foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(Kit.margin).padding(.top, Spacing.x16)
        }
        .scrollBounceBehavior(.basedOnSize).presentationDetents([.medium, .large])
        .manageSubscriptionsSheet(isPresented: $manage)
        .onChange(of: manage) { if !manage { Task { await store.refresh(); if !store.payingTwice { dismiss() } } } }
    }
}
