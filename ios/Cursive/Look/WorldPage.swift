import SwiftUI

/// The page of an outing: the real land fills the phone from edge to edge, and the numbers stand in it. Nothing has a box or
/// a panel. Where words are read the land itself is dark, in long slopes; while everything rests a pale sky lies over it.
struct WorldPage<Signs: View, Content: View, Foot: View>: View {
    enum Mood { case before, going, paused }
    /// The land, given how much of its foot lies under the buttons.
    var land: (CGFloat) -> World
    var mood: Mood
    @ViewBuilder var signs: Signs
    @ViewBuilder var content: Content
    @ViewBuilder var foot: Foot
    /// Where the buttons begin, from the top of the page.
    @State private var top: CGFloat?
    @State private var whole = false
    @Environment(\.accessibilityReduceMotion) private var still

    init(mood: Mood, land: @escaping (CGFloat) -> World, @ViewBuilder signs: () -> Signs, @ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot) {
        self.mood = mood; self.land = land; self.signs = signs(); self.content = content(); self.foot = foot()
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                ground(g).ignoresSafeArea()
                Dusk(mood: mood, line: line(g)).ignoresSafeArea()
                VStack(spacing: 0) {
                    HStack(spacing: Spacing.x8) { signs; WholeSign(open: $whole) }.frame(minHeight: 44)
                    content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    foot.frame(maxWidth: .infinity).padding(.bottom, Spacing.x8).onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("world")).minY } action: { top = $0 }
                }
                .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
            }
        }
        .coordinateSpace(.named("world"))
        .fullScreenCover(isPresented: $whole) { WholeWorld(follows: land(0).follows) { land(0).whole($0, foot: $1) } foot: { _ in EmptyView() } }
        .foregroundStyle(mood == .paused ? Kit.ink : .white)
        .animation(still ? nil : .easeInOut(duration: 0.4), value: mood)
        .background(World.dark, ignoresSafeAreaEdges: .all)
        .toolbarVisibility(.hidden, for: .navigationBar)
        // The clock is white on the dark land; what is made of paper stays light.
        .environment(\.colorScheme, .light).preferredColorScheme(mood == .paused ? .light : .dark)
    }
    /// Where the buttons begin, in parts of the whole screen.
    private func line(_ g: GeometryProxy) -> Double {
        let all = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
        return top.map { min(0.92, max(0.7, Double(($0 + g.safeAreaInsets.top) / max(1, all)))) } ?? 0.84
    }
    /// Apple's name stands on the land right above the buttons, never under one.
    private func ground(_ g: GeometryProxy) -> World {
        var w = land(top.map { g.size.height + g.safeAreaInsets.bottom - $0 } ?? 132)
        w.night = true
        return w
    }
}

/// Dusk where words stand, and a pale sky while everything rests. Slopes over the land, never a box: white on it is at least
/// 7:1 even over sand and snow. Right above the buttons the land is left clear, because Apple's name stands there.
private struct Dusk: View {
    var mood: WorldPage<EmptyView, EmptyView, EmptyView>.Mood
    /// Where the buttons begin, in parts of the screen.
    var line: Double
    @Environment(\.dynamicTypeSize) private var type
    init<A, B, C>(mood: WorldPage<A, B, C>.Mood, line: Double) { self.mood = switch mood { case .before: .before; case .going: .going; case .paused: .paused }; self.line = line }
    private static let night = Color(hex: "#061d29")
    /// The largest words reach further down, and so does their dusk.
    private var large: Bool { type.isAccessibilitySize }
    private func foot(_ dark: Double) -> [(dark: Double, at: Double)] { [(0.08, line - 0.005), (dark, line + 0.06), (0.86, 1)] }

    var body: some View {
        ZStack {
            before.opacity(mood == .before ? 1 : 0)
            going.opacity(mood == .going ? 1 : 0)
            resting.opacity(mood == .paused ? 1 : 0)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private var before: some View {
        ZStack {
            Self.down([(0.78, 0), (0.8, 0.2), (0.5, 0.31), (0.16, 0.42), (0.06, 0.6)] + foot(0.56))
            // Dark to the end of the names beside the round signs.
            Self.pool(at: UnitPoint(x: 0, y: large ? 0.53 : 0.46), wide: large ? 0.66 : 0.62, tall: large ? 0.32 : 0.36, dark: 0.8, fall: [(1, 0), (0.97, 0.55), (0.84, 0.78), (0.35, 0.92), (0, 1)])
        }
    }
    private var going: some View {
        ZStack {
            if large {
                Self.down([(0.74, 0), (0.72, 0.16), (0.64, 0.3), (0.6, 0.42), (0.16, 0.54), (0.06, 0.62)] + foot(0.56))
                Self.pool(at: UnitPoint(x: 0.1, y: 0.16), wide: 1, tall: 0.42, dark: 0.72)
                // Ends above Apple's name on the map, which must be read.
                Self.pool(at: UnitPoint(x: 0, y: 0.6), wide: 0.64, tall: 0.21, dark: 0.84, fall: Self.steep)
            } else {
                // Dark under the large number, then only where the words stand at the side: the land beside them is seen.
                Self.down([(0.74, 0), (0.74, 0.24), (0.7, 0.27), (0.22, 0.36), (0.12, 0.46), (0.06, 0.6)] + foot(0.56))
                Self.pool(at: UnitPoint(x: 0.1, y: 0.13), wide: 1.02, tall: 0.2, dark: 0.7)
                Self.pool(at: UnitPoint(x: 0, y: 0.345), wide: 0.84, tall: 0.13, dark: 0.8, fall: Self.steep)
                Self.pool(at: UnitPoint(x: 0, y: 0.57), wide: 0.67, tall: 0.235, dark: 0.84, fall: Self.steep)
            }
        }
    }
    private var resting: some View {
        ZStack {
            Self.down([(0.1, 0.4), (0.16, 0.6)] + foot(0.62))
            LinearGradient(stops: [("#a8d5e9", 1.0, 0.0), ("#d9ecf0", 1, 0.14), ("#f2f6ed", 0.96, 0.25), ("#f0f3ea", 0.9, 0.34), ("#eef1e8", 0.5, 0.42), ("#eef1e8", 0, 0.52)].map { .init(color: Color(hex: $0.0).opacity($0.1), location: $0.2) }, startPoint: .top, endPoint: .bottom)
        }
    }
    /// Dark to the end of the words, and gone soon after.
    private static let steep: [(Double, Double)] = [(1, 0), (0.97, 0.6), (0.84, 0.8), (0.4, 0.9), (0, 1)]
    private static func down(_ stops: [(dark: Double, at: Double)]) -> LinearGradient {
        LinearGradient(stops: stops.map { .init(color: night.opacity($0.dark), location: $0.at) }, startPoint: .top, endPoint: .bottom)
    }
    /// A round darkness with no edge, so wide and tall in parts of the screen.
    private static func pool(at p: UnitPoint, wide: Double, tall: Double, dark: Double, fall: [(Double, Double)] = [(1, 0), (0.92, 0.3), (0.66, 0.56), (0.26, 0.8), (0, 1)]) -> some View {
        GeometryReader { g in
            EllipticalGradient(stops: fall.map { .init(color: night.opacity(dark * $0.0), location: $0.1) }, center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: g.size.width * wide * 2, height: g.size.height * tall * 2).position(x: g.size.width * p.x, y: g.size.height * p.y)
        }
    }
}

/// The land over the whole screen, turned by hand, with the way back, the names of its places, and a few words at its foot.
struct WholeWorld<Land: View, Foot: View>: View {
    var follows = false
    /// Given its eye, and how much of its foot lies under words.
    @ViewBuilder var land: (WorldEye, CGFloat) -> Land
    @ViewBuilder var foot: (WorldEye) -> Foot
    @State private var eye = WorldEye()
    @State private var top: CGFloat?

    var body: some View {
        GeometryReader { g in
            ZStack {
                land(eye, top.map { g.size.height + g.safeAreaInsets.bottom - $0 } ?? 0).ignoresSafeArea()
                if !eye.failed { Evening(foot: Foot.self != EmptyView.self).ignoresSafeArea() }
                VStack(spacing: 0) {
                    HStack(spacing: Spacing.x8) {
                        BackSign(closes: true)
                        Spacer(minLength: 0)
                        if !eye.failed { NamesSign(); WorldSign(eye: eye, follows: follows) }
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 0) { foot(eye) }.frame(maxWidth: .infinity, minHeight: 1).onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("whole")).minY } action: { top = $0 }
                }
                .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8)
            }
        }
        .coordinateSpace(.named("whole"))
        .foregroundStyle(eye.failed ? Kit.ink : .white)
        .background(Kit.paper, ignoresSafeAreaEdges: .all)
        .onLand(eye)
    }
}

/// What stands at the foot of the whole screen: which way it is, what is at the mark, and the button that goes along it.
struct WholeWords: View {
    var name: String, there = ""
    var mover: LandMover?
    var eye: WorldEye
    var play = ""
    var body: some View {
        HStack(spacing: Spacing.x16) {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(name).kitType(.heading, 750).lineLimit(1).minimumScaleFactor(0.6)
                if !there.isEmpty { Text(there).kitType(.secondary, 550).monospacedDigit().contentTransition(.identity).accessibilityIdentifier("spotOpen") }
            }
            Spacer(minLength: 0)
            if let mover { PlaySign(mover: mover, eye: eye, name: play) }
        }
        .padding(.top, Spacing.x8).dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// Opens the land over the whole screen.
struct WholeSign: View {
    @Binding var open: Bool
    var body: some View { RoundSign("arrow.up.left.and.arrow.down.right", tr("Map")) { open = true }.accessibilityIdentifier("wholeMap") }
}

/// The names of places on the land, there or not: kept for every map.
private struct NamesSign: View {
    @AppStorage(World.named) private var on = false
    var body: some View {
        RoundSign(on ? "signpost.right.fill" : "signpost.right", tr("Place names")) { on.toggle(); Haptics.play(.tick) }
            .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle).accessibilityIdentifier("placeNames")
    }
}

/// Goes along the way, and stops. Nothing goes by itself where motion is reduced.
struct PlaySign: View {
    var mover: LandMover
    var eye: WorldEye
    var name: String
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if !still {
            RoundSign(mover.plays ? "pause.fill" : "play.fill", mover.plays ? tr("Pause") : name) {
                Haptics.play(.click)
                if mover.plays { mover.change { $0.pause() } } else { mover.change { $0.play() }; if eye.held { eye.back() } }
            }
            .accessibilityIdentifier("play")
        }
    }
}

/// Dusk at the top, where the clock and the signs are, and at the foot where words stand.
struct Evening: View {
    var foot = false
    private static let night = Color(hex: "#061d29")
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Self.night.opacity(0.62), Self.night.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 120)
            Spacer(minLength: 0)
            if foot { LinearGradient(stops: [.init(color: Self.night.opacity(0), location: 0), .init(color: Self.night.opacity(0.74), location: 0.5), .init(color: Self.night.opacity(0.86), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 176) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View {
    /// A page with the land at its top: the clock is white on it, and dark on paper while the land cannot come. What is made
    /// of paper stays light.
    func onLand(_ eye: WorldEye) -> some View { environment(\.colorScheme, .light).preferredColorScheme(eye.failed ? .light : .dark) }
}

/// A way on the land with a mark that is moved along it, by itself or by a finger on it. While it is under way the camera
/// goes behind it; at the end all of the way is seen again. A hand that turns the land stops it.
struct TraceWorld: View {
    var eye: WorldEye
    var mover: LandMover
    var trace: Trace
    var place: Point?
    var photos: [World.Photo] = []
    /// Nobody has gone it yet: a finer line, as wherever a way lies ahead.
    var planned = false
    var room: CGRect, foot: CGFloat
    /// The whole screen has the mark now: this one stands still under it.
    var rests = false
    var words = ""
    /// A finger took the mark from one point of the way to another.
    var slid: (Int, Int) -> Void = { _, _ in }
    /// The side to look from, all along the way.
    @State private var turns: CameraWay?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let s = rests ? trace.last : mover.flight.s.x, on = trace.at(s), side = trace.heading(s)
        // At rest at the end the flag alone says where that is.
        let ends = mover.place == nil && on != nil && place.map { $0.distance(to: on!) < 40 } == true
        World(eye: eye, ahead: planned ? trace.points : [], walked: planned ? [] : trace.points, place: place, you: ends ? nil : on, going: side, heights: trace.heights, photos: photos,
              near: near(on, side, s), holds: !rests && mover.flight.traced, pull: pull, room: room, foot: foot, words: words)
            .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
            .onChange(of: still, initial: true) { mover.change { $0.still = still } }
            .onChange(of: eye.held) {
                if $1 { mover.change { $0.pause() } }
                // Asked back to the whole way: the mark goes to its end again.
                else if !mover.plays, mover.place != nil { mover.change { $0.go(to: trace.last) } }
            }
            .task { let way = trace; turns = await Task.detached { way.turns() }.value }
    }
    private func near(_ on: Point?, _ side: Double, _ s: Double) -> World.Near? {
        guard !rests, !still, mover.place != nil, let on else { return nil }
        return .init(at: on, turn: turns.map { -Double($0.at(s).yaw) * 180 / .pi } ?? side)
    }
    private var pull: World.Pull {
        World.Pull(at: { [mover] in mover.flight.goal }, to: { [mover, slid] s in
            let from = Int(mover.flight.goal.rounded()), to = Int(s.rounded())
            mover.change { $0.trace(to: s) }
            if from != to { slid(from, to) }
        }, done: { [mover] in mover.change { $0.lift() } })
    }
    private func step(_ by: Int) { mover.change { [last = trace.last] in $0.go(to: $0.goal + Double(by) * max(1, last / 20)) } }
}

/// The one button that begins or goes on: sea glass on the land, read with one look and hit without one.
struct SeaButton: View {
    var text: String, icon: String?
    var action: () -> Void
    init(_ text: String, icon: String? = nil, action: @escaping () -> Void) { self.text = text; self.icon = icon; self.action = action }
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x12) {
                if let icon { Image(systemName: icon).font(.system(size: 21, weight: .bold)).accessibilityHidden(true) }
                Text(text).font(Kit.font("Manrope", 23, 760, .title2)).tracking(-1).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x24).frame(maxWidth: .infinity).frame(height: 72)
            .background(Capsule().fill(Kit.sea)).contentShape([.interaction, .accessibility], .capsule)
        }
        .buttonStyle(Pressed()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// A round sign on the land: matte and pale, or in sea glass for the one that matters.
struct WorldFace: View {
    var icon: String
    var side: CGFloat = 54
    var main = false
    var body: some View {
        Image(systemName: icon).font(.system(size: main ? side * 0.4 : 21, weight: main ? .bold : .medium)).foregroundStyle(Kit.ink)
            .contentTransition(.symbolEffect(.replace)).frame(width: side, height: side)
            .background { if main { Circle().fill(Kit.sea) } else { Circle().fill(Kit.paper.opacity(0.76)).background(.ultraThinMaterial, in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1)) } }
            .contentShape([.interaction, .accessibility], .circle)
    }
}
