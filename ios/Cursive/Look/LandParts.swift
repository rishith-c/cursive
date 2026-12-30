import SwiftUI

// The pieces the outing screens share.

/// A few words side by side, one of them chosen: a paper pill on a quiet track, which slides to the word that is touched.
struct Words<T: Hashable>: View {
    var all: [T]
    @Binding var chosen: T
    /// A sign before the word, where one says it sooner.
    var icon: ((T) -> String)?
    var text: (T) -> String
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still
    init(all: [T], chosen: Binding<T>, icon: ((T) -> String)? = nil, text: @escaping (T) -> String) { self.all = all; _chosen = chosen; self.icon = icon; self.text = text }
    var body: some View {
        // One under the other where they no longer fit on a line.
        ViewThatFits(in: .horizontal) {
            Shares { words }.padding(Spacing.x4).background(Capsule().fill(Kit.track))
            VStack(spacing: 0) { words }.padding(Spacing.x4).background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Kit.track))
        }
    }
    private var words: some View {
        ForEach(all, id: \.self) { one in
            let on = one == chosen
            Button { if !on { withAnimation(still ? nil : .spring(response: 0.32, dampingFraction: 0.86)) { chosen = one }; Haptics.play(.tick) } } label: {
                HStack(spacing: Spacing.x8) {
                    if let icon { Image(systemName: icon(one)).font(.system(size: 15, weight: on ? .semibold : .regular)).accessibilityHidden(true) }
                    Text(text(one)).kitType(.secondary, on ? 650 : 500).lineLimit(1)
                }
                .foregroundStyle(on ? Kit.ink : Kit.soft).padding(.horizontal, Spacing.x8).frame(maxWidth: .infinity, minHeight: 44)
                .background { if on { Capsule().fill(Kit.paper).shadow(color: .black.opacity(0.1), radius: 3, y: 1).matchedGeometryEffect(id: "chosen", in: space) } }
                .contentShape([.interaction, .accessibility], .rect)
            }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

/// Side by side in equal parts. Where one word needs more than its part, each gets the room it needs and the rest is
/// shared, so none is cut.
struct Shares: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let all = subviews.map { $0.sizeThatFits(.unspecified) }, need = all.reduce(0) { $0 + $1.width }
        return CGSize(width: max(need, proposal.replacingUnspecifiedDimensions(by: CGSize(width: need, height: 0)).width), height: all.map(\.height).max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = Self.widths(subviews.map { $0.sizeThatFits(.unspecified).width }, in: bounds.width)
        var x = bounds.minX
        for (view, width) in zip(subviews, widths) {
            view.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: bounds.height)); x += width
        }
    }
    static func widths(_ need: [CGFloat], in room: CGFloat) -> [CGFloat] {
        guard !need.isEmpty else { return [] }
        let part = room / CGFloat(need.count), rest = (room - need.reduce(0, +)) / CGFloat(need.count)
        return need.allSatisfy { $0 <= part } ? need.map { _ in part } : need.map { max(0, $0 + rest) }
    }
}

/// A name and a value on one line, or one under the other at the largest text sizes.
struct FactRow: View {
    var name: String, value: String
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))
        row {
            Text(name).kitType(.text)
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            Text(value).kitType(.text, 650).monospacedDigit()
        }
        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The large number of a page and its unit.
struct Reading: View {
    var value: String
    var unit: String?
    var size: CGFloat = 56
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size < 100 ? Spacing.x8 : Spacing.x12) {
            Text(value).font(Kit.font("Manrope", size, 760, .largeTitle)).tracking(size * -0.06).contentTransition(.numericText())
            if let unit { Text(unit).font(Kit.font("Manrope", size < 100 ? 24 : 27, 650, .title2)).tracking(-1).foregroundStyle(Kit.soft) }
        }
        .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.35)
        .accessibilityElement(children: .combine).accessibilityIdentifier("reading")
    }
}

/// One measured thing: its sign, its number, and its name for VoiceOver.
struct Measure: Identifiable {
    var icon: String, name: String, value: String
    var unit: String?
    var id: String { name }
    var said: String { [name, value, unit].compactMap { $0 }.joined(separator: " ") }

    static let way = "point.topleft.down.to.point.bottomright.curvepath"
    @MainActor static func distance(_ m: Double) -> Self { .init(icon: way, name: tr("Distance"), value: Say.units.distance(m), unit: Say.units.short) }
    static func time(_ s: Double, _ name: String = tr("Moving time"), unit: String? = nil) -> Self { .init(icon: "stopwatch", name: name, value: clock(s), unit: unit) }
    /// A ride is told by speed, a walk and a run by pace.
    @MainActor static func rate(_ p: Double, _ kind: OutingKind, now: Bool = false) -> Self {
        kind == .ride ? .init(icon: "gauge.with.needle", name: now ? tr("Current speed") : tr("Average speed"), value: Say.speed(p), unit: Say.speedUnit)
            : .init(icon: "gauge.with.needle", name: now ? tr("Current pace") : tr("Average pace"), value: Say.units.pace(p), unit: "/\(Say.units.short)")
    }
    @MainActor static func climb(_ m: Double) -> Self { .init(icon: "mountain.2", name: tr("Climb"), value: Say.heights.height(m).formatted(), unit: Say.heights.climb) }
    static func heart(_ beats: Double, _ name: String = tr("Heart rate")) -> Self { .init(icon: "heart", name: name, value: "\(Int(beats.rounded()))", unit: tr("bpm")) }
}

/// Measured things side by side, from margin to margin: beside their signs while moving, `tall` under them once it is done.
struct Measures: View {
    var all: [Measure]
    var tall = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.x12) { ForEach(all) { one($0, over: false) } }.frame(maxWidth: .infinity, alignment: .leading)
        } else if all.count > 2 {
            HStack(spacing: 0) { ForEach(Array(all.enumerated()), id: \.element.id) { i, m in if i > 0 { Spacer(minLength: Spacing.x8) }; one(m, over: tall) } }
        } else {
            HStack(spacing: Spacing.x48) { ForEach(all) { one($0, over: tall) } }.frame(maxWidth: .infinity, alignment: tall ? .leading : .center)
        }
    }
    private func one(_ m: Measure, over: Bool) -> some View {
        (over ? AnyLayout(VStackLayout(spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
            Image(systemName: m.icon).font(.system(size: tall ? 23 : 20)).foregroundStyle(tall ? Kit.ink : Kit.soft).frame(height: 32)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x4) {
                Text(m.value).font(Kit.font("Manrope", tall ? 20 : 22, 740, .title3)).tracking(-0.85).monospacedDigit().foregroundStyle(Kit.ink)
                if let unit = m.unit { Text(unit).kitType(.secondary, 550).foregroundStyle(tall ? Kit.ink : Kit.soft) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(m.said).accessibilityAddTraits(.isStaticText)
    }
}

/// An outing's splits as bars, each as long as it took, the fastest whole one darker. What is left at the end says how far
/// it was, where its bar leaves the room.
struct SplitBars: View {
    var splits: [Split]
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let most = max(1, splits.map(\.seconds).max() ?? 1), whole = splits.filter(Self.whole), best = whole.count > 1 ? whole.map(\.seconds).min() : nil
        VStack(spacing: type.isAccessibilitySize ? Spacing.x16 : 0) {
            ForEach(Array(splits.enumerated()), id: \.offset) { i, s in
                let share = Double(s.seconds) / Double(most), time = clock(Double(s.seconds))
                Group {
                    if type.isAccessibilitySize { VStack(alignment: .leading, spacing: Spacing.x4) { Text("\(Say.split(i, s)) · \(time)").kitType(.text, 650).monospacedDigit(); bar(s, share, best) } }
                    else {
                        HStack(spacing: Spacing.x12) {
                            bar(s, share, best)
                            Text(time).font(Kit.font("Manrope", 16, 690, .callout)).tracking(-0.4).monospacedDigit().lineLimit(1).fixedSize().frame(width: most >= 3600 ? 64 : 48, alignment: .trailing)
                        }
                    }
                }
                .foregroundStyle(Kit.ink).frame(minHeight: 28)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(Say.split(i, s)), \(time)").accessibilityAddTraits(.isStaticText)
            }
        }
    }
    private static func whole(_ s: Split) -> Bool { s.metres >= Say.units.metres - 0.01 }
    private func bar(_ s: Split, _ share: Double, _ best: Int?) -> some View {
        let whole = Self.whole(s)
        return SoftBar(share: share, deep: whole && s.seconds == best, words: whole || type.isAccessibilitySize ? nil : Say.distance(s.metres))
    }
}

/// One soft bar, as long as its share of the longest. The deep one is the one worth a look. `words` stand behind a short one.
struct SoftBar: View {
    var share: Double, deep = false
    var words: String?
    var body: some View {
        GeometryReader { g in
            HStack(spacing: Spacing.x8) {
                Capsule().fill(LinearGradient(colors: deep ? [Color(hex: "#a8ccd5"), Color(hex: "#45748c")] : [Color(hex: "#b6d3dc"), Color(hex: "#6298ae")], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(11, g.size.width * share), height: 11)
                if let words, share < 0.7 { Text(words).kitType(.fine).foregroundStyle(Kit.muted).lineLimit(1) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
    }
}

/// The time spent in each of the five zones of the heart rate, the hardest first, as bars like those of the splits. The zone
/// most of the outing was in is the deep one.
struct ZoneBars: View {
    /// Seconds in zones 1 to 5.
    var seconds: [Double]
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let most = max(1, seconds.max() ?? 1), large = type.isAccessibilitySize
        VStack(spacing: large ? Spacing.x16 : 0) {
            ForEach(Array(seconds.indices.reversed()), id: \.self) { i in
                let name = tr("Zone \(i + 1)"), time = clock(seconds[i])
                Group {
                    if large { VStack(alignment: .leading, spacing: Spacing.x4) { Text("\(name) · \(time)").kitType(.text, 650).monospacedDigit(); bar(i, most) } }
                    else {
                        HStack(spacing: Spacing.x12) {
                            Text(name).kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(1).fixedSize()
                            bar(i, most)
                            Text(time).font(Kit.font("Manrope", 16, 690, .callout)).tracking(-0.4).monospacedDigit().lineLimit(1).fixedSize().frame(width: most >= 3600 ? 64 : 48, alignment: .trailing)
                        }
                    }
                }
                .foregroundStyle(Kit.ink).frame(minHeight: 28)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(time)").accessibilityAddTraits(.isStaticText)
            }
        }
        .accessibilityIdentifier("zones")
    }
    /// Nothing where the heart never was.
    @ViewBuilder private func bar(_ i: Int, _ most: Double) -> some View {
        if seconds[i] >= 1 { SoftBar(share: seconds[i] / most, deep: seconds[i] == most) } else { Color.clear.frame(height: 12) }
    }
}

/// A line of values with the one looked at: the height along a way, the warmth of a day. Slides with the finger.
struct HeightLine: View {
    var points: [(index: Int, x: Double, y: Double)]
    /// The sample looked at.
    @Binding var at: Int?
    /// Samples shaded behind the line.
    var part: ClosedRange<Int>?
    var words = ""
    var name = tr("Height along the way")
    var tall: CGFloat = 64
    /// The finger has let go.
    var dropped: () -> Void = {}
    var body: some View {
        GeometryReader { g in
            let on = points.map { CGPoint(x: $0.x * g.size.width, y: g.size.height - 7 - $0.y * (g.size.height - 14)) }
            Canvas { ctx, size in
                if let part, let a = points.first(where: { $0.index >= part.lowerBound }), let b = points.last(where: { $0.index <= part.upperBound }) {
                    ctx.fill(Path(CGRect(x: a.x * size.width, y: 0, width: (b.x - a.x) * size.width, height: size.height)), with: .color(Kit.ink.opacity(0.05)))
                }
                var ground = Path(); ground.addLines([CGPoint(x: 0, y: size.height)] + on + [CGPoint(x: size.width, y: size.height)])
                ctx.fill(ground, with: .color(Kit.selection))
                ctx.stroke(Path { $0.addLines(on) }, with: .color(Kit.accent), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                if let at, let i = points.indices.min(by: { abs(points[$0].index - at) < abs(points[$1].index - at) }) {
                    let p = CGPoint(x: min(max(on[i].x, 6), size.width - 6), y: on[i].y)   // whole at both ends
                    ctx.stroke(Path { $0.move(to: CGPoint(x: p.x, y: 0)); $0.addLine(to: CGPoint(x: p.x, y: size.height)) }, with: .color(Kit.ink), lineWidth: 1.5)
                    let dot = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
                    ctx.fill(dot, with: .color(Kit.accent)); ctx.stroke(dot, with: .color(Kit.paper), lineWidth: 2)
                }
            }
            .contentShape(.rect)
            .gesture(Sideways(on: { pick($0.x / g.size.width) }, off: dropped))
        }
        .frame(height: tall)
        .accessibilityElement().accessibilityLabel(name).accessibilityValue(words)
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
    var off: () -> Void = {}
    /// Let go: how much further the finger was on its way, in points. A quick flick is short, and means as much as a long pull.
    var flung: ((CGFloat) -> Void)?
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Judge { Judge() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1; pan.delegate = context.coordinator
        return pan
    }
    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: on(context.converter.localLocation)
        case .ended: flung?((context.converter.localVelocity?.x ?? 0) * 0.15); off()
        case .cancelled, .failed: off()
        default: break
        }
    }
    final class Judge: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.translation(in: pan.view)
            return abs(v.x) >= abs(v.y)
        }
    }
}

/// How far the paper rises over the foot of a way, and how much of that foot is no longer read.
enum Shore { static let rise: CGFloat = 116, foot: CGFloat = 84 }

/// The page of an outing: its way at the top, on its land or its streets, which stays and melts into the paper the words
/// stand on; round signs float over it. The first words stand on the paper's edge, and the page scrolls under that.
struct LandPage<Top: View, Signs: View, Content: View>: View {
    /// The way takes whatever the words leave, and never less than a quarter of the screen. Else it has a third.
    var fills = false
    /// A finger is on the way: it keeps its height, whatever the words do.
    var holds = false
    /// On a map the clock is read on paper, not on a street's name.
    var streets = false
    @ViewBuilder var land: Top
    @ViewBuilder var signs: Signs
    @ViewBuilder var content: Content
    @State private var words: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        GeometryReader { g in
            let window = window(g)
            ZStack(alignment: .top) {
                // Measured once before it is on the screen, a page has no height: its land waits for the real one.
                if g.size.height > 0 {
                    land.frame(height: window)
                        .overlay(alignment: .top) { if streets { WorkoutView.paper(.top).frame(height: 112) } }
                        .ignoresSafeArea(edges: .top)
                }
                VStack(spacing: -Spacing.x48) {
                    WorkoutView.paper(.bottom).frame(height: Shore.rise).frame(height: window, alignment: .bottom)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) { content }
                            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x16).padding(.bottom, fills ? Spacing.x8 : Spacing.x24)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !holds { words = $0 } }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16); Color.black }.ignoresSafeArea(edges: .bottom) }
                    .background { Kit.paper.padding(.top, Spacing.x48).ignoresSafeArea(edges: .bottom) }
                }
                .ignoresSafeArea(edges: .top)
            }
        }
        .overlay(alignment: .top) { HStack(spacing: Spacing.x8) { signs }.padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).dynamicTypeSize(...DynamicTypeSize.accessibility2) }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
    /// How tall the way is, from the top of the screen.
    private func window(_ g: GeometryProxy) -> CGFloat {
        let large = type.isAccessibilitySize, full = g.size.height + g.safeAreaInsets.top, whole = full + g.safeAreaInsets.bottom
        // With under 100 points clear of the paper Apple's map leaves its logo out.
        return max(Shore.foot + 104, fills && words > 0 ? max(whole * (large ? 0.22 : 0.26), full - words + Spacing.x48) : whole * (large ? 0.28 : 0.35))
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
                .accessibilityLabel(tr("Photo from \(Say.time(p.date))")).accessibilityAddTraits(p.id == chosen ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.x4)
    }
}

/// One line of the splits table: a name, a time, a pace and a climb, each under its sign. One under the other at the largest
/// text sizes.
struct SplitLine: View {
    /// What each cell is, said beside it where there is no table to read it from.
    var heads: [String?] = []
    var cells: [String?]
    /// The one marked on the way.
    var on = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    Text(cells[0] ?? "").kitType(.text, 700)
                    ForEach(Array(zip(heads, cells).dropFirst().enumerated()), id: \.offset) { _, c in if let n = c.0, let v = c.1 { Text("\(n) \(v)").kitType(.text, on ? 650 : 400).monospacedDigit() } }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.x12)
            } else {
                HStack(spacing: 0) {
                    Text(cells[0] ?? "").kitType(.text, on ? 650 : 500).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(1..<4, id: \.self) { i in if let c = cells[i] { Text(c).font(Kit.font("Manrope", 17, on ? 760 : 620, .body)).tracking(-0.5).monospacedDigit().frame(width: Self.width(i), alignment: .trailing) } }
                }
                .lineLimit(1).minimumScaleFactor(0.6).frame(minHeight: 48)
            }
        }
        .foregroundStyle(Kit.ink).contentShape(.rect)
        .overlay(alignment: .leading) { if on { Capsule().fill(Kit.accent).frame(width: 4, height: 24).aside(-Spacing.x12) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(said)
    }
    /// For VoiceOver: each number after its name.
    var said: String { cells.indices.compactMap { i in
        guard let v = cells[i], !v.isEmpty else { return nil }
        return i > 0 && heads.indices.contains(i) ? [heads[i], v].compactMap { $0 }.joined(separator: " ") : v
    }.joined(separator: ", ") }
    static func width(_ i: Int) -> CGFloat { i == 1 ? 72 : 88 }

    /// The signs over the table. VoiceOver reads the names with the cells.
    static func signs(_ all: [String?]) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            ForEach(Array(["stopwatch", "gauge.with.needle", "mountain.2"].enumerated()), id: \.offset) { i, icon in
                if all[i + 1] != nil { Image(systemName: icon).font(.system(size: 20)).frame(width: width(i + 1), alignment: .trailing) }
            }
        }
        .foregroundStyle(Kit.soft).frame(height: 32).accessibilityHidden(true)
    }
}

/// Time gained on one stretch as a bar, or lost as an empty one; the words say which.
struct GainRow: View {
    var name: String, words: String
    /// Of the largest change: 1 is all of it gained, -1 all of it lost.
    var share: Double
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize, blue = Color(hex: "#45748c")
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
            Text(name).kitType(.secondary, 500).foregroundStyle(Kit.muted).frame(width: large ? nil : 88, alignment: .leading)
            GeometryReader { g in
                let bar = Capsule()
                Group { if share < 0 { bar.strokeBorder(blue, lineWidth: 1.5) } else { bar.fill(LinearGradient(colors: [Color(hex: "#a8ccd5"), blue], startPoint: .leading, endPoint: .trailing)) } }
                    .frame(width: share == 0 ? 0 : max(11, g.size.width * abs(share)), height: 11).frame(maxHeight: .infinity)
            }
            .frame(height: 12)
            Text(words).font(Kit.font("Manrope", 16, 690, .callout)).tracking(-0.4).monospacedDigit().frame(width: large ? nil : 112, alignment: .trailing)
        }
        .foregroundStyle(Kit.ink).lineLimit(large ? nil : 1).minimumScaleFactor(0.7).frame(minHeight: 32)
        .accessibilityElement(children: .combine).accessibilityIdentifier("gain")
    }
}

/// Numbers as the outing screens say them.
@MainActor enum Say {
    static var units: Units { Tracker.units }
    /// Britain goes by miles and climbs in metres.
    static var heights: Units { Measuring.heights }
    static func distance(_ m: Double) -> String { whole(m / units.metres, units == .miles ? .miles : .kilometers, 2) }
    static func height(_ m: Double) -> String { whole(Double(heights.height(m)), heights == .miles ? .feet : .meters) }
    /// A number with its unit as the language itself writes the two, the same on every page: "1.46 mi", "14公里".
    private static func whole(_ value: Double, _ unit: UnitLength, _ places: Int = 0) -> String {
        Measurement(value: value, unit: unit).formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(places))))
    }
    static func pace(_ p: Double) -> String { "\(units.pace(p)) /\(units.short)" }
    /// A ride is told by speed, a walk and a run by pace.
    static func speed(_ p: Double) -> String { String(format: "%.1f", locale: Tongue.locale, 3600 / (p * units.metres)) }
    static var speedUnit: String { units == .miles ? tr("mph") : tr("km/h") }
    /// How far to a turn, round enough to read while running: "200 ft", "0.3 mi", "60 m".
    static func near(_ m: Double) -> String {
        guard m < (units == .miles ? 300 : 1_000) else { return whole(m / units.metres, units == .miles ? .miles : .kilometers, 1) }
        let step = units == .miles ? 50.0 : 10, all = Double(units.height(m))
        return whole(max(step, (all / step).rounded() * step), units == .miles ? .feet : .meters)
    }
    static func time(_ d: Date, _ zone: TimeZone = .current) -> String { d.formatted(Date.FormatStyle(date: .omitted, time: .shortened).at(zone)) }
    /// "Tuesday, Jan 5", with the year when it is not this one.
    static func day(_ d: Date, weekday: Bool = true, zone: TimeZone = .current) -> String {
        var f = Date.FormatStyle.dateTime.month(.abbreviated).day()
        if weekday { f = f.weekday(.wide) }
        if !Zones.calendar(zone).isDate(d, equalTo: Clock.now, toGranularity: .year) { f = f.year() }
        return d.formatted(f.at(zone))
    }
    static func split(_ i: Int, _ s: Split) -> String {
        guard s.metres >= units.metres - 0.01, (s.metres / units.metres * 100).rounded() == 100 else { return tr("Last \(distance(s.metres))") }
        return units == .miles ? tr("Mile \(i + 1)") : tr("Kilometre \(i + 1)")
    }
    static func rate(_ p: Double, _ kind: OutingKind) -> String { kind == .ride ? "\(speed(p)) \(speedUnit)" : pace(p) }
    /// What a place on the way is: when, how high, how fast. Only what was measured.
    static func spot(_ s: Spot, _ kind: OutingKind, when: Bool = true) -> String {
        ([when ? time(s.date) : nil, s.height.map { tr("\(height($0)) high") }, s.pace.map { rate($0, kind) }] as [String?]).compactMap { $0 }.joined(separator: " · ")
    }
}
