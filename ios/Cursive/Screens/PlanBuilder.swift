import CoreLocation
import SwiftUI

/// Screen 13: the time comes from the sky screen (09); here who is coming and where to meet. Main action: Make the plan.
struct PlanBuilder: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    var gem: Gem
    var sky: SkyCall?
    var wish: Wish
    var finder: Finder
    /// The time from the sky screen, whether the person chose it (else it is the best time, a default), and the drive
    /// and forecast that screen had.
    var moment: Date
    var chance: SkyCall.Chance?
    var chose = false
    var legs: Legs?
    var hours: [SkyHour] = []
    @State private var crew: [Person] = []
    @State private var meet: String?
    /// Where you are now, in words.
    @State private var address: String?
    @State private var picking = false
    @State private var paywall = false
    @State private var making = false
    @State private var plan: Plan?
    @State private var problem: String?
    @State private var now = Clock.now
    /// The drive as last measured here.
    @State private var measured: Legs?
    /// The time this page moved to, once the one it opened with could not be made.
    @State private var moved: Date?
    /// The person took the next time offered: from then on it is a default.
    @State private var accepted = false

    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    private var when: Date { moved ?? moment }
    private var lead: TimeInterval { PlanMath.lead(measured ?? legs, metres: gem.candidate.metres) }
    private var next: Date { PlanMath.reachable(now: now, lead: lead, lat: lat, lon: lon) }
    private var late: Bool { when < PlanMath.earliest(now: now, lead: lead) }
    /// Where a default goes when it can no longer be made: the best time that still fits the wish.
    private var fitting: Date { PlanMath.fitting(wish, sky: sky, hours: hours, lat: lat, lon: lon, now: now, lead: lead) }
    /// The verdict for the hour shown: the sky screen's, or the same judgement at the time moved to.
    private var verdict: SkyCall.Chance? {
        moved == nil ? chance : SkyMoment.at(when, lat: lat, lon: lon, hours: hours, relief: sky.map { $0.relief ?? gem.candidate.ele ?? 0 }).verdict
    }

    var body: some View {
        HeroPage(shot: gem.shot, title: gem.name, subtitle: sky != nil ? "Above the clouds" : "Make a plan", height: 300) {
            VStack(alignment: .leading, spacing: Spacing.section) {
                section("When") {
                    // Change goes under the time at the accessibility sizes, so neither breaks by the letter.
                    (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
                        VStack(alignment: .leading, spacing: Spacing.x4) {
                            Text("\(when.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) · \(when.formatted(date: .omitted, time: .shortened))").kitType(.text, 550).foregroundStyle(Kit.ink)
                            Text(chanceLine).kitType(.secondary).foregroundStyle(Kit.muted)
                        }
                        Spacer()
                        KitButton(text: "Change", style: .quiet) { dismiss() }
                    }
                    if late {
                        Text(PlanMath.lateLine(when, next: next, legs: measured ?? legs, now: now)).kitType(.secondary).foregroundStyle(Kit.ink).accessibilityIdentifier("late")
                    } else if moved != nil, !accepted {
                        Text("Moved to the best time you can still get there.").kitType(.secondary).foregroundStyle(Kit.ink).accessibilityIdentifier("moved")
                    }
                }
                section("Who's coming") {
                    HRow {
                        HStack(spacing: Spacing.x16) {
                            Face(text: "You", filled: true)
                            ForEach(crew) { p in Face(text: p.initials, caption: p.name.split(separator: " ").first.map(String.init)).onTapGesture { crew.removeAll { $0 == p } } }
                            Button { picking = true } label: { Face.add }.buttonStyle(Pressed()).accessibilityLabel("Add a friend")
                        }
                    }
                    if let limit = FreeTier.people(pro: store.pro) { Text("Free plans are for \(limit) people, you included.").kitType(.fine).foregroundStyle(Kit.muted) }
                }
                // "Here" is said: the address you are at (audit 22). With no address there is nowhere to name, so no row.
                if let address {
                    Toggle(isOn: Binding(get: { meet != nil }, set: { meet = $0 ? address : nil })) {
                        VStack(alignment: .leading, spacing: Spacing.x4) {
                            Text("Meet here first").kitType(.text).foregroundStyle(Kit.ink)
                            Text(address).kitType(.secondary).foregroundStyle(Kit.muted)
                        }
                    }
                    .toggleStyle(KitSwitch()).frame(minHeight: Spacing.rowHeight)
                }
                if let problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink) }
            }
        }
        .actionBar {
            EmptyView()
        } main: {
            if late, !making { KitButton(text: "Change to \(PlanMath.say(next, now: now))") { moved = next; accepted = true } }
            else if making { KitButton(text: "Make the plan", busy: true) {} }
            else { HoldButton(text: "Make the plan") { Task { await make() } } }
        }
        // Made: the invite is the next screen, with the ticket one tap away (the Luma way).
        .navigationDestination(item: $plan) { WhosIn(plan: $0, finder: finder) }
        .sheet(isPresented: $picking) { ContactPicker { add($0) }.ignoresSafeArea() }
        .kitSheet(isPresented: $paywall) { Paywall(shot: gem.shot) }
        .task {
            #if DEBUG
            // -crew: two friends already in, for the ticket's crew rows.
            if Dump.args.contains("-crew") { crew = [Person(id: "a", name: "Maya Lin"), Person(id: "b", name: "Eli Park")] }
            if ["ticket", "invite"].contains(Dump.screen) { await make() }
            #endif
        }
        .task { if let here = await Here.now() { address = await Here.address(here) } }
        // The page can stay open while the clock runs, or open before the drive is known.
        .task {
            tick()
            if legs == nil, measured == nil, let here = await Here.now() { measured = await Planner.travel(to: gem, from: here) }
            while !Task.isCancelled { tick(); try? await Task.sleep(for: .seconds(2)) }
        }
    }

    private var chanceLine: String {
        switch verdict {
        case .good?: sky != nil ? "Good chance above the clouds" : "Good sky"
        case .fair?: sky != nil ? "Fair chance above the clouds" : "Fair sky"
        case .poor?: sky != nil ? "Poor chance above the clouds" : "Poor sky"
        case nil: "No forecast for this hour yet"
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Spacing.heading) { Text(title).kitType(.heading).foregroundStyle(Kit.ink); content() }
    }

    private func add(_ picked: [WhosIn.Friend]) {
        for f in picked where !crew.contains(where: { $0.id == f.id }) { crew.append(Person(id: f.id, name: f.name, phone: f.phone)) }
        if let limit = FreeTier.people(pro: store.pro), crew.count + 1 > limit { crew = Array(crew.prefix(limit - 1)); paywall = true }
    }

    /// A default that can no longer be made moves forward by itself; a time the person chose stays, and the page says so.
    private func tick() {
        let minute = Date(timeIntervalSinceReferenceDate: (Clock.now.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
        if now != minute { now = minute }
        if late, !chose || accepted { moved = fitting; accepted = false }
    }

    private func make() async {
        making = true; defer { making = false }
        guard let here = await Here.now() else { problem = "Location is off. Turn it on in Settings to plan the drive."; return }
        // Twice: the drive measured now can be longer than the one the time was picked with.
        for _ in 0..<2 {
            guard case .plan(var p) = await build(from: here) else { if late { return } else { continue } }
            p.crew = crew; p.meet = meet; p.people = crew.count + 1; p.chance = verdict
            Planned.add(); PlanStore.save(p); plan = p
            return
        }
        problem = "The drive time changed while the plan was made. Try again."
    }

    private func build(from here: CLLocation) async -> Planner.Outcome {
        let out = await Planner.build(gem, wish: wish, sky: sky, from: here, at: when)
        if case .late(let l) = out { measured = l; tick() }
        return out
    }
}

/// A face: initials in a circle, with a name under it.
struct Face: View {
    var text: String
    var caption: String?
    var filled = false
    /// The Add circle: the avatars' size and baseline, white with a 15 % ink hairline and a 20 pt plus in ink.
    var add = false
    static let add = Face(text: "", caption: "Add", add: true)
    var body: some View {
        VStack(spacing: 8) {
            Group {
                if add { Image(systemName: "plus").font(.system(size: 20, weight: .medium)) }
                // Two letters in a 52 pt circle: they shrink at the largest sizes instead of turning into "...".
                else { Text(text).font(Kit.inter(15, 600)).lineLimit(1).minimumScaleFactor(0.4) }
            }
            .foregroundStyle(filled ? Kit.paper : Kit.ink)
                .frame(width: 52, height: 52)
                .background(filled ? Kit.ink : add ? Color.white : Kit.control, in: .circle)
                .overlay(Circle().strokeBorder(filled ? .clear : add ? Kit.ink.opacity(0.15) : Kit.line, lineWidth: 1))
            if let caption { Text(caption).kitType(.fine).foregroundStyle(Kit.muted).lineLimit(1).minimumScaleFactor(0.5) }
            else if filled { Text("Host").kitType(.fine).foregroundStyle(Kit.muted) }
        }
        .frame(minWidth: 56)
    }
}

