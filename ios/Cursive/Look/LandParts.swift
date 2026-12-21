import SwiftUI

// The pieces the outing screens share.

/// A few words in a row, one of them chosen: bold with a line under it.
struct Words<T: Hashable>: View {
    var all: [T]
    @Binding var chosen: T
    var text: (T) -> String
    var body: some View {
        HStack(spacing: Spacing.x24) {
            ForEach(all, id: \.self) { one in
                let on = one == chosen
                Button { if !on { chosen = one; Haptics.play(.tick) } } label: {
                    Text(text(one)).kitType(.text, on ? 650 : 400).foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(minHeight: 44)
                        .overlay(alignment: .bottom) { Rectangle().fill(on ? Kit.ink : .clear).frame(height: 2).padding(.bottom, Spacing.x4) }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }
}

/// A name and a value on one line, or one under the other at the largest text sizes.
struct FactRow: View {
    var name: String, value: String
    var strong = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))
        row {
            Text(name).kitType(.text, strong ? 650 : 400)
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            Text(value).kitType(.text, 650).monospacedDigit()
        }
        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The large number of a page and its unit.
struct Reading: View {
    var value: String, unit: String?
    var size: CGFloat = 56
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
            Text(value).font(Kit.font("Manrope", size, 700, .largeTitle)).tracking(size * -0.05).monospacedDigit().contentTransition(.numericText())
            if let unit { Text(unit).kitType(.heading) }
        }
        .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.35)
        .accessibilityElement(children: .combine).accessibilityIdentifier("reading")
    }
}

/// Finish, held for 0.6 s: the outline fills from the left; letting go early runs it back. VoiceOver is asked once more
/// instead of having to hold.
struct HoldToFinish: View {
    var kind: OutingKind
    var action: () -> Void
    static let seconds = 0.6
    @State private var filled = 0.0
    @State private var hint = false
    @State private var asking = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: Spacing.x8) {
            Image(systemName: "flag")
            Text(hint ? "Keep holding" : "Hold to finish").lineLimit(1).minimumScaleFactor(0.5)
        }
        .font(Kit.inter(17, 550)).foregroundStyle(Kit.ink)
        .padding(.horizontal, Spacing.x12).frame(maxWidth: .infinity).frame(height: 64)
        .background {
            GeometryReader { g in Rectangle().fill(Kit.ink.opacity(0.14)).frame(width: g.size.width * filled) }.clipShape(.rect(cornerRadius: Kit.radiusSmall))
        }
        .overlay { RoundedRectangle(cornerRadius: Kit.radiusSmall).strokeBorder(Kit.ink.opacity(0.45)) }
        .contentShape(.rect(cornerRadius: Kit.radiusSmall))
        .onLongPressGesture(minimumDuration: Self.seconds) {
            Haptics.stopRise(); Haptics.play(.thud); filled = 0
            action()
        } onPressingChanged: { pressing in
            if pressing {
                hint = false; Haptics.startRise(seconds: Self.seconds)
                withAnimation(.linear(duration: Self.seconds)) { filled = 1 }
            } else {
                Haptics.stopRise()
                withAnimation(still ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { filled = 0 }
                hint = true
                Task { try? await Task.sleep(for: .seconds(1.6)); hint = false }
            }
        }
        .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel("Finish").accessibilityHint("Asks once more before it finishes")
        .accessibilityAction { asking = true }
        .accessibilityIdentifier("finish")
        .alert("Finish this \(kind.rawValue)?", isPresented: $asking) {
            Button("Finish", action: action)
            Button("Keep going", role: .cancel) {}
        }
    }
}

/// The height along the way as a line, with the place looked at. Slides with the finger.
struct HeightLine: View {
    var points: [(index: Int, x: Double, y: Double)]
    /// The sample looked at.
    @Binding var at: Int?
    /// Samples shaded behind the line.
    var part: ClosedRange<Int>?
    var words = ""
    var body: some View {
        GeometryReader { g in
            let on = points.map { CGPoint(x: $0.x * g.size.width, y: g.size.height - 2 - $0.y * (g.size.height - 12)) }
            Canvas { ctx, size in
                if let part, let a = points.first(where: { $0.index >= part.lowerBound }), let b = points.last(where: { $0.index <= part.upperBound }) {
                    ctx.fill(Path(CGRect(x: a.x * size.width, y: 0, width: (b.x - a.x) * size.width, height: size.height)), with: .color(Kit.ink.opacity(0.05)))
                }
                var ground = Path(); ground.addLines([CGPoint(x: 0, y: size.height)] + on + [CGPoint(x: size.width, y: size.height)])
                ctx.fill(ground, with: .color(Color(hex: "#e2ebf2")))
                ctx.stroke(Path { $0.addLines(on) }, with: .color(Kit.accent), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                if let at, let i = points.indices.min(by: { abs(points[$0].index - at) < abs(points[$1].index - at) }) {
                    let p = on[i]
                    ctx.stroke(Path { $0.move(to: CGPoint(x: p.x, y: 0)); $0.addLine(to: CGPoint(x: p.x, y: size.height)) }, with: .color(Kit.ink), lineWidth: 1.5)
                    let dot = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
                    ctx.fill(dot, with: .color(LandView.route)); ctx.stroke(dot, with: .color(Kit.accent), lineWidth: 2)
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2).onChanged { v in pick(v.location.x / g.size.width) })
        }
        .frame(height: 64)
        .accessibilityElement().accessibilityLabel("Height along the way").accessibilityValue(words)
        .accessibilityAdjustableAction { d in
            let now = points.last { $0.index <= at ?? 0 }?.x ?? 0
            pick(now + (d == .increment ? 0.05 : -0.05))
        }
        .accessibilityIdentifier("heightLine")
    }
    private func pick(_ x: Double) { at = points.min { abs($0.x - x) < abs($1.x - x) }?.index }
}

extension OutingKind { var done: String { switch self { case .hike: "walked"; case .run: "run"; case .ride: "ridden" } } }

/// Numbers as the outing screens say them.
@MainActor enum Say {
    static var units: Units { Tracker.units }
    static func distance(_ m: Double) -> String { "\(units.distance(m)) \(units.short)" }
    static func height(_ m: Double) -> String { "\(units.height(m).formatted()) \(units.climb)" }
    static func pace(_ p: Double) -> String { "\(units.pace(p)) /\(units.short)" }
    /// A ride is told by speed, a walk and a run by pace.
    static func speed(_ p: Double) -> String { String(format: "%.1f", 3600 / (p * units.metres)) }
    static var speedUnit: String { units == .miles ? "mph" : "km/h" }
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
    static func rate(_ p: Double, _ kind: OutingKind) -> String { kind == .ride ? "\(speed(p)) \(speedUnit)" : pace(p) }
    /// What a place on the way is: when, how high, how fast. Only what was measured.
    static func spot(_ s: Spot, _ kind: OutingKind, when: Bool = true) -> String {
        ([when ? time(s.date) : nil, s.height.map { "\(height($0)) high" }, s.pace.map { rate($0, kind) }] as [String?]).compactMap { $0 }.joined(separator: " · ")
    }
}
