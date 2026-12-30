import SwiftUI

extension Tally {
    /// Everything this person holds, in the units they read.
    var records: [Record] { Record.all(all, now: now, calendar: .current, units: Say.units, feet: Say.feet) }
}

extension Record {
    /// "Fastest 5 km", "Fastest 2,000 ft climb", "Longest hike", "Fastest East Peak hike".
    @MainActor func name(_ outing: Outing?) -> String {
        switch what {
        case .stretch(let s): return s.climbs ? tr("Fastest \(Say.length(s)) climb") : tr("Fastest \(Say.length(s))")
        case .far: return switch kind { case .run: tr("Longest run"); case .walk: tr("Longest walk"); case .hike: tr("Longest hike"); case .ride: tr("Longest ride") }
        case .high: return tr("Biggest climb")
        case .long: return tr("Longest moving time")
        case .way:
            let place = outing?.placeName.bare ?? ""
            return switch kind { case .run: tr("Fastest \(place) run"); case .walk: tr("Fastest \(place) walk"); case .hike: tr("Fastest \(place) hike"); case .ride: tr("Fastest \(place) ride") }
        }
    }
    /// How much better than the one before, in seconds or metres.
    @MainActor private var by: Double? { gain(Say.units, feet: Say.feet) }
    @MainActor func words(_ m: Mark) -> String {
        switch what {
        case .stretch, .way: Say.best(m.value, by: by)
        case .far: Say.far(m.value)
        case .high: Say.height(m.value)
        case .long: Say.long(m.value)
        }
    }
    /// "42 s faster", "1.2 mi farther". Nil for the first of its kind: it is the one to beat.
    @MainActor var better: String? {
        by.map { by in
            switch what {
            case .stretch, .way: tr("\(Say.ahead(by)) faster")
            case .far: tr("\(Say.far(by)) farther")
            case .high: tr("\(Say.height(by)) more")
            case .long: tr("\(Say.ahead(by)) longer")
            }
        }
    }
    @MainActor var day: String { Say.day(best.date, weekday: false, zone: best.zone ?? .current) }
}

/// Every personal record, sport by sport: large the two that say most about it, and small all the others.
struct RecordsPage: View {
    /// As the design lists them.
    private static let kinds: [OutingKind] = [.hike, .run, .walk, .ride]
    var body: some View {
        Tallied { t in
            let all = t.records
            PaperPage(title: tr("Personal records")) {
                if all.isEmpty { NothingYet(icon: "stopwatch", words: tr("Record an outing to start."), way: .workout) }
                VStack(alignment: .leading, spacing: Spacing.x24) {
                    ForEach(Self.kinds.filter { k in all.contains { $0.kind == k } }, id: \.self) { kind in sport(kind, all, t.outing) }
                }
            }
        }
    }
    private func sport(_ kind: OutingKind, _ all: [Record], _ outing: @escaping (UUID) -> Outing?) -> some View {
        let telling = Record.telling(all, kind), others = all.filter { r in r.kind == kind && !telling.contains { $0.id == r.id } }, first = (telling + others).first?.id
        return VStack(alignment: .leading, spacing: 0) {
            Text(kind.name).kitType(.heading, 700).accessibilityAddTraits(.isHeader)
            ForEach(telling + others) { r in
                if let o = outing(r.best.outing) {
                    NavigationLink { OutingView(outing: o) } label: { RecordRow(record: r, outing: o, large: telling.contains { $0.id == r.id }) }
                        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("record")
                        .overlay(alignment: .top) { if r.id != first { Hairline() } }
                }
            }
        }
    }
}

/// The latest three records, and the way to all of them. Nothing at all before the first outing.
struct RecordsPart: View {
    /// All there are.
    var records: [Record], now: Date
    var outing: (UUID) -> Outing?
    var body: some View {
        if !records.isEmpty {
            let latest = Record.glance(records)
            VStack(alignment: .leading, spacing: 0) {
                PartLink(title: tr("Personal records"), more: tr("All")) { RecordsPage() }.accessibilityIdentifier("records")
                ForEach(latest) { r in
                    if let o = outing(r.best.outing) {
                        // Only the last one that beat something is new, and only for a week.
                        let new = r.id == latest.first?.id && r.beaten != nil && now.timeIntervalSince(r.best.date) < 7 * 86_400
                        NavigationLink { OutingView(outing: o) } label: { RecordLine(record: r, outing: o, new: new) }
                            .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("record")
                            .overlay(alignment: .top) { if r.id != latest.first?.id { Hairline() } }
                    }
                }
            }
        }
    }
}

/// A record in full: what it is, the best there is and by how much it was better, where and when. The large one is to be read from
/// afar, the small one stands among many.
struct RecordRow: View {
    var record: Record, outing: Outing
    var large = true
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let tall = type.isAccessibilitySize
        Group {
            if large {
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    name
                    side(tall) {
                        Text(record.words(record.best)).kitType(.title).lineLimit(1).minimumScaleFactor(0.6)
                        if !tall { Spacer(minLength: 0) }
                        better
                    }
                    HStack(spacing: Spacing.x8) {
                        Text(([place, record.day] as [String?]).compactMap { $0 }.joined(separator: " · ")).kitType(.secondary).foregroundStyle(Kit.muted)
                        Image(systemName: "chevron.forward").font(.system(size: 12, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                    }
                }
                .padding(.vertical, Spacing.x16)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    side(tall) {
                        name
                        if !tall { Spacer(minLength: Spacing.x8) }
                        Text(record.words(record.best)).figures().fixedSize()
                    }
                    side(tall) {
                        better
                        Text(record.better == nil || tall ? record.day : "· " + record.day).kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                }
                .padding(.vertical, Spacing.x12)
            }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }
    private var name: some View { Text(record.name(outing)).kitType(.text) }
    @ViewBuilder private var better: some View { if let better = record.better { Text(better).figures(.secondary, 620).foregroundStyle(Kit.accent) } }
    private func side(_ tall: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        (tall ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: large ? Spacing.x8 : Spacing.x4))) { content() }
    }
    /// The place, where there was one. A way to a place has it in its name: there the length tells two ways apart.
    private var place: String? { if case .way = record.what { Say.far(outing.metres) } else { outing.placed ? outing.placeName.bare : nil } }
}

/// A record in one line: what it is, the best there is, and when.
struct RecordLine: View {
    var record: Record, outing: Outing
    var new = false
    /// Said at the end in place of the day.
    var end: String?
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x8))) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                Text(record.name(outing)).kitType(.text).fixedSize(horizontal: false, vertical: true)
                if new { Text(tr("New")).kitType(.fine, 680).foregroundStyle(Kit.accent).fixedSize() }
            }
            if !large { Spacer(minLength: 0) }
            Text(record.words(record.best)).figures().fixedSize()
            Text(end ?? record.day).kitType(.secondary).monospacedDigit().foregroundStyle(end == nil ? Kit.muted : Kit.accent).fixedSize().frame(minWidth: large ? nil : 60, alignment: .trailing)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
    }
}

/// The record the outing just finished has set, said once: what it is, by how much, and the two beside each other as bars of one
/// scale. A first of its kind beats nothing and is not announced. Nothing at all when there is none.
struct NewRecord: View {
    /// The outing just finished. Ask only then: an older record is never announced.
    var outing: UUID
    @State private var new: [Record] = []
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var still
    /// The last outing whose records were said.
    private static let key = "recordSaid"

    var body: some View {
        Tallied { t in
            VStack(alignment: .leading, spacing: 0) {
                // Its gap is its own: without a record there is none.
                if let first = new.first, let o = t.outing(outing) {
                    NewRecordBody(record: first, outing: o, here: here || still).padding(.top, Spacing.x32)
                    // The others in a line each, and never more than two.
                    ForEach(new.dropFirst().prefix(2)) { r in RecordLine(record: r, outing: o, end: r.better).overlay(alignment: .top) { Hairline() }.padding(.top, r.id == new.dropFirst().first?.id ? Spacing.x24 : 0) }
                }
            }
            .opacity(here ? 1 : 0).accessibilityIdentifier("newRecord")
            .task(id: t.looked) {
                guard new.isEmpty, t.looked, UserDefaults.standard.string(forKey: Self.key) != outing.uuidString else { return }
                // A badge from the same outing has its own stitch.
                let quiet = !Badge.fresh(t.awards, from: outing).isEmpty
                new = Record.beaten(by: outing, t.records)
                guard !new.isEmpty else { return }
                // The page has come to rest first.
                _ = try? await Task.sleep(for: .seconds(0.45))
                withAnimation(still ? .easeOut(duration: 0.12) : .timingCurve(0.22, 0.65, 0.3, 1, duration: 0.5)) { here = true }
                UserDefaults.standard.set(outing.uuidString, forKey: Self.key)
                if !quiet { Haptics.play(.stitch) }
            }
        }
    }
}

/// The new one and the one it beat.
struct NewRecordBody: View {
    var record: Record, outing: Outing
    /// The bars are as long as they become.
    var here = true
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let new = record.best.value, old = record.beaten?.value ?? new, most = max(new, old, 1), large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("New personal record")).kitType(.heading, 700).accessibilityAddTraits(.isHeader)
            Text(record.name(outing)).kitType(.text).padding(.top, Spacing.x4)
            row(large) {
                Text(record.words(record.best)).kitType(.hero).lineLimit(1).minimumScaleFactor(0.6)
                if !large { Spacer(minLength: 0) }
                if let better = record.better { Text(better).figures(.secondary, 620).foregroundStyle(Kit.accent) }
            }
            .padding(.top, Spacing.x12)
            bar(new / most, Kit.accent).padding(.top, Spacing.x8)
            if let beaten = record.beaten {
                row(large) {
                    Text(tr("Previous best")).kitType(.secondary).foregroundStyle(Kit.muted)
                    if !large { Spacer(minLength: 0) }
                    Text(record.words(beaten)).figures()
                }
                .padding(.top, Spacing.x16)
                bar(old / most, Color(hex: "#B5C6D5")).padding(.top, Spacing.x8)
            }
        }
        .foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private func row(_ large: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x8))) { content() }
    }
    private func bar(_ part: Double, _ color: Color) -> some View {
        GeometryReader { g in Capsule().fill(color).frame(width: max(12, g.size.width * (here ? part : 0))) }.frame(height: 12).accessibilityHidden(true)
    }
}
