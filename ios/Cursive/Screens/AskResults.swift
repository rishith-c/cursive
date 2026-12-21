import MapKit
import SwiftData
import SwiftUI

/// Screen 7, as drawn in docs/white-base-approved.jpg: the top pick's photo fading to paper behind your sentence and
/// where and when, then the places as a compact list (photo, name, why it fits, its sky), Filters and Open top pick.
/// "None fit" offers to look farther.
struct AskResults: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    var finder: Finder
    @State private var open: Gem?
    @State private var dealt = 0
    @State private var filtering = false
    @State private var widenNote: String?
    /// The same kinds switch as Discover's Filters.
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Namespace private var zoom

    private var three: [Gem] { finder.answer.map { ([$0.pick].compactMap { $0 } + $0.others).prefix(3).map { $0 } } ?? [] }
    private var shown: [Gem] { three.filter { !hiddenKinds.split(separator: ",").contains(Substring($0.kind.rawValue)) } }

    var body: some View {
        HeroPage(shot: shown.first?.shot, title: finder.sentence, subtitle: subline, height: 300) {
            VStack(alignment: .leading, spacing: 24) {
                if let q = finder.followUp {
                    Text(q.text).font(Kit.headline).foregroundStyle(Kit.ink)
                    HStack(spacing: 8) { ForEach(q.options, id: \.self) { o in KitChip(text: o) { Task { await finder.reply(o) } } } }
                } else if finder.busy {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous).fill(Kit.warm).frame(height: 120)
                    }
                } else if finder.answer == nil {
                    // Location off, offline or something else stopped the ask: say what; the bar tries again.
                    Text(finder.status ?? "Something went wrong before any places came back.").kitType(.text).foregroundStyle(Kit.muted)
                } else if let a = finder.answer {
                    if three.isEmpty { none(a) }
                    else if shown.isEmpty {
                        Text("Filters hide all \(three.count) places.").kitType(.text).foregroundStyle(Kit.muted)
                    } else {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, gem in
                            row(gem, sky: gem.id == a.pick?.id ? a.sky : nil)
                                .opacity(dealt > i ? 1 : 0).offset(y: dealt > i || still ? 0 : 40)
                        }
                        ForEach(a.notes, id: \.self) { Text($0).kitType(.secondary).foregroundStyle(Kit.muted) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Kit.paper)
        .actionBar {
            if !three.isEmpty { KitButton(text: hiddenKinds.isEmpty ? "Filters" : "Filters \(hiddenKinds.split(separator: ",").count)", style: .quiet) { filtering = true } }
        } main: {
            if let top = shown.first { KitButton(text: "Open top pick") { open = top } }
            else if !three.isEmpty { KitButton(text: "Show every kind") { hiddenKinds = "" } }
            else if finder.answer != nil, finder.followUp == nil { KitButton(text: "Look farther") { farther() } }
            else if finder.answer == nil, !finder.busy, finder.followUp == nil {
                KitButton(text: "Try again") { Task { await finder.ask(finder.sentence) } }
            }
        }
        .navigationDestination(item: $open) { gem in
            PlaceView(gem: gem, line: finder.lines[gem.id], sky: finder.answer?.pick?.id == gem.id ? finder.answer?.sky : nil, wish: finder.answer?.wish ?? Wish(), finder: finder)
                .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
        }
        .sheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds).presentationDetents([.medium]) }
        .onChange(of: shown.map(\.id), initial: true) { _, ids in deal(ids.count) }
        .task {
            #if DEBUG
            guard ["place", "sky", "builder", "ticket", "invite"].contains(Dump.screen) else { return }
            for _ in 0..<300 where finder.answer == nil { try? await Task.sleep(for: .milliseconds(200)) }
            if ["place", "sky", "builder", "ticket", "invite"].contains(Dump.screen) { open = finder.answer?.pick }
            #endif
        }
    }

    private func deal(_ n: Int) {
        dealt = 0
        guard n > 0 else { return }
        for i in 1...n {
            withAnimation(still ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.85).delay(Double(i - 1) * 0.09)) { dealt = i }
        }
    }

    private func farther() {
        Task { if await !finder.widen() { widenNote = "That is as far as Cursive looks." } }
    }

    /// Where and when: "Near San Francisco · Saturday morning".
    private var subline: String {
        if finder.busy { return "Looking…" }
        let near = finder.city.map { "Near \($0)" } ?? "Near you"
        guard let a = finder.answer else { return near }
        if let hour = a.sky?.hour { return "\(near) · \(Self.moment(hour))" }
        let when: [Wish.When: String] = [.today: "Today", .tomorrow: "Tomorrow", .weekend: "This weekend", .week: "This week"]
        return "\(near) · \(when[a.wish.when] ?? "This week")"
    }

    /// "This morning", "Tomorrow evening", "Saturday afternoon".
    static func moment(_ date: Date, calendar: Calendar = .current) -> String {
        let h = calendar.component(.hour, from: date)
        let part = h < 12 ? "morning" : h < 17 ? "afternoon" : "evening"
        if calendar.isDateInToday(date) { return "This \(part)" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow \(part)" }
        return "\(date.formatted(.dateTime.weekday(.wide))) \(part)"
    }

    /// A row: the photo, the name, why it fits, and its sky (the pick) or what and how far (the others).
    private func row(_ gem: Gem, sky: SkyCall?) -> some View {
        let stacked = type.isAccessibilitySize
        return Button { open = gem } label: {
            (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))) {
                Photo(shot: gem.shot)
                    .frame(width: stacked ? nil : 112, height: stacked ? 180 : 120).frame(maxWidth: stacked ? .infinity : nil)
                    .clipShape(.rect(cornerRadius: Kit.radiusSmall, style: .continuous))
                    .matchedTransitionSource(id: gem.id, in: zoom).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    Text(gem.name).font(Kit.inter(17, 600)).foregroundStyle(Kit.ink)
                    Text(finder.lines[gem.id] ?? Line.template(gem)).kitType(.secondary).foregroundStyle(Kit.ink)
                        .lineLimit(stacked ? nil : 3).accessibilityIdentifier("resultLine")
                    HStack(spacing: Spacing.x8) {
                        if let sky {
                            Image(systemName: "cloud").accessibilityHidden(true)
                            Text("\(sky.chance.rawValue.capitalized) chance")
                        } else {
                            Text([gem.kind.noun.capitalized, gem.distance].joined(separator: " · "))
                        }
                    }
                    .kitType(.fine).foregroundStyle(Kit.muted)
                }
                .multilineTextAlignment(.leading)
                .padding(.top, stacked ? 0 : Spacing.x4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(Pressed())
        .accessibilityIdentifier("resultRow")
    }

    private func none(_ a: Answer) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("None fit yet").kitType(.heading).foregroundStyle(Kit.ink)
            ForEach(a.notes, id: \.self) { Text($0).kitType(.text).foregroundStyle(Kit.muted) }
            if let widenNote { Text(widenNote).kitType(.secondary).foregroundStyle(Kit.muted) }
        }
    }
}


/// The Map tab: the places found near you as small photo pins on 3D terrain.
struct GemMap: View {
    var finder: Finder
    @Binding var tab: Tab
    @State private var open: Gem?
    var body: some View {
        NavigationStack {
            Map {
                ForEach(finder.feed) { gem in
                    Annotation(gem.name, coordinate: gem.coordinate) {
                        Button { open = gem } label: {
                            // A place with no photo of its own gets a plain pin, not a stand-in photo.
                            if let shot = Shot.pin(gem.shot, name: gem.name, lat: gem.candidate.latitude, lon: gem.candidate.longitude) {
                                Photo(shot: shot).frame(width: 44, height: 44).clipShape(.circle).overlay(Circle().strokeBorder(.white, lineWidth: 2.5)).shadow(radius: 3, y: 1)
                            } else {
                                Circle().fill(Kit.ink).frame(width: 16, height: 16).overlay(Circle().strokeBorder(.white, lineWidth: 2.5)).shadow(radius: 3, y: 1)
                                    .frame(width: 44, height: 44).contentShape(.circle)
                            }
                        }
                        .buttonStyle(Pressed())
                    }
                }
                UserAnnotation()
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
            .overlay(alignment: .top) {
                if finder.feed.isEmpty {
                    Text("Places show here once Discover has found some.").kitType(.secondary).foregroundStyle(Kit.ink)
                        .padding(.horizontal, 16).padding(.vertical, 12).background(.ultraThinMaterial, in: .capsule).padding(.top, 64)
                }
            }
            .floatingBar { TabBar(tab: $tab) }
            .navigationDestination(item: $open) { PlaceView(gem: $0, line: finder.lines[$0.id], finder: finder) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }
}

/// The Plans tab. Plans are kept on the phone for now; with accounts they will live in the shared ticket.
struct PlansHome: View {
    var finder: Finder
    @Binding var tab: Tab
    /// Plans still ahead, soonest first (audit 2).
    @State private var plans = PlanStore.upcoming()
    var body: some View {
        NavigationStack {
            Group {
                if plans.isEmpty { empty } else { list }
            }
            .background(Kit.paper)
            // The list fades out in the 32 pt above the word bar, so no plan shows behind it (as on Discover).
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
            .onAppear { plans = PlanStore.upcoming() }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Plans").kitTitle(34).foregroundStyle(Kit.ink)
            Spacer()
            Image(systemName: "ticket").font(.system(size: 40, weight: .ultraLight)).foregroundStyle(Kit.icon)
            Text("No plans yet").kitType(.heading).foregroundStyle(Kit.ink)
            Text("Find a place, tap Plan it, and your plan shows here with a countdown.").kitType(.text).foregroundStyle(Kit.muted)
            KitButton(text: "Find a place") { tab = .discover }.padding(.top, 8)
            Spacer(); Spacer()
        }
        .padding(Kit.margin).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Each plan: the place, when, and the time left; a tap opens its ticket.
    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Plans").kitTitle(34).foregroundStyle(Kit.ink).padding(.bottom, Spacing.x24)
                ForEach(plans) { plan in
                    NavigationLink { PlanView(plan: plan, finder: finder) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(plan.placeName).kitType(.heading).foregroundStyle(Kit.ink)
                            Text("\(plan.momentName) · \(plan.moment.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().hour().minute()))")
                                .kitType(.text).foregroundStyle(Kit.muted)
                            Text("In \(plan.moment, style: .relative)").kitType(.text).foregroundStyle(Kit.ink).accessibilityIdentifier("countdown")
                        }
                        .frame(maxWidth: .infinity, minHeight: Spacing.rowHeight, alignment: .leading)
                        .padding(.vertical, Spacing.x12)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Kit.margin)
        }
        .scrollEdgeEffectHidden(true, for: .bottom)
        .fadesUnderClock()
        .fadesUnderBar()
    }
}

/// The You tab: saved places and places you have been.
struct YouHome: View {
    var finder: Finder
    @Binding var tab: Tab
    var body: some View {
        NavigationStack {
            Saved(finder: finder, root: true).floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
        }
    }
}
