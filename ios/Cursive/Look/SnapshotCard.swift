import CoreTransferable
import SwiftUI

/// This week in two lines: how many of the wanted days somebody was out, and how often, how long and how far. A tap opens the
/// week, and the sign beside it sends it as a picture.
struct SnapshotCard: View {
    var week: Snapshot
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        HStack(alignment: .top, spacing: Spacing.x8) {
            VStack(alignment: .leading, spacing: 0) {
                // Without a goal the first line leads to where one is set.
                NavigationLink { if week.days(of: week.goal) == nil { WeekPage() } else { SnapshotPage() } } label: { heading }.accessibilityIdentifier("goal")
                NavigationLink { SnapshotPage() } label: { line }.accessibilityIdentifier("snapshot")
            }
            .buttonStyle(Pressed())
            if week.sum.outings > 0 { ShareWeek(week: week) { Image(systemName: "square.and.arrow.up").font(.system(size: 21)).foregroundStyle(Kit.ink).frame(width: 44, height: 44) }.buttonStyle(Pressed()).padding(.trailing, -Spacing.x8) }
        }
    }
    private var heading: some View {
        HStack(spacing: Spacing.x8) {
            Whole(week.days(of: week.goal).map { tr("\("\(week.out)") of \($0) days this week") } ?? tr("Set a goal")).kitType(.heading, 700)
            Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(minHeight: 36).contentShape(.rect)
    }
    private var line: some View {
        Text(Say.activities(week.sum.outings) + " · " + Say.long(week.sum.moving) + " · " + Say.far(week.sum.metres)).kitType(.text).monospacedDigit().foregroundStyle(Kit.ink)
            .multilineTextAlignment(.leading).lineLimit(type.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading).contentShape(.rect)
    }
}

extension Snapshot {
    /// How many days a week are wanted. Nil without such a goal.
    func days(of goal: Goal?) -> Int? { goal.flatMap { $0.measure == .days ? min(7, max(1, Int($0.amount))) : nil } }
    /// As many days as were wanted.
    var met: Bool { days(of: goal).map { out >= $0 } ?? false }
}

/// The seven days of a week side by side, each as high as it was long, with its minutes over it. A day without is a pale line.
struct WeekBars: View {
    var days: [OutDay], now: Date
    /// The highest bar, and how wide and round each is.
    var tall: CGFloat = 125, wide: CGFloat = 36
    /// On a picture there are no minutes: the whole is said beside it.
    var numbers = true
    @Environment(\.dynamicTypeSize) private var type
    private static let none = Color(hex: "#CCD8E1")

    var body: some View {
        let long = days.map { Totals($0.efforts).moving }, most = max(1_800, long.max() ?? 0)
        if numbers, type.isAccessibilitySize {
            // At the largest text sizes each day is a line of its own. The days to come have nothing to say yet.
            VStack(alignment: .leading, spacing: Spacing.x12) { ForEach(days.filter { $0.date <= now }) { d in line(d) } }
        } else {
            HStack(alignment: .bottom, spacing: numbers ? Spacing.x8 : 0) {
                ForEach(days.indices, id: \.self) { i in bar(days[i], long[i], most).frame(maxWidth: .infinity) }
            }
            // As high as it is: the name under the highest bar is not to be squeezed.
            .fixedSize(horizontal: false, vertical: true).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }
    private func bar(_ d: OutDay, _ long: Double, _ most: Double) -> some View {
        let out = long > 0, today = Calendar.current.isDate(d.date, inSameDayAs: now)
        return VStack(spacing: Spacing.x8) {
            if numbers, out { Text("\(Snapshot.minutes(long))").figures(.secondary, 620).foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.7) }
            RoundedRectangle(cornerRadius: out ? wide / 4 : 2, style: .continuous).fill(out ? Kit.accent : Self.none).frame(height: out ? max(wide / 2, tall * long / most) : 4).frame(maxWidth: wide)
            Text(d.date.formatted(.dateTime.weekday(.abbreviated))).kitType(.fine, today && numbers ? 700 : 500).foregroundStyle(today && numbers ? Kit.accent : out ? Kit.ink : Kit.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Say.day(d.date)).accessibilityValue(Say.heard(Totals(d.efforts))).accessibilityIdentifier("dayBar")
        .accessibilityHidden(d.date > now)
    }
    private func line(_ d: OutDay) -> some View {
        let sum = Totals(d.efforts)
        return VStack(alignment: .leading, spacing: 0) {
            Text(Say.date(d.date, now: now)).kitType(.secondary).foregroundStyle(Kit.muted)
            Text(sum.outings > 0 ? Say.done(sum) : tr("No outing")).figures().foregroundStyle(sum.outings > 0 ? Kit.ink : Kit.muted)
        }
        .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine).accessibilityIdentifier("dayBar")
    }
}

/// Sends a week as a picture.
struct ShareWeek<Face: View>: View {
    var week: Snapshot
    @ViewBuilder var face: () -> Face
    var body: some View {
        let picture = SnapshotPicture(week: week)
        ShareLink(item: picture, preview: SharePreview(Say.span(week.start, week.end), image: picture)) { face() }.accessibilityLabel(tr("Share")).accessibilityIdentifier("shareWeek")
    }
}

/// A week as a picture to send, 1080 by 1350, made when it is asked for: its dates, how many of the wanted days, and what it came
/// to. Nobody's name is on it, no place and no way.
struct SnapshotPicture: Transferable {
    var week: Snapshot
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }.suggestedFileName("Cursive.png")
    }
    @MainActor func png() throws -> Data {
        let r = ImageRenderer(content: Card(week: week)); r.scale = 3; r.isOpaque = true
        guard let data = r.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    /// A third of its size. Its type is part of the picture and does not follow the phone's text size.
    struct Card: View {
        var week: Snapshot
        var body: some View {
            ZStack(alignment: .top) {
                Kit.paper
                SkyGround().frame(height: 372)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Spacing.x16) {
                        Lettering().frame(width: 104)
                        Spacer(minLength: 0)
                        words(Say.span(week.start, week.end, year: true), "Inter", 15, 550)
                    }
                    .padding(.top, Spacing.x24)
                    words(Say.activities(week.sum.outings), "Manrope", 44, 760).padding(.top, Spacing.x32)
                    words(week.days(of: week.goal).map { tr("Weekly goal") + " · " + tr("\("\(week.out)") of \($0) days") } ?? Say.days(week.out), "Inter", 17, 520)
                    Spacer(minLength: Spacing.x24)
                    WeekBars(days: week.days, now: .distantPast, tall: 124, numbers: false)
                    HStack(alignment: .top, spacing: Spacing.x24) { sum(tr("Moving time"), Say.long(week.sum.moving)); if week.sum.metres > 0 { sum(tr("Distance"), Say.far(week.sum.metres)) } }
                        .padding(.top, Spacing.x32).padding(.bottom, Spacing.x24)
                }
                .padding(.horizontal, Spacing.x24)
            }
            .foregroundStyle(Kit.ink).frame(width: 360, height: 450).dynamicTypeSize(.large)
            .environment(\.layoutDirection, Tongue.rightToLeft ? .rightToLeft : .leftToRight).environment(\.locale, Tongue.locale)
        }
        private func sum(_ name: String, _ value: String) -> some View {
            VStack(alignment: .leading, spacing: 0) { words(name, "Inter", 15, 450).foregroundStyle(Kit.muted); words(value, "Manrope", 34, 720) }.frame(maxWidth: .infinity, alignment: .leading)
        }
        private func words(_ text: String, _ family: String, _ size: CGFloat, _ weight: CGFloat) -> some View {
            Text(text).font(Font(Kit.uiFont(family, size, weight))).tracking(Tongue.latin ? size * (family == "Inter" ? -0.018 : -0.047) : 0).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}
