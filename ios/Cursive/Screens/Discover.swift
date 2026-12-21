import SwiftData
import SwiftUI

/// Finds and holds what the screens show.
@MainActor @Observable final class Finder {
    let engine = GemFinder()
    var feed: [Gem] = []
    var lines: [String: String] = [:]
    var answer: Answer?
    var followUp: FollowUp?
    var pending: Wish?
    var status: String?
    var busy = false

    func loadFeed(pro: Bool) async {
        guard feed.isEmpty else { return }
        status = "Finding places near you…"
        guard let here = await Here.now() else { status = "Location is off. Turn it on in Settings to find places near you."; return }
        feed = await engine.find(around: here, radius: 10_000, kinds: [.view, .peak, .beach, .trail, .park], count: 8)
        status = feed.isEmpty ? "Nothing with a good photo was found within 10 km." : nil
        await write(feed)
    }

    func ask(_ sentence: String, pro: Bool) async {
        busy = true; defer { busy = false }
        answer = nil; followUp = nil
        let (wish, _) = await Wish.read(sentence)
        if let question = wish.followUp { pending = wish; followUp = question; return }
        await run(wish, pro: pro)
    }

    func reply(_ option: String, pro: Bool) async {
        guard var wish = pending else { return }
        busy = true; defer { busy = false }
        wish.answer(option); followUp = nil; pending = nil
        await run(wish, pro: pro)
    }

    private func run(_ wish: Wish, pro: Bool) async {
        guard let here = await Here.now() else { status = "Location is off. Turn it on in Settings to find places near you."; return }
        #if DEBUG
        let a = await Asker.answer(wish, byModel: false, here: here, pro: pro, finder: engine, sky: Dump.sky)
        #else
        let a = await Asker.answer(wish, byModel: false, here: here, pro: pro, finder: engine)
        #endif
        answer = a
        await write([a.pick].compactMap { $0 } + a.others)
    }

    private func write(_ gems: [Gem]) async {
        for gem in gems where lines[gem.id] == nil { lines[gem.id] = await Line.write(gem) }
    }
}

struct Discover: View {
    @Environment(Store.self) private var store
    @State private var finder = Finder()
    @State private var text = ""
    @State private var paywall = false
    @State private var opened = Opened.today()
    @State private var open: Gem?
    @Namespace private var zoom

    private let examples = ["Above the clouds", "A peak for sunset", "Swimming hole", "Hidden beach", "Snowy trail", "Easy and pretty", "Somewhere nobody goes"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Kit.gap) {
                    HStack {
                        Text("Cursive").font(Kit.headline).foregroundStyle(Kit.ink)
                        Spacer()
                        NavigationLink { Saved(finder: finder) } label: { Image(systemName: "bookmark").font(Kit.headline).foregroundStyle(Kit.ink) }
                        Button { paywall = true } label: { Text(store.pro ? "Pro" : "Go Pro").font(Kit.inter(14, 600)).foregroundStyle(Kit.ink) }
                            .buttonStyle(.plain).padding(.leading, 12)
                    }
                    Text("What do you want to see?").font(Kit.title(34)).foregroundStyle(Kit.ink).padding(.top, 8)
                    KitField(text: $text, prompt: "A peak above the clouds this weekend…") { submit() }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(examples, id: \.self) { e in KitChip(text: e) { text = e; submit() } } }
                    }
                    .scrollClipDisabled()

                    if finder.busy { Text("Looking…").font(Kit.body).foregroundStyle(Kit.muted) }
                    if let q = finder.followUp {
                        Text(q.text).font(Kit.headline).foregroundStyle(Kit.ink)
                        HStack(spacing: 8) { ForEach(q.options, id: \.self) { o in KitChip(text: o) { Task { await finder.reply(o, pro: store.pro) } } } }
                    }
                    if let a = finder.answer {
                        ForEach(a.notes, id: \.self) { Text($0).font(Kit.small).foregroundStyle(Kit.muted) }
                        if let pick = a.pick {
                            card(pick, sky: a.sky)
                            if !a.others.isEmpty { Text("Also worth it").font(Kit.headline).foregroundStyle(Kit.ink).padding(.top, 8) }
                            ForEach(a.others.prefix(6)) { card($0) }
                        }
                    } else if !finder.busy {
                        if let s = finder.status { Text(s).font(Kit.body).foregroundStyle(Kit.muted) }
                        if !finder.feed.isEmpty { Text("Near you").font(Kit.headline).foregroundStyle(Kit.ink).padding(.top, 8) }
                        ForEach(finder.feed) { card($0) }
                    }
                    footer
                }
                .padding(.horizontal, Kit.margin).padding(.bottom, 40)
            }
            .background(Kit.paper)
            .scrollDismissesKeyboard(.interactively)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(item: $open) { gem in
                PlaceView(gem: gem, line: finder.lines[gem.id], sky: finder.answer?.pick?.id == gem.id ? finder.answer?.sky : nil, wish: finder.answer?.wish ?? Wish(), finder: finder)
                    .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
            }
            .kitSheet(isPresented: $paywall) { Paywall() }
            .task {
                #if DEBUG
                Dump.useFixtures()
                if let sentence = Dump.open {
                    text = sentence; await finder.ask(sentence, pro: true)
                    open = finder.answer?.pick; return
                }
                #endif
                await finder.loadFeed(pro: store.pro)
            }
        }
    }

    private func submit() {
        let sentence = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return }
        Task { await finder.ask(sentence, pro: store.pro) }
    }

    private func card(_ gem: Gem, sky: SkyCall? = nil) -> some View {
        let allowed = FreeTier.canOpen(gem.id, pro: store.pro, openedToday: opened)
        return Button {
            if allowed { Opened.add(gem.id); opened = Opened.today(); open = gem } else { paywall = true }
        } label: {
            KitCard(shot: gem.shot, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.distance, gem.height].compactMap { $0 }.joined(separator: " · ")) {
                if let sky { Text("Above the clouds: \(sky.chance.rawValue) chance").font(Kit.inter(13, 600)).foregroundStyle(Kit.onPhoto)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(.ultraThinMaterial, in: .capsule) }
                if !allowed { Label("Pro", systemImage: "lock.fill").font(Kit.inter(13, 600)).foregroundStyle(Kit.onPhoto)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(.ultraThinMaterial, in: .capsule) }
            }
        }
        .buttonStyle(.plain)
        .matchedTransitionSource(id: gem.id, in: zoom)
    }

    private var footer: some View {
        let all = finder.feed + (finder.answer.map { [$0.pick].compactMap { $0 } + $0.others } ?? [])
        return VStack(alignment: .leading, spacing: 4) {
            if !store.pro { Text("\(max(0, FreeTier.gemsPerDay - opened.count)) of \(FreeTier.gemsPerDay) free places left today") }
            if all.contains(where: \.candidate.osm) { Text("Places: Apple Maps and \(OSM.credit)") }
            if all.contains(where: { $0.shot?.source == .commons }) { Text("Photos: Wikimedia Commons; each photo is credited on its page.") }
        }
        .font(Kit.tiny).foregroundStyle(Kit.muted).padding(.top, 8)
    }
}
