import SwiftData
import SwiftUI

/// The top of the You tab (A21): the latest route on its land and what this week adds up to. One target, to History.
struct WeekCard: View {
    @Query(Outings.newestFirst) private var all: [Outing]
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        NavigationLink { HistoryView() } label: {
            VStack(alignment: .leading, spacing: Spacing.x12) {
                // Without a track there is no route to draw.
                if let last = all.first, last.metres > 0 { RouteCard(outing: last).frame(height: 202) }
                let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))
                row {
                    VStack(alignment: .leading, spacing: Spacing.x4) { words }
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    HStack(spacing: Spacing.x8) { Text("History"); Image(systemName: "chevron.right") }.kitType(.text, 550)
                }
            }
            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(Pressed()).accessibilityIdentifier("weekCard")
    }
    @ViewBuilder private var words: some View {
        let t = Outings(context).total(.weekOfYear, now: Clock.now)
        if all.isEmpty { Text("Finish your first hike, run or ride and it shows here.").kitType(.text).lineHeight(.text) }
        else if t.count == 0 { Text("No outings this week").kitType(.heading) }
        else {
            Text("\(t.metres > 0 ? Say.distance(t.metres) : clock(t.elapsed)) this week").kitType(.heading).monospacedDigit()
            Text(HistoryView.sums(t)).kitType(.secondary)
        }
    }
}
