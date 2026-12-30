import SwiftUI

/// Where a look is worn.
enum LookSide: String, CaseIterable, Sendable {
    case icon, ground
    @MainActor var name: String { self == .icon ? tr("App icon") : tr("Background") }
}

/// A look as it is worn: as the icon on the Home Screen, or as the ground of a small page.
struct LookArt: View {
    var theme: Theme
    var side = LookSide.icon
    var size: CGFloat = 64
    var body: some View {
        Group {
            switch side {
            case .icon: Image("Look-\(theme.id)" + (size > 84 ? "-large" : "")).resizable().interpolation(.high).frame(width: size, height: size)
            case .ground:
                ThemeGround(theme: theme, words: 0.6).frame(width: size * 0.78, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Kit.line) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The looks of the app, for its icon and for the ground of its pages, chosen apart (design, Themes): the ones there from the
/// start, the ones earned, and what the others take. The page itself stands on the ground that is worn.
struct ThemesPage: View {
    /// Over the whole app instead of in a stack.
    var closes = false
    @State var side = LookSide.icon
    @State private var choosing: Theme?
    /// Chosen as the icon in the sheet, and put on once that is gone.
    @State private var next: Theme?
    @State private var failed = false
    private let wardrobe = Wardrobe.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        LookPage(theme: wardrobe.background) { BackSign(closes: closes); Spacer(minLength: 0) } head: {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Themes")).accessibilityAddTraits(.isHeader)
                sides.padding(.top, Spacing.x16)
                Whole(tr("Free")).kitType(.heading).padding(.top, Spacing.x24).accessibilityAddTraits(.isHeader)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Kit.margin)
        } content: {
            Tallied { t in
                let all = wardrobe.stands(t.awards.sampled)
                looks(all.filter { $0.open && $0.theme.way == .free }, all.filter { $0.open && $0.theme.way != .free }, all.filter { !$0.open })
            }
            .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .sheet(item: $choosing, onDismiss: change) { WearSheet(theme: $0, first: side, icon: $next) }
        .alert(tr("That did not work. Try again in a moment."), isPresented: $failed) { Button(tr("OK")) {} }
    }
    /// iOS says in a window of its own that the icon has changed, over whatever is on top: never over a sheet on its way out.
    private func change() {
        guard let theme = next else { return }
        next = nil
        Task { failed = await !wardrobe.wear(icon: theme) }
    }

    // MARK: What is worn

    /// The icon and the ground, each with what is worn there. The one chosen here is what the page below shows.
    private var sides: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x16)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            ForEach(LookSide.allCases, id: \.self) { s in
                let on = s == side, worn = s == .icon ? wardrobe.icon : wardrobe.background
                Button { side = s; Haptics.play(.tick) } label: { label(s, worn, on) }
                    .accessibilityElement(children: .ignore).accessibilityLabel(s.name).accessibilityValue(worn.name)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("side.\(s.rawValue)")
            }
        }
    }
    private func label(_ s: LookSide, _ worn: Theme, _ on: Bool) -> some View {
        let dark = wardrobe.background.dark
        return VStack(alignment: .leading, spacing: Spacing.x12) {
            HStack(spacing: Spacing.x12) {
                LookArt(theme: worn, side: s, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.name).kitType(.text, 600)
                    Text(worn.name).kitType(.secondary).foregroundStyle(wardrobe.quiet)
                }
                // One line each, so both sides end at one height. Only the width may make them smaller.
                .lineLimit(1).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            Capsule().fill(on ? (dark ? .white : Kit.accent) : wardrobe.ink.opacity(0.16)).frame(height: on ? 3 : 1).frame(height: 3, alignment: .bottom)
        }
        .contentShape(.rect)
    }

    // MARK: The looks

    private func looks(_ free: [ThemeStand], _ earned: [ThemeStand], _ locked: [ThemeStand]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            gallery(free)
            if !earned.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                    Whole(tr("Earned")).kitType(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.x8)
                    Text(tr("\(earned.count) of \(earned.count + locked.count)")).kitType(.secondary).foregroundStyle(Kit.muted).monospacedDigit()
                }
                .padding(.top, Spacing.x24)
                gallery(earned)
            }
            if !locked.isEmpty {
                HStack(spacing: Spacing.x8) {
                    Whole(tr("Locked")).kitType(.heading).accessibilityAddTraits(.isHeader)
                    Image(systemName: "lock").font(.system(size: 17, weight: .medium)).foregroundStyle(Kit.muted).accessibilityHidden(true)
                }
                .padding(.top, Spacing.x32)
                ForEach(locked) { s in
                    NavigationLink { LockedLook(theme: s.theme) } label: { row(s) }.accessibilityElement(children: .combine).accessibilityIdentifier("locked.\(s.id)")
                    if s.id != locked.last?.id { Hairline() }
                }
            }
        }
    }
    /// Three beside each other, two where the words are large, and where they are largest one line each.
    private func gallery(_ some: [ThemeStand]) -> some View {
        let across = type.isAccessibilitySize ? (alone ? 1 : 2) : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x12, alignment: .top), count: across), spacing: Spacing.x16) {
            ForEach(some) { s in
                let on = s.theme == (side == .icon ? wardrobe.icon : wardrobe.background)
                Button { choosing = s.theme } label: { tile(s.theme, on) }
                    .accessibilityElement(children: .ignore).accessibilityLabel(s.theme.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("look.\(s.id)")
            }
        }
        .padding(.top, Spacing.x12)
    }
    private var alone: Bool { type >= .accessibility3 }
    private func tile(_ theme: Theme, _ on: Bool) -> some View {
        (alone ? AnyLayout(HStackLayout(spacing: Spacing.x12)) : AnyLayout(VStackLayout(spacing: Spacing.x4))) {
            LookArt(theme: theme, side: side)
                .frame(width: side == .icon ? 76 : 62, height: 76)
                // What is worn has a line round it, with paper between: it shows on a dark ground too.
                .background { if on, wardrobe.background.dark { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Kit.paper) } }
                .overlay { if on { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Kit.accent, lineWidth: 2) } }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x4) {
                if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.accent) }
                Text(theme.name).kitType(.secondary, on ? 650 : 500)
            }
            .multilineTextAlignment(alone ? .leading : .center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: alone ? .leading : .center).contentShape(.rect)
    }
    private func row(_ s: ThemeStand) -> some View {
        HStack(spacing: Spacing.x16) {
            LookArt(theme: s.theme, side: side, size: 60).frame(width: 60)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(s.theme.name).kitType(.text, 600)
                if let rule = s.theme.rule?.todo { Text(rule).kitType(.secondary) }
                if let far = s.far { Text(far).kitType(.fine).foregroundStyle(Kit.muted).monospacedDigit() }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.x16).frame(maxWidth: .infinity, alignment: .leading).contentShape([.interaction, .accessibility], .rect)
    }
}

/// What to do with a look somebody has: on the app's icon, on its pages, or both. What the page showed comes first.
struct WearSheet: View {
    var theme: Theme, first: LookSide
    /// Set when it is to be the icon. The page does that.
    @Binding var icon: Theme?
    private let wardrobe = Wardrobe.shared
    @State private var tall: CGFloat = 356
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Spacing.x12) {
                    Whole(theme.name).kitType(.heading, 700).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    RoundSign("xmark", tr("Close")) { dismiss() }
                }
                HStack(spacing: Spacing.x16) { LookArt(theme: theme, size: 72); LookArt(theme: theme, side: .ground, size: 72) }.padding(.top, Spacing.x8).padding(.bottom, Spacing.x16)
                let sides = first == .icon ? LookSide.allCases : LookSide.allCases.reversed()
                ForEach(sides, id: \.self) { s in choice(s.name, on: worn(s)) { wear([s]) }.accessibilityIdentifier("wear.\(s.rawValue)"); Hairline() }
                choice(tr("Use both"), on: sides.allSatisfy(worn)) { wear(LookSide.allCases) }.accessibilityIdentifier("wear.both")
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.top, Spacing.x24)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(tall)]).presentationBackground(Kit.paper).presentationCornerRadius(Kit.radius + 8)
    }
    private func worn(_ s: LookSide) -> Bool { theme == (s == .icon ? wardrobe.icon : wardrobe.background) }
    private func choice(_ words: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.x12) {
                Whole(words).kitType(.text, 550).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Kit.accent) }
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(.rect)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    private func wear(_ sides: [LookSide]) {
        Haptics.play(.click)
        if sides.contains(.ground) { wardrobe.wear(background: theme) }
        if sides.contains(.icon) { icon = theme }
        dismiss()
    }
}

/// The top of a page about one look: its icon, large on its own light, and under it its name and how it stands.
private struct LookHero<Below: View>: View {
    var theme: Theme, open: Bool, closes: Bool
    @ViewBuilder var below: Below
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        // Closer together on a small phone, and where the words need the room.
        GeometryReader { g in page(low: type.isAccessibilitySize || g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom < 740) }
    }
    private func page(low: Bool) -> some View {
        LookPage(theme: theme, tall: low ? 480 : 620, early: low ? 120 : 164) { BackSign(closes: closes); Spacer(minLength: 0) } head: {
            LookArt(theme: theme, size: low ? 120 : 164).shadow(color: .black.opacity(0.18), radius: 24, y: 12)
                .frame(maxWidth: .infinity).padding(.top, low ? Spacing.x8 : Spacing.x48).padding(.bottom, low ? Spacing.x12 : Spacing.x24)
        } content: {
            VStack(spacing: 0) {
                Whole(theme.name).kitType(.title).lineHeight(.title).accessibilityAddTraits(.isHeader).padding(.top, low ? Spacing.x24 : Spacing.x48)
                HStack(spacing: Spacing.x4) {
                    Image(systemName: open ? "checkmark" : "lock").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                    Text(open ? tr("Unlocked") : tr("Locked")).kitType(.secondary, 600)
                }
                .foregroundStyle(open ? Kit.accent : Kit.soft).padding(.top, Spacing.x8)
                below
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
    }
}

/// A look still to earn, in its own colours: what it takes, and how far along that is.
struct LockedLook: View {
    var theme: Theme
    @Environment(\.setUp) private var setUp
    var body: some View {
        Tallied { t in
            let stand = Wardrobe.shared.stands(t.awards.sampled).first { $0.theme == theme } ?? ThemeStand(theme: theme, open: false)
            LookHero(theme: theme, open: stand.open, closes: false) {
                if let rule = theme.rule { Text(stand.open ? rule.done : rule.todo).kitType(.text).lineHeight(.text).padding(.top, Spacing.x32) }
                if let far = stand.far {
                    FarLine(part: stand.part).padding(.top, Spacing.x24)
                    Text(far).kitType(.text, 600).monospacedDigit().padding(.top, Spacing.x12).accessibilityIdentifier("lookFar")
                }
            }
            // The way to it.
            .actionBar {} main: { if !stand.open { KitButton(text: tr("Start a workout"), style: .clear) { setUp() } } }
        }
    }
}

/// A look just earned, said once: its light, its icon and what it was earned with, and whether to wear it now. When one outing
/// has earned more than one, the others stand small below, to look at.
struct EarnedLook: View {
    var looks: [Theme]
    var done: () -> Void
    @State private var shown: Theme?
    @State private var failed = false
    private let wardrobe = Wardrobe.shared
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if let theme = shown ?? looks.first {
            LookHero(theme: theme, open: true, closes: true) {
                if let rule = theme.rule { Text(rule.done).kitType(.text).lineHeight(.text).padding(.top, Spacing.x32) }
                if looks.count > 1 {
                    HStack(spacing: Spacing.x12) {
                        ForEach(looks) { other in
                            let on = other == theme
                            Button { withAnimation(still ? nil : .easeInOut(duration: 0.35)) { shown = other }; Haptics.play(.tick) } label: {
                                LookArt(theme: other, size: 48).frame(width: 60, height: 60).overlay { if on { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Kit.accent, lineWidth: 2) } }
                            }
                            .accessibilityLabel(other.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.top, Spacing.x24)
                }
            }
            .actionBar { KitButton(text: tr("Not now"), style: .quiet, action: done) } main: { KitButton(text: tr("Use \(theme.name)")) { wear(theme) } }
            .alert(tr("That did not work. Try again in a moment."), isPresented: $failed) { Button(tr("OK")) {} }
            .task { _ = try? await Task.sleep(for: .seconds(still ? 0.1 : 0.4)); Haptics.play(.rise) }
        }
    }
    /// On the icon and on the pages: each can be changed alone later. The page closes when iOS has said what it has to say.
    private func wear(_ theme: Theme) {
        wardrobe.wear(background: theme)
        Task {
            guard await wardrobe.wear(icon: theme) else { failed = true; return }
            for _ in 0..<200 { try? await Task.sleep(for: .seconds(0.3)); if !Self.told { break } }
            done()
        }
    }
    private static var told: Bool {
        var top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let over = top?.presentedViewController { top = over }
        return top is UIAlertController
    }
}

/// Over the page that follows an outing: what it has just earned, once, a moment after that page has come up.
private struct TellsLooks: ViewModifier {
    var outing: UUID?
    @State private var new: New?
    private struct New: Identifiable { var id: UUID, looks: [Theme] }
    func body(content: Content) -> some View {
        content
            .background {
                Tallied { t in
                    // Asked again once the outing is kept.
                    Color.clear.task(id: "\(outing?.uuidString ?? "") \(t.all.count)") {
                        guard let outing, new == nil else { return }
                        let looks = Wardrobe.shared.news(of: outing, t.awards, t.all)
                        guard !looks.isEmpty, (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
                        Wardrobe.shared.take(t.awards, t.all); Wardrobe.shared.tell(looks)
                        new = New(id: outing, looks: looks)
                    }
                }
                .accessibilityHidden(true)
            }
            .fullScreenCover(item: $new) { n in NavigationStack { EarnedLook(looks: n.looks) { new = nil } } }
    }
}
extension View {
    /// Shows the looks an outing has just earned over this page, once and only then. Nil: not yet.
    func earnedLooks(from outing: UUID?) -> some View { modifier(TellsLooks(outing: outing)) }
}

// MARK: The ways to it

/// A line of Settings: the icon that is worn, and its name.
struct LooksLine: View {
    var tall: CGFloat = 48
    var body: some View {
        HStack(spacing: Spacing.x12) {
            LookArt(theme: Wardrobe.shared.icon, size: 26).frame(width: 28)
            Whole(tr("Themes and app icon")).kitType(.text, 550).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.x8)
            Text(Wardrobe.shared.icon.name).kitType(.secondary).foregroundStyle(Kit.muted)
            Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: tall, alignment: .leading).contentShape([.interaction, .accessibility], .rect)
    }
}

/// On You and over the badges: the icon that is worn, and how many looks somebody has.
struct LooksRow: View {
    var size: CGFloat = 48
    var body: some View {
        let mine = Wardrobe.shared
        NavigationLink { ThemesPage() } label: {
            HStack(spacing: Spacing.x12) {
                LookArt(theme: mine.icon, size: size)
                VStack(alignment: .leading, spacing: 0) {
                    Whole(tr("Themes and app icon")).kitType(.text, 600)
                    Text(verbatim: mine.icon.name + " · " + tr("\(mine.count) of \(Theme.offered.count)")).kitType(.secondary).foregroundStyle(Kit.soft).monospacedDigit()
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            .foregroundStyle(Kit.ink).frame(minHeight: 52).contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("themesRow")
    }
}

/// On the page of a badge: the look that comes with it.
struct LookOfBadge: View {
    var badge: Badge
    var body: some View {
        if let theme = Theme.of(badge) {
            let open = Wardrobe.shared.has(theme)
            NavigationLink { if open { ThemesPage() } else { LockedLook(theme: theme) } } label: {
                HStack(spacing: Spacing.x16) {
                    LookArt(theme: theme, size: 48)
                    VStack(alignment: .leading, spacing: 0) {
                        Whole(theme.name).kitType(.text, 600)
                        Text(open ? tr("Unlocked") : tr("Locked")).kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                }
                .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("lookOfBadge")
        }
    }
}

// MARK: To look at them

extension [Award] {
    /// -themesample: how far somebody modest has come, whatever is in the store.
    @MainActor var sampled: [Award] {
        #if DEBUG
        guard Dump.args.contains("-themesample") else { return self }
        let far: [Badge: Double] = [.fiveK: 4.2, .tenK: 4.2, .tenOnWheels: 0, .hourOut: 52, .fivePlaces: 3, .backAgain: 1, .allFour: 3, .sevenDays: 6, .hundredMiles: 98.8]
        return map { Award(badge: $0.badge, earned: nil, amount: far[$0.badge] ?? 0) }
        #else
        return self
        #endif
    }
}

#if DEBUG
/// `-tab You -screen themes`, and further in: `backgrounds`, `lockedlook`, `newlook`, `newlooks`.
struct ThemesDebug: View {
    static let names: Set<String> = ["themes", "backgrounds", "lockedlook", "newlook", "newlooks"]
    var name: String
    var body: some View {
        switch name {
        case "backgrounds": ThemesPage(side: .ground)
        case "lockedlook": LockedLook(theme: .aurora)
        case "newlook": EarnedLook(looks: [.clouds]) {}
        case "newlooks": EarnedLook(looks: [.clouds, .alpine]) {}
        default: ThemesPage()
        }
    }
}
#endif
