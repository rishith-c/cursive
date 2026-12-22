import SwiftUI

// The pieces the outing screens share.

/// A few words in a row, one of them chosen: bold with a line under it.
struct Words<T: Hashable>: View {
    var all: [T]
    @Binding var chosen: T
    var text: (T) -> String
    var body: some View {
        // One under the other where they no longer fit on a line: never at three sizes.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.x24) { words; Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 0) { words }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var words: some View {
        ForEach(all, id: \.self) { one in
            let on = one == chosen
            Button { if !on { chosen = one; Haptics.play(.tick) } } label: {
                Text(text(one)).kitType(.text, on ? 650 : 400).foregroundStyle(Kit.ink).lineLimit(1)
                    .frame(minHeight: 44)
                    .overlay(alignment: .bottom) { Rectangle().fill(on ? Kit.ink : .clear).frame(height: 2).padding(.bottom, Spacing.x4) }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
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
            let on = points.map { CGPoint(x: $0.x * g.size.width, y: g.size.height - 7 - $0.y * (g.size.height - 14)) }
            Canvas { ctx, size in
                if let part, let a = points.first(where: { $0.index >= part.lowerBound }), let b = points.last(where: { $0.index <= part.upperBound }) {
                    ctx.fill(Path(CGRect(x: a.x * size.width, y: 0, width: (b.x - a.x) * size.width, height: size.height)), with: .color(Kit.ink.opacity(0.05)))
                }
                var ground = Path(); ground.addLines([CGPoint(x: 0, y: size.height)] + on + [CGPoint(x: size.width, y: size.height)])
                ctx.fill(ground, with: .color(Color(hex: "#e2ebf2")))
                ctx.stroke(Path { $0.addLines(on) }, with: .color(Kit.accent), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                if let at, let i = points.indices.min(by: { abs(points[$0].index - at) < abs(points[$1].index - at) }) {
                    let p = CGPoint(x: min(max(on[i].x, 6), size.width - 6), y: on[i].y)   // whole at both ends
                    ctx.stroke(Path { $0.move(to: CGPoint(x: p.x, y: 0)); $0.addLine(to: CGPoint(x: p.x, y: size.height)) }, with: .color(Kit.ink), lineWidth: 1.5)
                    let dot = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
                    ctx.fill(dot, with: .color(LandView.route)); ctx.stroke(dot, with: .color(Kit.accent), lineWidth: 2)
                }
            }
            .contentShape(.rect)
            .gesture(Sideways { pick($0.x / g.size.width) })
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

/// A finger drawn to the side. One that goes up or down is left to the page, which scrolls.
struct Sideways: UIGestureRecognizerRepresentable {
    var on: (CGPoint) -> Void
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Judge { Judge() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1; pan.delegate = context.coordinator
        return pan
    }
    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        if pan.state == .began || pan.state == .changed { on(context.converter.localLocation) }
    }
    final class Judge: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.translation(in: pan.view)
            return abs(v.x) >= abs(v.y)
        }
    }
}

extension OutingKind { var done: String { switch self { case .hike: "walked"; case .run: "run"; case .ride: "ridden" } } }

/// The page of a recorded outing: the land stays at the top, the words scroll under it.
struct LandPage<Top: View, Content: View>: View {
    var back = true
    /// A button at the land's lower corner, below the way.
    var corner: AnyView?
    @ViewBuilder var land: Top
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                land
                    .overlay(alignment: .bottom) { LinearGradient(colors: [Kit.paper.opacity(0), Kit.paper], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x64).allowsHitTesting(false) }
                    .overlay(alignment: .bottomLeading) { corner?.padding(.leading, Kit.margin).padding(.bottom, Spacing.x12) }
                    .overlay(alignment: .topLeading) {
                        if back { Button { dismiss() } label: { Image(systemName: "chevron.left") }.buttonStyle(Circled()).accessibilityLabel("Back").padding(.leading, Kit.margin).padding(.top, g.safeAreaInsets.top) }
                    }
                    .frame(height: (g.size.height + g.safeAreaInsets.top) * (type.isAccessibilitySize ? 0.28 : 0.42))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content }
                        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// The outing's photos in a row. The one nearest to the place looked at has a line round it.
struct PhotoStrip: View {
    var photos: [OutingPhotos.One]
    var chosen: String?
    var pick: (OutingPhotos.One) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if photos.count > 3 {
            ScrollViewReader { r in
                HRow { row.frame(height: 84) }
                    .onAppear { if let chosen { r.scrollTo(chosen) } }
                    .onChange(of: chosen) { _, id in if let id { withAnimation(still ? nil : .snappy) { r.scrollTo(id) } } }
            }
        } else { row }
    }
    private var row: some View {
        HStack(spacing: Spacing.x8) {
            ForEach(photos) { p in
                Button { pick(p) } label: {
                    Color.clear.overlay { Image(uiImage: p.image).resizable().scaledToFill() }
                        .frame(minWidth: photos.count > 3 ? 108 : 0, maxWidth: photos.count > 1 ? .infinity : 170).frame(height: 76)
                        .clipShape(.rect(cornerRadius: Spacing.x16)).contentShape(.rect)
                        .overlay { if p.id == chosen { RoundedRectangle(cornerRadius: Spacing.x16 + 4).strokeBorder(Kit.ink, lineWidth: 2).padding(-Spacing.x4) } }
                }
                .buttonStyle(Pressed())
                .accessibilityLabel("Photo from \(Say.time(p.date))").accessibilityAddTraits(p.id == chosen ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.x4)
    }
}

/// An outing's splits, a line between them.
struct SplitRows: View {
    var splits: [Split]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(splits.enumerated()), id: \.offset) { i, s in
                if i > 0 { Divider().overlay(Kit.line) }
                FactRow(name: Say.split(i, s), value: clock(Double(s.seconds)))
            }
        }
    }
}

extension View {
    /// The chosen row of a list: a short ink bar in the margin.
    func inkBar(_ on: Bool) -> some View {
        overlay(alignment: .leading) { if on { Capsule().fill(Color(hex: "#0B0C0E")).frame(width: 3, height: 24).offset(x: -Spacing.x12) } }
    }
}

/// One line of the splits table: a name, a time, a pace and a climb. One under the other at the largest text sizes.
struct SplitLine: View {
    /// What each cell is, said beside it where there is no table to read it from.
    var heads: [String?] = []
    var cells: [String?]
    var head = false, on = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isAccessibilitySize {
            if !head {
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    Text(cells[0] ?? "").kitType(.text, on ? 700 : 550)
                    ForEach(Array(zip(heads, cells).dropFirst().enumerated()), id: \.offset) { _, c in if let n = c.0, let v = c.1 { Text("\(n) \(v)").kitType(.text, on ? 650 : 400).monospacedDigit() } }
                }
                .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.x12).contentShape(.rect)
            }
        } else {
            HStack(spacing: 0) {
                Text(cells[0] ?? "").frame(maxWidth: .infinity, alignment: .leading)
                ForEach(1..<4, id: \.self) { i in if let c = cells[i] { Text(c).monospacedDigit().frame(width: i == 1 ? 72 : 86, alignment: .trailing) } }
            }
            .kitType(head ? .secondary : .text, on ? 650 : 400).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(Kit.ink).frame(minHeight: head ? 40 : 56).contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Time gained on one stretch as a bar, or lost as an empty one; the words say which.
struct GainRow: View {
    var name: String, words: String
    /// Of the largest change: 1 is all of it gained, -1 all of it lost.
    var share: Double
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x8))
        row {
            Text(name).frame(width: type.isAccessibilitySize ? nil : 92, alignment: .leading)
            GeometryReader { g in
                let bar = Capsule()
                Group { if share < 0 { bar.strokeBorder(Kit.ink, lineWidth: 1.5) } else { bar.fill(Color(hex: "#0B0C0E")) } }
                    .frame(width: share == 0 ? 0 : max(6, g.size.width * abs(share)), height: 6).frame(maxHeight: .infinity)
            }
            .frame(height: 8)
            Text(words).monospacedDigit().frame(width: type.isAccessibilitySize ? nil : 128, alignment: .trailing)
        }
        .kitType(.secondary).foregroundStyle(Kit.ink).lineLimit(type.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7).frame(minHeight: 24)
        .accessibilityElement(children: .combine).accessibilityIdentifier("gain")
    }
}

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
    /// "Tuesday, Jan 5", with the year when it is not this one.
    static func day(_ d: Date, weekday: Bool = true) -> String {
        var f = Date.FormatStyle.dateTime.month(.abbreviated).day()
        if weekday { f = f.weekday(.wide) }
        if !Calendar.current.isDate(d, equalTo: Clock.now, toGranularity: .year) { f = f.year() }
        return d.formatted(f)
    }
    static func split(_ i: Int, _ s: Split) -> String {
        s.metres >= units.metres - 0.01 && units.distance(s.metres) == "1.00" ? "\(units == .miles ? "Mile" : "Kilometre") \(i + 1)" : "Last \(distance(s.metres))"
    }
    static func rate(_ p: Double, _ kind: OutingKind) -> String { kind == .ride ? "\(speed(p)) \(speedUnit)" : pace(p) }
    /// What a place on the way is: when, how high, how fast. Only what was measured.
    static func spot(_ s: Spot, _ kind: OutingKind, when: Bool = true) -> String {
        ([when ? time(s.date) : nil, s.height.map { "\(height($0)) high" }, s.pace.map { rate($0, kind) }] as [String?]).compactMap { $0 }.joined(separator: " · ")
    }
}
