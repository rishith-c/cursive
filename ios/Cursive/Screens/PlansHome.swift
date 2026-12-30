import SwiftData
import SwiftUI

/// The Plans tab: the next plan first, the others and what friends ask under it, and then mornings that are still free, each
/// a tap away from being a plan. With nothing planned those are the page.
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
    /// The first place's photo, for a plan a friend sent, and its sky.
    @State private var photo: Shot?
    @State private var trail = TrailModel()
    /// Who comes along, asked from here.
    @State private var inviting: Plan?
    /// Which maps app shows the way to the next one.
    @State private var leading = false
    /// Looking for another place to plan.
    @State private var searching = false
    @State private var results = false
    @State private var place: Finder.Opening?
    @Environment(\.setUp) private var setUp
    @Namespace private var zoom
    /// The free morning being planned, and what stood in the way of one.
    @State private var making: String?
    @State private var problem: (id: String, words: String)?
    /// The way to each free morning for the hour one would leave, as its plan will have it.
    @State private var ways: [String: Legs] = [:]

    /// What the page opens on: the next plan, or with none what a friend asks.
    private var first: Plan? { plans.first ?? social.invitations.first?.details }
    private var bare: Bool { plans.isEmpty && social.invitations.isEmpty }

    var body: some View {
        NavigationStack {
            ScenePage(tall: 512) { SkyGround() } signs: {
                PageTitle(tr("Plans")).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                // With nothing planned it stands on the page in words.
                if !bare || guest { RoundSign("ticket", tr("Enter invite code")) { joining = true } }
                if !guest { RoundSign("plus", tr("New plan")) { withAnimation(fade) { searching = true } } }
            } content: {
                VStack(alignment: .leading, spacing: 0) { list }
                    .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
            }
            .floatingBar { if guest { free } else { TabBar(tab: $tab) } }
            .accessibilityHidden(searching)
            .overlay {
                if searching {
                    SearchPage(finder: finder, picture: nil, zoom: zoom, open: { place = .init(gem: $0) }, results: { results = true }, workout: { setUp() }) { withAnimation(fade) { searching = false } }.transition(.opacity)
                }
            }
            .navigationDestination(isPresented: $results) { AskResults(finder: finder) }
            .navigationDestination(item: $place) { it in PlaceView(gem: it.gem, sky: it.sky, aim: it.aim, finder: finder).navigationTransition(.zoom(sourceID: it.gem.id, in: zoom)) }
            .navigationDestination(item: $inviting) { WhosIn(plan: $0) }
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
            .task(id: first?.id) { trail = TrailModel(); if let p = first { await trail.load(p.gem.coordinate) } }
            .task { if !guest { await finder.mornings.begin() } }
            .task(id: mornings.map(\.m.id)) { await measure() }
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

    private var fade: Animation { still ? .linear(duration: 0.08) : .easeOut(duration: 0.15) }

    // MARK: The page

    @ViewBuilder private var list: some View {
        ForEach(social.calledOff) { news($0, $0.words) }
        ForEach(social.moved) { news($0, "\($0.place)\n\($0.time)") }
        if let next = plans.first { lead(next) }
        // Never more than one plan over what waits for an answer.
        ForEach(plans.dropFirst().prefix(1)) { row($0) }
        ForEach(social.invitations) { plan in
            let leads = plans.isEmpty && plan.id == first?.id
            if !leads { Hairline() }
            Invitation(plan: plan, shot: leads ? photo : nil, leads: leads) { open = plan.details }.padding(.top, leads ? 0 : Spacing.x16).padding(.bottom, Spacing.x16)
        }
        ForEach(plans.dropFirst(2)) { row($0) }
        if !guest { still(free: mornings) }
        if bare {
            Hairline().padding(.top, Spacing.x8)
            if !guest { NavigationLink { FriendsPage() } label: { SignRow(icon: "person.2", text: tr("Friends")) }.buttonStyle(Pressed()); Hairline() }
            Button { joining = true } label: { SignRow(icon: "ticket", text: tr("Enter invite code")) }.buttonStyle(Pressed())
        }
        // Whose photos these are, and whose weather.
        Sources(weather: !mornings.isEmpty || sky != nil, photos: ([first?.gem(photo)].compactMap { $0 } + plans.dropFirst().map(\.gem) + mornings.map(\.m.gem))).padding(.top, Spacing.x16)
    }

    // MARK: Mornings that are free

    /// The next mornings nothing is planned for, in their order and each at another place: the good ones of each day, then
    /// other places on those good days, then dry ones without a view to promise. Rain only when there is nothing else.
    static func open(_ r: BestMornings.Ranked, busy: [Date], places: Set<String> = [], zone: TimeZone, now: Date = Clock.now, count: Int) -> [BestMornings.Morning] {
        let cal = Zones.calendar(zone), taken = Set(busy.map { cal.startOfDay(for: $0) })
        var used = places, days: [BestMornings.Morning] = []
        for m in r.each where m.date > now && !taken.contains(cal.startOfDay(for: m.date)) {
            let other = used.contains(m.gem.id) ? r.all.first { cal.isDate($0.date, inSameDayAs: m.date) && !used.contains($0.gem.id) } : nil
            days.append(other ?? m); used.insert((other ?? m).gem.id)
        }
        var out = days.filter { $0.sight != .none }
        for m in r.all where m.date > now && !taken.contains(cal.startOfDay(for: m.date)) && !used.contains(m.gem.id) { out.append(m); used.insert(m.gem.id) }
        let grey = days.filter { $0.sight == .none }.sorted { $0.score > $1.score }
        out += grey.filter { $0.rain != true }
        if out.isEmpty { out = grey }
        return Array(out.prefix(count)).sorted { $0.date < $1.date }
    }
    private var mornings: [(m: BestMornings.Morning, centre: Mornings.Centre)] {
        guard !guest, case .found(let ranked, let centre, _) = finder.mornings.state else { return [] }
        let all = plans + social.invitations.map(\.details)
        return Self.open(ranked, busy: all.map(\.moment), places: Set(all.map(\.placeID)), zone: centre.zone, count: all.isEmpty ? 3 : all.count == 1 ? 2 : 1).map { ($0, centre) }
    }
    @ViewBuilder private func still(free all: [(m: BestMornings.Morning, centre: Mornings.Centre)]) -> some View {
        if !all.isEmpty {
            Whole(bare ? tr("Plan a sunrise") : tr("Free mornings")).kitType(.heading, 700).frame(minHeight: 44).accessibilityAddTraits(.isHeader).padding(.top, bare ? 0 : Spacing.x16)
            ForEach(Array(all.enumerated()), id: \.element.m.id) { i, it in
                if i > 0 { Hairline() }
                morning(it.m, it.centre)
            }
        } else if bare {
            switch finder.mornings.state {
            case .looking:
                // Their room is kept, so nothing jumps when they come.
                VStack(alignment: .leading, spacing: Spacing.x24) {
                    ForEach(0..<3, id: \.self) { _ in
                        HStack(spacing: Spacing.x16) {
                            RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous).fill(Kit.ink.opacity(0.06)).frame(width: 92, height: 104)
                            VStack(alignment: .leading, spacing: Spacing.x12) { ForEach([120.0, 168, 96], id: \.self) { Capsule().fill(Kit.ink.opacity(0.06)).frame(width: $0, height: 12) } }
                        }
                    }
                }
                .padding(.vertical, Spacing.x12).accessibilityElement().accessibilityLabel(tr("Checking the sky…"))
            default:
                Text(tr("No plans yet")).kitType(.title).padding(.bottom, Spacing.x16)
                KitButton(text: tr("Find a place"), style: .clear) { withAnimation(fade) { searching = true } }.padding(.bottom, Spacing.x16)
            }
        }
    }
    private func morning(_ m: BestMornings.Morning, _ centre: Mornings.Centre) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.x8) {
                Button { place = .init(gem: centre.placed(m.gem), aim: centre.aim(m), sky: centre.call(m)) } label: {
                    MorningRow(gem: m.gem, at: m.date, zone: centre.zone, look: m.look, under: leaving(m).map { tr("Leave at \($0)") } ?? m.gem.reach, tall: bare) { EmptyView() }
                }
                .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("freeMorning")
                AddSign(name: tr("Plan it"), busy: making == m.id) { add(m, centre) }.disabled(making != nil)
            }
            if let problem, problem.id == m.id { Text(problem.words).kitType(.secondary).fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x12) }
        }
    }
    /// When to leave for it: by the drive every list says, and as soon as that is known by the one for that very hour.
    private func leaving(_ m: BestMornings.Morning) -> String? {
        let legs = ways[m.id] ?? Roads.shared.way(to: m.gem.id).map { Legs(driveSeconds: $0.seconds, walkSeconds: $0.walk > 80 ? $0.walk / 1.39 : nil) }
        return legs.map { PlanMath.leaving(m.date - PlanMath.lead($0, metres: m.gem.candidate.metres), for: m.date, there: m.gem.zone) }
    }
    private func measure() async {
        guard !mornings.isEmpty, let here = await Here.now() else { return }
        for it in mornings where ways[it.m.id] == nil {
            let legs = await Planner.travel(to: it.centre.placed(it.m.gem), from: here, leaving: Planner.leaving(for: it.m.date, it.m.gem))
            if Task.isCancelled { return }
            if legs.driveSeconds != nil { withAnimation(.easeOut(duration: 0.2)) { ways[it.m.id] = legs } }
        }
    }
    /// One tap makes it a plan: the same way and the same sky its page would have given it.
    private func add(_ m: BestMornings.Morning, _ centre: Mornings.Centre) {
        guard making == nil else { return }
        Haptics.play(.click); making = m.id; problem = nil
        Task {
            defer { making = nil }
            let gem = centre.placed(m.gem)
            guard let here = await Here.now() else { problem = (m.id, tr("Location is off. Turn it on in Settings to plan the drive.")); return }
            switch await Planner.build(gem, wish: Wish(), sky: centre.call(m), from: here, at: m.date) {
            case .plan(var p):
                let hours = await Forecasts.shared.hours(for: [gem], from: Sky.live)[gem.id] ?? []
                p.people = 1; p.chance = SkyMoment.at(m.date, lat: p.lat, lon: p.lon, hours: hours, relief: m.relief).verdict
                do { _ = try await Planner.keep(p, social) } catch { problem = (m.id, (error as? SocialError ?? .server).words); return }
                Haptics.play(.rise)
                withAnimation(still ? nil : .easeInOut(duration: 0.3)) { listed() }
                await alerts.askOnce()
            case .late(let legs): problem = (m.id, PlanMath.lateLine(m.date, next: PlanMath.reachable(now: Clock.now, lead: PlanMath.lead(legs, metres: gem.candidate.metres), lat: gem.candidate.latitude, lon: gem.candidate.longitude, calendar: gem.calendar), legs: legs, now: Clock.now, calendar: gem.calendar))
            case .none: problem = (m.id, tr("The drive time changed while the plan was made. Try again."))
            }
        }
    }

    /// The next plan: when to leave for it, who comes, and with nothing else planned the way there.
    private func lead(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanButton(plan: plan, open: { open = plan }, cancelled: { gone(plan, tell: $0) }) { NextPlan(plan: plan, shot: photo, sky: sky) }
            let shared = social.shared(plan), asks = !guest && (shared.map { [.yes, .maybe].contains($0.answer(of: social.me?.id)) } ?? true)
            HStack(spacing: Spacing.x12) {
                Faces(plan: plan)
                if asks, plan.moment > Clock.now {
                    Button { inviting = plan } label: {
                        HStack(spacing: Spacing.x8) { Image(systemName: "person.badge.plus").font(.system(size: 17, weight: .medium)).accessibilityHidden(true); Text(tr("Invite friends")).kitType(.text, 600) }
                            .foregroundStyle(Kit.accent).frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect)
                    }
                    .buttonStyle(Pressed())
                }
                Spacer(minLength: 0)
                if let shared { ChatSign(plan: shared) }
            }
            .frame(minHeight: 44).padding(.vertical, Spacing.x12)
            if plans.count == 1, social.invitations.isEmpty {
                KitButton(text: tr("Directions"), icon: "arrow.triangle.turn.up.right.diamond", style: .clear) { leading = true }.directions($leading, to: plan.gem(photo), finder).padding(.bottom, Spacing.x8)
            }
        }
    }
    /// The sky of the first plan's hour, as far as the forecast reaches.
    private var sky: PlanSky? { plans.first.flatMap { PlanSky(chance: $0.chance, hour: trail.weather?.hour(at: $0.moment), at: $0.gem.spot) } }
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
                PlanButton(plan: plan, open: { open = plan }, cancelled: { gone(plan, tell: $0) }) {
                    MorningRow(gem: plan.gem, at: plan.moment, zone: plan.clock, under: plan.leave.map { tr("Leave at \(PlanMath.leaving($0, for: plan.moment, there: plan.clock))") } ?? "") {
                        Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                    }
                }
                if let shared = social.shared(plan), social.unread(plan.id) > 0 { ChatSign(plan: shared) }
            }
        }
    }
    private func gone(_ plan: Plan, tell: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) { listed() }
        if tell { telling = plan }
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
    var shot: Shot?
    /// The page opens on it: with its photo, as the next plan has one.
    var leads: Bool
    var open: () -> Void
    @State private var attempt = Try()

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: Spacing.x12) {
                    if leads { NextPlan(plan: plan.details, shot: shot) }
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

/// A small pill with a word: blue for a yes, quiet for the rest. Its words wrap, so a large text size cuts nothing.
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
            .foregroundStyle(filled ? Kit.onAccent : Kit.ink).padding(.horizontal, Spacing.x16).frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 48 : 44)
            .background(filled ? Kit.accent : Kit.track, in: .rect(cornerRadius: Spacing.x24, style: .continuous)).contentShape([.interaction, .accessibility], .rect)
        }
        .buttonStyle(Pressed())
    }
}
