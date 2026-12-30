import CoreLocation
import MapKit
import SwiftUI

/// Any place by its name while it is typed, or a wish in plain words: the field where Home's stands, a strip of the picture
/// behind it, and what fits underneath. It lies over the page it was opened from and stays there while a place is open, so
/// the way back leads to the same list.
struct SearchPage: View {
    var finder: Finder
    /// The picture of the page under it.
    var picture: Gem?
    var zoom: Namespace.ID
    var open: (Gem) -> Void
    /// The results of a wish are coming: show them.
    var results: () -> Void
    var workout: () -> Void
    var close: () -> Void

    @State private var text = ""
    @State private var places = PlaceSearch()
    /// The wish as it is understood, and the first places that answer it.
    @State private var wish: Wish?
    @State private var answers: [Gem] = []
    @State private var looking = false
    /// The row that is being opened.
    @State private var opening: String?
    @State private var lost: String?
    @State private var recent = Lookups.all
    @State private var pending: Task<Void, Never>?
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    static var prompt: String { tr("Search places") }

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// A name is meant, not a wish: something is called what is typed.
    private var named: Bool { places.hits.first.map { PlaceSearch.fit(words, $0.name) >= 2 } ?? false }
    /// The workout it asks for, read once for each change: "3 mile run".
    @State private var sport: OutingKind?
    /// The wish leads the list when every word speaks of one, or when nothing has that name.
    private var leads: Wish? { wish.flatMap { w in w.says && (!named || Wish.plain(words)) ? w : nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // The list comes in once, as one; from then on it changes in place.
                if words.isEmpty { ideas } else { VStack(alignment: .leading, spacing: 0) { found }.modifier(Arrives()) }
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.top, Spacing.x12).padding(.bottom, Spacing.x24)
        }
        .scrollDismissesKeyboard(.immediately).scrollBounceBehavior(.basedOnSize).fadesUnderClock()
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 60) }
        .background { backdrop }
        .overlay(alignment: .top) { field }
        .onAppear {
            typing = true; places.start(from: Here.known); Wish.prewarm()
            #if DEBUG
            if let i = Dump.args.firstIndex(of: "-type"), i + 1 < Dump.args.count { text = Dump.args[i + 1] }
            #endif
        }
        .onChange(of: text) { typed() }
        .accessibilityElement(children: .contain).accessibilityIdentifier("searchPage")
    }

    // MARK: The field

    private var field: some View {
        HStack(spacing: Spacing.x12) {
            HStack(spacing: Spacing.x8) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                ZStack(alignment: .leading) {
                    if text.isEmpty { Text(Self.prompt).kitType(.text, 450).foregroundStyle(Kit.muted).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) }
                    TextField("", text: $text).kitType(.text, 500).tint(Kit.accent).focused($typing).submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .onSubmit(go).accessibilityLabel(Self.prompt).accessibilityIdentifier("searchField")
                }
                if !text.isEmpty {
                    Button { text = ""; typing = true } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Kit.icon).frame(width: 44, height: 44).contentShape([.interaction, .accessibility], .rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(tr("Clear")).accessibilityIdentifier("clear")
                }
            }
            .foregroundStyle(Kit.ink).padding(.leading, Spacing.x16).padding(.trailing, text.isEmpty ? Spacing.x16 : Spacing.x4).frame(minHeight: 44)
            .glassEffect(.regular.interactive(), in: .capsule)
            .contentShape(.capsule).onTapGesture { typing = true }
            Button { typing = false; close() } label: { Text(tr("Cancel")).kitType(.text, 500).foregroundStyle(Kit.ink).lineLimit(1).fixedSize().frame(minHeight: 44).contentShape(.rect) }
                .buttonStyle(Pressed()).accessibilityIdentifier("cancelSearch")
        }
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The page's own picture, folded up to a strip behind the field.
    private var backdrop: some View {
        Kit.paper.overlay(alignment: .top) {
            ZStack {
                SkyGround(look: .clear)
                if let picture { Scenery(gem: picture).opacity(0.55) }
                LinearGradient(stops: [.init(color: Kit.paper.opacity(0.4), location: 0), .init(color: Kit.paper.opacity(0.3), location: 0.45), .init(color: Kit.paper, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .frame(height: 221).clipped()
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }

    // MARK: Before anything is typed

    @ViewBuilder private var ideas: some View {
        ForEach(Self.ideas(finder), id: \.words) { idea in
            Button { ask(idea.words) } label: { line(idea.icon, Finder.word(idea.words)) }.accessibilityIdentifier("idea")
        }
        if !recent.isEmpty {
            Kit.line.frame(height: 1).padding(.top, Spacing.x16)
            HStack {
                Text(tr("Recent")).font(Kit.font("Manrope", 19, 700, .title3)).tracking(Tongue.latin ? -0.7 : 0).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.x8)
                Button { Lookups.all = []; withAnimation(.easeOut(duration: 0.15)) { recent = [] } } label: { Text(tr("Clear")).kitType(.secondary, 500).foregroundStyle(Kit.muted).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect) }
                    .accessibilityLabel(tr("Clear recent places")).accessibilityIdentifier("clearRecent")
            }
            .padding(.top, Spacing.x16)
            ForEach(recent) { gem in
                Button { show(gem) } label: {
                    HStack(spacing: Spacing.x16) {
                        Image(systemName: "clock").font(.system(size: 19, weight: .regular)).foregroundStyle(Kit.soft).frame(width: 28).accessibilityHidden(true)
                        Text(gem.name).font(Kit.font("Manrope", 17, 670, .body)).tracking(Tongue.latin ? -0.5 : 0)
                        Spacer(minLength: 0)
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 49, alignment: .leading).contentShape(.rect).matchedTransitionSource(id: gem.id, in: zoom)
                }
                .accessibilityIdentifier("recent")
            }
        }
    }
    private func line(_ icon: String, _ words: String) -> some View {
        HStack(spacing: Spacing.x16) {
            Image(systemName: icon).font(.system(size: 21, weight: .regular)).foregroundStyle(Kit.soft).frame(width: 28).accessibilityHidden(true)
            Text(words).kitType(.text, 470)
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(.rect)
    }
    /// What the land here allows, and something to do. In English, as `Wish` and `Request` read them; `Finder.word` shows them.
    static func ideas(_ finder: Finder) -> [(icon: String, words: String)] {
        let see = Finder.wishes(finder.feed + finder.more + finder.peaks, ground: finder.ground).filter { $0 != "Easy and pretty" }.prefix(3)
        return see.map { (icon($0), $0) } + [("figure.run", Say.units == .miles ? "3 mile run" : "5 km run")]
    }
    private static func icon(_ wish: String) -> String {
        let w = wish.lowercased()
        return w.contains("cloud") ? "cloud.fog" : w.contains("sunset") ? "sunset" : w.contains("sunrise") ? "sunrise" : w.contains("beach") ? "beach.umbrella" : w.contains("waterfall") ? "water.waves.and.arrow.down" : "leaf"
    }

    // MARK: While it is typed

    @ViewBuilder private var found: some View {
        if let sport {
            Button { begin() } label: { first(sport.icon, [words]) }.accessibilityIdentifier("wish")
        } else if let w = leads {
            Button { ask() } label: { first(w.kinds.first?.icon ?? "magnifyingglass", w.parts) }.accessibilityHint(tr("Shows every place that fits")).accessibilityIdentifier("wish")
            ForEach(answers) { gem in
                Button { show(gem) } label: { PlaceHit(gem: gem, name: gem.name, typed: "", detail: Self.detail(gem), large: true).matchedTransitionSource(id: gem.id, in: zoom) }.accessibilityIdentifier("answer")
            }
            if looking, answers.isEmpty { ProgressView().tint(Kit.ink).frame(maxWidth: .infinity, minHeight: 76) }
        }
        // Beside a workout or a wish only what is called just that.
        let hits = sport != nil ? places.hits.filter { PlaceSearch.fit(words, $0.name) >= 2 } : leads == nil ? places.hits : places.hits.filter { h in PlaceSearch.fit(words, h.name) > 0 && !answers.contains { $0.name == h.name } }
        if !hits.isEmpty, leads != nil || sport != nil { Kit.line.frame(height: 1).padding(.vertical, Spacing.x8) }
        ForEach(hits) { hit in
            Button { take(hit) } label: { row(hit) }.disabled(opening != nil).accessibilityIdentifier("hit")
        }
        if let lost { Text(lost).kitType(.text).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16) }
        else if hits.isEmpty, leads == nil, sport == nil, places.settled { nothing }
        // Rows of our own places name their source where they stand.
        if hits.contains(where: { if case .ours = $0.what { true } else { false } }) || !answers.isEmpty { Sources(weather: false).padding(.top, Spacing.x8) }
    }
    /// The whole wish as the first row, with the one dark sign of the page.
    private func first(_ icon: String, _ parts: [String]) -> some View {
        HStack(spacing: Spacing.x12) {
            Image(systemName: icon).font(.system(size: 21, weight: .regular)).frame(width: 34).accessibilityHidden(true)
            Text(parts.joined(separator: " · ")).kitType(.text, 680).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.x8)
            Image(systemName: "arrow.forward").font(.system(size: 16, weight: .medium)).foregroundStyle(Kit.paper).frame(width: 34, height: 34).background(Circle().fill(Kit.ink)).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 68, alignment: .leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func row(_ hit: PlaceSearch.Hit) -> some View {
        switch hit.what {
        case .ours(let gem): PlaceHit(gem: gem, name: hit.name, typed: words, detail: Self.detail(gem, hit.place)).matchedTransitionSource(id: gem.id, in: zoom)
        case .maps: PlaceHit(name: hit.name, typed: words, detail: [Kind(named: hit.name)?.name, hit.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "), icon: Kind(named: hit.name) ?? .place, busy: opening == hit.id)
        case .town(let t): PlaceHit(name: hit.name, typed: words, detail: t.land.isEmpty ? tr("Places nearby") : PlaceSearch.brief(t.land, home: []), icon: nil, busy: opening == hit.id)
        }
    }
    /// "Peak · CA · 41 min · 34 mi".
    private static func detail(_ gem: Gem, _ place: String = "") -> String {
        [gem.kind == .place ? "" : gem.kind.name, place, gem.reach].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    /// Nothing has that name and no word of it is known here: it can still be asked, and the phone's own model may read it.
    private var nothing: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            if places.failed { Text(tr("You are offline, so places cannot be looked up.")).kitType(.text).foregroundStyle(Kit.muted) }
            else if looking { ProgressView().tint(Kit.ink).frame(maxWidth: .infinity, minHeight: 76) }
            else {
                Text(tr("No place by that name")).kitType(.heading)
                Text(tr("Try its full name, or say what you want to see.")).kitType(.text).foregroundStyle(Kit.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16)
    }

    // MARK: What it does

    private func typed() {
        pending?.cancel(); lost = nil; opening = nil
        let now = words
        sport = now.isEmpty ? nil : Request.workout(now)?.kind
        places.ask(now)
        guard !now.isEmpty, sport == nil else { wish = nil; answers = []; looking = false; return }
        let read = Wish.template(now)
        // The rows of a wish that only gained a letter stay until the new ones are here.
        if read != wish { let same = read.want == wish?.want && read.mood == wish?.mood; wish = read; if !same { answers = [] } }
        looking = false
        pending = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            var w = read
            // No word of it is known here, and nothing has that name: the phone's own model reads it.
            if !w.says {
                for _ in 0..<15 where !places.settled { try? await Task.sleep(for: .milliseconds(100)) }
                guard !Task.isCancelled, places.hits.isEmpty, now.split(separator: " ").count > 1 else { return }
                looking = true
                let (model, by) = await Wish.read(now)
                guard !Task.isCancelled else { return }
                looking = false
                guard by, model.says else { return }
                w = model; wish = model
            }
            guard !named || Wish.plain(now) else { return }
            looking = true
            let here = await Here.now()
            if w.near != nil { w.spot = await Wish.Spot.find(w, from: here) }
            guard !Task.isCancelled else { return }
            guard let centre = here ?? w.spot?.location else { looking = false; return }
            if w.spot != nil { wish = w }
            let rows = await Asker.rows(w, byModel: false, here: centre, finder: GemFinder())
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.15)) { answers = Array(rows.gems.prefix(5)); looking = false }
        }
    }
    /// The Search key: a workout begins, a wish is asked, a name is opened.
    private func go() {
        guard !words.isEmpty else { return }
        // The last letter and the key can come in the same moment, and the letter is then told after the key.
        if places.asked != words { typed() }
        if sport != nil { begin(); return }
        if Wish.plain(words) { ask(); return }
        Task {
            for _ in 0..<15 where !places.settled { try? await Task.sleep(for: .milliseconds(100)) }
            if named, let hit = places.hits.first { take(hit) } else if wish?.says == true { ask() } else if let hit = places.hits.first { take(hit) } else { ask() }
        }
    }
    private func ask(_ idea: String? = nil) {
        let sentence = idea ?? words
        guard !sentence.isEmpty else { return }
        if let idea, Request.workout(idea) != nil { begin(idea); return }
        typing = false; pending?.cancel()
        let read = idea == nil ? wish : nil
        Task { if let read, read.says { await finder.ask(sentence, as: read) } else { await finder.ask(sentence) } }
        results()
    }
    private func begin(_ idea: String? = nil) {
        guard let w = Request.workout(idea ?? words) else { return }
        typing = false
        WorkoutDraft.prepare(w.kind, metres: w.metres, seconds: w.seconds)
        workout()
    }
    private func show(_ gem: Gem) {
        typing = false; pending?.cancel()
        Lookups.add(gem)
        open(gem)
        // Behind the page that opens, so the list does not jump.
        Task { try? await Task.sleep(for: .milliseconds(600)); recent = Lookups.all }
    }
    private func take(_ hit: PlaceSearch.Hit) {
        switch hit.what {
        case .ours(let gem): show(gem)
        case .maps:
            guard let c = places.completion(hit), opening == nil else { return }
            opening = hit.id
            Task {
                let item = try? await MKLocalSearch(request: .init(completion: c)).start().mapItems.first
                guard opening == hit.id else { return }
                guard let item else { opening = nil; lost = tr("\(hit.name) could not be opened just now."); return }
                let gem = await GemFinder.whole(item, name: hit.name, here: Here.known)
                guard opening == hit.id else { return }
                opening = nil; show(gem)
            }
        case .town(let t):
            typing = false; pending?.cancel()
            var w = Wish(); w.near = t.whole; w.said = true
            Task { await finder.ask(t.short, as: w) }
            results()
        }
    }
}

/// Fades in and comes down a little, once, as one piece.
private struct Arrives: ViewModifier {
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(here ? 1 : 0).offset(y: here || still ? 0 : -6)
            .onAppear { withAnimation(still ? .linear(duration: 0.08) : .timingCurve(0.2, 0, 0, 1, duration: 0.15)) { here = true } }
    }
}

/// A place in the list while it is looked for: its photo or its kind's sign, its name with the letters typed in bold, and where
/// it is.
struct PlaceHit: View {
    var gem: Gem?
    var name: String, typed: String, detail: String
    /// The kind whose sign stands for a photo; nil is a town.
    var icon: Kind?
    var large = false, busy = false
    @State private var shot: Shot?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: Spacing.x16) {
            tile.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(Self.marked(name, typed)).tracking(Tongue.latin ? -0.5 : 0).lineLimit(type.isAccessibilitySize ? 4 : 1).truncationMode(.tail)
                if !detail.isEmpty { Text(detail).kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(type.isAccessibilitySize ? 4 : 1) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if busy { ProgressView().tint(Kit.ink) } else { Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true) }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: large ? 76 : 70, alignment: .leading).contentShape([.interaction, .accessibility], .rect)
        .accessibilityElement(children: .combine)
        .task(id: gem?.candidate.photoFile) {
            guard let c = gem?.candidate, c.photoFile != nil else { return }
            shot = Photos.cached(c)
            if shot?.waiting ?? true, let sharp = await Photos.fetch(c, width: Photos.width(for: 56, scale: 3), ahead: true) { withAnimation(.easeOut(duration: 0.2)) { shot = sharp } }
        }
    }
    @ViewBuilder private var tile: some View {
        let w: CGFloat = large ? 56 : 46, h: CGFloat = large ? 50 : 46, k = gem?.kind ?? icon, look = Self.look(k)
        if let shot { Photo(shot: shot).frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
        else {
            Image(systemName: k?.icon ?? "building.2").font(.system(size: 19, weight: .regular)).foregroundStyle(look.sign).frame(width: 46, height: 46).background(Circle().fill(look.ground)).frame(width: w, height: h)
        }
    }
    /// Green for land, blue for water, sand for what people built.
    private static func look(_ kind: Kind?) -> (ground: Color, sign: Color) {
        switch kind {
        case .waterfall, .hotSpring, .geyser, .spring, .swim, .lake, .river, .wetland, .beach, .island, .cape, .pier: (Color(hex: "#e8f0f4"), Color(hex: "#375364"))
        case nil, .cafe, .bakery, .thrift, .records, .gear, .lighthouse, .bridge, .historicSite: (Color(hex: "#f1eee6"), Color(hex: "#605948"))
        default: (Color(hex: "#eaf0e9"), Color(hex: "#40594b"))
        }
    }
    /// The beginning of each word that was typed stands out.
    static func marked(_ name: String, _ typed: String) -> AttributedString {
        var s = AttributedString(name)
        s.font = Kit.font("Manrope", 17.5, 620, .body)
        let bold = Kit.font("Manrope", 17.5, 800, .body)
        for w in PlaceSearch.words(typed) {
            var from = name.startIndex
            while let r = name.range(of: w, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], range: from..<name.endIndex) {
                if r.lowerBound == name.startIndex || !name[name.index(before: r.lowerBound)].isLetter {
                    if let a = AttributedString.Index(r.lowerBound, within: s), let b = AttributedString.Index(r.upperBound, within: s) { s[a..<b].font = bold }
                    break
                }
                from = r.upperBound
            }
        }
        return s
    }
}
