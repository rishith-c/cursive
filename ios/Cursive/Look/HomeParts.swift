import SwiftUI

/// One of the best mornings, small enough that two and a bit stand side by side: the place, the day and the hour of the
/// light, what the sky will be, and how far it is. Who took the photo stands behind one word at the foot of the page.
struct MorningTile: View {
    var morning: BestMornings.Morning
    var zone: TimeZone
    static let width: CGFloat = 156
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Scenery(gem: morning.gem, at: morning.date, side: 220).frame(height: 104).clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous))
                .padding(.bottom, Spacing.x8)
            HStack(spacing: Spacing.x8) {
                Text(BestMornings.weekday(morning.date, now: Clock.now, zone: zone)).kitType(.text, 650)
                Text(BestMornings.hour(morning.date, zone: zone)).font(Kit.font("Manrope", 15, 600, .subheadline)).monospacedDigit().minimumScaleFactor(0.8)
                if !large { Image(systemName: morning.look.icon).font(.system(size: 16, weight: .regular)).accessibilityHidden(true) }
            }
            .lineLimit(1)
            Text(large ? morning.gem.name : morning.gem.brief).kitType(.text, 650).lineLimit(large ? 3 : 1)
            Text(morning.gem.reach).kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(large ? 2 : 1).minimumScaleFactor(0.85)
        }
        .frame(width: large ? 280 : Self.width, alignment: .leading)
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([BestMornings.brief(morning.date, now: Clock.now, zone: zone), morning.gem.name, morning.short, morning.gem.reach].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

/// A place near here: its photo, its name and the real way to it.
struct NearTile: View {
    var gem: Gem
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Scenery(gem: gem, side: 220).frame(height: large ? 140 : 96).clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous))
                .padding(.bottom, Spacing.x4)
            Text(large ? gem.name : gem.brief).kitType(.text, 650).lineLimit(large ? 4 : 1)
            // Its line keeps its room while the way is still being measured.
            Text(gem.reach.isEmpty ? " " : gem.reach).kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(large ? 2 : 1).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel([gem.name, gem.reach].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

extension Gem {
    /// As a small tile calls it: "Rancho San Antonio" for "Rancho San Antonio County Park". Only what kind of land it is
    /// goes, and only from a name too long for the tile.
    var brief: String {
        guard name.count > 20 else { return name }
        let ends = [" Regional Open Space Preserve", " Open Space Preserve", " State Recreation Area", " National Wildlife Refuge", " State Natural Reserve", " Regional Preserve", " Nature Preserve", " Regional Park", " County Park", " State Beach", " State Park"]
        return ends.first { name.hasSuffix($0) && name.count - $0.count > 4 }.map { String(name.dropLast($0.count)) } ?? name
    }
}

/// How long a drive may be: three choices side by side, the one in force on white.
struct DrivePicker: View {
    var within: Radius
    var choose: (Radius) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var knob
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Radius.all, id: \.self) { r in
                let on = r == within
                Button { if !on { Haptics.play(.tick); choose(r) } } label: {
                    Text(r.words).kitType(.secondary, on ? 650 : 500).foregroundStyle(on ? Kit.ink : Kit.soft).lineLimit(1).fixedSize()
                        .padding(.horizontal, Spacing.x12).frame(minHeight: 32)
                        .background { if on { Capsule().fill(Kit.paper).shadow(color: .black.opacity(0.08), radius: 3, y: 1).matchedGeometryEffect(id: "on", in: knob) } }
                        .frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityLabel(r.minutes < 60 ? tr("\(r.minutes) min drive") : tr("\(r.minutes / 60) h drive")).accessibilityIdentifier("within\(r.minutes)")
            }
        }
        .padding(.horizontal, 2)
        .background { Capsule().fill(Kit.track).frame(height: 36) }
        .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: within)
    }
}

/// Where the places are looked for: the phone's own place with its arrow, or a town somebody chose.
struct TownChip: View {
    var name: String, here: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x4) {
                Image(systemName: here ? "location.fill" : "mappin.and.ellipse").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                Text(name).kitType(.secondary, 550).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Kit.ink).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel(name).accessibilityHint(tr("Choose another town")).accessibilityIdentifier("otherTown")
    }
}
