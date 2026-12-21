import SwiftUI

/// One strip of hourly sky colours, and it is the scrubber: drag or tap along it to move the time in five-minute steps,
/// with a tick you can feel at each hour. The good window is underlined. No dial, gauge or ring (docs/gems.md).
struct SkyStrip: View {
    /// Minutes since midnight.
    @Binding var minute: Int
    /// The hours shown, first to last.
    var hours: ClosedRange<Int>
    /// The sky colour of each hour.
    var colour: (Int) -> Color
    /// The hours with a good chance.
    var good: Set<Int>
    /// The verdict for the moment, read with the time by VoiceOver.
    var spoken = ""
    @ScaledMetric(relativeTo: .footnote) private var labelHeight: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            GeometryReader { g in
                let n = hours.count, gap: CGFloat = 4, w = (g.size.width - gap * CGFloat(n - 1)) / CGFloat(n)
                let x = position(width: g.size.width, bar: w, gap: gap)
                ZStack(alignment: .topLeading) {
                    HStack(spacing: gap) {
                        ForEach(Array(hours), id: \.self) { h in
                            VStack(spacing: Spacing.x4) {
                                RoundedRectangle(cornerRadius: 4).fill(colour(h))
                                Rectangle().fill(good.contains(h) ? Kit.accent : .clear).frame(height: 3)
                            }
                        }
                    }
                    Rectangle().fill(Kit.accent).frame(width: 2, height: g.size.height + Spacing.x8).offset(x: x - 1, y: -Spacing.x4)
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let f = max(0, min(1, v.location.x / g.size.width))
                    let m = hours.lowerBound * 60 + Int((f * Double(n * 60 - 1) / 5).rounded()) * 5
                    if m != minute { minute = m }
                })
            }
            .frame(height: 76)
            // Each label under the start of its own hour, the last hour included, so the strip says what it spans.
            GeometryReader { g in
                let n = CGFloat(hours.count)
                ZStack(alignment: .topLeading) {
                    ForEach(labels, id: \.self) { h in
                        let x = CGFloat(h - hours.lowerBound) / n * g.size.width
                        Text(label(h)).kitType(.fine).foregroundStyle(Kit.ink).fixedSize()
                            .alignmentGuide(.leading) { d in -min(x, g.size.width - d.width) }
                    }
                }
                .frame(width: g.size.width, alignment: .leading)
            }
            .frame(height: labelHeight)
        }
        .onChange(of: minute / 60) { Haptics.play(.tick) }
        .accessibilityElement()
        .accessibilityLabel("Time")
        .accessibilityValue([label(minute / 60, minute % 60), spoken].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAdjustableAction { d in
            let m = minute + (d == .increment ? 30 : -30)
            minute = max(hours.lowerBound * 60, min(hours.upperBound * 60 + 55, m))
        }
    }

    private func position(width: CGFloat, bar: CGFloat, gap: CGFloat) -> CGFloat {
        let i = CGFloat(minute / 60 - hours.lowerBound), f = CGFloat(minute % 60) / 60
        return i * (bar + gap) + f * bar
    }
    private var labels: [Int] {
        let step = max(1, hours.count / 4)
        var l = Array(stride(from: hours.lowerBound, through: hours.upperBound, by: step))
        if let last = l.last, last != hours.upperBound { if hours.upperBound - last < step / 2 + 1, l.count > 1 { l.removeLast() }; l.append(hours.upperBound) }
        return l
    }
    private func label(_ h: Int, _ m: Int = 0) -> String {
        Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: .now)!.formatted(m == 0 ? .dateTime.hour() : .dateTime.hour().minute())
    }
}
