import SwiftData
import SwiftUI

/// The switch for one place's sky, and what stands in its way: notifications off, or a second place without Pro. On the
/// place page as large as its name (A27, the third look), and what it says changes in place: what you would get, then
/// that the place is watched, then what happens next. On Saved, one of a list, named by its place.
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
        VStack(alignment: .leading, spacing: 0) {
            let large = type.isAccessibilitySize
            Toggle(isOn: Binding(get: { on || turning }, set: { set($0) })) {
                if listed { Text(gem.name).kitType(.text) }
                // Broken as drawn, where it fits so.
                else if large { Text("Tell me when the sky is good").kitType(.text, 650) }
                else { Text("Tell me when\nthe sky is good").kitTitle().lineHeight(.multiple(factor: 1.12)).accessibilityLabel("Tell me when the sky is good") }
            }
            .toggleStyle(KitSwitch(turning: turning && !on, alignment: large && !listed ? .top : .center)).foregroundStyle(Kit.ink).frame(minHeight: Spacing.rowHeight)
            .accessibilityIdentifier("skySwitch")
            // In a list, once: under the first place watched.
            let off = refused || (on && alerts.refused && (!listed || alerts.watched.first?.id == gem.id))
            if !listed, !off {
                // One room for all three, so nothing under them moves.
                ZStack(alignment: .topLeading) {
                    line("The night before, get a message with the best hour and when to leave.", shown: !on)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) { Image(systemName: "checkmark"); Text("Watching \(gem.name)") }
                        .kitType(.secondary, 600).foregroundStyle(Kit.ink).opacity(on && new ? 1 : 0).accessibilityHidden(!(on && new))
                    line("We’ll watch the forecast here. If it looks good, we’ll tell you at 7 PM the night before.", shown: on && !new)
                }
                .fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x12)
                .animation(still ? nil : .easeOut(duration: 0.18), value: on).animation(still ? nil : .easeOut(duration: 0.18), value: new)
            }
            if off {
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

    private func line(_ text: String, shown: Bool) -> some View {
        Text(text).kitType(.secondary).foregroundStyle(Kit.muted).opacity(shown ? 1 : 0).accessibilityHidden(!shown)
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
                else if let pick = alert.picks.first { SkyPlan(plan: pick.plan, finder: finder) }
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

/// The weekend's best places and hours, best first (A26, the first look): the best morning fills the top, the others
/// stand below. Free sees the first and is told how many more there are.
private struct WeekendPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    var picks: [SkyPick]
    var finder: Finder
    @State private var paywall = false
    @State private var opened: Plan?

    var body: some View {
        GeometryReader { g in page(g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom, wide: g.size.width) }
            .navigationDestination(item: $opened) { SkyPlan(plan: $0, finder: finder) }
            .kitSheet(isPresented: $paywall) { Paywall(shot: picks.first?.plan.shot) }
    }

    private func page(_ height: CGFloat, wide: CGFloat) -> some View {
        let mine = FreeTier.picks(picks, pro: store.pro), hidden = picks.count - mine.count, first = mine.first
        // Taller when it stands alone; the header's height is as drawn on a 393 pt wide screen.
        return HeroPage(shot: first?.plan.shot, title: first?.plan.placeName ?? "This weekend", height: height * (mine.count > 1 ? 0.54 : 0.6) * 393 / max(1, wide),
                 name: "This weekend", under: first.map { AnyView(lines($0, day: .wide, type: .text)) }, open: first.map { p in { opened = p.plan } }) {
            VStack(alignment: .leading, spacing: Spacing.x24) {
                if mine.count == 1 { credit(mine) }
                ForEach(mine.dropFirst()) { p in Button { opened = p.plan } label: { row(p) }.buttonStyle(Pressed()) }
                if hidden > 0 {
                    note(hidden == 1 ? "One more this weekend" : "\(Self.count(hidden)) more this weekend",
                         "Your first pick is free. See the other \(hidden == 1 ? "one" : Self.count(hidden).lowercased()) with Cursive Pro.")
                    Button { paywall = true } label: {
                        HStack(spacing: Spacing.x8) { Text("See Pro options").kitType(.text, 600); Image(systemName: "chevron.right").font(Kit.inter(15, 500)) }
                            .foregroundStyle(Kit.ink).frame(minHeight: 44)
                    }
                    .buttonStyle(Pressed())
                } else if let few { note(few.0, few.1) }
                if mine.count > 1 { credit(mine) }
            }
        }
    }

    private static func count(_ n: Int) -> String { n == 2 ? "Two" : n == 3 ? "Three" : "\(n)" }

    /// Three different places or fewer: never one twice to fill the page, and a line says so. A Friday told with them is
    /// not one of the weekend's.
    private var few: (String, String)? {
        let names = picks.filter { !$0.friday }.map(\.plan.placeName)
        guard (1...2).contains(names.count) else { return nil }
        return (names.count == 1 ? "Just one this weekend" : "Just two this weekend",
                "Only \(names.formatted(.list(type: .and))) \(names.count == 1 ? "looks" : "look") good nearby. Check back Thursday for next weekend.")
    }

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) { Text(title).kitType(.text, 600); Text(text).kitType(.text).lineHeight(.text) }
            .foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x8)
    }

    /// When, what the sky does, and the drive when it is known.
    private func lines(_ p: SkyPick, day: Date.FormatStyle.Symbol.Weekday, type: TextStyle) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(p.plan.moment.formatted(.dateTime.weekday(day).hour().minute())).kitType(type, 600)
            Text(p.words + ".").kitType(type)
            if let m = p.plan.driveMinutes { Text("\(m) min drive").kitType(.secondary).foregroundStyle(type == .text ? Kit.ink : Kit.muted) }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading)
    }

    private func row(_ p: SkyPick) -> some View {
        let large = type.isAccessibilitySize
        return (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            if p.plan.shot != nil {
                Photo(shot: p.plan.shot).frame(maxWidth: large ? .infinity : 120).frame(height: large ? 220 : 136)
                    .clipShape(.rect(cornerRadius: Kit.radiusSmall, style: .continuous)).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(p.plan.placeName).kitType(.text, 650).foregroundStyle(Kit.ink)
                lines(p, day: .abbreviated, type: .secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Who took the photos shown, each a link to its page.
    private func credit(_ shown: [SkyPick]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown.compactMap(\.plan.shot).filter { $0.shortCredit != nil }, id: \.file) { s in
                let words = Text(s.shortCredit!).multilineTextAlignment(.leading).frame(minHeight: 44)
                if let page = s.page { Link(destination: page) { words.contentShape([.interaction, .accessibility], .rect) } } else { words }
            }
        }
        .kitType(.secondary).foregroundStyle(Kit.muted)
    }
}
