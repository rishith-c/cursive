import SwiftUI

/// What to say to Siri: one sentence large, a few more in rows, and the way to Shortcuts, where all of them are.
struct SiriPage: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        let code = SiriWords.code(SiriWords.phone), lines = SiriWords.lines(code, units: Measuring.units)
        PaperPage(title: "Siri") {
            Group {
                // 34 on 42: Manrope's own lines stand further apart.
                Whole(SiriWords.first(code)).kitType(.title).lineHeight(.multiple(factor: 42.0 / 34)).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x24)
                    .accessibilityIdentifier("siriFirst")
                // A heading brings room of its own, over and under it. All five rows end above the button.
                PartHead(tr("More ways to ask")).padding(.top, Spacing.x32).padding(.bottom, Spacing.x4)
                ForEach(lines) { line in
                    if line != lines.first { Hairline() }
                    SiriLine(line: line)
                }
            }
            // The sentences are in the language Siri hears, which can be another than the app's.
            .typesettingLanguage(Locale.Language(identifier: code))
        }
        .actionBar {} main: {
            KitButton(text: tr("Open Shortcuts"), icon: "square.stack.3d.up") { if let url = URL(string: "shortcuts://") { openURL(url) } }
        }
    }
}

/// One sentence behind its sign. At the largest text it stands under it and has the whole width.
private struct SiriLine: View {
    var line: SiriWords.Line
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let way = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))
        way {
            Image(systemName: line.icon).font(.system(size: 20)).foregroundStyle(Kit.muted).frame(width: 24).accessibilityHidden(true)
            Whole(line.words).kitType(.text, 500).frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.vertical, Spacing.x12).frame(minHeight: 72)
    }
}

#if DEBUG
/// -tab You -screen siricards: the cards Siri draws under its answers, to look at them without Siri.
struct SiriCards: View {
    var body: some View {
        PaperPage(title: "Siri") {
            ForEach(Self.answers, id: \.title) { a in
                PartHead(a.title).padding(.top, Spacing.x24)
                Text(a.said).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true)
                SiriCard(answer: a).background(RoundedRectangle(cornerRadius: Kit.radius).fill(Kit.quiet)).padding(.top, Spacing.x8)
            }
        }
    }
    private static var answers: [SiriAnswer] {
        let now = Clock.now, calendar = Calendar.current
        func out(_ days: Int, _ kind: OutingKind, _ minutes: Double, _ metres: Double) -> Effort {
            let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
            return Effort(id: UUID(), start: start, end: start + minutes * 60, kind: kind, moving: minutes * 60, metres: metres)
        }
        let all = [out(0, .run, 28, 4_990), out(1, .walk, 41, 3_200), out(2, .hike, 96, 6_760)]
        let peak = Gem(candidate: Candidate(id: "peak", name: "Mission Peak", kind: .peak, metres: 0, latitude: 37.5126, longitude: -121.8806))
        let best = BestMornings.Morning(gem: peak, date: now + 86_400, event: .sunrise, sight: .clear, score: 1, reason: "Clear sky")
        return [.week(all, now: now, calendar: calendar, units: Measuring.units), .streak(Streak(all, now: now, calendar: calendar), now: now, calendar: calendar),
                .morning(Mornings.Best(morning: best, zone: .current, poor: false), now: now)]
    }
}
#endif
