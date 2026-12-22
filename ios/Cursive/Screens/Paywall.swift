import StoreKit
import SwiftUI
import UserNotifications

/// Screen 32, Cursive Pro. Shown at the second watched place, at the second plan in a week, and from You. The trial, the
/// price and how to cancel are said plainly before anyone pays (Apple guideline 3.1.2), in the App Store's own numbers;
/// the page can be read before they arrive.
struct Paywall: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    var shot: Shot?
    @State private var choice = Store.yearly
    @State private var manage = false
    @State private var privacy = false
    @State private var reminding = false

    var body: some View {
        // With no photo the page starts at the top, the title just under the close button, so the title, the prices and
        // the first facts are in the first view on the smallest phone.
        HeroPage(shot: shot, title: "Cursive Pro", subtitle: subtitle, height: 280, closes: true) {
            VStack(alignment: .leading, spacing: 24) {
                // The prices first, so at rest they end above the bar (audit 3).
                if !store.pro { prices }
                if let problem = store.problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink).accessibilityIdentifier("storeProblem") }
                VStack(alignment: .leading, spacing: 8) {
                    // Only what Pro does today, in the order of docs/brief-v1.md 5B.
                    KitFact(icon: "bell", title: "Sky alerts for all your places", detail: "The evening before, where to go and when to leave. Free is \(FreeTier.watchedPlaces) place.")
                    KitFact(icon: "sun.horizon", title: "Weekend picks", detail: "On Thursday, your three best places and hours. Free is the first.")
                    KitFact(icon: "ticket", title: "Unlimited plans", detail: "Make as many plans as you like. Free is \(FreeTier.plansPerWeek) plan a week.")
                    KitFact(icon: "mountain.2", title: "Every terrain style", detail: "\(styles) for the 3D land. Free has Sage.")
                }
                // Stacked at the accessibility sizes, where "Terms" was cut to "T...".
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: Spacing.x24))) {
                    if store.pro { KitButton(text: "Manage", style: .quiet) { manage = true } } else { KitButton(text: "Restore", style: .quiet) { Task { await store.restore() } } }
                    Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) { Text("Terms").modifier(PillLook(main: false)) }
                    KitButton(text: "Privacy", style: .quiet) { privacy = true }
                }
            }
        }
        .actionBar {
                KitButton(text: store.pro ? "" : "Not now", style: .quiet) { dismiss() }.opacity(store.pro ? 0 : 1)
        } main: {
                if store.pro { KitButton(text: "Done") { dismiss() } }
                else if waiting { KitWaiting(text: store.products.isEmpty ? "Getting the prices" : "Asking the App Store") }
                else { KitButton(text: mainText) { Task { if let p = chosen { await buy(p) } else { await store.load() } } } }
        }
        // An old error (a failed Restore last time) is not this opening's; prices are fetched again if missing.
        .task { store.problem = nil; if store.products.isEmpty { await store.load() } }
        // Said first, since iOS's own question cannot say why.
        .alert("Allow notifications next, so we can remind you \(TrialReminder.daysBefore) days before you are charged.", isPresented: $reminding) {
            Button("Continue") { Task { await store.askToRemind() } }
        }
        .manageSubscriptionsSheet(isPresented: $manage)
        .kitSheet(isPresented: $privacy) { PrivacyNote() }
    }

    /// A trial just started is the moment to ask about its reminder, once: iOS asks only the first time.
    private func buy(_ p: Product) async {
        guard await store.buy(p) else { return }
        reminding = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    private var chosen: Product? { store.products.first { $0.id == choice } }
    /// The trial only once a loaded product offers it, and this account can still take it.
    private var subtitle: String {
        if store.pro { return "On. Thank you." }
        if store.trialAvailable, let trial = chosen?.trial { return "\(trial.prefix(1).uppercased() + trial.dropFirst()) free" }
        return "The mornings worth waking up for"
    }
    /// "Clay, Snow, Night and Blueprint".
    private var styles: String { Skin.allCases.filter { $0.pro && $0 != .navy }.map(\.name).formatted(.list(type: .and)) }
    private var mainText: String {
        guard let p = chosen else { return "Try again" }
        guard store.trialAvailable, let trial = p.trial else { return "Subscribe" }
        return "Start \(trial) free"
    }
    /// The App Store has not answered yet.
    private var waiting: Bool { store.busy || (chosen == nil && store.problem == nil) }

    @ViewBuilder private var prices: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Both as tall as the taller.
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))) {
                ForEach([Store.yearly, Store.monthly], id: \.self) { id in tile(id) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if let p = chosen { Text(terms(p)).kitType(.fine).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func tile(_ id: String) -> some View {
        let p = store.products.first { $0.id == id }
        let on = choice == id
        return Button { choice = id } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(id == Store.yearly ? "Yearly" : "Monthly").font(Kit.inter(15, 600))
                    Spacer()
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 18, weight: .light)).foregroundStyle(on ? Kit.ink : Kit.line)
                }
                // Until the App Store answers the price is left out, its room kept so nothing jumps.
                Text(p?.displayPrice ?? " ").font(Kit.manrope(24, 700)).contentTransition(.numericText())
                Text(p.map { id == Store.yearly ? "\($0.period), about \(($0.price / 12).formatted($0.priceFormatStyle)) a month" : $0.period } ?? (waiting ? " \n " : "No price yet"))
                    .kitType(.fine).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).accessibilityHidden(p == nil && waiting)
            }
            .foregroundStyle(Kit.ink).padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Kit.surface, in: .rect(cornerRadius: Kit.radiusSmall))
            .overlay(RoundedRectangle(cornerRadius: Kit.radiusSmall).strokeBorder(on ? Kit.ink : Kit.line, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(Pressed())
        .sensoryFeedback(.selection, trigger: choice)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func terms(_ p: Product) -> String {
        let renew = "Cursive Pro renews automatically at \(p.perPeriod) until you cancel. Cancel any time in Settings > Apple Account > Subscriptions, at least 24 hours before the end of the current period. Payment is charged to your Apple Account."
        guard store.trialAvailable, let trial = p.trial else { return renew }
        return "Free for \(trial), then \(p.perPeriod). If notifications are on, we remind you \(TrialReminder.daysBefore) days before it ends. If you cancel at least 24 hours before the trial ends, you pay nothing. " + renew
    }
}

/// What Cursive keeps and where, in plain words.
struct PrivacyNote: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Privacy").kitTitle(30).foregroundStyle(Kit.ink)
                Text("Cursive keeps your saved places, plans and trips on this phone. Your location is used on this phone to search Apple Maps, OpenStreetMap and Wikimedia Commons, and is not kept. The one exception: while you have sky alerts on, the place you last opened Cursive is kept on this phone, to within about 100 m, to work out when to leave.")
                    .kitType(.text).foregroundStyle(Kit.muted)
            }
            .padding(Kit.margin).padding(.top, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
    }
}
