import SwiftUI

/// The name of a part of a page, and the way to all of it.
struct PartHead: View {
    var title: String
    /// "4 of 14", beside the arrow.
    var more: String?
    var action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var type
    init(_ title: String, more: String? = nil, action: (() -> Void)? = nil) { self.title = title; self.more = more; self.action = action }
    var body: some View {
        if let action { Button(action: action) { row(true) }.buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader) } else { row(false).accessibilityAddTraits(.isHeader) }
    }
    private func row(_ leads: Bool) -> some View {
        HStack(spacing: Spacing.x8) {
            // Under the title at the largest text, where side by side they break in the middle of a word.
            VStack(alignment: .leading, spacing: 0) {
                Whole(title).kitType(.heading, 700).foregroundStyle(Kit.ink)
                if type.isAccessibilitySize, let more { Whole(more).kitType(.secondary, 500).foregroundStyle(Kit.muted) }
            }
            Spacer(minLength: Spacing.x8)
            if !type.isAccessibilitySize, let more { Text(more).kitType(.secondary, 500).foregroundStyle(Kit.muted) }
            if leads { Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true) }
        }
        .multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(.rect)
    }
}

/// One thing worth knowing at a glance: its sign, its number, its name. Tapped, it opens the rest.
struct IconFact: View {
    var icon: String, name: String
    /// nil while it is being found out.
    var value: String?
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Button(action: action) {
            let large = type.isAccessibilitySize
            (large ? AnyLayout(HStackLayout(spacing: Spacing.x16)) : AnyLayout(VStackLayout(spacing: Spacing.x4))) {
                Image(systemName: icon).font(.system(size: 24, weight: .regular)).foregroundStyle(Kit.ink).frame(width: 40, height: 40)
                if large {
                    // One under the other: side by side they would break in the middle of a word.
                    VStack(alignment: .leading, spacing: 0) { Whole(name).kitType(.text).foregroundStyle(Kit.ink); number }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.x8)
                } else {
                    number
                    Text(name).kitType(.fine).foregroundStyle(Kit.muted).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: large ? 60 : 92).contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(value ?? tr("Checking")).accessibilityAddTraits(.isButton)
        .animation(.easeOut(duration: 0.25), value: value)
    }
    private var number: some View {
        Text(value ?? " ").font(Kit.font("Manrope", 18, 730, .body)).tracking(-0.7).foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.75).contentTransition(.numericText())
            .overlay { if value == nil { Capsule().fill(Kit.track).frame(width: 36, height: 8) } }
    }
}

/// A line with its sign that turns something on or off.
struct SwitchLine: View {
    var icon: String, text: String
    @Binding var on: Bool
    var body: some View {
        Toggle(isOn: $on) { SignWord(icon: icon, text: text) }.toggleStyle(KitSwitch()).frame(minHeight: 56)
    }
}

/// A sign and its word, as the lines of a page begin.
struct SignWord: View {
    var icon: String, text: String
    var weight: CGFloat = 550
    var body: some View {
        HStack(spacing: Spacing.x12) {
            Image(systemName: icon).font(.system(size: 19, weight: .regular)).foregroundStyle(Kit.ink).frame(width: 28).accessibilityHidden(true)
            Whole(text).kitType(.text, weight).foregroundStyle(Kit.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A line with its sign that leads further.
struct SignRow: View {
    var icon: String, text: String
    /// What it is set to, at the right.
    var value: String?
    /// A word more under it.
    var under: String?
    var leads = true
    var body: some View {
        HStack(spacing: Spacing.x12) {
            Image(systemName: icon).font(.system(size: 19, weight: .regular)).foregroundStyle(Kit.ink).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Whole(text).kitType(.text, 550).foregroundStyle(Kit.ink)
                if let under { Text(under).kitType(.fine).foregroundStyle(Kit.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.x8)
            if let value { Text(value).kitType(.secondary).foregroundStyle(Kit.muted) }
            if leads { Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true) }
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape([.interaction, .accessibility], .rect)
    }
}

/// A place as a picture with round corners, its name and a word under it.
struct PlaceTile: View {
    var gem: Gem
    var at: Date?
    var line: String?
    var width: CGFloat = 172, height: CGFloat = 124
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Scenery(gem: gem, at: at, side: width * 1.2).frame(width: width, height: height).clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(gem.name).font(Kit.font("Manrope", 16, 700, .callout)).tracking(-0.5).foregroundStyle(Kit.ink).lineLimit(1)
                if let line { Text(line).kitType(.fine).foregroundStyle(Kit.muted).lineLimit(1) }
            }
        }
        .frame(width: width, alignment: .leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// A place in a list: its picture with round corners, its name, and a word with its sign.
struct PlaceLine: View {
    var gem: Gem
    var at: Date?
    var line: String?, icon: String?
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            Scenery(gem: gem, at: at, side: large ? 440 : 180).frame(width: large ? nil : 84, height: large ? 160 : 64).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Whole(gem.name).font(Kit.font("Manrope", 18, 700, .body)).tracking(-0.6)
                if let line { DotLine(line: line, icon: icon).foregroundStyle(Kit.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if !large {
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, alignment: .leading)
        .contentShape([.interaction, .accessibility], .rect).accessibilityElement(children: .combine)
    }
}

/// "Sun, 11:00 AM · Fog likely below" on one line. Where that is too long it breaks at the dot, never inside the words, and the
/// sign goes with the words it stands for.
struct DotLine: View {
    var line: String, icon: String?
    var body: some View {
        ViewThatFits(in: .horizontal) {
            signed(line).fixedSize(horizontal: true, vertical: false)
            if let dot = line.range(of: " · ", options: .backwards) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(line[..<dot.lowerBound])).kitType(.secondary)
                    signed(String(line[dot.upperBound...]))
                }
            } else {
                signed(line)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(line).accessibilityAddTraits(.isStaticText)
    }
    private func signed(_ words: String) -> some View {
        HStack(spacing: Spacing.x4) {
            if let icon { Image(systemName: icon).font(.system(size: 14, weight: .medium)) }
            Text(words).kitType(.secondary)
        }
    }
}

/// A sign, a name and its value on one line.
struct ValueRow: View {
    var icon: String, name: String, value: String
    /// A word more behind the value.
    var more: String?
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
            SignWord(icon: icon, text: name)
            if !large { Spacer(minLength: 0) }
            HStack(spacing: Spacing.x8) {
                Text(value).kitType(.text, 700).foregroundStyle(Kit.ink)
                if let more { Text(more).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
            .monospacedDigit()
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// The name of a page.
struct PageTitle: View {
    var words: String
    init(_ words: String) { self.words = words }
    var body: some View { Whole(words).kitType(.title) }
}

/// A text whose words stay whole. Where one is too long for its line, as the largest text makes it, the text is set a size
/// smaller until it fits. Scripts that are written without spaces break where they always do.
struct Whole: View {
    var text: String
    init(_ text: String) { self.text = text }
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isAccessibilitySize, let word {
            ViewThatFits(in: .horizontal) {
                ForEach(DynamicTypeSize.allCases.filter { .large ... type ~= $0 }.reversed(), id: \.self) { size in
                    AsWideAsItsWord { Text(text); Text(verbatim: word).lineLimit(1).fixedSize().hidden() }.dynamicTypeSize(size)
                }
            }
        } else { Text(text) }
    }
    /// Thai and Lao, Burmese, Khmer, Japanese, Chinese.
    private static let unspaced: [ClosedRange<UInt32>] = [0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, 0x3040...0x30FF, 0x3400...0x9FFF]
    private var word: String? {
        let bound = text.unicodeScalars.contains { c in Self.unspaced.contains { $0.contains(c.value) } }
        if bound { return nil }
        let words = text.split(whereSeparator: { (c: Character) in c.isWhitespace || c == "-" }).map { String($0) }
        return words.max { $0.count < $1.count }
    }
}
/// The first view as it is, but asking for no less than the width of the second, which is never seen.
private struct AsWideAsItsWord: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.width == nil ? subviews[1].sizeThatFits(.unspecified) : subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        subviews[1].place(at: bounds.origin, proposal: .unspecified)
    }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        subviews[0].dimensions(in: ProposedViewSize(bounds.size))[explicit: guide]
    }
}

/// A small shift towards the end of the line: to the right, and to the left in Arabic, Hebrew and Urdu.
private struct Aside: ViewModifier {
    var x: CGFloat, y: CGFloat
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View { content.offset(x: direction == .rightToLeft ? -x : x, y: y) }
}
extension View { func aside(_ x: CGFloat, y: CGFloat = 0) -> some View { modifier(Aside(x: x, y: y)) } }
