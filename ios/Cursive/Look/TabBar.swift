import SwiftUI

/// The places in the app. A workout is no place: it starts from any of them.
enum Tab: String, CaseIterable {
    case home = "Home", plans = "Plans", you = "You"
    var name: String { switch self { case .home: tr("Home##the first tab"); case .plans: tr("Plans"); case .you: tr("You##the last tab") } }
    func icon(_ on: Bool) -> String { switch self { case .home: on ? "house.fill" : "house"; case .plans: "calendar"; case .you: on ? "person.fill" : "person" } }
}

/// The foot of the first pages: where you are in one matte frosted pill, and beside it the one thing to do from anywhere.
struct TabBar: View {
    @Binding var tab: Tab
    @Environment(\.setUp) private var setUp
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(Tracker.self) private var tracker: Tracker?
    @Environment(Social.self) private var social: Social?
    @Namespace private var space

    var body: some View {
        HStack(spacing: Spacing.x8) {
            HStack(spacing: 0) { ForEach(Tab.allCases, id: \.self) { name($0) } }
                .padding(Spacing.tabInset).background { frost }
            // While something is recorded the way back to it stands at the top of every page, and there is nothing to start.
            if tracker?.live == nil { start }
        }
        .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x4)
        .background(alignment: .bottom) { PaperUnderBar().opacity(0.9) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .sensoryFeedback(.selection, trigger: tab)
        .accessibilityElement(children: .contain).accessibilityIdentifier("tabBar")
    }

    private var frost: some View {
        Capsule().fill(Kit.paper.opacity(0.82)).background(.regularMaterial, in: .capsule).overlay(Capsule().strokeBorder(Kit.ink.opacity(0.07)))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }
    /// Someone asked them along: a dot at Plans.
    private func news(_ t: Tab) -> Bool { t == .plans && social?.invitations.isEmpty == false }

    private func name(_ t: Tab) -> some View {
        let on = t == tab
        return Button { withAnimation(still ? nil : .spring(response: 0.34, dampingFraction: 0.82)) { tab = t } } label: {
            VStack(spacing: Spacing.tabGap) {
                Image(systemName: t.icon(on)).font(.system(size: 19, weight: on ? .semibold : .regular)).frame(height: 24)
                    .overlay(alignment: .topTrailing) { if news(t) { Circle().fill(Kit.deep).frame(width: 8, height: 8).aside(6, y: -1) } }
                if !type.isAccessibilitySize { Text(t.name).kitType(.fine, on ? 680 : 520).lineLimit(1).minimumScaleFactor(0.5) }
            }
            .foregroundStyle(on ? Kit.ink : Kit.soft).frame(maxWidth: .infinity, minHeight: 52)
            .background { if on { Capsule().fill(Kit.ink.opacity(0.065)).matchedGeometryEffect(id: "tab", in: space) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // As the system tab bar: a long press shows the word large.
        .accessibilityShowsLargeContentViewer { Label(t.name, systemImage: t.icon(on)) }
        .accessibilityLabel(news(t) ? tr("\(t.name), new invitation") : t.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var start: some View {
        Button { Haptics.play(.click); setUp() } label: {
            HStack(spacing: Spacing.x8) {
                Image(systemName: "play.fill").font(.system(size: 16))
                if !type.isAccessibilitySize { Text(tr("Start")).font(Kit.font("Manrope", 17, 740, .body)).tracking(-0.5).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x16).frame(minWidth: 64, minHeight: 64)
            .background(Capsule().fill(Kit.sea)).contentShape([.interaction, .accessibility], .capsule)
        }
        .buttonStyle(Pressed()).accessibilityLabel(tr("Start a workout")).accessibilityIdentifier("startWorkout")
    }
}
