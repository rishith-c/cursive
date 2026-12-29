import SwiftData
import SwiftUI

/// The switch for one place's sky, and what stands in its way: notifications off, or a second place without a membership.
/// On the place page with one line about when; in Settings one of a list, named by its place.
struct SkySwitch: View {
    @Environment(SkyAlerts.self) private var alerts
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    var gem: Gem
    var listed = false
    @State private var paywall = false
    /// Shown on at the tap, while iOS asks.
    @State private var turning = false
    /// This page's tap was refused: said once, here, until the page is left.
    @State private var refused = false
    /// Just turned on: "Watching East Peak", for a second.
    @State private var new = false

    var body: some View {
        let on = alerts.isOn(gem.id, pro: store.pro)
        // In a list, once: under the first place watched.
        let off = refused || (on && alerts.refused && (!listed || alerts.watched.first?.id == gem.id))
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding(get: { on || turning }, set: { set($0) })) {
                if listed { Text(gem.name).kitType(.text) } else {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x12) {
                        Image(systemName: on ? "bell.fill" : "bell").font(.system(size: 19, weight: .regular)).contentTransition(.symbolEffect(.replace)).frame(width: 28).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tr("Sky alerts")).kitType(.text, 550)
                            if !off {
                                Text(on && new ? tr("Watching \(gem.name)") : tr("At 7 PM the evening before, if it looks good")).kitType(.fine).foregroundStyle(Kit.muted)
                                    .contentTransition(.opacity).animation(still ? nil : .easeOut(duration: 0.18), value: new)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .toggleStyle(KitSwitch(turning: turning && !on, alignment: type.isAccessibilitySize && !listed ? .top : .center)).foregroundStyle(Kit.ink).frame(minHeight: Spacing.rowHeight)
            .accessibilityIdentifier("skySwitch")
            if off {
                Text(tr("Notifications are off for Cursive, so no message can reach you.")).kitType(.secondary).foregroundStyle(Kit.ink).padding(.top, Spacing.x12)
                    .accessibilityIdentifier("skyRefused")
                KitButton(text: tr("Open Settings"), style: .quiet) { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            }
        }
        // Paying there turns on what was tapped.
        .kitSheet(isPresented: $paywall, onDismiss: { if store.pro { set(true) } }) { Paywall(shot: gem.shot) }
        // Back from Settings with notifications on: the switch does what it was tapped for.
        .onChange(of: phase) { _, now in if now == .active, refused { Task { if await alerts.isAllowed() { set(true) } } } }
    }

    private func set(_ on: Bool) {
        guard on else { alerts.unwatch(gem.id, pro: store.pro); return }
        turning = true
        Task {
            // Long enough to see the knob give, even when iOS has nothing to ask.
            if !still { try? await Task.sleep(for: .milliseconds(130)) }
            let answer = await alerts.watch(gem, pro: store.pro)
            new = answer == .on && !still
            turning = false; refused = answer == .refused
            switch answer {
            // Saved too, so the place and its switch can be found again.
            case .on: let p = context.place(for: gem); if !p.saved { p.saved = true; p.savedAt = .now }
            case .needsPro: paywall = true
            case .refused: break
            }
            if new { try? await Task.sleep(for: .seconds(1.06)); new = false }
        }
    }
}

/// What a tapped message opens: the plan for its place and hour, or the weekend's picks.
struct SkyMessage: View {
    @Environment(SkyAlerts.self) private var alerts
    var alert: SkyAlert
    @State private var finder = Finder()
    /// The cover first lays its page out with no width. Drawn then, the header asks for its photo at three sizes in one
    /// go, and SwiftUI often drops the last: the photo stayed soft. So the page waits for its real width.
    @State private var ready = false
    var body: some View {
        ZStack {
            Kit.paper.ignoresSafeArea().onGeometryChange(for: Bool.self) { $0.size.width > 0 } action: { ready = $0 }
            if ready {
                if alert.weekend { WeekendPage(picks: alert.picks, finder: finder) }
                // A trip message's plan is shown as it is kept: its page says what changed.
                else if let pick = alert.picks.first, TripWatch.plan(of: alert.id) != nil { PlanView(plan: pick.plan, finder: finder) }
                else if let pick = alert.picks.first { SkyPlan(plan: PlanStore.kept(for: pick.plan) ?? pick.plan, finder: finder) }
            }
        }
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

/// The weekend's best places and hours, best first: the best morning is the page, the others follow as rows. Without a
/// membership the first is shown, and how many more there are.
private struct WeekendPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    var picks: [SkyPick]
    var finder: Finder
    @State private var paywall = false
    @State private var opened: Plan?

    var body: some View {
        let mine = FreeTier.picks(picks, pro: store.pro), hidden = picks.count - mine.count
        ScenePage(tall: 468, words: 299) {
            ZStack { SkyGround(); if let first = mine.first { Melt(titled: true) { Scenery(gem: first.plan.gem, at: first.plan.moment) } } }
        } signs: {
            BackSign()
            Text(tr("This weekend")).kitType(.heading).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if let first = mine.first { lead(first) }
                ForEach(mine.dropFirst()) { p in
                    Hairline()
                    Button { opened = p.plan } label: { PlaceLine(gem: p.plan.gem, at: p.plan.moment, line: PlanWords.when(p.plan), icon: Self.icon(p)) }.accessibilityValue(words(p))
                }
                if hidden > 0 {
                    Hairline()
                    Button { paywall = true } label: { SignRow(icon: "lock", text: Self.more(hidden), under: tr("See membership")) }
                } else if let few { Text(few).kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x8) }
                Sources()
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .navigationDestination(item: $opened) { SkyPlan(plan: PlanStore.kept(for: $0) ?? $0, finder: finder) }
        .kitSheet(isPresented: $paywall) { Paywall(shot: picks.first?.plan.shot) }
    }

    private func lead(_ p: SkyPick) -> some View {
        Button { opened = p.plan } label: {
            VStack(alignment: .leading, spacing: Spacing.x8) {
                HStack(spacing: Spacing.x12) {
                    OpenName(name: p.plan.placeName)
                    Spacer(minLength: 0)
                    if !type.isAccessibilitySize { PaperSign("arrow.up.forward") }
                }
                Text(PlanWords.when(p.plan)).kitType(.text, 650)
                HStack(spacing: Spacing.x8) {
                    Image(systemName: Self.icon(p)).font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                    Text(words(p)).kitType(.secondary)
                }
                .foregroundStyle(Kit.soft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).contentShape(.rect)
        }
        .overlay(alignment: .topTrailing) { CreditMark(shot: p.plan.shot).aside(CreditMark.room, y: -Spacing.x48) }
        .padding(.bottom, Spacing.x24)
    }
    private static func icon(_ p: SkyPick) -> String { p.event == .aboveClouds ? "cloud.fog" : "sun.horizon" }
    private static func more(_ n: Int) -> String {
        switch n { case 1: tr("One more this weekend"); case 2: tr("Two more this weekend"); case 3: tr("Three more this weekend"); default: tr("\(n) more this weekend") }
    }

    /// Fewer than three different places: never one twice to fill the page, and a line says so. A Friday told with them is
    /// not one of the weekend's.
    private var few: String? {
        let n = picks.count { !$0.friday }
        return n == 1 ? tr("Just one this weekend") : n == 2 ? tr("Just two this weekend") : nil
    }
    /// What the sky does, and the drive when it is known.
    private func words(_ p: SkyPick) -> String { [p.event == .aboveClouds ? tr("Fog likely below") : tr("Colorful sky possible"), p.plan.driveMinutes.map { tr("\($0) min drive") }].compactMap { $0 }.joined(separator: " · ") }
}
