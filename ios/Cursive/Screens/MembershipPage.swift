import StoreKit
import SwiftUI

/// The membership: whose it is and since when, what happens next and when, what can be done about it, and at its foot the way to cancel.
/// Everything Apple decides is asked of Apple, and the page says only what the App Store has confirmed.
struct MembershipPage: View {
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
    @Environment(\.openURL) private var openURL
    @State private var managing = false
    @State private var refunding = false
    @State private var privacy = false
    @State private var terms = false
    @State private var prices = false
    @State private var restored: String?
    private static let billing = URL(string: "https://apps.apple.com/account/billing")!
    private var membership: Membership? {
        #if DEBUG
        staged ?? store.membership
        #else
        store.membership
        #endif
    }

    var body: some View {
        PaperPage(title: membership == nil ? tr("Membership") : "") {
            if let m = membership { mine(m) }
            else if store.pro || !store.checked { Text(tr("Checking membership…")).kitType(.text).foregroundStyle(Kit.muted) }
            else {
                Text(tr("You have no membership.")).kitType(.text)
                KitButton(text: tr("See prices")) { prices = true }.padding(.top, Spacing.x24)
                restore.padding(.top, Spacing.x24)
            }
            HStack(spacing: Spacing.x24) {
                Button { terms = true } label: { word(tr("Terms")) }
                Button { privacy = true } label: { word(tr("Privacy")) }
            }
            .frame(maxWidth: .infinity).padding(.top, Spacing.x16)
        }
        .task { store.problem = nil; await store.refresh() }
        .modifier(AppleSubscriptions(shown: $managing, group: membership?.group))
        // Whatever was done on Apple's page is read again, never assumed.
        .onChange(of: managing) { if !managing { Task { await store.refresh() } } }
        .refundRequestSheet(for: membership?.transaction ?? 0, isPresented: $refunding) { _ in Task { await store.refresh() } }
        .wall($prices)
        .kitSheet(isPresented: $privacy) { WordsPage(page: .privacy) }
        .kitSheet(isPresented: $terms) { WordsPage(page: .terms) }
        #if DEBUG
        // -member plans: on to the other plans.
        .navigationDestination(isPresented: $plans) { ChangePlan() }
        .task { if UserDefaults.standard.string(forKey: "member") == "plans" { try? await Task.sleep(for: .seconds(1)); plans = true } }
        #endif
    }

    @ViewBuilder private func mine(_ m: Membership) -> some View {
        head(m)
        next(m).padding(.top, Spacing.x32)
        // What it needs of them, if anything, stands out.
        if m.renews, m.failing { KitButton(text: tr("Update payment"), icon: "creditcard") { openURL(Self.billing) }.padding(.top, Spacing.x16) }
        else if !m.renews, m.plan != .lifetime { KitButton(text: tr("Keep membership")) { manage(m, stop: false) }.accessibilityIdentifier("keepMembership").padding(.top, Spacing.x16) }
        SignGroup {
            if m.plan != .lifetime { NavigationLink { ChangePlan() } label: { SignLine("arrow.left.arrow.right", tr("Change plan"), tall: 56) }.accessibilityIdentifier("changePlan") }
            if m.renews, !m.failing, m.plan != .lifetime { Link(destination: Self.billing) { SignLine("creditcard", tr("Update payment"), end: .outside, tall: 56) } }
            if m.transaction != nil { Button { refunding = true } label: { SignLine("arrow.uturn.backward", tr("Ask for a refund"), tall: 56) } }
            restore
        }
        .padding(.top, Spacing.x24)
        if m.renews { Button { manage(m, stop: true) } label: { SignLine("minus.circle", m.plan == .lifetime ? tr("Manage subscriptions") : tr("Cancel membership"), under: tr("Opens Apple Subscriptions"), end: .outside, tall: 64) }.accessibilityIdentifier("cancelMembership").padding(.top, Spacing.x24) }
    }

    /// The name of the app in its own hand, and under it who is a member and since when. No card: it is theirs, not a ticket.
    private func head(_ m: Membership) -> some View {
        let day = m.since.formatted(.dateTime.month(.wide).year()), name = social.me?.name, since = name == nil ? tr("Since \(day)") : tr("Member since \(day)")
        return VStack(alignment: .leading, spacing: Spacing.x4) {
            Lettering().frame(maxWidth: 248).padding(.bottom, Spacing.x32)
            Text(name ?? tr("Member")).kitType(.title).lineHeight(.title).fixedSize(horizontal: false, vertical: true)
            Text(since).kitType(.text).foregroundStyle(Kit.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, Spacing.x16)
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Membership")).accessibilityValue([name ?? tr("Member"), since].joined(separator: Tongue.comma)).accessibilityAddTraits([.isHeader, .isStaticText])
    }

    /// The plan, when it goes on and for how much, on one line. Whatever else there is to say is said in a sentence.
    @ViewBuilder private func next(_ m: Membership) -> some View {
        let words = m.lines(), title = Text(words.title).kitType(.text, 700).accessibilityIdentifier("membership")
        if m.plan != .lifetime, m.renews, m.known, !m.failing, m.changesTo == nil, let day = m.until {
            let renews = Text(tr("renews \(day.formatted(date: .long, time: .omitted))")).kitType(.secondary).foregroundStyle(Kit.muted).accessibilityIdentifier("membershipLine")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.x4) {
                    title; Spacer(minLength: 0); Text(verbatim: "·").foregroundStyle(Kit.muted).accessibilityHidden(true); Spacer(minLength: 0); renews
                    if let price = m.price { Spacer(minLength: 0); Text(verbatim: "·").foregroundStyle(Kit.muted).accessibilityHidden(true); Spacer(minLength: 0); Text(price).kitType(.text, 700) }
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: Spacing.x4) { HStack { title; Spacer(minLength: 0); if let price = m.price { Text(price).kitType(.text, 700) } }; renews }
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.x4) { title; Text(words.detail).kitType(.text).lineHeight(.text).accessibilityIdentifier("membershipLine") }.fixedSize(horizontal: false, vertical: true)
        }
    }
    private var restore: some View {
        Button { Task { await again() } } label: { SignLine("clock.arrow.circlepath", tr("Restore purchases"), under: restored, end: .none, tall: 56) }.disabled(store.busy)
    }
    private func word(_ s: String) -> some View { Text(s).kitType(.secondary, 550).foregroundStyle(Kit.muted).frame(minWidth: 44, minHeight: 44) }

    /// Apple's own page, at once and with nothing in between. A test build has no subscription there, and pretends.
    private func manage(_ m: Membership, stop: Bool) {
        #if DEBUG
        if m.transaction == nil { if stop { store.pretendCancel() } else { store.pretendRenew() }; return }
        #endif
        managing = true
    }
    private func again() async {
        restored = nil; store.problem = nil
        await store.restore()
        restored = store.problem ?? (store.pro ? tr("Membership restored.") : tr("No purchase found.")); store.problem = nil
    }

    #if DEBUG
    @State private var plans = false
    /// -member bought, ending, failing, changing, lifetime or both: the page as it is then, to look at.
    private var staged: Membership? {
        guard var m = store.membership, let word = UserDefaults.standard.string(forKey: "member") else { return nil }
        // A cancelling tried by hand on this phone stays out of the picture.
        m.renews = m.plan != .lifetime
        switch word {
        case "now": break
        case "bought": m.transaction = 1
        case "ending": m.renews = false
        case "failing": m.failing = true
        case "changing": m.changesTo = .monthly; m.price = store.offers[.monthly]?.shown ?? "$9.99"
        case "lifetime": m.plan = .lifetime; m.renews = false
        case "both": m.plan = .lifetime
        default: return nil
        }
        return m
    }
    #endif
}

/// Apple's page for the subscriptions of this app, the right one open when its group is known.
struct AppleSubscriptions: ViewModifier {
    @Binding var shown: Bool
    var group: String?
    func body(content: Content) -> some View {
        if let group { content.manageSubscriptionsSheet(isPresented: $shown, subscriptionGroupID: group) } else { content.manageSubscriptionsSheet(isPresented: $shown) }
    }
}

/// Another plan for someone who has one: theirs checked, and what the App Store will do before it is asked to.
private struct ChangePlan: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Offer.Plan?
    private var chosen: Offer.Plan? { choice ?? store.membership?.changesTo ?? store.plan }
    var body: some View {
        PaperPage(title: tr("Change plan")) {
            Offers(plans: OfferRow.order.filter { store.offers[$0] != nil }, chosen: chosen, paper: true) { choice = $0 }
            if let words { Text(words).kitType(.text).lineHeight(.text).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x24).accessibilityIdentifier("changeLine") }
            if let problem = store.problem { Text(problem).kitType(.secondary, 550).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16) }
        }
        .actionBar { EmptyView() } main: {
            if store.busy || store.offers.isEmpty && store.problem == nil { KitWaiting(text: tr("Asking the App Store")) }
            else if let chosen, let offer = store.offers[chosen], chosen != (store.membership?.changesTo ?? store.plan) {
                KitButton(text: change(offer)) { Task { await change(to: offer) } }
            }
            else if store.offers.isEmpty { KitButton(text: tr("Try again")) { Task { await store.load() } } }
            // One that is still to come is not theirs yet: the line above says when it starts.
            else if chosen == store.plan { KitButton(text: tr("Your plan"), enabled: false) {} }
        }
        .task { store.problem = nil; await store.freshen() }
    }

    private var words: String? {
        guard let chosen, let offer = store.offers[chosen], chosen != store.plan else { return nil }
        if let m = store.membership, chosen == m.changesTo { return m.lines().detail }
        guard chosen == .lifetime else { return tr("Apple shows what it costs and when it starts before you confirm.") }
        let today = tr("\(offer.shown) today.")
        guard let m = store.membership, m.renews else { return today }
        return switch m.plan {
        case .monthly: today + " " + tr("Your monthly subscription still renews until you cancel it.")
        case .yearly: today + " " + tr("Your yearly subscription still renews until you cancel it.")
        case .lifetime: today
        }
    }
    private func change(_ offer: Offer) -> String {
        switch offer.plan { case .monthly: tr("Change to Monthly"); case .yearly: tr("Change to Yearly"); case .lifetime: offer.action }
    }
    private func change(to offer: Offer) async {
        store.problem = nil
        await store.buy(offer)
        await store.refresh()
        if store.plan == offer.plan || store.membership?.changesTo == offer.plan { Haptics.play(.rise); dismiss() }
    }
}
