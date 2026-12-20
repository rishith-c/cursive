import SwiftUI

struct SummaryView: View {
    var app: AppModel, run: Run, demo: Bool
    var body: some View { Page { Inner(app: app, run: run, demo: demo ? app.demo : nil, trace: run.trace()) } }

    private struct Inner: View {
        @Environment(\.k) private var k
        var app: AppModel, run: Run, demo: DemoFile?, trace: [TracePoint]
        @State private var tab = 0
        @State private var at = 71
        @State private var first = 0

        private var units: Units { app.units }

        var body: some View {
            HStack {
                Text(demo == nil ? run.name : "Demo · \(run.name)").foregroundStyle(Color.ink)
                Spacer()
                Text(run.metres > 0 ? "\(units.distance(run.metres)) \(units.short)" : "No distance").foregroundStyle(Color.forest)
            }
            .text(18).lineLimit(1).at(21, 56, 351, 44, .leading)
            title
            HStack(alignment: .top) {
                Fact(value: run.pace.map(units.pace), label: "Avg pace · /\(units.short)")
                Spacer()
                Fact(value: run.heart.map { String(Int($0.rounded())) }, label: run.heart == nil ? "No heart rate" : "Avg bpm")
                Spacer()
                Fact(value: run.climb.map { String(units.height($0)) }, label: run.climb == nil ? "No climb" : "Climb · \(units.climb)")
            }
            .at(20, 244, 353, 66, .top)
            if trace.isEmpty {
                Text("Too short to draw.").text(17).foregroundStyle(Color.grey).at(21, 380, 351, 40)
            } else { chart }
            Pills(names: ["Splits", "Heart rate zones"], chosen: $tab).at(20, 540, 353, 44, .leading)
            Group { if tab == 0 { splits } else { zones } }.at(20, 601, 353, 76)
            Text(insight).text(17).lineSpacing(3).foregroundStyle(Color(hex: "#484548")).at(21, 687, 352, 66)
            HStack {
                ShareLink(item: shareText) { Text("Share").text(24).frame(height: 62 * k).contentShape(Rectangle()) }.foregroundStyle(Color.ink)
                Spacer()
                Button { demo == nil ? app.go(.ask) : app.closeDemo() } label: { Text("Done").text(24).frame(height: 62 * k).contentShape(Rectangle()) }.foregroundStyle(Color.forest)
            }
            .buttonStyle(.plain).at(21, 748, 351, 62)
        }

        private var title: some View {
            let time = clock(run.seconds), size = Face.fit(time, 112, in: 330)
            return HStack(alignment: .firstTextBaseline, spacing: size * 0.068 * k) { Letters(text: time, size: size).foregroundStyle(Color.ink); Stop(size: size) }
                .accessibilityElement(children: .ignore).accessibilityLabel("Time \(time)").accessibilityAddTraits(.isHeader)
                .at(17, 115, 360, 100, .leading)
        }

        // MARK: Pace, heart rate and climb on one axis

        private struct Line { var values: [Double], y: CGFloat, height: CGFloat, colour: String, reversed = false }
        private var rows: [Line] {
            var r = [Line(values: trace.map(\.pace), y: 330, height: 35, colour: "#0b6b45", reversed: true)]
            func known(_ key: KeyPath<TracePoint, Double?>) -> [Double]? {
                var last = trace.first { $0[keyPath: key] != nil }?[keyPath: key]
                guard last != nil else { return nil }
                return trace.map { last = $0[keyPath: key] ?? last; return last! }
            }
            if let h = known(\.heart) { r.append(Line(values: h, y: 386, height: 34, colour: "#06281a")) }
            if let c = known(\.climb) { r.append(Line(values: c, y: 441, height: 33, colour: "#258f54")) }
            return r
        }
        @ViewBuilder private var chart: some View {
            let rows = rows, i = min(at, trace.count - 1), p = trace[i], x = 393 * CGFloat(i) / CGFloat(trace.count - 1)
            ForEach(rows.indices, id: \.self) { n in
                Trace(values: rows[n].values, height: rows[n].height, colour: Color(hex: rows[n].colour), reversed: rows[n].reversed).equatable().drawn(after: 0.3 + 0.15 * Double(n)).at(0, rows[n].y, 393, rows[n].height * 1.5)
            }
            Art { c in
                c.fill(Path(CGRect(x: x - 1, y: 324, width: 2, height: 169)), with: .color(.now))
                for r in rows {
                    let y = r.y + Trace.edge(r.values, r.height, r.reversed)[i]
                    c.disc(x, y, 5.2, .color(.paper)); c.disc(x, y, 3.8, .color(.now))
                }
            }
            let reading = ["\(units.distance(p.d)) \(units.short)", "\(units.pace(p.pace)) /\(units.short)", p.heart.map { "\(Int($0.rounded())) bpm" },
                           p.climb.map { "\(units.height($0)) \(units.climb) up" }].compactMap { $0 }.joined(separator: "  ·  ")
            Text(reading).text(15).lineLimit(1).foregroundStyle(Color(hex: "#484548")).at(10, 500, 373, 22, .center).accessibilityHidden(true)
            GeometryReader { g in
                Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let n = min(trace.count - 1, max(0, Int((Double(trace.count - 1) * v.location.x / g.size.width).rounded())))
                    if n != at { at = n; UISelectionFeedbackGenerator().selectionChanged() }
                })
            }
            .at(0, 324, 393, 169)
            .accessibilityElement().accessibilityLabel("Your run at a distance").accessibilityValue(reading)
            .accessibilityAdjustableAction { at = min(trace.count - 1, max(0, at + ($0 == .increment ? 5 : -5))) }
        }

        // MARK: Splits and zones

        private var splits: some View {
            let all = run.splits(units.metres), whole = all.filter { $0.metres >= units.metres - 11 }, best = whole.count > 1 ? whole.map(\.seconds).min() : nil
            return ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(all.indices, id: \.self) { i in
                        let s = all[i], isWhole = s.metres >= units.metres - 11, isBest = isWhole && s.seconds == best
                        Fact(value: clock(Double(s.seconds)), label: isWhole ? "\(units == .miles ? "Mile" : "Km") \(i + 1)" + (isBest ? " · best" : "") : "Last \(units.distance(s.metres)) \(units.short)",
                             size: 31, colour: isBest ? .forest : .ink)
                            .frame(width: 353 * k / CGFloat(min(3, max(1, all.count))), alignment: .leading)
                    }
                }
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }
        @ViewBuilder private var zones: some View {
            if run.heart == nil { Text("No heart rate was recorded on this run.").text(17).foregroundStyle(Color.grey) }
            else if let starts = demo?.zones ?? app.today.age.map({ age in [0] + [0.6, 0.7, 0.8, 0.9].map { $0 * Double(220 - age) } }) {
                VStack(alignment: .leading, spacing: 4 * k) {
                    HStack(alignment: .top) {
                        let z = run.zones(starts)
                        ForEach(z.indices.filter { z[$0] >= 1 }, id: \.self) { i in Fact(value: clock(z[i]), label: "Zone \(i + 1)", size: 24).frame(maxWidth: .infinity, alignment: .leading) }
                    }
                    if demo == nil { Text("Estimated from your age").text(13, 440).foregroundStyle(Color.grey) }
                }
            } else { Text("Add your date of birth in Health to see zones.").text(17).foregroundStyle(Color.grey) }
        }

        private var insight: String {
            guard let pace = run.pace else { return "Nothing was measured. Allow location to record distance." }
            if let d = demo {
                return "\(Int((d.usualPace - pace * 1609.344).rounded())) sec/mi faster at \(Int((d.usualHeart - run.heart!).rounded())) bpm below usual. Walk 20 min tomorrow after a fast final mile."
            }
            let past = app.runs.filter { $0.start < run.start && $0.metres >= 1000 }.prefix(10).compactMap(\.pace)
            guard !past.isEmpty else { return "Saved on this phone. Your next runs are compared with this one." }
            let gap = Int(((past.reduce(0, +) / Double(past.count) - pace) * units.metres).rounded())
            return abs(gap) < 3 ? "Right at your usual pace." : "\(abs(gap)) sec/\(units.short) \(gap > 0 ? "faster" : "slower") than your last \(past.count == 1 ? "run" : "\(past.count) runs")."
        }
        private var shareText: String {
            (demo == nil ? "" : "Demo · ") + "\(run.name) · \(units.distance(run.metres)) \(units.short) in \(clock(run.seconds))" + (run.climb.map { " · \(units.height($0)) \(units.climb) up" } ?? "")
        }
    }
}
