import CoreLocation
import SwiftUI

/// Screen 13: the time comes from the sky screen (09); here who is coming, where to meet and the cars. Main action: Make the plan.
struct PlanBuilder: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var gem: Gem
    var sky: SkyCall?
    var wish: Wish
    var finder: Finder
    var moment: Date
    var chance: SkyCall.Chance?
    @State private var crew: [Person] = []
    @State private var meet: String?
    @State private var cars = 1
    @State private var picking = false
    @State private var paywall = false
    @State private var making = false
    @State private var plan: Plan?
    @State private var problem: String?

    var body: some View {
        HeroPage(shot: gem.shot, title: gem.name, subtitle: sky != nil ? "Above the clouds" : "Make a plan", height: 300) {
            VStack(alignment: .leading, spacing: Spacing.section) {
                section("When") {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: Spacing.x4) {
                            Text(moment.formatted(.dateTime.weekday(.wide).hour().minute())).kitType(.text).foregroundStyle(Kit.ink)
                            Text(chanceLine).kitType(.secondary).foregroundStyle(Kit.muted)
                        }
                        Spacer()
                        KitButton(text: "Change", style: .quiet) { dismiss() }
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
                Toggle("Meet here first", isOn: Binding(get: { meet != nil }, set: { meet = $0 ? "here" : nil }))
                    .kitType(.text).foregroundStyle(Kit.ink).tint(Kit.accent).frame(minHeight: Spacing.rowHeight)
                section("Cars") {
                    HStack(spacing: Spacing.x8) {
                        ForEach(1...4, id: \.self) { n in KitChip(text: "\(n)", on: n == cars) { cars = n } }
                    }
                    Text("\(cars * 4) seats").kitType(.secondary).foregroundStyle(Kit.muted)
                    if crew.count + 1 > cars * 4 { Text("Not enough seats for everyone yet.").kitType(.secondary).foregroundStyle(Kit.muted) }
                }
                if let problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink) }
            }
            .padding(.top, Spacing.x12)
        }
        .actionBar {
            EmptyView()
        } main: {
            if making { KitButton(text: "Make the plan", busy: true) {} }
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
    }

    private var chanceLine: String {
        switch chance {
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

    private func make() async {
        making = true; defer { making = false }
        guard let here = await Here.now() else { problem = "Location is off. Turn it on in Settings to plan the drive."; return }
        guard var p = await Planner.build(gem, wish: wish, sky: sky, from: here, at: moment) else { problem = "That time has passed. Change it to a later one."; return }
        p.crew = crew; p.meet = meet; p.cars = cars; p.people = crew.count + 1; p.chance = chance
        Planned.add(); plan = p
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
                else { Text(text).font(Kit.inter(15, 600)) }
            }
            .foregroundStyle(filled ? Kit.paper : Kit.ink)
                .frame(width: 52, height: 52)
                .background(filled ? Kit.accent : add ? Color.white : Kit.control, in: .circle)
                .overlay(Circle().strokeBorder(filled ? .clear : add ? Kit.ink.opacity(0.15) : Kit.line, lineWidth: 1))
            if let caption { Text(caption).kitType(.fine).foregroundStyle(Kit.muted).lineLimit(1) }
            else if filled { Text("Host").kitType(.fine).foregroundStyle(Kit.muted) }
        }
        .frame(minWidth: 56)
    }
}

