import SwiftUI

/// A week at a glance: the days of the goal, how long each day was, and how often, how long, how far and how high it was, beside
/// the week before. A finger drawn along the days, or the arrows, lead to every earlier week.
struct SnapshotPage: View {
    @AppStorage(Goal.key) private var stored: Data?
    /// The first day of the week that is shown. Nil is the running one.
    @State var start: Date?
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var still
    /// Where a finger began, and where it is.
    @State private var drawn: (from: CGFloat, to: CGFloat)?

    var body: some View {
        Tallied { t in
            let weeks = Snapshot.all(t.all, goal: Goal.stored(stored), now: t.now, calendar: .current), at = start.flatMap { s in weeks.firstIndex { $0.start == s } } ?? 0
            PaperPage(title: tr("Weekly snapshot"), signs: { if weeks[at].sum.outings > 0 { ShareWeek(week: weeks[at]) { Image(systemName: "square.and.arrow.up") }.buttonStyle(Circled()) } }) {
                week(weeks[at], t.now, before: at + 1 < weeks.count ? { go(to: weeks[at + 1]) } : nil, after: at > 0 ? { go(to: weeks[at - 1]) } : nil)
            }
        }
    }

    @ViewBuilder private func week(_ w: Snapshot, _ now: Date, before: (() -> Void)?, after: (() -> Void)?) -> some View {
        Turner(name: w.running ? tr("This week") : Say.span(w.start, w.end, year: !Calendar.current.isDate(w.start, equalTo: now, toGranularity: .year)), before: before, after: after)
        SnapshotGoal(week: w).padding(.top, Spacing.x24)
        SnapshotNews(week: w).padding(.top, Spacing.x32)
        WeekBars(days: w.days, now: now).padding(.top, Spacing.x16).contentShape(.rect)
            .gesture(Sideways(on: { drawn = (drawn?.from ?? $0.x, $0.x) }, off: { drawn = nil }, flung: { more in
                guard let drawn else { return }
                let way = (drawn.to - drawn.from + more) * (direction == .rightToLeft ? -1 : 1)
                // Drawn towards the end of the line, the week before comes in, as a page is turned back.
                if way > 60 { before?() } else if way < -60 { after?() }
            }))
            .accessibilityElement(children: .contain).accessibilityIdentifier("week")
        SnapshotTable(week: w).padding(.top, Spacing.x48)
    }
    private func go(to w: Snapshot) { withAnimation(still ? nil : .easeOut(duration: 0.25)) { start = w.start } }
}

/// How many of the wanted days somebody was out, and the way to change how many are wanted. Nobody kept what was wanted in an
/// earlier week, so that one says its days alone.
private struct SnapshotGoal: View {
    var week: Snapshot
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let goal = week.days(of: week.goal), large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
            HStack(spacing: Spacing.x8) {
                Text(goal.map { tr("\("\(week.out)") of \($0) days") } ?? Say.days(week.out)).kitType(.title).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                if week.met { Image(systemName: "checkmark").font(.system(size: 22, weight: .semibold)).foregroundStyle(Kit.accent).accessibilityHidden(true) }
            }
            .foregroundStyle(Kit.ink).accessibilityElement(children: .combine).accessibilityIdentifier("goalSoFar")
            if !large { Spacer(minLength: 0) }
            if week.running {
                NavigationLink { WeekPage() } label: {
                    HStack(spacing: Spacing.x4) {
                        Text(goal == nil ? tr("Set a goal") : tr("Weekly goal")).kitType(.secondary, 600)
                        Image(systemName: "chevron.forward").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(goal == nil ? Kit.accent : Kit.ink).fixedSize().frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(Pressed()).accessibilityIdentifier("goal")
            }
        }
        .frame(minHeight: 44)
    }
}

/// What the bars measure, and how the week stands beside the one before, where there is something to say.
private struct SnapshotNews: View {
    var week: Snapshot
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) { unit.fixedSize(); Spacer(minLength: Spacing.x8); if let news { Text(news).kitType(.secondary, 600).foregroundStyle(Kit.accent).fixedSize() } }
            VStack(alignment: .leading, spacing: Spacing.x4) { if let news { Text(news).kitType(.secondary, 600).foregroundStyle(Kit.accent) }; unit }.fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var unit: some View { Text(tr("Time in minutes")).kitType(.secondary).foregroundStyle(Kit.muted) }
    private var news: String? {
        guard let more = week.more, more != 0 else { return nil }
        let by = Say.long(Double(abs(more)) * 60)
        return week.running ? tr("\(by) more than last week") : more > 0 ? tr("\(by) more than the week before") : tr("\(by) less than the week before")
    }
}

/// How often, how long, how far and how high, beside the same of the week before.
private struct SnapshotTable: View {
    var week: Snapshot
    @Environment(\.dynamicTypeSize) private var type
    private struct Line: Identifiable { var name: String, now: String, before: String; var id: String { name } }
    private var lines: [Line] {
        let a = week.sum, b = week.before
        return [Line(name: tr("Activities"), now: "\(a.outings)", before: "\(b.outings)"), Line(name: tr("Moving time"), now: Say.long(a.moving), before: Say.long(b.moving)),
                Line(name: tr("Distance"), now: Say.far(a.metres), before: Say.far(b.metres))]
            + (max(a.climb, b.climb) >= 1 ? [Line(name: tr("Climb"), now: Say.height(a.climb), before: Say.height(b.climb))] : [])
    }
    var body: some View {
        // By the calendar: a week in which the clocks change is an hour longer or shorter.
        func earlier(_ d: Date) -> Date { Calendar.current.date(byAdding: .day, value: -7, to: d) ?? d }
        let before = Say.span(earlier(week.start), earlier(week.end)), compared = week.before.outings > 0, large = type.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) {
            if compared, !large {
                HStack(spacing: Spacing.x8) {
                    Spacer(minLength: 0)
                    Text(Say.span(week.start, week.end)).frame(width: 114, alignment: .trailing)
                    Text(before).frame(width: 104, alignment: .trailing)
                }
                .kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(1).minimumScaleFactor(0.7).padding(.bottom, Spacing.x12).accessibilityHidden(true)
            }
            ForEach(lines) { l in
                Hairline()
                (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x8))) {
                    Text(l.name).kitType(.text).fixedSize(horizontal: false, vertical: true)
                    if !large { Spacer(minLength: 0) }
                    Text(l.now).kitType(.heading).monospacedDigit().frame(width: large || !compared ? nil : 114, alignment: .trailing)
                    // One under the other there is no heading to say which week it is.
                    if compared { Text(large ? before + " · " + l.before : l.before).kitType(large ? .secondary : .text).monospacedDigit().foregroundStyle(Kit.muted).frame(width: large ? nil : 104, alignment: .trailing) }
                }
                .foregroundStyle(Kit.ink).lineLimit(large ? nil : 1).minimumScaleFactor(0.7).padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel(l.name).accessibilityValue(l.now + (compared ? ". " + before + Tongue.comma + l.before : "")).accessibilityIdentifier("snapshotLine")
            }
        }
    }
}
