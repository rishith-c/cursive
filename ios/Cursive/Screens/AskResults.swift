import MapKit
import SwiftData
import SwiftUI

/// What was asked for and every place that fits: the best one is the page, with its picture under the clock and the sky over it
/// once that is known; the others stand under it. "None fit" offers to look farther.
struct AskResults: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.setUp) private var setUp
    @Environment(\.dynamicTypeSize) private var type
    var finder: Finder
    @State private var open: Gem?
    @State private var dealt = 0
    @State private var filtering = false
    @State private var searching = false
    @State private var widenNote: String?
    @State private var town: Towns.Town?
    @FocusState private var typing: Bool
    /// The same kinds switch as Home's Filters.
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Namespace private var zoom

    private var all: [Gem] { finder.answer?.gems ?? [] }
    private var shown: [Gem] { all.filter { !hiddenKinds.split(separator: ",").contains(Substring($0.kind.rawValue)) } }
    /// The place the page opens with.
    private var top: Gem? { finder.busy || finder.followUp != nil ? nil : shown.first }
    private var fade: Animation { still ? .linear(duration: 0.08) : .easeOut(duration: 0.15) }
    private var sky: SkyCall? { top?.id == finder.answer?.pick?.id ? finder.answer?.sky : nil }

    var body: some View {
        ScenePage(tall: top == nil ? 400 : 540, words: top == nil ? nil : 332) {
            ZStack {
                SkyGround()
                if let top { Melt { Scenery(gem: top, at: sky?.hour) }.id(top.id).transition(.opacity) }
            }
            .animation(still ? nil : .easeOut(duration: 0.3), value: top?.id)
        } signs: {
            BackSign()
            Button { withAnimation(fade) { searching = true } } label: {
                HStack(spacing: Spacing.x8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).accessibilityHidden(true)
                    Text(Finder.word(finder.sentence)).kitType(.secondary, 550).multilineTextAlignment(.leading).lineLimit(type.isAccessibilitySize ? 2 : 1).padding(.vertical, Spacing.x4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(FrostPill()).accessibilityHint(tr("Search again")).accessibilityIdentifier("asked")
            if !all.isEmpty { RoundSign("slider.horizontal.3", Filters.word(hiddenKinds)) { filtering = true } }
        } content: {
            VStack(alignment: .leading, spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .actionBar { EmptyView() } main: {
            // With places, the rows are the action: no button repeats a tap on the first (coordinator, a97094c).
            if !shown.isEmpty { EmptyView() }
            else if !all.isEmpty { KitButton(text: tr("Show every kind")) { hiddenKinds = "" } }
            else if finder.answer != nil, finder.followUp == nil { KitButton(text: tr("Look farther"), busy: finder.busy) { farther() } }
            else if finder.answer == nil, !finder.busy, finder.followUp == nil, !finder.needTown {
                KitButton(text: tr("Try again")) { Task { await finder.ask(finder.sentence) } }
            }
        }
        .accessibilityHidden(searching)
        .overlay {
            if searching {
                SearchPage(finder: finder, picture: top, zoom: zoom, open: { open = $0 }, results: { withAnimation(fade) { searching = false } }, workout: { setUp() }) { withAnimation(fade) { searching = false } }.transition(.opacity)
            }
        }
        .navigationDestination(item: $open) { gem in
            PlaceView(gem: gem, sky: finder.answer?.pick?.id == gem.id ? finder.answer?.sky : finder.answer?.skies[gem.id], wish: finder.answer?.wish ?? Wish(), finder: finder)
                .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
        }
        .kitSheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds) }
        .onChange(of: shown.map(\.id), initial: true) { _, ids in deal(ids.count) }
        .task {
            #if DEBUG
            guard ["place", "sky", "builder", "ticket", "invite", "weather", "walk", "drive"].contains(Dump.screen) else { return }
            for _ in 0..<300 where finder.answer == nil || finder.filling { try? await Task.sleep(for: .milliseconds(200)) }
            open = finder.answer?.pick
            #endif
        }
    }

    @ViewBuilder private var content: some View {
        if let q = finder.followUp {
            PageTitle(q.text).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x16)
            ForEach(q.options, id: \.self) { o in Button { Task { await finder.reply(o) } } label: { SignRow(icon: "arrow.turn.down.right", text: FollowUp.word(o)) }.buttonStyle(Pressed()) }
        } else if finder.busy {
            // Nothing drawn in the shape of what is not there yet; a quiet line only after 4 s (brief 6).
            Slow(text: tr("Looking for places near you"))
        } else if finder.answer == nil, finder.needTown {
            // The phone's place never came and none is known: one line, and the field ready for a town.
            VStack(alignment: .leading, spacing: Spacing.x16) {
                Text(finder.status ?? Finder.townLine).kitType(.heading).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
                TownField(prompt: tr("Your town"), icon: "magnifyingglass", town: town?.short ?? "", typing: $typing) { town = $0; chooseTown() }.onAppear { typing = true }
                if finder.trouble == .offline { KitButton(text: tr("Try again"), style: .quiet) { chooseTown() } }
                LocationWayBack(finder: finder)
            }
        } else if let a = finder.answer {
            if let top { found(a, top) }
            else if all.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.x8) {
                    PageTitle(tr("Nothing yet")).foregroundStyle(Kit.ink)
                    ForEach(a.notes, id: \.self) { Text($0).kitType(.text).foregroundStyle(Kit.soft) }
                    if let widenNote { Text(widenNote).kitType(.secondary).foregroundStyle(Kit.soft) }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else { Text(all.count == 1 ? tr("Filters hide the only place.") : tr("Filters hide all \(all.count) places.")).kitType(.heading).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true) }
        } else {
            // Location off, offline or something else stopped the ask: say what; the bar tries again.
            Text(finder.status ?? tr("Something went wrong before any places came back.")).kitType(.heading).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The best one large, then the others.
    @ViewBuilder private func found(_ a: Answer, _ top: Gem) -> some View {
        Button { open = top } label: {
            SceneWords(name: top.name, when: sky?.hour.map { BestMornings.brief($0, now: Clock.now, zone: top.zone) } ?? top.reach, icon: SkyLook.fog.icon, line: sky?.chance.fog).matchedTransitionSource(id: top.id, in: zoom)
        }
        .buttonStyle(Pressed()).accessibilityIdentifier("resultRow")
        ForEach(a.notes, id: \.self) { Text($0).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x12) }
        let others = Array(shown.dropFirst()), fog = others.map { a.skies[$0.id]?.chance.fog }
        // Said once, over all of them, where it is true of every one; else each says its own, or nothing.
        let said = Set(fog).count == 1 ? fog[0] : nil
        VStack(alignment: .leading, spacing: Spacing.x4) {
            if let said { Text(said).kitType(.text, 650).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).opacity(dealt > 1 ? 1 : 0).accessibilityAddTraits(.isHeader) }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(others.enumerated()), id: \.element.id) { i, gem in
                    Button { open = gem } label: { PlaceLine(gem: gem, line: [said == nil ? fog[i] : nil, gem.reach].compactMap { $0 }.joined(separator: " · ")).matchedTransitionSource(id: gem.id, in: zoom) }
                        .buttonStyle(Pressed()).accessibilityIdentifier("resultRow")
                        .opacity(dealt > i + 1 ? 1 : 0).offset(y: dealt > i + 1 || still ? 0 : 24)
                }
            }
        }
        .padding(.top, Spacing.x24)
        Sources(weather: a.sky != nil)
    }

    private func chooseTown() {
        if let town { Task { await finder.choose(town.whole) } }
    }
    private func deal(_ n: Int) {
        dealt = 0
        guard n > 0 else { return }
        for i in 1...n { withAnimation(still ? .easeInOut(duration: 0.12) : .timingCurve(0.22, 0.65, 0.30, 1, duration: 0.26).delay(Double(min(i, 7) - 1) * 0.05)) { dealt = i } }
    }
    private func farther() { Task { if await !finder.widen() { widenNote = tr("That is as far as Cursive looks.") } } }

    /// Inside a sentence: "this morning", "tomorrow evening", "Saturday afternoon".
    static func moment(_ date: Date, calendar: Calendar = .current) -> String {
        let h = calendar.component(.hour, from: date)
        if calendar.isDateInToday(date) { return h < 12 ? tr("this morning") : h < 17 ? tr("this afternoon") : tr("this evening") }
        if calendar.isDateInTomorrow(date) { return h < 12 ? tr("tomorrow morning") : h < 17 ? tr("tomorrow afternoon") : tr("tomorrow evening") }
        let day = date.formatted(.dateTime.weekday(.wide).at(calendar.timeZone))
        return h < 12 ? tr("\(day) morning") : h < 17 ? tr("\(day) afternoon") : tr("\(day) evening")
    }
}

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
