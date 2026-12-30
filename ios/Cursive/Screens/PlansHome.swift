import SwiftData
import SwiftUI

/// The Plans tab: the next plan is the page, under the picture of its place; the others follow, and what friends ask.
struct PlansHome: View {
    var finder: Finder
    @Binding var tab: Tab
    /// A guest has paid.
    var paid: () -> Void = {}
    @Environment(\.guest) private var guest
    @Environment(Store.self) private var store
    @State private var prices = false
    @State private var plans: [Plan] = []
    @Environment(Social.self) private var social
    @Environment(SkyAlerts.self) private var alerts
    @Environment(Tracker.self) private var tracker
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    /// Read, so that "Tomorrow" is said anew when the app comes back on another day.
    @Environment(\.scenePhase) private var phase
    @State private var joining = false
    /// A chat opened from its notification.
    @State private var chat: SharedPlan?
    /// The plan whose ticket is open, and one cancelled from this page, while the others are written to.
    @State private var open: Plan?
    @State private var telling: Plan?
    /// The first place's photo, for a plan a friend sent.
    @State private var photo: Shot?

    /// What the page opens on: the next plan, or with none what a friend asks.
    private var first: Plan? { plans.first ?? social.invitations.first?.details }

    var body: some View {
        NavigationStack {
            ScenePage(tall: 468, words: 299) { picture } signs: {
                PageTitle(tr("Plans")).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                RoundSign("qrcode", tr("Enter invite code")) { joining = true }
            } content: {
                VStack(alignment: .leading, spacing: 0) { list }
                    .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
            }
            .floatingBar { if guest { free } else { TabBar(tab: $tab) } }
            .wall($prices, leave: tr("Back to Plans")) { if store.pro { paid() } }
            // A guest held the app's icon and wants more than plans.
            .onChange(of: QuickAction.asked, initial: true) { if guest, QuickAction.asked != nil { QuickAction.asked = nil; prices = true } }
            .onChange(of: social.plans, initial: true) { listed() }
            // A friend's plan that is off goes from the list, with what waited for it, and its chat closes.
            .onChange(of: social.calledOff, initial: true) { _, off in
                listed(); alerts.tripsChanged()
                if let c = chat, off.contains(where: { $0.id == c.id }) { chat = nil }
            }
            .onAppear { listed() }
            .onChange(of: phase) { if phase == .active { listed() } }
            .task(id: first?.id) {
                photo = nil
                let found = await first?.photo()
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { photo = found } }
            }
            .task(id: social.tapped) {
                if let id = social.tapped {
                    if social.plans.isEmpty { await social.refresh() }
                    if let p = social.plans.first(where: { $0.id == id }), p.answer(of: social.me?.id) != .invited { chat = p }
                    social.tapped = nil
                }
                while !Task.isCancelled { await social.refresh(); listed(); try? await Task.sleep(for: .seconds(20)) }
            }
            .navigationDestination(item: $chat) { ChatPage(plan: $0) }
            // As the list has it now: the host can move it while it is open.
            .navigationDestination(item: $open) { p in PlanView(plan: plans.first { $0.id == p.id } ?? p, finder: finder) { open = nil; listed() } }
            .kitSheet(isPresented: $joining) { JoinSheet() }
            .sheet(item: $telling) { OffMessage(plan: $0) }
            #if DEBUG
            .task {
                guard let page = Dump.screen else { return }
                try? await Task.sleep(for: .seconds(1))
                switch page {
                case "ticket", "route", "people", "bring", "invite", "cancel": open = plans.first
                case "chat": chat = plans.first.flatMap(social.shared)
                case "join": joining = true
                default: break
                }
            }
            #endif
        }
    }

    /// The next one first, what has begun below. A guest sees the plans of others only: their own, from a membership that
    /// has ended, wait for the next one.
    private func listed() {
        let all = social.listed().filter { !guest || !social.mayMove($0) }
        // One of your own that was gone on is done; a shared one keeps its chat.
        plans = all.filter { $0.moment > Clock.now } + all.filter { $0.moment <= Clock.now && (social.isShared($0) || !tracker.finished($0)) }
    }

    private var picture: some View {
        ZStack {
            SkyGround()
            if let first { Melt(titled: true) { Scenery(gem: first.gem(photo), at: first.moment) }.id(first.id).transition(.opacity) }
        }
        .animation(still ? nil : .easeInOut(duration: 0.35), value: first?.id)
    }

    // MARK: The page

    @ViewBuilder private var list: some View {
        ForEach(social.calledOff) { news($0, $0.words) }
        ForEach(social.moved) { news($0, "\($0.place)\n\($0.time)") }
        if let next = plans.first { lead(next) } else if social.invitations.isEmpty { empty }
        // Never more than one plan over what waits for an answer.
        ForEach(plans.dropFirst().prefix(1)) { row($0) }
        ForEach(social.invitations) { plan in
            let leads = plans.isEmpty && plan.id == first?.id
            if !leads { Hairline().padding(.top, Spacing.x8) }
            Invitation(plan: plan, leads: leads) { open = plan.details }.padding(.vertical, leads ? 0 : Spacing.x16)
        }
        ForEach(plans.dropFirst(2)) { row($0) }
    }

    /// The next plan: its name, when, and when to leave; under it who comes, and how long it is until then.
    private func lead(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            PlanButton(plan: plan, open: { open = plan }, cancelled: { gone(plan, tell: $0) }) {
                VStack(alignment: .leading, spacing: Spacing.x8) {
                    HStack(spacing: Spacing.x12) {
                        OpenName(name: plan.placeName)
                        Spacer(minLength: 0)
                        if !type.isAccessibilitySize { PaperSign("arrow.up.forward") }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.x12) { when(plan); if let leave = plan.leave { Rectangle().fill(Kit.line).frame(width: 1, height: 16); leaving(leave, plan) } }
                        VStack(alignment: .leading, spacing: Spacing.x4) { when(plan); if let leave = plan.leave { leaving(leave, plan) } }
                    }
                }
                .contentShape(.rect)
            }
            .overlay(alignment: .topTrailing) { CreditMark(shot: plan.shot ?? photo).aside(CreditMark.room, y: -Spacing.x48) }
            HStack(spacing: Spacing.x12) {
                Faces(plan: plan)
                TimelineView(.everyMinute) { _ in Text(Self.ahead(plan.moment, calendar: plan.calendar)).kitType(.secondary).foregroundStyle(Kit.muted).accessibilityIdentifier("countdown") }
                Spacer(minLength: 0)
                if let shared = social.shared(plan) { ChatSign(plan: shared) }
            }
            .frame(minHeight: 44)
        }
        .padding(.bottom, Spacing.x16)
    }
    private func when(_ plan: Plan) -> some View {
        let sun = Sun.near(plan.moment, lat: plan.lat, lon: plan.lon)
        return HStack(spacing: Spacing.x8) {
            Image(systemName: sun?.icon ?? "calendar").font(.system(size: 18, weight: .medium)).foregroundStyle(sun == nil ? Kit.ink : Kit.accent).accessibilityHidden(true)
            Text(PlanWords.when(plan)).kitType(.text, 650).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func leaving(_ at: Date, _ plan: Plan) -> some View { Text(tr("Leave at \(PlanMath.leaving(at, for: plan.moment, there: plan.clock))")).kitType(.secondary).foregroundStyle(Kit.soft) }
    /// "in 5 days"; closer than two days the hours and minutes.
    static func ahead(_ moment: Date, now: Date = Clock.now, calendar cal: Calendar = .current) -> String {
        let days = cal.days(from: now, to: moment)
        if days > 1 { return tr("in \(days) days") }
        return Plan.left(to: moment, now: now).map { tr("in \($0)") } ?? tr("started")
    }

    private func row(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            HStack(spacing: Spacing.x8) {
                PlanButton(plan: plan, open: { open = plan }, cancelled: { gone(plan, tell: $0) }) { PlaceLine(gem: plan.gem, at: plan.moment, line: PlanWords.when(plan)).padding(.vertical, Spacing.x8) }
                if let shared = social.shared(plan), social.unread(plan.id) > 0 { ChatSign(plan: shared) }
            }
        }
    }
    private func gone(_ plan: Plan, tell: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) { listed() }
        if tell { telling = plan }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Spacing.x24) {
            OpenName(name: tr("No plans yet"))
            if !guest { KitButton(text: tr("Find a place"), style: .clear) { tab = .home } }
        }
    }

    /// "East Peak on Saturday is off.", or the new time of one that was moved, until it has been read.
    private func news(_ p: FriendPlan, _ words: String) -> some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x8)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            Text(words).kitType(.text, 550).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            WordPill(text: tr("OK")) { withAnimation(.easeInOut(duration: 0.2)) { social.putAway(p) } }
        }
        .padding(.bottom, Spacing.x16)
    }

    /// A guest's foot in place of the tabs: what is free, what is not, and the way to the prices (Astra, 2026-12-28).
    private var free: some View {
        VStack(spacing: 0) {
            // Paid for elsewhere, or a parent said yes, while they stand here: the way on, and no page taken away.
            if store.pro { KitButton(text: tr("Open Cursive"), action: paid) }
            else {
                Text(tr("Plans you’re invited to are free.")).kitType(.text, 550).foregroundStyle(Kit.ink)
                Text(tr("The rest of Cursive is for paid members.")).kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x4)
                KitButton(text: tr("See membership prices"), style: .quiet) { prices = true }.padding(.top, Spacing.x8)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x16).padding(.bottom, Spacing.x12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2).environment(\.quietHeight, 44)
    }
}

/// A plan to tap. A long press on one of your own offers to cancel it, with the question its page asks.
private struct PlanButton<Label: View>: View {
    @Environment(Social.self) private var social
    var plan: Plan
    var open: () -> Void
    /// It is off; true when the others are to be told now.
    var cancelled: (Bool) -> Void
    @ViewBuilder var label: Label
    @State private var asking = false
    @State private var ending = Try()

    var body: some View {
        let mine = social.mayMove(plan) && plan.moment > Clock.now
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Button(action: open) { label }.buttonStyle(Pressed()).disabled(ending.busy)
                .contextMenu(menuItems: { if mine { Button(tr("Cancel plan"), role: .destructive) { asking = true } } },
                             preview: { PlanWords(plan: plan).padding(Spacing.x24).background(Kit.paper) })
                .accessibilityActions { if mine { Button(tr("Cancel plan")) { asking = true } } }
                .modifier(CancelQuestion(plan: plan, asking: $asking, attempt: ending, cancelled: cancelled))
            if ending.busy { Text(tr("Cancelling…")).kitType(.secondary).foregroundStyle(Kit.muted) }
            else if let p = ending.problem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink) }
        }
    }
}

/// What a friend asks: the place, when, and the two answers. A tap on it opens the plan, where there is a maybe too.
private struct Invitation: View {
    @Environment(Social.self) private var social
    @Environment(SkyAlerts.self) private var alerts
    @Environment(\.dynamicTypeSize) private var type
    var plan: SharedPlan
    /// The page opens on it: its place is the picture.
    var leads: Bool
    var open: () -> Void
    @State private var attempt = Try()

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: Spacing.x12) {
                    if leads { OpenName(name: plan.details.placeName) }
                    HStack(spacing: Spacing.x12) {
                        if let host = plan.host { Avatar(host, size: leads ? 40 : 52) }
                        VStack(alignment: .leading, spacing: 0) {
                            if !leads { Text(plan.details.placeName).font(Kit.font("Manrope", 20, 740, .title3)).tracking(-0.8) }
                            Text((plan.host == nil ? tr("A friend invites you") : tr("\(plan.asker(social.friends)) invites you")) + " · " + PlanWords.when(plan.details)).kitType(.secondary).foregroundStyle(Kit.muted)
                        }
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(Pressed()).accessibilityHint(tr("Opens the plan"))
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.x8)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
                WordPill(text: tr("I’m in"), icon: "checkmark", filled: true, wide: true) { say(.yes) }
                WordPill(text: tr("Can’t"), wide: true) { say(.no) }
            }
            if let p = attempt.problem { Text(p).kitType(.secondary) }
        }
        .disabled(attempt.busy)
        .onAppear { social.saw(invitation: plan.id) }
    }
    private func say(_ answer: Member.Answer) { Haptics.play(.click); attempt { try await social.answer(answer, to: plan); if answer != .no { await alerts.askOnce() } } }
}

/// The name a page opens on, over the foot of its picture.
struct OpenName: View {
    var name: String
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let style = type.isAccessibilitySize ? TextStyle.title : .hero
        Text(name).kitType(style).lineHeight(style).minimumScaleFactor(0.7).lineLimit(type.isAccessibilitySize ? 4 : 2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
}

/// A round sign on paper that leads further.
struct PaperSign: View {
    var icon: String
    init(_ icon: String) { self.icon = icon }
    var body: some View {
        Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundStyle(Kit.ink).frame(width: 44, height: 44)
            .background(Circle().fill(Kit.paper.opacity(0.7))).overlay(Circle().strokeBorder(Kit.line)).accessibilityHidden(true)
    }
}

/// A small pill with a word: ink for a yes, quiet for the rest. Its words wrap, so a large text size cuts nothing.
struct WordPill: View {
    var text: String
    var icon: String?
    var filled = false, wide = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x8) {
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true) }
                Text(text).kitType(.text, 600).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(filled ? Kit.paper : Kit.ink).padding(.horizontal, Spacing.x16).frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 48 : 44)
            .background(filled ? Kit.ink : Kit.track, in: .rect(cornerRadius: Spacing.x24, style: .continuous)).contentShape([.interaction, .accessibility], .rect)
        }
        .buttonStyle(Pressed())
    }
}
