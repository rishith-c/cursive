import SwiftUI

/// The page of a finished outing. Its land lies under the whole page and shows through the window at the top; the paper
/// with the words and the action bar slides down off it when Play is pressed or the land is pinched. The land is one and
/// the same view all the time, so the fingers keep hold of it while it opens.
struct ReplayPage<Land: View, Page: View>: View {
    var mover: LandMover
    var name: String, there: String
    /// Back to where the page came from; without it there is no way back but the action bar.
    var back: (() -> Void)?
    /// Given the height of the window, and how much the foot of the whole screen covers.
    @ViewBuilder var land: (CGFloat, CGFloat) -> Land
    /// Given a view that is told the height of the window.
    @ViewBuilder var page: (@escaping (CGFloat) -> Void) -> Page
    @State private var window: CGFloat = 0
    @State private var foot: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { g in
            let whole = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom, open = CGFloat(mover.open)
            ZStack(alignment: .topLeading) {
                Kit.paper
                if window > 0 { land(window, foot + Spacing.x64).frame(height: whole) }
                page { window = $0 }
                    .safeAreaPadding(g.safeAreaInsets)
                    .offset(y: open * (whole - window + Spacing.x64))
                    .allowsHitTesting(!mover.opened).accessibilityHidden(mover.opened)
                words(g.safeAreaInsets.bottom).frame(maxHeight: .infinity, alignment: .bottom)
                    .offset(y: (1 - open) * (foot + Spacing.x64)).allowsHitTesting(mover.opened).accessibilityHidden(!mover.opened)
                if window > 0, !still { player.padding(.leading, Kit.margin).offset(y: (window + (whole - foot - window) * open) - 56) }
                if back != nil || open > 0 {
                    Button { if mover.opened { mover.change { $0.close() } } else { back?() } } label: { Image(systemName: mover.opened ? "xmark" : "chevron.left") }
                        .buttonStyle(Circled()).accessibilityLabel(mover.opened ? "Close" : "Back").opacity(back == nil ? open : 1)
                        .padding(.leading, Kit.margin).padding(.top, g.safeAreaInsets.top)
                }
            }
            .ignoresSafeArea()
        }
        .background(Kit.paper)
        .environment(\.colorScheme, .light)
        // The clock and the battery take the colour that is read on the land behind them.
        .preferredColorScheme(mover.dark ? .dark : .light)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private var player: some View {
        Button { mover.change { if mover.plays { $0.pause() } else { $0.enter(); $0.play() } } } label: { Image(systemName: mover.plays ? "pause" : "play").contentTransition(.symbolEffect(.replace)) }
            .buttonStyle(Circled()).accessibilityLabel(mover.plays ? "Pause" : "Play the outing").accessibilityIdentifier("play")
    }
    /// What is left of the page on the whole screen: where, and what was measured at the marker.
    private func words(_ under: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(name).kitType(.heading).lineLimit(1).minimumScaleFactor(0.6)
            Text(there).kitType(.secondary, 550).monospacedDigit().contentTransition(.identity).accessibilityIdentifier("spotOpen")
        }
        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).padding(.bottom, max(Spacing.x16, under))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foot = $0 }
        .background(alignment: .top) {
            VStack(spacing: 0) { LinearGradient(colors: [Kit.paper.opacity(0), Kit.paper], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x64); Kit.paper }
                .padding(.top, -Spacing.x64).allowsHitTesting(false)
        }
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 8).onEnded { d in if d.translation.height > 32 { mover.change { $0.close() } } })
    }
}

/// The paper of that page: clear at the top, where the land shows, with the words scrolling under it.
struct ReplayPaper<Content: View>: View {
    var told: (CGFloat) -> Void
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        GeometryReader { g in
            let window = (g.size.height + g.safeAreaInsets.top) * (type.isAccessibilitySize ? 0.28 : 0.42)
            VStack(spacing: 0) {
                LinearGradient(colors: [Kit.paper.opacity(0), Kit.paper], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x64)
                    .frame(height: window, alignment: .bottom).allowsHitTesting(false)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content }
                        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
                }
                .scrollBounceBehavior(.basedOnSize).background(Kit.paper)
            }
            .ignoresSafeArea(edges: .top)
            .onChange(of: window, initial: true) { told(window) }
        }
    }
}
