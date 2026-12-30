import SwiftUI

/// The days in a row: how many, beside a sign of our own, two Cs written in one go as one day runs into the next. It is always
/// there. At none it says what starts it, and on the first day what keeps it.
struct StreakSign: View {
    enum Size { case small, large }
    var streak: Streak
    var size = Size.small
    /// Said under it in place of its own line.
    var under: String?
    /// It leads to its page.
    var leads = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        Group {
            if size == .large {
                VStack(alignment: .leading, spacing: Spacing.x8) {
                    Mark().frame(width: 104, height: 104 * Mark.tall)
                    (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))) { count(72); name }
                    ForEach([streak.best > streak.days ? best : nil, line ?? Streak.rule].compactMap { $0 }, id: \.self) { words($0) }
                }
            } else {
                (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
                    HStack(spacing: Spacing.x12) { Mark().frame(width: 56, height: 56 * Mark.tall); count(44) }
                    VStack(alignment: .leading, spacing: 0) { name; if let line { words(line) } }
                }
                .frame(minHeight: 56)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Day streak"))
        .accessibilityValue([tr("\(streak.days), best \(streak.best)"), line].compactMap { $0 }.joined(separator: ". ")).accessibilityIdentifier("streak")
    }

    private func count(_ size: CGFloat) -> some View {
        Text("\(streak.days)").font(Kit.font("Manrope", size, 760, .largeTitle)).tracking(size * -0.05).monospacedDigit().contentTransition(.numericText())
            .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.5)
    }
    private var name: some View {
        HStack(spacing: Spacing.x8) {
            Whole(tr("Day streak")).kitType(.heading, 700).foregroundStyle(Kit.ink)
            if leads { Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon) }
        }
    }
    private func words(_ line: String) -> some View { Text(line).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true) }
    private var best: String { tr("Best \(streak.best)") }
    private var line: String? {
        if let under { return under }
        return streak.days == 0 ? tr("Record an outing to start.") : streak.days == 1 ? Streak.rule : size == .small && streak.best > streak.days ? best : nil
    }

    /// The sign alone, as high as `tall` of its width.
    struct Mark: View {
        var color = Kit.accent
        static let tall = 21.0 / 24
        private static let pen = Pen("M9 9C7 3 1.8 9 1.8 14.2C1.8 19.4 7 18.4 11.7 11.8M18.6 7C16.4 1.2 10.5 8.2 10.5 13.1C10.5 18 16.4 17.2 22.2 9.6", CGSize(width: 24, height: 21))
        var body: some View {
            GeometryReader { g in
                PenLine(pen: Self.pen).stroke(color, style: StrokeStyle(lineWidth: g.size.width * 2.5 / 24, lineCap: .round, lineJoin: .round))
            }
            // Written from left to right in every language.
            .environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
        }
    }
}
