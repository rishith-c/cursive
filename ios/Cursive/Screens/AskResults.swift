import MapKit
import SwiftData
import SwiftUI

/// Screen 7: your sentence at the top, then three places dealt out, each with why it fits and its sky chance.
/// "None fit" offers to look farther.
struct AskResults: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    var finder: Finder
    @State private var open: Gem?
    @State private var dealt = 0
    @State private var paywall = false
    @State private var opened = Opened.today()
    @State private var widenNote: String?
    @Namespace private var zoom

    private var three: [Gem] { finder.answer.map { ([$0.pick].compactMap { $0 } + $0.others).prefix(3).map { $0 } } ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Button { dismiss() } label: { Image(systemName: "chevron.left") }.buttonStyle(Circled()).accessibilityLabel("Back")
                Text("“\(finder.sentence)”").kitTitle(30).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
                if let q = finder.followUp {
                    Text(q.text).font(Kit.headline).foregroundStyle(Kit.ink)
                    HStack(spacing: 8) { ForEach(q.options, id: \.self) { o in KitChip(text: o) { Task { await finder.reply(o, pro: store.pro) } } } }
                } else if finder.busy {
                    Text("Looking…").font(Kit.inter(15, 500)).foregroundStyle(Kit.muted)
                    ForEach(0..<3, id: \.self) { i in RoundedRectangle(cornerRadius: Kit.radius).fill(Kit.warm).frame(height: i == 0 ? 380 : 260) }
                } else if finder.answer == nil {
                    // Location off, offline or something else stopped the ask: say what, offer to try again.
                    Text(finder.status ?? "Something went wrong before any places came back.").kitType(.text).foregroundStyle(Kit.muted)
                    KitButton(text: "Try again") { Task { await finder.ask(finder.sentence, pro: store.pro) } }
                } else if let a = finder.answer {
                    if three.isEmpty { none(a) } else {
                        Text(subline(a)).font(Kit.inter(15, 500)).foregroundStyle(Kit.muted)
                        ForEach(Array(three.enumerated()), id: \.element.id) { i, gem in
                            place(gem, sky: i == 0 ? a.sky : nil, big: i == 0)
                                .opacity(dealt > i ? 1 : 0).offset(y: dealt > i || still ? 0 : 40)
                        }
                        ForEach(a.notes, id: \.self) { Text($0).kitType(.secondary).foregroundStyle(Kit.muted) }
                    }
                }
            }
            .padding(.horizontal, Kit.margin).padding(.bottom, 48)
        }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationDestination(item: $open) { gem in
            PlaceView(gem: gem, line: finder.lines[gem.id], sky: finder.answer?.pick?.id == gem.id ? finder.answer?.sky : nil, wish: finder.answer?.wish ?? Wish(), finder: finder)
                .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
        }
        .kitSheet(isPresented: $paywall) { Paywall(shot: three.first?.shot) }
        .onChange(of: three.map(\.id), initial: true) { _, ids in deal(ids.count) }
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

    private func subline(_ a: Answer) -> String {
        "\(three.count) place\(three.count == 1 ? "" : "s") within \(Gem.distance(a.wish.reach(pro: store.pro)))"
    }

    private func place(_ gem: Gem, sky: SkyCall?, big: Bool) -> some View {
        let allowed = FreeTier.canOpen(gem.id, pro: store.pro, openedToday: opened)
        let tint = Tint(gem.shot)
        return Button {
            if allowed { Opened.add(gem.id); opened = Opened.today(); open = gem } else { paywall = true }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                KitCard(shot: gem.shot, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.distance, gem.height].compactMap { $0 }.joined(separator: " · "),
                        height: big ? 380 : 260, titleSize: big ? 30 : 24) {
                    if !allowed { Label("Pro", systemImage: "lock.fill").font(Kit.inter(13, 600)).foregroundStyle(Kit.onPhoto)
                        .padding(.horizontal, 12).padding(.vertical, 4).background(.ultraThinMaterial, in: .capsule) }
                }
                .matchedTransitionSource(id: gem.id, in: zoom)
                HStack(alignment: .top, spacing: 12) {
                    if sky != nil { Image(systemName: "cloud").kitType(.text).foregroundStyle(Kit.icon).frame(width: 24) }
                    VStack(alignment: .leading, spacing: 4) {
                        if let sky { Text("\(sky.chance.rawValue.capitalized) chance of clouds below").font(Kit.inter(15, 600)).foregroundStyle(Kit.ink) }
                        Text(finder.lines[gem.id] ?? Line.template(gem)).kitType(.secondary).foregroundStyle(Kit.muted).multilineTextAlignment(.leading)
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(.bottom, 8)
            .background(alignment: .bottom) { tint.deep.opacity(0.06).clipShape(.rect(cornerRadius: Kit.radius)).padding(.top, 64) }
        }
        .buttonStyle(Pressed())
    }

    private func none(_ a: Answer) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("None fit yet").kitType(.heading).foregroundStyle(Kit.ink)
            ForEach(a.notes, id: \.self) { Text($0).kitType(.text).foregroundStyle(Kit.muted) }
            if let widenNote { Text(widenNote).kitType(.secondary).foregroundStyle(Kit.muted) }
            KitButton(text: "Look farther") {
                Task {
                    if await !finder.widen(pro: store.pro) {
                        if store.pro { widenNote = "That is as far as Cursive looks." } else { paywall = true }
                    }
                }
            }
        }
        .padding(.top, 8)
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
