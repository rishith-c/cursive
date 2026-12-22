import SwiftData
import SwiftUI

/// The switch for one place's sky, and what stands in its way: notifications off, or a second place without Pro. On the
/// place page with its line; on Saved, one of a list, named by its place.
struct SkySwitch: View {
    @Environment(SkyAlerts.self) private var alerts
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    var gem: Gem
    var listed = false
    @State private var paywall = false
    /// Shown on at the tap, while iOS asks.
    @State private var turning = false
    /// This page's tap was refused: said once, here, until the page is left.
    @State private var refused = false

    var body: some View {
        let on = alerts.isOn(gem.id, pro: store.pro)
        VStack(alignment: .leading, spacing: 0) {
            Toggle(listed ? gem.name : "Tell me when the sky is good", isOn: Binding(get: { on || turning }, set: { set($0) }))
                .toggleStyle(KitSwitch()).kitType(.text).foregroundStyle(Kit.ink).frame(minHeight: Spacing.rowHeight)
                .accessibilityIdentifier("skySwitch")
            if !listed { Text("A message the evening before, with when to leave.").kitType(.secondary).foregroundStyle(Kit.muted) }
            // In a list, once: under the first place watched.
            if refused || (on && alerts.refused && (!listed || alerts.watched.first?.id == gem.id)) {
                Text("Notifications are off for Cursive, so no message can reach you.").kitType(.secondary).foregroundStyle(Kit.ink).padding(.top, Spacing.x12)
                    .accessibilityIdentifier("skyRefused")
                KitButton(text: "Open Settings", style: .quiet) { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            }
        }
        // Buying Pro there turns on what was tapped.
        .kitSheet(isPresented: $paywall, onDismiss: { if store.pro { set(true) } }) { Paywall(shot: gem.shot) }
        // Back from Settings with notifications on: the switch does what it was tapped for.
        .onChange(of: phase) { _, now in if now == .active, refused { Task { if await alerts.isAllowed() { set(true) } } } }
    }

    private func set(_ on: Bool) {
        guard on else { alerts.unwatch(gem.id, pro: store.pro); return }
        turning = true
        Task {
            let answer = await alerts.watch(gem, pro: store.pro)
            turning = false; refused = answer == .refused
            switch answer {
            // Saved too, so the place and its switch can be found again.
            case .on: let p = context.place(for: gem); if !p.saved { p.saved = true; p.savedAt = .now }
            case .needsPro: paywall = true
            case .refused: break
            }
        }
    }
}

/// What a tapped message opens: the plan for its place and hour, or the weekend's picks.
struct SkyMessage: View {
    @Environment(SkyAlerts.self) private var alerts
    var alert: SkyAlert
    @State private var finder = Finder()
    var body: some View {
        if alert.weekend { WeekendPage(picks: alert.picks, finder: finder) }
        else if let pick = alert.picks.first { SkyPlan(plan: pick.plan, finder: finder) }
    }
}

/// A message's plan, shown at once and then judged by the newest forecast.
private struct SkyPlan: View {
    @Environment(SkyAlerts.self) private var alerts
    @State var plan: Plan
    var finder: Finder
    var body: some View {
        PlanView(plan: plan, finder: finder).task { plan = await alerts.check(plan); PlanStore.save(plan) }
    }
}

/// The weekend's best places and hours, best first. Free sees the first.
private struct WeekendPage: View {
    @Environment(Store.self) private var store
    var picks: [SkyPick]
    var finder: Finder
    @State private var paywall = false
    var body: some View {
        let mine = FreeTier.picks(picks, pro: store.pro)
        HeroPage(shot: picks.first?.plan.shot, title: "This weekend") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(mine) { p in
                    NavigationLink { SkyPlan(plan: p.plan, finder: finder) } label: {
                        YouRow(p.plan.placeName, detail: "\(p.plan.moment.formatted(.dateTime.weekday(.wide).hour().minute())) · \(p.words)")
                    }
                }
                if mine.count < picks.count {
                    Button { paywall = true } label: { YouRow("\(picks.count - mine.count) more with Pro") }
                }
                // Three different places or fewer: never one twice to fill the list.
                let places = picks.filter { !$0.friday }.count
                if places < 3 {
                    Text("Only \(places == 1 ? "one place has" : "two places have") a good sky this weekend. Watch more places to get up to three.")
                        .kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x16)
                }
            }
            .buttonStyle(Pressed())
        }
        .kitSheet(isPresented: $paywall) { Paywall(shot: picks.first?.plan.shot) }
    }
}
