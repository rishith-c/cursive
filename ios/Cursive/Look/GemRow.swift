import SwiftUI

/// A place as a row: its name, what it is, how far and how high, and the pick's forecast. With `pictured` its photo
/// leads; a place with no picture of itself shows none, never one of somewhere else.
struct GemRow: View {
    var gem: Gem
    var sky: SkyCall?
    var pictured = false
    var zoom: Namespace.ID?
    var open: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let stacked = type.isAccessibilitySize
        Button(action: open) {
            (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))) {
                if pictured, gem.shot != nil {
                    photo.frame(width: stacked ? nil : 112, height: stacked ? 180 : 120).frame(maxWidth: stacked ? .infinity : nil)
                        .clipShape(.rect(cornerRadius: Kit.radiusSmall, style: .continuous))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    Text(gem.name).font(Kit.inter(17, 600)).foregroundStyle(Kit.ink)
                    Text(Line.facts(gem)).kitType(.secondary).foregroundStyle(Kit.ink).accessibilityIdentifier("resultLine")
                    if let sky {
                        HStack(spacing: Spacing.x8) {
                            Image(systemName: "cloud").accessibilityHidden(true)
                            Text("\(sky.chance.rawValue.capitalized) chance")
                        }
                        .kitType(.fine).foregroundStyle(Kit.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.top, stacked || !pictured ? 0 : Spacing.x4)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(Pressed())
    }

    @ViewBuilder private var photo: some View {
        if let zoom { Photo(shot: gem.shot).matchedTransitionSource(id: gem.id, in: zoom) } else { Photo(shot: gem.shot) }
    }
}
