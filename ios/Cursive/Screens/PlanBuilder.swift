import CoreLocation
import SwiftUI

/// Plan it: the time with its sky, the way there joined from one sign to the next, where to meet first if you like, and one
/// button. Friends are asked once there is a plan.
struct PlanBuilder: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(Social.self) private var social
    @Environment(SkyAlerts.self) private var alerts
    var gem: Gem
    var sky: SkyCall?
    var wish: Wish
    var finder: Finder
    /// The time, whether the person chose it (else it is the best time, a default), and the drive and forecast the place's
    /// page had.
    var moment: Date
    var chance: SkyCall.Chance?
    var chose = false
    var legs: Legs?
    var hours: [SkyHour] = []
    @State private var meet: String?
    /// Where you are now, in words.
    @State private var address: String?
    @State private var trail = TrailModel()
    @State private var changing = false
    @State private var making = false
    /// The plan being made: let go of when the page is left.
    @State private var work: Task<Void, Never>?
    @State private var plan: Plan?
    @State private var problem: String?
    @State private var now = Clock.now
    /// The drive as last measured here, and whether it has been asked for.
    @State private var measured: Legs?
    @State private var asked = false
    /// The time moved to that the drive has been measured for.
    @State private var timed: Date?
    /// The time this page moved to, once the one it opened with could not be made, or another one was chosen.
    @State private var moved: Date?
    /// The person chose the time moved to in Daylight.
    @State private var picked = false
    /// The person took the next time offered: from then on it is a default.
    @State private var accepted = false

    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    private var known: Legs? { measured ?? legs }
    private var when: Date { moved ?? moment }
    private var lead: TimeInterval { PlanMath.lead(known, metres: gem.candidate.metres) }
    private var next: Date { PlanMath.reachable(now: now, lead: lead, lat: lat, lon: lon, calendar: gem.calendar) }
    private var late: Bool { when < PlanMath.earliest(now: now, lead: lead) }
    /// Where a default goes when it can no longer be made: the best time that still fits the wish.
    private var fitting: Date { PlanMath.fitting(wish, sky: sky, hours: hours, lat: lat, lon: lon, now: now, lead: lead, calendar: gem.calendar) }
    /// The verdict for the hour shown: the sky screen's, or the same judgement at the time moved to.
    private var verdict: SkyCall.Chance? {
        moved == nil ? chance : SkyMoment.at(when, lat: lat, lon: lon, hours: hours, relief: sky.map { $0.relief ?? gem.candidate.ele ?? 0 }).verdict
    }

    var body: some View {
        ScenePage(tall: 348, words: 230) { Melt { Scenery(gem: gem, at: when) } } signs: { BackSign(); Spacer(minLength: 0) } content: {
            VStack(alignment: .leading, spacing: 0) {
                OpenName(name: gem.name).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .topTrailing) { CreditMark(shot: gem.shot).aside(CreditMark.room, y: -Spacing.x48) }
                time.padding(.top, Spacing.x12)
                if late { note(PlanMath.lateLine(when, next: next, legs: known, now: now, calendar: gem.calendar)).accessibilityIdentifier("late") }
                else if moved != nil, !accepted, !picked { note(tr("Moved to the best time you can still get there.")).accessibilityIdentifier("moved") }
                // Today's, without hours: they say nothing about a morning further off.
                let warnings = Trail.soon(when, now: now) ? known?.notices?.compactMap(TrailWarning.init(notice:)) ?? [] : []
                if !warnings.isEmpty { WarningLines(all: warnings).padding(.top, Spacing.x8) }
                if let local = gem.localTime { note(local).accessibilityIdentifier("localTime") }
                Hairline().padding(.top, Spacing.x12).padding(.bottom, Spacing.x24)
                Stops(all: stops).padding(.bottom, Spacing.x24)
                // "Here" is said: the address you are at (audit 22). With no address there is nowhere to name, so no row.
                if let address {
                    Hairline().padding(.bottom, Spacing.x8)
                    SwitchLine(icon: "person.2", text: tr("Meet here first"), on: Binding { meet != nil } set: { on in withAnimation(.easeOut(duration: 0.2)) { meet = on ? address : nil } }).accessibilityHint(address)
                    if meet != nil { Text(address).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).transition(.opacity) }
                }
                if let problem { note(problem) }
                if weather != nil { WeatherMark() }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x16)
        }
        .actionBar { EmptyView() } main: {
            if late, !making { KitButton(text: tr("Change to \(PlanMath.say(next, now: now, calendar: gem.calendar))")) { moved = next; accepted = true; picked = false } }
            else if making { KitWaiting(text: tr("Making the plan")) }
            else { KitButton(text: tr("Make plan")) { Haptics.play(.click); work = Task { await make() } } }
        }
        .navigationDestination(isPresented: $changing) { SkyScreen(gem: gem, sky: sky, at: when, wish: wish) { moved = $0; picked = true; accepted = false } }
        // Made: the ticket, where friends are asked.
        .navigationDestination(item: $plan) { PlanView(plan: $0, finder: finder) }
        .task {
            #if DEBUG
            if ["ticket", "invite"].contains(Dump.screen) { await make() }
            #endif
        }
        .task { if let here = await Here.now(), Here.exact(here) { address = await Here.address(here) } }
        .task { await trail.load(gem.coordinate) }
        .task(id: moved) { await measure() }
        .onDisappear { if plan == nil { work?.cancel() } }
        // The page can stay open while the clock runs, or open before the drive is known.
        .task {
            tick()
            // Also when the place's page had no answer about the drive, as without a connection.
            if known?.driveSeconds == nil, let here = await Here.now() {
                let new = await Planner.travel(to: gem, from: here)
                if known == nil || new.driveSeconds != nil && known?.driveSeconds == nil { measured = new }
            }
            asked = true
            while !Task.isCancelled { tick(); try? await Task.sleep(for: .seconds(2)) }
        }
    }
    /// The drive for the hour you would leave for the new time, as the plan will measure it.
    private func measure() async {
        guard let t = moved else { return }
        if let here = await Here.now() {
            let new = await Planner.travel(to: gem, from: here, leaving: Planner.leaving(for: t, gem))
            if Task.isCancelled { return }
            if new.driveSeconds != nil { measured = new }
        }
        timed = t; tick()
    }
    private func note(_ s: String) -> some View { Text(s).kitType(.secondary, 500).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x8) }

    /// The sky of the hour shown, as far as it is known.
    private var weather: PlanSky? { PlanSky(chance: verdict, hour: trail.weather?.hour(at: when), at: gem.spot) }

    /// The time and its sky; it opens the light of the day, where every other time can be chosen.
    private var time: some View {
        let at = BestMornings.when(when, now: now, zone: gem.zone), sky = weather
        return Button { changing = true } label: {
            HStack(spacing: Spacing.x16) {
                if !type.isAccessibilitySize { SkyDisc(look: sky?.look ?? .clear, size: 60) }
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    Text(at).font(Kit.font("Manrope", 20, 720, .title3)).tracking(-0.8).contentTransition(.numericText()).animation(.easeOut(duration: 0.25), value: at)
                    if let sky { Text([sky.words, sky.degrees].compactMap { $0 }.joined(separator: " · ")).kitType(.secondary).foregroundStyle(Kit.muted) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityHint(tr("Change the day or the time")).accessibilityIdentifier("planTime")
    }

    /// When to leave, to be there, and the light, as the plan will have them.
    private var stops: [Stop] {
        let looking = known == nil && !asked, waits = looking || moved != nil && moved != timed
        let arrive = PlanMath.arrive(known, for: when), drive = known?.driveSeconds, walk = known?.walkMetres.flatMap { $0 > 80 ? $0 : nil }
        var all: [Stop] = []
        if waits || drive != nil, !late {
            all.append(.init(icon: "car", name: tr("Leave"), at: when - lead, said: PlanMath.leaving(when - lead, for: when, there: gem.zone), waits: waits, way: waits ? nil : drive.map { .drive(DrivePage.length($0)) }))
        }
        all.append(.init(icon: "mappin.and.ellipse", name: tr("Arrive"), at: arrive, zone: gem.zone, waits: looking, way: walk.map { .walk(Say.distance($0)) }))
        if let sun = Sun.near(when, lat: lat, lon: lon), sun.at >= arrive { all.append(.init(icon: sun.icon, name: sun.name, at: sun.at, zone: gem.zone, light: true)) }
        else { all.append(.init(icon: "flag", name: tr("Start##a time"), at: when, zone: gem.zone)) }
        return all
    }

    /// A default that can no longer be made moves forward by itself; a time the person chose stays, and the page says so.
    private func tick() {
        let minute = Date(timeIntervalSinceReferenceDate: (Clock.now.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
        if now != minute { now = minute }
        if late, !(picked || chose && moved == nil) || accepted { moved = fitting; accepted = false; picked = false }
    }

    private func make() async {
        making = true; defer { making = false }
        guard let here = await Here.now() else { problem = tr("Location is off. Turn it on in Settings to plan the drive."); return }
        // Twice: the drive measured now can be longer than the one the time was picked with.
        for _ in 0..<2 {
            let out = await build(from: here)
            // The page was left meanwhile: nothing is made behind the person's back.
            if Task.isCancelled { return }
            guard case .plan(var p) = out else { if late { return } else { continue } }
            p.meet = meet; p.people = 1; p.chance = verdict
            #if DEBUG
            // -crew: two friends already in, for the ticket's crew rows.
            if Dump.args.contains("-crew") { p.crew = [Person(id: "a", name: "Maya Lin"), Person(id: "b", name: "Eli Park")]; p.people = 3 }
            #endif
            // Made before for the same place and minute: it stays that plan, with the friends in it.
            let old = PlanStore.kept(for: p).flatMap { social.mayMove($0) ? $0 : nil }
            if let old { p.id = old.id }
            do { try await social.move(p) } catch { problem = (error as? SocialError ?? .server).words; return }
            if old == nil { Planned.add() }
            plan = p
            await alerts.askOnce()
            return
        }
        problem = tr("The drive time changed while the plan was made. Try again.")
    }

    private func build(from here: CLLocation) async -> Planner.Outcome {
        let out = await Planner.build(gem, wish: wish, sky: sky, from: here, at: when)
        if case .late(let l) = out, !Task.isCancelled { measured = l; tick() }
        return out
    }
}
