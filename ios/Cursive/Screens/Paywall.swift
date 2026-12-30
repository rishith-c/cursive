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
            let small = g.size.height < 680
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: Spacing.x8)
                    title(g.size.width, small)
                    if !member {
                        words
                        Spacer(minLength: Spacing.x16)
                        Offers(plans: plans, chosen: chosen, small: small || g.size.width < 390) { choice = $0 }
                    }
                    Spacer(minLength: Spacing.x16)
                    main
                    if !member { foot.padding(.top, Spacing.x12) }
                    links.padding(.top, Spacing.x8)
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

    /// "Join" and the word, which rises to the right and leaves the page as the c leaves the icon. One picture, laid out
    /// from left to right in every language and no larger with larger text; it is read aloud as the sentence it is.
    private func title(_ width: CGFloat, _ small: Bool) -> some View {
        let said = store.pro ? tr("You’re in.") : tr("Join Cursive"), (before, after) = member ? (nil, said) : Self.around(said)
        let k = (width - 12) / 390, size: CGFloat = small ? 44 : 54, long = before.map { Self.width($0, size) > 206 * k } ?? false
        let head: CGFloat = before == nil ? 16 : small ? 48 : 56, down: CGFloat = long ? 16 : 0
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: head + down + 94 * k)
                .overlay(alignment: .topLeading) {
                    if let before { Text(before).font(Font(Kit.uiFont("Manrope", long ? size * 0.63 : size, 750))).tracking(long ? -1.4 : size * -0.06).lineLimit(1).minimumScaleFactor(0.5) }
                }
                .overlay {
                    TimelineView(.animation(paused: still || morning)) { t in
                        let now = still || morning ? Daybreak.ends : t.date.timeIntervalSince(began)
                        Lettering(written: Daybreak.pen(now), dot: Daybreak.sun(now), sun: Daybreak.yellow).frame(width: 390 * k).rotationEffect(.degrees(-8))
                    }
                    .position(x: width / 2 + 16 - Kit.margin, y: head + down + 23 * k)
                }
            if let after { Text(after).font(Kit.font("Manrope", member ? 48 : 34, 750, .largeTitle)).tracking(-1.8).lineLimit(2).minimumScaleFactor(0.6).padding(.top, member ? Spacing.x24 : 0).padding(.bottom, Spacing.x8).frame(maxWidth: .infinity, alignment: member ? .center : .leading) }
        }
        .environment(\.layoutDirection, .leftToRight).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore).accessibilityLabel(said).accessibilityAddTraits([.isHeader, .isStaticText]).accessibilityIdentifier("prices")
    }
    /// What stands before and after the name, where a language writes it as a word of its own. Else the name says enough.
    static func around(_ said: String) -> (before: String?, after: String?) {
        if said.hasSuffix(" Cursive") { return (String(said.dropLast(8)), nil) }
        if said.hasPrefix("Cursive ") { return (nil, String(said.dropFirst(8))) }
        return (nil, nil)
    }
    private static func width(_ s: String, _ size: CGFloat) -> CGFloat { (s as NSString).size(withAttributes: [.font: Kit.uiFont("Manrope", size, 750), .kern: size * -0.06]).width }

    private var words: some View {
        // Nobody has to pay to stay in a friend's plan.
        Text(guest ? tr("Your invitation works without paying.") : Self.sentences([tr("Best mornings"), tr("Plans with friends"), tr("Every workout")], TongueNow.shared.code))
            .kitType(.secondary, 500).lineHeight(.secondary).fixedSize(horizontal: false, vertical: true)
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
                .kitType(.secondary, 550)
                // Keeps its place under Lifetime, which has nothing to cancel.
                let stop = store.offers.compactMap(\.terms.second).first, renews = offer?.terms.second != nil
                Text(stop ?? " ").kitType(.fine, 500).foregroundStyle(Kit.pine).opacity(renews ? 1 : 0).accessibilityHidden(!renews)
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
            if !member {
                Button(action: demo) { link(tr("Demo")) }.accessibilityIdentifier("seeDemo"); gap
                Button { Task { await store.restore() } } label: { link(tr("Restore")) }; gap
            }
            Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) { link(tr("Terms")) }; gap
            Button { privacy = true } label: { link(tr("Privacy")) }
            // Reachable without paying (Apple guideline 5.1.1).
            if social.signedIn, !member { gap; Button { leaving = true } label: { link(tr("Delete account")) } }
        }
        .frame(maxWidth: .infinity)
    }
    @ViewBuilder private var gap: some View { if !large { Spacer(minLength: Spacing.x4) } }
    private func link(_ text: String) -> some View {
        Text(text).kitType(.secondary, 550).foregroundStyle(Kit.pine).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 44, minHeight: 44).contentShape([.interaction, .accessibility], .rect)
    }
}

/// The wall's sunrise, moment by moment, as Astra timed it: the pen writes the word, the dot of the i comes up from behind
/// it, and the sky turns from the last minutes of night over a pale yellow to sea glass. Then only the light goes on moving,
/// so slowly that one feels it more than one sees it. Black on it is never under 4.5 to 1.
enum Daybreak {
    /// Astra's seconds, and how much slower they pass here: the hand is there to be seen writing.
    private static let pace = 1.8
    static let ends = 1.6 * pace, yellow = Color(hex: "#FFF1AD")

    private static func curve(_ x: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        UnitCurve.bezier(startControlPoint: .init(x: a, y: b), endControlPoint: .init(x: c, y: d)).value(at: min(1, max(0, x)))
    }
    private static func between(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }

    static func pen(_ now: Double) -> Double {
        let t = now / pace
        return t < 0.1 ? 0 : t < 0.4 ? curve((t - 0.1) / 0.3, 0.45, 0, 0.8, 0.4) / 2 : 0.5 + curve((t - 0.4) / 0.1, 0.2, 0.2, 0.6, 1) / 2
    }
    static func sun(_ now: Double) -> Lettering.Dot? {
        let t = now / pace, half = Lettering.Dot(x: 2772.2, y: 183.45, wide: 140)
        func mixed(_ a: Lettering.Dot, _ b: Lettering.Dot, _ k: Double) -> Lettering.Dot { .init(x: between(a.x, b.x, k), y: between(a.y, b.y, k), wide: between(a.wide, b.wide, k)) }
        if t < 0.5 { return nil }
        return t < 0.84 ? mixed(.init(x: 2754, y: 237, wide: 140), half, curve((t - 0.5) / 0.34, 0.42, 0, 0.7, 0.5)) : mixed(half, .up, curve((t - 0.84) / 0.76, 0.25, 0.27, 0.31, 1))
    }

    private static let night: [Int] = [0x398D88, 0x56ABA5, 0x71BFB4, 0x77CBBF, 0x7ED5C6], sunrise: [Int] = [0x439F9F, 0x74C7B9, 0xDFF4CC, 0x95E4CF, 0x79D7C8]
    private static let day: [Int] = [0x4EB0AF, 0x6BD3C5, 0xACF1DD, 0x86E4D5, 0x86E4D5]
    /// The sky's five colours, red, green and blue, and where each stands, from the top.
    static func sky(_ now: Double) -> [(rgb: SIMD3<Double>, at: Double)] {
        let t = now / pace
        func parts(_ c: Int) -> SIMD3<Double> { .init(Double(c >> 16 & 255), Double(c >> 8 & 255), Double(c & 255)) / 255 }
        let (from, to, k) = t < 0.84 ? (night, sunrise, curve((t - 0.5) / 0.34, 0.42, 0, 0.58, 1)) : (sunrise, day, curve((t - 0.84) / 0.76, 0.42, 0, 0.58, 1))
        // Up and down again in twenty-eight seconds.
        let turn = max(0, now - ends).truncatingRemainder(dividingBy: 28) / 14, tide = curve(turn < 1 ? turn : 2 - turn, 0.42, 0, 0.58, 1)
        return zip(zip(from, to), [0, 0.18, 0.35 + 0.05 * tide, 0.54, 1]).map { c, at in (parts(c.0) + (parts(c.1) - parts(c.0)) * k, at) }
    }

    struct Sky: View {
        var began: Date, still: Bool
        @State private var slow = false
        @Environment(\.scenePhase) private var phase
        var body: some View {
            TimelineView(.animation(minimumInterval: slow ? 1 / 12 : nil, paused: still || phase != .active)) { t in
                LinearGradient(stops: Daybreak.sky(still ? Daybreak.ends : t.date.timeIntervalSince(began)).map { .init(color: Color(red: $0.rgb.x, green: $0.rgb.y, blue: $0.rgb.z), location: $0.at) }, startPoint: .top, endPoint: .bottom)
            }
            .task { try? await Task.sleep(for: .seconds(Daybreak.ends)); slow = true }
            .accessibilityHidden(true)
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
