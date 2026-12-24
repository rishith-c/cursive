import MapKit
import SwiftData
import SwiftUI

/// Screen 7 (A21): on plain paper your sentence and where and when, then the places as a compact list (photo, name,
/// facts, its forecast on a line of its own), and Filters.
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
    @State private var town = ""
    /// The same kinds switch as Discover's Filters.
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Namespace private var zoom

    private var three: [Gem] { finder.answer.map { ([$0.pick].compactMap { $0 } + $0.others).prefix(3).map { $0 } } ?? [] }
    private var shown: [Gem] { three.filter { !hiddenKinds.split(separator: ",").contains(Substring($0.kind.rawValue)) } }

    private func chooseTown() {
        let t = town.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { Task { await finder.choose(t) } }
    }

    var body: some View {
        HeroPage(title: finder.sentence, subtitle: subline, quoted: true) {
            VStack(alignment: .leading, spacing: 24) {
                if let q = finder.followUp {
                    Text(q.text).font(Kit.headline).foregroundStyle(Kit.ink)
                    HStack(spacing: 8) { ForEach(q.options, id: \.self) { o in KitChip(text: o) { Task { await finder.reply(o) } } } }
                } else if finder.busy {
                    // The page's real words at once; a quiet line only after 4 s; no grey or beige boxes (brief 6).
                    Slow(text: "Looking for places near you")
                } else if finder.answer == nil, finder.needTown {
                    // The phone's place never came and none is known: one line, and the field ready for a town.
                    Text(finder.status ?? Finder.townLine).kitType(.text).foregroundStyle(Kit.ink)
                    KitField(text: $town, prompt: "Your town", ready: true) { chooseTown() }
                    if finder.status == Finder.noConnection { KitButton(text: "Try again", style: .quiet) { chooseTown() } }
                    LocationWayBack(finder: finder)
                } else if finder.answer == nil {
                    // Location off, offline or something else stopped the ask: say what; the bar tries again.
                    Text(finder.status ?? "Something went wrong before any places came back.").kitType(.text).foregroundStyle(Kit.muted)
                } else if let a = finder.answer {
                    if three.isEmpty { none(a) }
                    else if shown.isEmpty {
                        Text("Filters hide all \(three.count) places.").kitType(.text).foregroundStyle(Kit.muted)
                    } else {
                        VStack(spacing: Spacing.x24) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { i, gem in
                                GemRow(gem: gem, sky: gem.id == a.pick?.id ? a.sky : nil, pictured: true, zoom: zoom) { open = gem }
                                    .accessibilityIdentifier("resultRow")
                                    .opacity(dealt > i ? 1 : 0).offset(y: dealt > i || still ? 0 : 40)
                            }
                        }
                        ForEach(a.notes, id: \.self) { Text($0).kitType(.secondary).foregroundStyle(Kit.muted) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Kit.paper)
        .actionBar {
            if !three.isEmpty { KitButton(text: Filters.word(hiddenKinds), style: .quiet) { filtering = true } }
        } main: {
            // With places, the rows are the action: no button repeats a tap on the first (coordinator, a97094c).
            if !shown.isEmpty { EmptyView() }
            else if !three.isEmpty { KitButton(text: "Show every kind") { hiddenKinds = "" } }
            else if finder.answer != nil, finder.followUp == nil { KitButton(text: "Look farther") { farther() } }
            else if finder.answer == nil, !finder.busy, finder.followUp == nil, !finder.needTown {
                KitButton(text: "Try again") { Task { await finder.ask(finder.sentence) } }
            }
        }
        .navigationDestination(item: $open) { gem in
            PlaceView(gem: gem, sky: finder.answer?.pick?.id == gem.id ? finder.answer?.sky : nil, wish: finder.answer?.wish ?? Wish(), finder: finder)
                .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
        }
        .kitSheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds) }
        .onChange(of: shown.map(\.id), initial: true) { _, ids in deal(ids.count) }
        .task {
            #if DEBUG
            guard ["place", "sky", "builder", "ticket", "invite"].contains(Dump.screen) else { return }
            for _ in 0..<300 where finder.answer == nil || finder.filling { try? await Task.sleep(for: .milliseconds(200)) }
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
        let near = finder.city.map { "Near \($0)" } ?? "Near you"
        if let hour = finder.answer?.sky?.hour, !finder.busy { return "\(near) · \(Self.moment(hour))" }
        guard let wish = finder.answer?.wish ?? (finder.sentence.isEmpty ? nil : Wish.template(finder.sentence)) else { return near }
        let when: [Wish.When: String] = [.today: "Today", .tomorrow: "Tomorrow", .weekend: "This weekend", .week: "This week"]
        return "\(near) · \(when[wish.when] ?? "This week")"
    }

    /// "This morning", "Tomorrow evening", "Saturday afternoon".
    static func moment(_ date: Date, calendar: Calendar = .current) -> String {
        let h = calendar.component(.hour, from: date)
        let part = h < 12 ? "morning" : h < 17 ? "afternoon" : "evening"
        if calendar.isDateInToday(date) { return "This \(part)" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow \(part)" }
        return "\(date.formatted(.dateTime.weekday(.wide))) \(part)"
    }

    private func none(_ a: Answer) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("None fit yet").kitType(.heading).foregroundStyle(Kit.ink)
            ForEach(a.notes, id: \.self) { Text($0).kitType(.text).foregroundStyle(Kit.muted) }
            if let widenNote { Text(widenNote).kitType(.secondary).foregroundStyle(Kit.muted) }
        }
    }
}

/// The map: the places found near you as photo pins on 3D terrain. Pins that would touch are one pin with a count, and a
/// tap on it zooms in until they part (audit 28).
struct GemMap: View {
    var finder: Finder
    @Binding var tab: Tab
    @State private var open: Gem?
    /// The places under each pin, for the zoom shown.
    @State private var pins: [[Gem]] = []
    @State private var camera = MapCameraPosition.automatic
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        NavigationStack {
            MapReader { map in
                Map(position: $camera) {
                    ForEach(pins, id: \.first?.id) { places in
                        if let gem = places.first {
                            Annotation(places.count == 1 ? gem.name : "\(gem.name) and \(places.count - 1) more", coordinate: gem.coordinate) {
                                Button { if places.count == 1 { open = gem } else { withAnimation(still ? nil : .default) { camera = .region(MapPins.region(places)) } } }
                                    label: { pin(gem, count: places.count) }
                                    .buttonStyle(Pressed()).accessibilityIdentifier("pin")
                                    .accessibilityLabel(places.count == 1 ? gem.name : "\(gem.name), \(places.count) places")
                            }
                        }
                    }
                    UserAnnotation()
                }
                .onMapCameraChange(frequency: .continuous) { group(map) }
                .onChange(of: finder.feed.map(\.id), initial: true) { group(map) }
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
            .overlay(alignment: .top) {
                if finder.feed.isEmpty {
                    Text("Places show here once Discover has found some.").kitType(.secondary).foregroundStyle(Kit.ink)
                        .padding(.horizontal, 16).padding(.vertical, 12).background(.ultraThinMaterial, in: .capsule).padding(.top, 64)
                }
            }
            .floatingBar { TabBar(tab: $tab) }
            .navigationDestination(item: $open) { PlaceView(gem: $0, finder: finder) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    private func group(_ map: MapProxy) {
        let new = MapPins.groups(finder.feed) { map.convert($0.coordinate, to: .local) }
        if new.map({ $0.map(\.id) }) != pins.map({ $0.map(\.id) }) { pins = new }
    }

    /// A place with no photo of its own gets a plain pin, not a stand-in photo.
    private func pin(_ gem: Gem, count: Int = 1) -> some View {
        Group {
            if let shot = Shot.pin(gem.shot) { Photo(shot: shot).frame(width: 44, height: 44) }
            else { Circle().fill(Kit.ink).frame(width: count == 1 ? 16 : 44, height: count == 1 ? 16 : 44) }
        }
        .clipShape(.circle).overlay(Circle().strokeBorder(Kit.paper, lineWidth: 2.5)).shadow(color: Kit.ink.opacity(0.25), radius: 3, y: 1)
        .frame(width: 44, height: 44)
        .overlay(alignment: .topTrailing) {
            if count > 1 {
                Text("\(count)").font(Font(Kit.uiFont("Inter", 13, 700))).foregroundStyle(Kit.ink).frame(minWidth: 20, minHeight: 20)
                    .background(Kit.paper, in: .circle).offset(x: Spacing.x4, y: -Spacing.x4)
            }
        }
        .contentShape(.circle)
    }
}

/// Which places share a pin.
enum MapPins {
    /// A pin and the least gap beside it, count badge included.
    static let apart: CGFloat = 52
    /// Each place joins the first pin it would touch, in the feed's order, so the best place leads its pin.
    static func groups(_ gems: [Gem], at point: (Gem) -> CGPoint?) -> [[Gem]] {
        var pins: [(at: CGPoint, places: [Gem])] = []
        for g in gems {
            guard let p = point(g) else { pins.append((CGPoint(x: CGFloat.infinity, y: 0), [g])); continue }
            if let i = pins.firstIndex(where: { hypot($0.at.x - p.x, $0.at.y - p.y) < apart }) { pins[i].places.append(g) }
            else { pins.append((p, [g])) }
        }
        return pins.map(\.places)
    }
    /// The places of one pin, spread over the middle of the map.
    static func region(_ places: [Gem]) -> MKCoordinateRegion {
        let lat = places.map(\.coordinate.latitude), lon = places.map(\.coordinate.longitude)
        let a = lat.min() ?? 0, b = lat.max() ?? 0, c = lon.min() ?? 0, d = lon.max() ?? 0
        return .init(center: .init(latitude: (a + b) / 2, longitude: (c + d) / 2),
                     span: .init(latitudeDelta: max(0.0005, (b - a) * 2.5), longitudeDelta: max(0.0005, (d - c) * 2.5)))
    }
}

/// The Plans tab. Plans are kept on the phone for now; with accounts they will live in the shared ticket.
struct PlansHome: View {
    var finder: Finder
    @Binding var tab: Tab
    /// Plans still ahead, soonest first (audit 2).
    @State private var plans = PlanStore.upcoming()
    @Environment(Social.self) private var social
    @State private var joining = false
    /// A chat opened from its notification.
    @State private var chat: SharedPlan?
    var body: some View {
        NavigationStack {
            Group {
                if plans.isEmpty, social.invitations.isEmpty { empty } else { list }
            }
            .background(Kit.paper)
            // The list fades out in the 32 pt above the word bar, so no plan shows behind it (as on Discover).
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
            .onAppear { plans = PlanStore.upcoming() }
            .onChange(of: social.plans) { plans = PlanStore.upcoming() }
            .task(id: social.tapped) {
                if let id = social.tapped {
                    if social.plans.isEmpty { await social.refresh() }
                    if let p = social.plans.first(where: { $0.id == id }), p.answer(of: social.me?.id) != .invited { chat = p }
                    social.tapped = nil
                }
                while !Task.isCancelled { await social.refresh(); try? await Task.sleep(for: .seconds(20)) }
            }
            .navigationDestination(item: $chat) { ChatPage(plan: $0) }
            .kitSheet(isPresented: $joining) { JoinSheet() }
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
            KitButton(text: "Join with a code", style: .quiet) { joining = true }.frame(maxWidth: .infinity)
            Spacer(); Spacer()
        }
        .padding(Kit.margin).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Each plan: the place, when, and the time left; a tap opens its ticket.
    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Plans").kitTitle(34).foregroundStyle(Kit.ink).padding(.bottom, Spacing.x24)
                ForEach(social.invitations) { plan in
                    VStack(alignment: .leading, spacing: Spacing.x12) {
                        Text("\(plan.host?.name ?? "A friend") asked you along").kitType(.text, 550).foregroundStyle(Kit.ink)
                        PlanWords(plan: plan.details)
                        AnswerRow(plan: plan)
                    }
                    .padding(.bottom, Spacing.x24)
                }
                ForEach(plans) { plan in
                    NavigationLink { PlanView(plan: plan, finder: finder) } label: {
                        PlanWords(plan: plan)
                        .frame(maxWidth: .infinity, minHeight: Spacing.rowHeight, alignment: .leading)
                        .padding(.vertical, Spacing.x12)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if let shared = social.shared(plan) { ChatLine(plan: shared) }
                }
                KitButton(text: "Join with a code", style: .quiet) { joining = true }.padding(.top, Spacing.x16)
            }
            .padding(Kit.margin)
        }
        .scrollEdgeEffectHidden(true, for: .bottom)
        .fadesUnderClock()
        .fadesUnderBar()
    }
}

/// Ticks on the minutes still left before a time, then each second of the last minute.
struct Countdown: TimelineSchedule {
    var moment: Date
    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var next: Date? = start
        return AnyIterator {
            guard let t = next else { return nil }
            let left = moment.timeIntervalSince(t)
            // Just under a whole minute left, so the text shown is the new one.
            if left > 60 { next = moment.addingTimeInterval(-(ceil(left / 60) - 1) * 60 + 0.01) }
            else { next = left > 0 ? t.addingTimeInterval(1) : nil }
            return t
        }
    }
}
extension TimelineSchedule where Self == Countdown { static func countdown(to moment: Date) -> Countdown { Countdown(moment: moment) } }

/// Words that appear only when a wait has run past 4 seconds; before that, nothing.
struct Slow: View {
    var text: String
    @State private var shown = false
    var body: some View {
        Text(text).kitType(.text).foregroundStyle(Kit.muted).opacity(shown ? 1 : 0)
            .accessibilityHidden(!shown)
            .task { try? await Task.sleep(for: .seconds(4)); withAnimation(.easeOut(duration: 0.3)) { shown = true } }
    }
}
