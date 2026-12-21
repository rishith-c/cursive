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
            HStack {
                ForEach(labels, id: \.self) { h in
                    Text(label(h)).font(Kit.tiny).foregroundStyle(Kit.muted)
                    if h != labels.last { Spacer() }
                }
            }
        }
        .onChange(of: minute / 60) { Haptics.play(.tick) }
        .accessibilityElement()
        .accessibilityLabel("Time")
        .accessibilityValue(label(minute / 60, minute % 60))
        .accessibilityAdjustableAction { d in
            let m = minute + (d == .increment ? 15 : -15)
            minute = max(hours.lowerBound * 60, min(hours.upperBound * 60 + 55, m))
        }
    }

    private func position(width: CGFloat, bar: CGFloat, gap: CGFloat) -> CGFloat {
        let i = CGFloat(minute / 60 - hours.lowerBound), f = CGFloat(minute % 60) / 60
        return i * (bar + gap) + f * bar
    }
    private var labels: [Int] { Array(stride(from: hours.lowerBound, through: hours.upperBound, by: max(1, hours.count / 4))) }
    private func label(_ h: Int, _ m: Int = 0) -> String {
        Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: .now)!.formatted(m == 0 ? .dateTime.hour() : .dateTime.hour().minute())
    }
}
