import CoreText
import SwiftUI
import WatchKit

/// How Cursive looks on the wrist: white on black, and sea glass once or twice.
@MainActor enum Wrist {
    static let sea = colour(0x86E4D5), ink = colour(0x0B0C0E)
    /// Units and second lines, and the same with the wrist down. Both are more than 7:1 on black.
    static let quiet = colour(0xBCC4C7), dim = colour(0x959A9D)
    /// What is still ahead on a bar, and a button that is not the first.
    static let track = colour(0x3A3A3C), button = colour(0x272829)

    /// The look is drawn for a watch 208 points wide: a smaller one gets all of it smaller.
    static let scale = min(1, WKInterfaceDevice.current().screenBounds.width / 208)

    /// Numbers read on the way: as large as the screen allows, whatever text size is set.
    static func number(_ size: CGFloat) -> Font {
        Tongue.latin ? .custom(manrope(size, 730), fixedSize: size * scale) : .system(size: size * scale, weight: .bold)
    }
    /// Words: they grow with the text size.
    static func words(_ size: CGFloat, _ weight: CGFloat = 660) -> Font {
        Tongue.latin ? .custom(manrope(size, weight), size: size * scale, relativeTo: .body) : .system(size >= 20 ? .title3 : size >= 16 ? .body : .footnote, weight: .semibold)
    }
    /// The name of the font at this weight: SwiftUI's own weights do not reach a variable font (as in Kit on the phone).
    private static func manrope(_ size: CGFloat, _ weight: CGFloat) -> String {
        let axis = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String), wght = NSNumber(value: 0x77676874)
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: "Manrope", axis: [wght: NSNumber(value: Double(weight))]]), size: size).fontName
    }

    nonisolated static func colour(_ v: Int) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
}

extension OutingKind {
    /// Its sign, as on the phone.
    var icon: String { switch self { case .run: "figure.run"; case .walk: "figure.walk"; case .hike: "figure.hiking"; case .ride: "figure.outdoor.cycle" } }
    @MainActor var sky: [Color] {
        let all = switch self {
        case .run: [0x23587E, 0x5796B0, 0xA6CECF]
        case .walk: [0x334C5C, 0x658293, 0xA7C0C7]
        case .hike: [0x27463B, 0x4F7B66, 0x9DBBA0]
        case .ride: [0x285C5E, 0x4A8580, 0xA0BCA4]
        }
        return all.map(Wrist.colour)
    }
}

/// A number with its unit: "9:12 /mi".
struct Amount: View {
    var reading: WristReading, size: CGFloat, unit: CGFloat
    var quiet = Wrist.quiet
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x4) {
            Text(verbatim: reading.value).font(Wrist.number(size)).monospacedDigit().tracking(Tongue.latin ? -0.045 * size * Wrist.scale : 0)
            if !reading.unit.isEmpty { Text(verbatim: reading.unit).font(Wrist.number(unit)).foregroundStyle(quiet) }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
    }
}

/// How much is done, 0 to 1.
struct Bar: View {
    var part: Double
    var body: some View {
        Capsule().fill(Wrist.track).overlay(alignment: .leading) {
            GeometryReader { g in Capsule().fill(Wrist.sea).frame(width: max(g.size.height, g.size.width * min(1, max(0, part)))) }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

/// The wide button: sea glass with ink for the first thing to do, grey for the other.
struct WideButton: ButtonStyle {
    var first = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Wrist.words(17, 750)).foregroundStyle(first ? Wrist.ink : .white)
            .frame(maxWidth: .infinity, minHeight: 44).background(first ? Wrist.sea : Wrist.button, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The gaps of the phone, as far as the wrist needs them.
enum Spacing { static let x4: CGFloat = 4, x8: CGFloat = 8, x12: CGFloat = 12, x16: CGFloat = 16, x24: CGFloat = 24 }

/// The sign or the few words at the top, beside the clock.
extension View {
    func top(_ words: Text) -> some View { navigationTitle { words.foregroundStyle(Wrist.sea) } }
    func top(_ kind: OutingKind) -> some View { top(Text(Image(systemName: kind.icon)).accessibilityLabel(kind.name)) }
}
