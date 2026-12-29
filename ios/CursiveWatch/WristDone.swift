import SwiftUI

/// The outing is over: how far, how long, the heart and its line. It is kept already, so there is nothing to decide.
struct WristDone: View {
    var run: WristRun
    var body: some View {
        if let outing = run.outing { DoneFace(outing: outing, heart: run.heartThen, saved: run.step == .finished, inHealth: run.inHealth, done: run.done).top(Text(tr("Finished"))) }
    }
}

struct DoneFace: View {
    var outing: WristOuting, heart: Double?, saved: Bool, inHealth: Bool
    var done: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Amount(reading: outing.distance, size: 49, unit: 22)
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: outing.time).font(Wrist.number(20)).monospacedDigit().accessibilityLabel(tr("Moving time")).accessibilityValue(outing.time)
                    Spacer(minLength: Spacing.x8)
                    Amount(reading: outing.average, size: 20, unit: 14)
                }
                HStack {
                    if let heart {
                        Image(systemName: "heart.fill").font(.system(size: 14 * Wrist.scale)).foregroundStyle(Wrist.quiet).accessibilityHidden(true)
                        Amount(reading: WristReading(value: String(Int(heart.rounded())), unit: tr("bpm")), size: 20, unit: 14).accessibilityLabel(tr("Average heart rate"))
                    }
                    Spacer(minLength: Spacing.x8)
                    Trail(points: outing.walked).stroke(Wrist.sea, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 70 * Wrist.scale, height: 32 * Wrist.scale).accessibilityHidden(true)
                }
                if saved {
                    Button(tr("Done"), action: done).buttonStyle(WideButton(first: true)).padding(.top, Spacing.x4)
                    Label { Text(inHealth ? tr("Saved in Health") : tr("Saved")) } icon: { Image(systemName: "checkmark") }
                        .font(Wrist.words(14, 560)).foregroundStyle(Wrist.quiet).frame(maxWidth: .infinity).padding(.top, Spacing.x4)
                } else {
                    ProgressView().tint(Wrist.sea).frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(.horizontal, Spacing.x8)
        }
    }
}

/// The way as a line, as large as there is room.
struct Trail: Shape {
    var points: [Point]
    /// East is on the right in every language.
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in r: CGRect) -> Path {
        guard let first = points.first, points.count > 1 else { return Path() }
        let all = points.map { $0.offset(from: first) }, xs = all.map(\.x), ys = all.map(\.y)
        let (left, right, low, high) = (xs.min()!, xs.max()!, ys.min()!, ys.max()!)
        let scale = min(r.width / max(1, right - left), r.height / max(1, high - low))
        return Path { p in
            p.addLines(all.map { CGPoint(x: r.midX + ($0.x - (left + right) / 2) * scale, y: r.midY - ($0.y - (low + high) / 2) * scale) })
        }
    }
}
