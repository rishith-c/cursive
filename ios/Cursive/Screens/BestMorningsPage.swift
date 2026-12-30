import SwiftUI

/// The next ten mornings around here, a small sky for each. The ones touched are listed, best first, the first one large.
struct BestMorningsPage: View {
    var finder: Finder
    /// Another town, looked at here only: Home stays where the person is.
    @State private var away: Mornings?
    var range = MorningsRange.all
    /// The days looked at; nil until one is touched, and then the best morning's day, or the weekend.
    @State private var picked: Date?
    @State private var sight = Sight.all
    @State private var opened: Finder.Opening?
    @State private var choosing = false
    @Environment(\.dynamicTypeSize) private var type
    private enum Sight: CaseIterable {
        case all, sunrise, clouds
        var name: String { switch self { case .all: tr("All"); case .sunrise: tr("Sunrise"); case .clouds: tr("Above clouds") } }
    }

    private var model: Mornings { away ?? finder.mornings }

    var body: some View {
        ScenePage(tall: 620) { SkyGround() } signs: {
            BackSign()
            Spacer(minLength: 0)
            Button { choosing = true } label: {
                HStack(spacing: Spacing.x8) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 15, weight: .medium)).accessibilityHidden(true)
                    Text(model.town ?? finder.city ?? tr("Near you")).kitType(.secondary, 600).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                }
            }
            .buttonStyle(GlassPill()).accessibilityHint(tr("Changes the town")).accessibilityIdentifier("town")
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Best mornings")).accessibilityAddTraits(.isHeader)
                switch model.state {
                case .looking: Text(tr("Checking the sky…")).kitType(.text).padding(.top, Spacing.x8)
                case .stopped(let sentence, let again):
                    Text(sentence).kitType(.text).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16).accessibilityIdentifier("morningsStopped")
                    if again { KitButton(text: tr("Try again"), style: .quiet) { Task { await model.load() } } }
                    else { KitButton(text: model.town == nil ? tr("Choose a town") : tr("Choose another town"), style: .quiet) { choosing = true } }
                case .found(let ranked, let centre, let now): list(ranked, centre, now)
                }
                Sources().padding(.top, Spacing.x16)
            }
            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .navigationDestination(item: $opened) { PlaceView(gem: $0.gem, sky: $0.sky, aim: $0.aim, finder: finder) }
        .kitSheet(isPresented: $choosing) { MorningsTown(away: $away) }
        .onChange(of: model.town) { picked = nil }
        .task { await finder.mornings.refresh() }
    }

    @ViewBuilder private func list(_ ranked: BestMornings.Ranked, _ centre: Mornings.Centre, _ now: Date) -> some View {
        let cal = Self.calendar(centre.zone), days = days(ranked, cal, now, centre.zone)
        let fits = { (m: BestMornings.Morning) in sight == .all || (m.sight != .none && (m.event == .aboveClouds) == (sight == .clouds)) }
        if centre.zone.secondsFromGMT(for: now) != TimeZone.current.secondsFromGMT(for: now) { Text(centre.town.map { tr("\($0) time") } ?? tr("Local time")).kitType(.secondary).foregroundStyle(Kit.soft) }
        DayStrip(each: ranked.each, seen: ranked.each.first { days.contains(cal.startOfDay(for: $0.date)) }?.id) { days.contains(cal.startOfDay(for: $0.date)) } faint: { m in
            sight != .all && !ranked.all.contains { cal.isDate($0.date, inSameDayAs: m.date) && fits($0) }
        } name: { Self.day($0.date, centre.zone) } said: { "\(Self.day($0.date, centre.zone)), \($0.short)" } choose: { picked = cal.startOfDay(for: $0.date) }
        .padding(.horizontal, -Kit.margin).padding(.top, Spacing.x16)
        Words(all: Sight.allCases, chosen: $sight) { $0.name }.padding(.top, Spacing.x24)
        // A day with nothing good shows the best there is of it, and says what is in the way.
        let good = ranked.all.filter { days.contains(cal.startOfDay(for: $0.date)) && fits($0) }
        let shown = good.isEmpty && sight == .all ? ranked.each.filter { days.contains(cal.startOfDay(for: $0.date)) } : good
        if let top = shown.first {
            first(top, centre).padding(.top, Spacing.x24)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(shown.dropFirst()) { m in
                    Button { open(m, centre) } label: { PlaceLine(gem: m.gem, at: m.date, line: "\(BestMornings.brief(m.date, now: Clock.now, zone: centre.zone)) · \(m.short)", icon: m.look.icon) }.buttonStyle(Pressed()).accessibilityIdentifier("morningRow")
                }
            }
            .padding(.top, Spacing.x16)
        } else { Text(tr("Nothing stands out")).kitType(.heading).padding(.top, Spacing.x32).accessibilityIdentifier("nothing") }
    }
    private func first(_ m: BestMornings.Morning, _ centre: Mornings.Centre) -> some View {
        Button { open(m, centre) } label: {
            VStack(alignment: .leading, spacing: Spacing.x16) {
                Scenery(gem: m.gem, at: m.date).frame(height: type.isAccessibilitySize ? 160 : 220).clipShape(RoundedRectangle(cornerRadius: Kit.radius, style: .continuous)).accessibilityHidden(true)
                    .overlay(alignment: .bottomTrailing) { CreditMark(shot: m.gem.shot).padding(Spacing.x4) }
                SceneWords(name: m.gem.name, when: BestMornings.brief(m.date, now: Clock.now, zone: centre.zone), icon: m.look.icon, line: m.short)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("morningFirst")
    }
    private func open(_ m: BestMornings.Morning, _ centre: Mornings.Centre) { opened = .init(gem: centre.placed(m.gem), aim: centre.aim(m), sky: centre.call(m)) }

    private func days(_ ranked: BestMornings.Ranked, _ cal: Calendar, _ now: Date, _ zone: TimeZone) -> Set<Date> {
        if let picked { return [picked] }
        if range == .weekend { let w = Set(BestMornings.weekend(ranked.each, now: now, zone: zone).map { cal.startOfDay(for: $0.date) }); if !w.isEmpty { return w } }
        return Set(ranked.list.prefix(1).map { cal.startOfDay(for: $0.date) })
    }
    private static func calendar(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    /// "Wed 30".
    private static func day(_ date: Date, _ zone: TimeZone) -> String { var f = Date.FormatStyle().weekday(.abbreviated).day(); f.timeZone = zone; return date.formatted(f) }
}

/// Any town, so it also plans a trip.
private struct MorningsTown: View {
    @Binding var away: Mornings?
    @State private var model = Mornings()
    @State private var town: Towns.Town?
    @FocusState private var typing: Bool
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x16) {
                Text(tr("Choose a town")).kitType(.heading).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                TownField(prompt: tr("Town"), icon: "magnifyingglass", town: town?.short ?? "", typing: $typing) { town = $0; choose() }
                if busy { Text(tr("Looking…")).kitType(.secondary).foregroundStyle(Kit.muted) }
                else if let p = model.townProblem {
                    Text(p).kitType(.secondary).foregroundStyle(Kit.ink)
                    if town != nil { KitButton(text: tr("Try again"), style: .quiet) { choose() } }
                }
                if away != nil { KitButton(text: tr("Back to near you"), style: .quiet) { away = nil; dismiss() } }
            }
            .padding(Spacing.margin).padding(.top, Spacing.x8)
        }
        .scrollBounceBehavior(.basedOnSize).presentationDetents([.large])
        .onAppear { typing = true }
        .onChange(of: model.town) { if $1 != nil { away = model; dismiss() } }
    }
    /// The page fills by itself: the sheet only waits until the town is known.
    private func choose() {
        guard let town, !busy else { return }
        busy = true
        Task { await model.choose(town.whole); busy = false }
    }
}
