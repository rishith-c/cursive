import StoreKit
import SwiftUI

extension View {
    /// The wall over the whole screen, for whoever is in the app already. There it has a way out.
    func wall(_ shown: Binding<Bool>, leave: String = tr("Not now"), gone: (() -> Void)? = nil) -> some View {
        fullScreenCover(isPresented: shown, onDismiss: gone) { Paywall(leave: leave) }
    }
}

struct Paywall: View {
    var leave: String
    @Environment(\.dismiss) private var dismiss
    @State private var demo: Demo.Opening?
    var body: some View {
        Wall(leave: leave, demo: { atOnce { demo = .init(next: tr("See prices")) } }, paid: { dismiss() }).demo($demo)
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

/// The wall (Astra's design, 2026-12-29): the whole screen in the icon's own colour, and nothing of the app behind it or on
/// it. It opens just before sunrise. The pen writes "cursive", the dot of its i comes up like the sun, and the page turns
/// to morning with it. Under the word the three ways to pay, Lifetime chosen from the start. Nothing is free first: the demo
/// shows what is paid for. Every number is the App Store's own or worked out from it, and what will be charged stands right
/// by the button (Apple guideline 3.1.2). Everything can be read and tapped from the first moment: nobody waits for the pen.
struct Wall: View {
    /// What the round cross says. On the way in there is none: nothing opens until it is paid for.
    var leave: String?
    var demo: () -> Void
    /// Paid for, and nothing left to say.
    var paid: () -> Void
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.guest) private var guest
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var choice = Offer.Plan.lifetime
    /// The plan being bought; still set once it is, while what comes next is decided.
    @State private var buying: Offer.Plan?
    @State private var privacy = false
    @State private var leaving = false
    @State private var twice = false
    /// When the page opened, and that its sunrise is over.
    @State private var began = Date.now
    @State private var morning = false
    @State private var scrolled = false

    private var large: Bool { type.isAccessibilitySize }
    /// All of them while the prices load, then those the App Store sells.
    private var plans: [Offer.Plan] { OfferRow.order.filter { store.offers.isEmpty || store.offers[$0] != nil } }
    /// The plan the button is about.
    private var chosen: Offer.Plan { plans.contains(choice) ? choice : plans.first ?? choice }
    private var offer: Offer? { store.offers[chosen] }
    private var member: Bool { store.pro && buying == nil }

    var body: some View {
        GeometryReader { g in
            // A small phone has less air, and everything on it is a size smaller.
            let small = g.size.height < 680, air = small && leave == nil ? Spacing.x8 : Spacing.x16
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: Spacing.x8)
                    title(g.size.width, small)
                    if !member {
                        words
                        Spacer(minLength: air)
                        Offers(plans: plans, chosen: chosen, small: small || g.size.width < 390) { choice = $0 }
                    }
                    Spacer(minLength: air)
                    main
                    if !member {
                        foot.padding(.top, Spacing.x12)
                        // A friend's plan needs no membership. From inside the app a code is typed on Plans.
                        if leave == nil { Button { social.code = "" } label: { link(tr("Enter invite code"), lines: 2) }.frame(maxWidth: .infinity) }
                        links.padding(.top, leave == nil ? 0 : Spacing.x8)
                    }
                }
                .buttonStyle(Pressed()).foregroundStyle(Kit.ink)
                .padding(.horizontal, Kit.margin)
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize).scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { scrolled = $1 }
            .clearOfTopBar(scrolled)
        }
        .overlay(alignment: .topTrailing) {
            if let leave { NotNow(text: store.pro ? tr("Done") : leave, action: paid).padding(.horizontal, Kit.margin).padding(.top, Spacing.x4) }
        }
        .background { Daybreak.Sky(began: began, still: still).ignoresSafeArea() }
        .task { try? await Task.sleep(for: .seconds(Daybreak.ends)); morning = true }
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

    /// "Join" and under it the word, level and as wide as the page. Laid out from left to right in every language and no larger
    /// with larger text; it is read aloud as the sentence it is.
    private func title(_ width: CGFloat, _ small: Bool) -> some View {
        let said = store.pro ? tr("You’re in.") : tr("Join Cursive"), (before, after) = member ? (nil, said) : Self.around(said)
        return VStack(alignment: .leading, spacing: Spacing.x16) {
            if let before { word(before) }
            TimelineView(.animation(paused: still || morning)) { t in
                let now = still || morning ? Daybreak.ends : t.date.timeIntervalSince(began)
                Lettering(written: Daybreak.pen(now), up: Daybreak.sun(now))
            }
            .frame(maxWidth: 420).offset(x: -2)
            if let after { word(after) }
        }
        .padding(.bottom, Spacing.x24).fixedSize(horizontal: false, vertical: true)
        .environment(\.layoutDirection, .leftToRight).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore).accessibilityLabel(said).accessibilityAddTraits([.isHeader, .isStaticText]).accessibilityIdentifier("prices")
    }
    private func word(_ s: String) -> some View { Text(s).font(Kit.font("Manrope", 30, 640, .title)).tracking(Tongue.latin ? -1.2 : 0).lineLimit(1).minimumScaleFactor(0.6) }
    /// What stands before and after the name, where a language writes it as a word of its own. Else the name says enough.
    static func around(_ said: String) -> (before: String?, after: String?) {
        if said.hasSuffix(" Cursive") { return (String(said.dropLast(8)), nil) }
        if said.hasPrefix("Cursive ") { return (nil, String(said.dropFirst(8))) }
        return (nil, nil)
    }

    private var words: some View {
        // Nobody has to pay to stay in a friend's plan.
        let said = Text(guest ? tr("Your invitation works without paying.") : Self.sentences([tr("Best mornings"), tr("Plans with friends"), tr("Every workout")], TongueNow.shared.code))
        // On one line where it can be: a hair closer or a little smaller, before the last word falls to a second one.
        return ViewThatFits(in: .horizontal) {
            said.kitType(.secondary, 500).lineLimit(1)
            said.tracking(-0.2).kitType(.secondary, 500).lineLimit(1)
            said.kitType(.fine, 500).lineLimit(1)
            said.kitType(.secondary, 500).lineHeight(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    /// Each a sentence of its own, ended as its script ends one.
    static func sentences(_ all: [String], _ code: String) -> String {
        let (end, gap) = switch code.prefix(2) {
        case "ja", "zh": ("。", "")
        case "hi", "bn", "pa", "or": ("।", " ")
        case "ur": ("۔", " ")
        case "th": ("", "  ")
        default: (".", " ")
        }
        return all.map { $0 + end }.joined(separator: gap)
    }

    // MARK: Paying

    /// What is charged and when, as tall for every plan, so choosing one moves nothing.
    private var foot: some View {
        VStack(spacing: Spacing.x4) {
            if let problem = store.problem { Text(problem).kitType(.secondary, 600).accessibilityIdentifier("storeProblem") }
            if offer != nil || store.problem == nil {
                ZStack(alignment: .top) {
                    // As tall as the longest of them, and before the prices have come as one line.
                    Text(verbatim: " ")
                    ForEach(store.offers) { Text($0.terms.first).hidden().accessibilityHidden(true) }
                    if let offer { Text(offer.terms.first) }
                }
                .tracking(Tongue.latin ? -0.1 : 0).kitType(.secondary, 550)
                // Keeps its place under Lifetime, which has nothing to cancel.
                let stop = store.offers.compactMap(\.terms.second).first, renews = offer?.terms.second != nil
                Text(stop ?? " ").kitType(.fine, 500).foregroundStyle(Kit.muted).opacity(renews ? 1 : 0).accessibilityHidden(!renews)
            }
            #if DEBUG
            if store.pretending { Text(verbatim: "Test build. Nothing is charged.").kitType(.fine).accessibilityIdentifier("pretending") }
            #endif
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var main: some View {
        if member { KitButton(text: tr("Done"), action: paid) }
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
        (large ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))) {
            Button(action: demo) { link(tr("Demo")) }.accessibilityIdentifier("seeDemo"); gap
            Button { Task { await store.restore() } } label: { link(tr("Restore")) }; gap
            Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) { link(tr("Terms")) }; gap
            Button { privacy = true } label: { link(tr("Privacy")) }
            // Reachable without paying (Apple guideline 5.1.1).
            if social.signedIn { gap; Button { leaving = true } label: { link(tr("Delete account")) } }
        }
        .frame(maxWidth: .infinity)
    }
    @ViewBuilder private var gap: some View { if !large { Spacer(minLength: Spacing.x4) } }
    private func link(_ text: String, lines: Int = 1) -> some View {
        Text(text).kitType(.secondary, 550).foregroundStyle(Kit.muted).multilineTextAlignment(.center).lineLimit(lines).minimumScaleFactor(0.7).frame(minWidth: 44, minHeight: 44).contentShape([.interaction, .accessibility], .rect)
    }
}

/// The wall's first moments: the pen writes the word, and the dot of its i comes up behind it like the sun.
enum Daybreak {
    static let ends = 2.4
    private static func eased(_ x: Double) -> Double { UnitCurve.bezier(startControlPoint: .init(x: 0.45, y: 0.05), endControlPoint: .init(x: 0.35, y: 1)).value(at: min(1, max(0, x))) }
    static func pen(_ now: Double) -> Double { eased((now - 0.25) / 1.35) }
    static func sun(_ now: Double) -> Double { eased((now - 1.45) / 0.8) }

    struct Sky: View {
        var began: Date, still: Bool
        var body: some View {
            LinearGradient(stops: [(0, "#3595FF"), (0.22, "#86CBFF"), (0.42, "#CFEBFF"), (0.62, "#F4FAFF"), (0.78, "#FFFFFF")].map { .init(color: Color(hex: $0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom).accessibilityHidden(true)
        }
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
                SkySign(icon: "ticket", fill: .blue, size: 56)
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
