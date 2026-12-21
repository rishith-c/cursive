import SwiftUI

/// The Sky screen's time picker (docs/gems.md, A11 option 2 "Sun path"): one tall rounded panel filled with the day's
/// real sky colours as one picture (Engine/SunPanel.swift), the sun's curve over it in white with a dot at the chosen time,
/// the hours under it and a short line under the good window. Dragging along the panel moves the time, the dot and the
/// verdict together, a minute at a time, with a tick you can feel at each hour.
struct SunPath: View {
    /// Minutes since midnight.
    @Binding var minute: Int
    /// The minutes shown, first to last.
    var span: ClosedRange<Int>
    /// The earliest minute that may be chosen (the first you can get there by).
    var earliest: Int
    /// The sun's height in degrees at a minute.
    var elevation: (Double) -> Double
    /// How much of the sky is covered at a minute, 0…1.
    var cover: (Double) -> Double
    /// Sunrise and sunset in minutes: the drag snaps to them within 4 minutes.
    var snaps: [Int] = []
    /// The good (or fair) window in minutes, underlined.
    var window: ClosedRange<Int>?
    /// The time and verdict, read by VoiceOver.
    var spoken = ""
    /// Drawn as while a finger is on it (debug shots).
    var held = false
    @State private var dragging = false
    @State private var picture: CGImage?
    @State private var width: CGFloat = 0
    @Environment(\.displayScale) private var scale
    @ScaledMetric(relativeTo: .footnote) private var labelHeight: CGFloat = 18
    @Environment(\.dynamicTypeSize) private var type
    static let height: CGFloat = 112

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            GeometryReader { g in
                let w = g.size.width, h = g.size.height, hs = heights
                ZStack(alignment: .topLeading) {
                    Group { if let picture { Image(decorative: picture, scale: scale).resizable().transition(.opacity) } else { Kit.warm } }
                        .clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall))
                    curve(w, h, hs).stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall))
                    // While a finger is on it: a larger dot and a hairline down to the hours.
                    let down = dragging || held, dx = min(max(x(minute, w), Spacing.x12), w - Spacing.x12), dy = min(y(minute, h, hs), h - Spacing.x12)
                    if down { Rectangle().fill(.white).frame(width: 1, height: max(0, h - dy)).position(x: dx, y: (dy + h) / 2) }
                    Circle().fill(.white).frame(width: down ? 24 : 16, height: down ? 24 : 16)
                        .shadow(color: Kit.accent.opacity(0.27), radius: 2, y: 1)
                        .position(x: dx, y: dy)
                }
                .contentShape(.rect)
                .animation(.easeOut(duration: 0.15), value: dragging)
                .gesture(DragGesture(minimumDistance: 0).onEnded { _ in dragging = false }.onChanged { v in
                    dragging = true
                    let t = span.lowerBound + Int((max(0, min(1, v.location.x / w)) * Double(span.count - 1)).rounded())
                    let snapped = snaps.first { abs($0 - t) < 4 } ?? t
                    let m = max(earliest, min(span.upperBound, snapped))
                    minute = m
                })
            }
            .frame(height: Self.height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // The picture is made once for a day, its forecast and the panel's width, off the main thread; dragging
            // only moves the dot.
            .task(id: moments) {
                let m = moments, h = Int(Self.height * scale)
                guard !m.isEmpty else { return }
                let made = await Task.detached(priority: .userInitiated) { SunPanel.image(m, height: h) }.value
                if !Task.isCancelled { withAnimation(picture == nil ? .easeOut(duration: 0.2) : nil) { picture = made } }
            }
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    let gw = g.size.width
                    ForEach(labels, id: \.self) { m in
                        let cx = x(m, gw)
                        Text(Self.hour(m / 60)).kitType(.fine).foregroundStyle(Kit.ink).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .alignmentGuide(.leading) { d in -max(0, min(cx - d.width / 2, gw - d.width)) }
                    }
                }
                .frame(width: g.size.width, alignment: .leading)
            }
            .frame(height: labelHeight)
            // The line's room is kept without a window, so the page does not move between days.
            GeometryReader { g in
                if let window {
                    Capsule().fill(Kit.ink).frame(width: max(4, x(window.upperBound, g.size.width) - x(window.lowerBound, g.size.width)), height: 2)
                        .offset(x: x(window.lowerBound, g.size.width))
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .onChange(of: minute / 60) { Haptics.play(.tick) }
        .accessibilityElement()
        .accessibilityLabel("Time")
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { d in
            let m = minute + (d == .increment ? 15 : -15)
            minute = max(earliest, min(span.upperBound, m))
        }
    }

    /// One moment for each column of pixels.
    private var moments: [SunPanel.Moment] {
        let w = Int(width * scale)
        guard w > 1 else { return [] }
        return (0..<w).map { x in
            let m = Double(span.lowerBound) + Double(span.count - 1) * Double(x) / Double(w - 1)
            return SunPanel.Moment(elevation: elevation(m), cover: cover(m))
        }
    }

    /// The sun's height from the panel's top (noon, 12 pt in) to its bottom (the lowest sun on the panel, 12 pt in).
    private var heights: (top: Double, bottom: Double) {
        let all = stride(from: span.lowerBound, through: span.upperBound, by: 10).map { elevation(Double($0)) }
        return (all.max() ?? 1, all.min() ?? 0)
    }
    private func x(_ m: Int, _ w: CGFloat) -> CGFloat { CGFloat(m - span.lowerBound) / CGFloat(max(1, span.count - 1)) * w }
    private func y(_ m: Int, _ h: CGFloat, _ hs: (top: Double, bottom: Double)) -> CGFloat {
        let (top, bottom) = hs, f = (top - elevation(Double(m))) / max(0.1, top - bottom)
        return Spacing.x12 + CGFloat(f) * (h - Spacing.x24)
    }
    private func curve(_ w: CGFloat, _ h: CGFloat, _ hs: (top: Double, bottom: Double)) -> Path {
        Path { p in
            for (i, m) in stride(from: span.lowerBound, through: span.upperBound, by: 5).enumerated() {
                let pt = CGPoint(x: x(m, w), y: y(m, h, hs))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
    }

    /// Every third hour on the panel; every sixth at the accessibility sizes, where five labels ran into each other.
    private var labels: [Int] {
        Array(stride(from: (span.lowerBound + 59) / 60, through: span.upperBound / 60, by: 1)).filter { $0 % (type.isAccessibilitySize ? 6 : 3) == 0 }.map { $0 * 60 }
    }

    /// "6 am", "Noon", "3 pm".
    static func hour(_ h: Int) -> String { h == 12 ? "Noon" : h == 0 || h == 24 ? "Midnight" : "\(h % 12) \(h < 12 ? "am" : "pm")" }
}
