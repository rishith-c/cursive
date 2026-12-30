import SwiftUI

/// The top of You: your face with the week round it, your name, and the look the app wears. A tap on the face changes it.
struct YouTop: View {
    var week: [OutDay]
    var name: () -> Void
    @Environment(Social.self) private var social
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage(Goal.key) private var stored: Data?
    var body: some View {
        let large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x16)) : AnyLayout(HStackLayout(spacing: Spacing.x24))) {
            NavigationLink { AvatarPage() } label: {
                FaceRings(days: week.ring, goal: Goal.days(stored), size: 116, ground: .sky) { OwnAvatar(size: $0) }.contentShape(.circle)
            }
            .accessibilityElement(children: .combine).accessibilityLabel(tr("Your avatar")).accessibilityIdentifier("avatar")
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Button(action: name) {
                    HStack(spacing: Spacing.x8) {
                        Whole(social.me?.name ?? tr("Sign in")).kitType(.heading, 700)
                        Image(systemName: social.me == nil ? "chevron.forward" : "pencil").font(.system(size: 15, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44).contentShape(.rect)
                }
                .accessibilityHint(social.me == nil ? "" : tr("Edit profile")).accessibilityIdentifier("yourName")
                looks
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).buttonStyle(Pressed())
    }
    /// The icon that is worn and how many looks there are to choose from.
    private var looks: some View {
        let mine = Wardrobe.shared
        return NavigationLink { ThemesPage() } label: {
            HStack(spacing: Spacing.x12) {
                LookArt(theme: mine.icon, size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    Whole(tr("Themes")).kitType(.text, 600)
                    Text(verbatim: mine.icon.name + " · " + tr("\(mine.count) of \(Theme.offered.count)")).kitType(.secondary).foregroundStyle(Kit.soft).monospacedDigit()
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            .frame(minHeight: 52).contentShape(.rect)
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier("themesRow")
    }
}
