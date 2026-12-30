import SwiftUI

/// Once, right after the account was made or at the next sign-in to an older one: whether a second code shall guard it.
/// Never forced. Later it is a switch in Account and security.
struct ProtectPage: View {
    /// Answered, whichever way.
    var done: () -> Void
    @State private var adding = false
    @State private var asking = false

    var body: some View {
        NavigationStack {
            ScenePage(tall: 560, words: 330) { SkyGround() } signs: { EmptyView() } content: {
                VStack(alignment: .leading, spacing: 0) {
                    SkySign(icon: "key", fill: .blue, size: 56)
                    PageTitle(tr("Protect your account")).accessibilityAddTraits(.isHeader).padding(.top, Spacing.x16)
                    Text(tr("When you sign in, Cursive also asks for a code from your Passwords app.")).kitType(.text).lineHeight(.text).padding(.top, Spacing.x8)
                }
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(Kit.ink)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
            }
            .actionBar {
                KitButton(text: tr("Not now"), style: .quiet, action: done)
            } main: {
                KitButton(text: tr("Turn on"), enabled: !asking) { turnOn() }
            }
            .navigationDestination(isPresented: $adding) { SecondStepPage(done: done) }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("protect")
        .onAppear { AccessibilityNotification.ScreenChanged().post() }
    }
    /// Whoever holds the phone could lock its owner out with it, so the phone asks who they are, as the switch does.
    private func turnOn() {
        Task { asking = true; if await Owner.ask(tr("Turn on two-step sign-in.")) { adding = true }; asking = false }
    }
}

/// Puts that page over the app when it is due. Not a sheet: another one can be open just then (an invitation they signed in
/// for), and this waits under it. It never comes over an outing, nor over one that waits to be saved.
struct OffersProtection: ViewModifier {
    @Environment(Social.self) private var social
    @Environment(Tracker.self) private var tracker
    @State private var due = false
    func body(content: Content) -> some View {
        let up = due && social.signedIn && tracker.live == nil && tracker.unfinished == nil
        ZStack {
            content.accessibilityHidden(up)
            if up { ProtectPage { social.answeredProtect(); due = false }.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.35), value: up)
        // Another account is asked anew: what was due for the one before says nothing about it.
        .task(id: social.me?.id) { due = false; let asks = await social.asksToProtect(); if !Task.isCancelled { due = asks } }
    }
}
