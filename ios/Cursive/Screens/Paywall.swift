import StoreKit
import SwiftUI
import UserNotifications

/// Screen 32, Cursive Pro (A24, the second look, with the first one's explanations). Shown at the second watched place,
/// at the second plan in a week, and from You. It opens on what is sold: the message itself. The price, the trial and how
/// it renews stand by the button (Apple guideline 3.1.2), in the App Store's own numbers; before they arrive the page
/// reads whole without them.
struct Paywall: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    /// Not in this look, which has its own photo; the callers keep giving it while the look is unconfirmed.
    var shot: Shot?
    /// The person's own next morning, from the first run, in place of the example.
    var mine: (title: String, words: String)?
    @State private var choice = Store.yearly
    @State private var manage = false
    @State private var privacy = false
    @State private var reminding = false
    /// The smallest phones: a lower photo.
    @State private var small = false

    var body: some View {
        let large = type.isAccessibilitySize
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if store.pro { Text("On. Thank you.").kitType(.text).foregroundStyle(Kit.ink).padding(.bottom, Spacing.x16) }
                message
                Text("Karthik Sreenivas · Unsplash").kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x8)
                // Only what Pro does today, in the order of docs/brief-v1.md 5B.
                VStack(alignment: .leading, spacing: 0) {
                    perk("Best mornings", "The next 10 days ranked, near you or anywhere you travel.")
                    Hairline()
                    perk("Alerts for every place", "Free watches one place. Pro watches them all.")
                    Hairline()
                    perk("Weekend picks", "Get three ideas every Thursday evening.")
                    Hairline()
                    perk("Unlimited plans", "Make more than one plan a week.")
                    Hairline()
                    perk("The light, everywhere", "Slide through the coming day at every place, and share films without our name.")
                    Hairline()
                    perk("All land styles", "See the terrain in Clay, Snow and more.")
                }
                .padding(.top, Spacing.x16)
                // At the accessibility sizes the foot has room for the button alone.
                if large { VStack(alignment: .leading, spacing: Spacing.x16) { payment; links }.padding(.top, Spacing.x24) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x16)
        }
        .scrollEdgeEffectHidden(true, for: .top)
        .safeAreaInset(edge: .top, spacing: 0) { top }
        .actionBar {
            if !large { payment.padding(.bottom, Spacing.x16) }
        } main: {
            if store.pro { KitButton(text: "Done") { dismiss() } }
            else if waiting { KitWaiting(text: store.products.isEmpty ? "Getting the prices" : "Asking the App Store") }
            else { KitButton(text: mainText) { Task { if let p = chosen { await buy(p) } else { await store.load() } } } }
            if !large { links }
        }
        .background(Kit.paper)
        .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { small = $0 }
        // An old error (a failed Restore last time) is not this opening's; prices are fetched again if missing.
        .task { store.problem = nil; if store.products.isEmpty { await store.load() } }
        // Said first, since iOS's own question cannot say why.
        .alert("Allow notifications next, so we can remind you \(TrialReminder.daysBefore) days before you are charged.", isPresented: $reminding) {
            Button("Continue") { Task { await store.askToRemind() } }
        }
        .manageSubscriptionsSheet(isPresented: $manage)
        .kitSheet(isPresented: $privacy) { PrivacyNote() }
    }

    private var top: some View {
        HStack(spacing: Spacing.x16) {
            Text("Cursive Pro").kitTitle().lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Kit.ink).accessibilityIdentifier("frostCaption").accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Circled(folded: 1)).accessibilityLabel("Close")
        }
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x16)
        // As in HeroPage's bar: the page fades out under it, never cut by a line.
        .background {
            VStack(spacing: 0) {
                Kit.paper
                LinearGradient(colors: [Kit.paper, Kit.paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16)
            }
            .padding(.bottom, -Spacing.x16).ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
    }

    /// The message as it comes, on the sky it is about. At the accessibility sizes it stands under the photo.
    @ViewBuilder private var message: some View {
        let words = VStack(alignment: .leading, spacing: Spacing.x4) {
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())) {
                Text("Cursive").kitType(.secondary, 600)
                if !type.isAccessibilitySize { Spacer() }
                Text("7:00 PM").kitType(.secondary)
            }
            Text(mine?.title ?? "Mount Tam, tomorrow 7:05").kitType(.text, 600)
            Text(mine?.words ?? "Fog below, clear above. Leave by 5:50.").kitType(.text)
        }
        .foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A message, for example: \(mine?.title ?? "Mount Tam, tomorrow 7:05"). \(mine?.words ?? "Fog below, clear above. Leave by 5:50.")")
        let photo = RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous)
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.x16) {
                Photo(shot: SkyPhotos.message).frame(height: 204).clipShape(photo).accessibilityHidden(true)
                words
            }
        } else {
            words.padding(Spacing.x16)
                .background(Kit.paper.opacity(0.7), in: photo).background(.ultraThinMaterial, in: photo)
                .padding(Spacing.x12)
                .frame(minHeight: small ? 156 : 204, alignment: .bottom)
                .background { Photo(shot: SkyPhotos.message).clipShape(photo).accessibilityHidden(true) }
        }
    }

    private func perk(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).kitType(.text, 600).foregroundStyle(Kit.ink)
            Text(detail).kitType(.secondary).foregroundStyle(Kit.muted)
        }
        .fixedSize(horizontal: false, vertical: true).padding(.vertical, Spacing.x8)
    }

    /// The two prices, then how the chosen one is paid; or, without prices, what went wrong.
    @ViewBuilder private var payment: some View {
        if !store.pro {
            VStack(alignment: .leading, spacing: 0) {
                row(Store.yearly, "Yearly")
                row(Store.monthly, "Monthly")
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    if let problem = store.problem { Text(problem).foregroundStyle(Kit.ink).accessibilityIdentifier("storeProblem") }
                    if chosen != nil || store.problem == nil { Text(terms).foregroundStyle(Kit.muted) }
                }
                // Two lines from the start, so nothing moves when the prices come.
                .kitType(.secondary).lineLimit(2...).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x8)
            }
        }
    }

    /// Without a price the row is only its name: never a dash or a made-up number.
    private func row(_ id: String, _ name: String) -> some View {
        let on = choice == id
        return Button { choice = id } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x12) {
                Image(systemName: on ? "circle.inset.filled" : "circle").dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())) {
                    Text(name)
                    if !type.isAccessibilitySize { Spacer() }
                    if let p = store.products.first(where: { $0.id == id }) { Text(p.priceAndPeriod).lineLimit(1).minimumScaleFactor(0.8) }
                }
            }
            .kitType(.text, 550).foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
        .buttonStyle(Pressed())
        .sensoryFeedback(.selection, trigger: choice)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var links: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: Spacing.x24))) {
            if store.pro { Button { manage = true } label: { link("Manage") } } else { Button { Task { await store.restore() } } label: { link("Restore") } }
            Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) { link("Terms") }
            Button { privacy = true } label: { link("Privacy") }
        }
        .buttonStyle(Pressed())
    }
    private func link(_ text: String) -> some View {
        Text(text).kitType(.secondary, 550).foregroundStyle(Kit.ink).frame(minWidth: 44, minHeight: 44).contentShape([.interaction, .accessibility], .rect)
    }

    /// A trial just started is the moment to ask about its reminder, once: iOS asks only the first time.
    private func buy(_ p: Product) async {
        guard await store.buy(p) else { return }
        reminding = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    private var chosen: Product? { store.products.first { $0.id == choice } }
    private var mainText: String {
        guard let p = chosen else { return "Try again" }
        guard store.trialAvailable, let trial = p.trial else { return "Subscribe" }
        return "Start \(trial) free"
    }
    /// The App Store has not answered yet.
    private var waiting: Bool { store.busy || (chosen == nil && store.problem == nil) }

    /// The trial only once a loaded product offers it, and this account can still take it.
    private var terms: String {
        guard let p = chosen else { return "Subscriptions renew automatically. Cancel anytime." }
        let renews = "Renews automatically unless you cancel 24 hours before."
        guard store.trialAvailable, let trial = p.trial else { return "\(p.perPeriod). \(renews)" }
        return "\(trial) free, then \(p.perPeriod). \(renews)"
    }
}

/// What Cursive keeps and where, in plain words.
struct PrivacyNote: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Privacy").kitTitle(30).foregroundStyle(Kit.ink)
                Text("Cursive keeps your outings, routes and saved places on this phone. To find places near you, your location is sent to our places search and to Apple Maps, without your name or an account. While you have sky alerts on, the place you last opened Cursive is kept on this phone, to within about 100 m, to work out when to leave.")
                    .kitType(.text).foregroundStyle(Kit.muted)
                Text("If you use friends, our server keeps your name, username, friends, the plans you share and their messages, so the people in a plan can see them. Your drive, your contacts and your outings are never part of it. If you turn on “Meet here first”, that address is in the plan. Delete your account in Settings and all of it is deleted.")
                    .kitType(.text).foregroundStyle(Kit.muted)
            }
            .padding(Kit.margin).padding(.top, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
    }
}
