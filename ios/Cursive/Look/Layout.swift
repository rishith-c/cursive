import SwiftUI

/// Every measurement of the design lives in Resources/layout.json, copied from prototypes/onboarding.
/// All positions are on a 393 by 852 page that is scaled to the phone.
struct Layout: Decodable, Sendable {
    struct Step: Decodable, Sendable {
        struct Title: Decodable, Sendable {
            var x, y, size: CGFloat, centred: Bool
            init(from d: Decoder) throws {
                var c = try d.unkeyedContainer()
                x = try c.decode(CGFloat.self); y = try c.decode(CGFloat.self); size = try c.decode(CGFloat.self); centred = try c.decode(Bool.self)
            }
        }
        var id, headline, body, next: String
        var title: Title, orb: [CGFloat], ribbon: [CGFloat]?, bodyY: CGFloat, permission: String?
    }
    struct World: Decodable, Sendable { var name, paper, ink, muted, accent, shadow, light: String, available: Bool }
    struct Controls: Decodable, Sendable {
        struct Extra: Decodable, Sendable {
            /// Milliseconds.
            struct Timing: Decodable, Sendable { var listen, think, answer: Int }
            var distanceFont, voiceFont, goalSize, goalItalicSize, heroSizeFactor, beadSize, beadGap, spacing, caret, stroke: CGFloat
            var textInput, voiceHint, answer1, answer2, waveform: [CGFloat], timing: Timing
        }
        var back, bottom, skip, slider, units, distance, modeName, modeState, keep, modeCounter: [CGFloat]
        var radius, margin, bodyWidth, choiceHeight, choiceStep, modeFont, goalY: CGFloat
        var extra: Extra
    }
    struct Motion: Decodable, Sendable {
        struct Move: Decodable, Sendable {
            var frames: Double, curve: [Double]
            var seconds: Double { frames / 60 }
            var animation: Animation { .timingCurve(curve[0], curve[1], curve[2], curve[3], duration: seconds) }
            func value(_ time: Double) -> Double {
                UnitCurve.bezier(startControlPoint: .init(x: curve[0], y: curve[1]), endControlPoint: .init(x: curve[2], y: curve[3]))
                    .value(at: min(1, max(0, time / seconds)))
            }
        }
        struct Permission: Decodable, Sendable { var pulseSeconds, cadence, ringSeconds, dropSeconds: Double }
        var wake, travel, fold, sweep, rings: Move, permission: Permission
    }
    struct Art: Decodable, Sendable { var strands: Int, stroke, waveLength, orbHaloScale, haloOpacity, meshMinimumRadius: CGFloat, phasePerSecond: Double }
    struct Distance: Decodable, Sendable { var min, max, step, midpoint: Double }
    struct Sizes: Decodable, Sendable { var body, cta, secondary, small: CGFloat }

    var controls: Controls, motion: Motion, art: Art, distance: Distance, type: Sizes
    var modes: [World], steps: [Step]

    /// The approved pictures set headlines this much lower than layout.json says, in parts of the type size.
    static let drop: CGFloat = 0.17
    static let page = CGSize(width: 393, height: 852)
    static let it: Layout = bundled("layout")
}

func bundled<T: Decodable>(_ name: String) -> T {
    try! JSONDecoder().decode(T.self, from: Data(contentsOf: Bundle.main.url(forResource: name, withExtension: "json")!))
}

extension EnvironmentValues { @Entry var k: CGFloat = 1 }

/// The scaled page. Its background runs to the edges of the phone.
struct Page<Content: View>: View {
    var paper: Color
    @ViewBuilder var content: Content
    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / Layout.page.width, g.size.height / Layout.page.height)
            ZStack(alignment: .topLeading) { content }
                .frame(width: Layout.page.width * k, height: Layout.page.height * k, alignment: .topLeading)
                .environment(\.k, k)
                .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .background(paper)
        .ignoresSafeArea()
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

private struct At: ViewModifier {
    @Environment(\.k) var k
    var box: [CGFloat], alignment: Alignment
    func body(content: Content) -> some View {
        content.frame(width: box[2] * k, height: box[3] * k, alignment: alignment).offset(x: box[0] * k, y: box[1] * k)
    }
}
extension View {
    /// Left, top, width, height on the page.
    func at(_ box: [CGFloat], _ alignment: Alignment = .center) -> some View { modifier(At(box: box, alignment: alignment)) }
    func at(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ alignment: Alignment = .topLeading) -> some View { at([x, y, w, h], alignment) }
}

extension Color {
    init(hex: String) {
        let v = Int(hex.dropFirst(), radix: 16)!
        self.init(.sRGB, red: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    static let paper = Color(hex: "#f7f3f4"), ink = Color(hex: "#110c10"), grey = Color(hex: "#555157")
    static let forest = Color(hex: "#075837"), now = Color(hex: "#f44426"), pill = Color(hex: "#211f22")
}

// MARK: Type

enum Face {
    private static func descriptor(_ file: String) -> CTFontDescriptor {
        (CTFontManagerCreateFontDescriptorsFromURL(Bundle.main.url(forResource: file, withExtension: "ttf")! as CFURL) as! [CTFontDescriptor])[0]
    }
    nonisolated(unsafe) private static let geist = descriptor("Geist"), stix = descriptor("STIXTwoText-Italic")

    static func font(_ size: CGFloat, _ weight: CGFloat, italic: Bool) -> CTFont {
        if italic { return CTFontCreateWithFontDescriptor(stix, size, nil) }
        let attributes: [CFString: Any] = [
            kCTFontVariationAttribute: [0x77676874: weight],   // 'wght'
            kCTFontFeatureSettingsAttribute: [[kCTFontOpenTypeFeatureTag: "tnum", kCTFontOpenTypeFeatureValue: 1]]]
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(geist, attributes as CFDictionary), size, nil)
    }
    /// Width of one line in page points.
    static func width(_ text: String, _ size: CGFloat, _ weight: CGFloat = 500, tracking: CGFloat = -0.044) -> CGFloat {
        let s = NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font(size, weight, italic: false),
                                                              .init(kCTKernAttributeName as String): size * tracking])
        return CTLineGetTypographicBounds(CTLineCreateWithAttributedString(s), nil, nil, nil)
    }
    /// The largest size up to `size` at which the longest line fits.
    static func fit(_ text: String, _ size: CGFloat, in space: CGFloat) -> CGFloat {
        let widest = text.split(separator: "\n").map { width(String($0), size) }.max() ?? 0
        return widest > space ? size * space / widest : size
    }
}

private struct Typeset: ViewModifier {
    @Environment(\.k) var k
    @ScaledMetric(relativeTo: .body) var larger = 1.0
    var size, weight, tracking: CGFloat, italic, follows: Bool
    func body(content: Content) -> some View {
        let s = size * k * (follows ? larger : 1)
        content.font(Font(Face.font(s, weight, italic: italic))).tracking(s * tracking)
    }
}
extension View {
    /// Display type. Already as large as the page allows, so it does not follow Dynamic Type.
    func hero(_ size: CGFloat, _ weight: CGFloat = 500, italic: Bool = false) -> some View {
        modifier(Typeset(size: size, weight: weight, tracking: -0.044, italic: italic, follows: false)).lineLimit(1)
    }
    /// Reading type. Follows Dynamic Type and shrinks only when its place is full.
    func text(_ size: CGFloat, _ weight: CGFloat = 500) -> some View {
        modifier(Typeset(size: size, weight: weight, tracking: -0.022, italic: false, follows: true)).minimumScaleFactor(0.5)
    }
}

// MARK: Pieces used on more than one screen

/// A large number with its small grey label under it. A missing value is said, not filled in.
struct Fact: View {
    @Environment(\.k) var k
    var value: String?
    var label: String, size: CGFloat = 36, small: CGFloat = 15, gap: CGFloat = 5
    var centred = false, colour = Color.ink, muted = Color.grey
    var body: some View {
        VStack(alignment: centred ? .center : .leading, spacing: gap * k) {
            Text(value ?? "–").hero(size).foregroundStyle(value == nil ? muted : colour).minimumScaleFactor(0.5).contentTransition(.numericText())
            Text(label).text(small, 440).foregroundStyle(muted).lineLimit(1)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value ?? "Not known")
    }
}

struct Pills: View {
    @Environment(\.k) var k
    var names: [String]
    @Binding var chosen: Int
    var size: CGFloat = 16, padding: CGFloat = 17
    @Namespace private var space
    var body: some View {
        HStack(spacing: 2 * k) {
            ForEach(names.indices, id: \.self) { i in
                Button { withAnimation(.timingCurve(0.66, 0, 0.44, 0.93, duration: 0.46)) { chosen = i } } label: {
                    Text(names[i]).text(size).lineLimit(1).foregroundStyle(i == chosen ? .white : .ink)
                        .padding(.horizontal, padding * k).frame(height: 44 * k)
                        .background { if i == chosen { Capsule().fill(Color.pill).matchedGeometryEffect(id: "pill", in: space) } }
                        .contentShape(Capsule())
                }
                .accessibilityAddTraits(i == chosen ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
    }
}

/// Arrows are drawn: the fonts do not have them.
struct Arrow: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.move(to: CGPoint(x: r.maxX - r.height / 2, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX - r.height / 2, y: r.maxY))
        }
    }
}

struct BackButton: View {
    @Environment(\.k) var k
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Arrow().stroke(lineWidth: 2.4 * k).frame(width: 22 * k, height: 14 * k).scaleEffect(x: -1)
                .frame(width: 54 * k, height: 48 * k).contentShape(Rectangle())
        }
        .buttonStyle(.plain).at(Layout.it.controls.back).accessibilityLabel("Back")
    }
}

/// A circle that opens from a point. The new screen shows inside it, so type changes colour exactly at its edge.
private struct Opening: Shape {
    var open: Double, x: CGFloat, y: CGFloat
    var animatableData: Double { get { open } set { open = newValue } }
    func path(in r: CGRect) -> Path {
        if open >= 1 { return Path(r.insetBy(dx: -2000, dy: -2000)) }
        let k = min(r.width / Layout.page.width, r.height / Layout.page.height)
        let c = CGPoint(x: r.midX + (x - Layout.page.width / 2) * k, y: r.midY + (y - Layout.page.height / 2) * k)
        let radius = hypot(max(c.x, r.width - c.x), max(c.y, r.height - c.y)) * open
        return Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius))
    }
}
private struct Open: ViewModifier {
    var open: Double, x: CGFloat, y: CGFloat
    func body(content: Content) -> some View { content.clipShape(Opening(open: open, x: x, y: y)) }
}
private struct Stay: ViewModifier {
    var amount: Double
    func body(content: Content) -> some View { content.opacity(amount) }
}
extension AnyTransition {
    /// Opens out of the orb over the old screen, which stays until it is covered.
    static func opening(x: CGFloat = 196.5, y: CGFloat = 218) -> AnyTransition {
        .asymmetric(insertion: .modifier(active: Open(open: 0, x: x, y: y), identity: Open(open: 1, x: x, y: y)),
                    removal: .modifier(active: Stay(amount: 0.99), identity: Stay(amount: 1)))
    }
    /// Words fold up into place.
    static var fold: AnyTransition {
        .asymmetric(insertion: .modifier(active: Fold(amount: 1), identity: Fold(amount: 0)), removal: .identity)
    }
}
private struct Fold: ViewModifier {
    var amount: Double
    func body(content: Content) -> some View {
        content.rotation3DEffect(.degrees(66 * amount), axis: (1, 0, 0), perspective: 0.7).blur(radius: 5 * amount).opacity(1 - amount)
    }
}
