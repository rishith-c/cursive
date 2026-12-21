import SwiftUI
import UIKit

/// Cursive's own controls. The tokens are neutral on purpose: the chosen design direction fills them in.
/// Screens use only these and the real Toggle (docs/feel.md, Controls); never Form, List, Picker or system blue.
enum Kit {
    // The standard: docs/look-standard.png (Rishith, 2026-12-20). Colours sampled from it. Change them here only.
    static let paper = Color(hex: "#fffefa")
    /// The warm white the photo fades into at the top of a page.
    static let warm = Color(hex: "#f3efe7")
    static let surface = Color(hex: "#fffefa").opacity(0.93)
    static let ink = Color(hex: "#202620")
    static let muted = Color(hex: "#686e65")
    static let line = Color(hex: "#202620").opacity(0.12)
    static let control = Color(hex: "#202620").opacity(0.05)
    static let onPhoto = Color.white
    /// The one filled button and selected text: deep navy (Rishith's direction 3, docs/gems.md).
    static let accent = Color(hex: "#142b48")
    static let onAccent = Color.white
    /// Small line icons beside rows.
    static let icon = Color(hex: "#67726a")
    static let radius: CGFloat = 28
    /// Small tiles.
    static let radiusSmall: CGFloat = 20
    static let gap = Spacing.x16
    static let margin = Spacing.margin
    /// How tall the frost is where a hero photo meets the page: Rishith is choosing between about 120 and a taller one.
    static let frost: CGFloat = 120

    // Manrope for titles, Inter for text (pair 03, both OFL, bundled in Resources/Fonts). Both are variable fonts:
    // the weight is set on the font's weight axis, since SwiftUI's .weight() does not reach a custom variable font.
    static func uiFont(_ family: String, _ size: CGFloat, _ weight: CGFloat) -> UIFont {
        let base = UIFontDescriptor(fontAttributes: [.family: family])
        let wght = NSNumber(value: 0x77676874) // 'wght'
        let d = base.addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: NSNumber(value: Double(weight))]])
        return UIFont(descriptor: d, size: size)
    }
    static func font(_ family: String, _ size: CGFloat, _ weight: CGFloat, _ style: UIFont.TextStyle) -> Font {
        Font(UIFontMetrics(forTextStyle: style).scaledFont(for: uiFont(family, size, weight)))
    }
    /// Every size asked for snaps to one of the five text styles (docs/feel.md); the weight is free.
    static func manrope(_ size: CGFloat, _ weight: CGFloat) -> Font { style(size >= 28 ? .title : size >= 18 ? .heading : TextStyle.snap(size), weight) }
    static func inter(_ size: CGFloat, _ weight: CGFloat = 400) -> Font { style(TextStyle.snap(size), weight) }
    static func style(_ t: TextStyle, _ weight: CGFloat? = nil) -> Font { font(t.family, t.size, weight ?? t.weight, t.scales) }
    static func title(_ size: CGFloat = 34) -> Font { style(size >= 28 ? .title : .heading) }
    static func heading(_ size: CGFloat = 24) -> Font { style(.heading) }
    static let titleTracking: CGFloat = -0.025
    static let headline = inter(17, 500)
    static let body = style(.text)
    static let small = style(.secondary)
    static let tiny = style(.fine)
    /// Live numbers on a trip only: read at a glance in sunlight.
    static let number = manrope(48, 700)
}

extension Text {
    /// A large heading with the tight tracking of the look.
    func kitTitle(_ size: CGFloat = 34) -> some View { let t: TextStyle = size >= 28 ? .title : .heading; return font(Kit.style(t)).tracking(t.size * Kit.titleTracking) }
}

/// The only gaps in Cursive (docs/feel.md): a grid of 4. Every padding and stack spacing uses one of these;
/// SpacingLintTests fails on any other number.
enum Spacing {
    static let x4: CGFloat = 4, x8: CGFloat = 8, x12: CGFloat = 12, x16: CGFloat = 16
    static let x24: CGFloat = 24, x32: CGFloat = 32, x48: CGFloat = 48, x64: CGFloat = 64
    /// Where a hero title sits over a frosted fade of height `frost`: just above the band, where the blur is still zero.
    static func aboveFrost(_ frost: CGFloat) -> CGFloat { frost * 0.75 + x8 }
    /// How far the photo runs under the top of the content: a quarter of the frost.
    static func underFrost(_ frost: CGFloat) -> CGFloat { frost / 4 }
    static let allowed: Set<CGFloat> = [0, 4, 8, 12, 16, 24, 32, 48, 64]
    /// The side margin on every screen: one left edge.
    static let margin = x24
    /// Section to section.
    static let section = x32
    /// A heading to its text.
    static let heading = x12
    /// Row to row; rows are at least `rowHeight` tall.
    static let row = x16
    static let rowHeight: CGFloat = 56
}

/// The five text styles, and no others: size / line height.
enum TextStyle: CaseIterable {
    /// 34/40 Manrope bold, the title on a photo.
    case title
    /// 24/30 Manrope.
    case heading
    /// 17/24 Inter.
    case text
    /// 15/20 Inter.
    case secondary
    /// 13/18 Inter.
    case fine

    var size: CGFloat { switch self { case .title: 34; case .heading: 24; case .text: 17; case .secondary: 15; case .fine: 13 } }
    var lineHeight: CGFloat { switch self { case .title: 40; case .heading: 30; case .text: 24; case .secondary: 20; case .fine: 18 } }
    var family: String { self == .title || self == .heading ? "Manrope" : "Inter" }
    var weight: CGFloat { switch self { case .title: 700; case .heading: 600; default: 400 } }
    var scales: UIFont.TextStyle { switch self { case .title: .largeTitle; case .heading: .title2; case .text: .body; case .secondary: .subheadline; case .fine: .footnote } }
    /// The Inter style nearest a size asked for.
    static func snap(_ size: CGFloat) -> TextStyle { size >= 16 ? .text : size >= 14 ? .secondary : .fine }
}

extension View {
    /// The line height of a text style, for text that can run to more than one line.
    func lineHeight(_ t: TextStyle) -> some View {
        lineSpacing(max(0, t.lineHeight - Kit.uiFont(t.family, t.size, t.weight).lineHeight))
    }

    /// The bottom of a page: the action bar, with scrolling content inset by its height + 24 so nothing is ever under it.
    func actionBar<Quiet: View, Main: View>(@ViewBuilder quiet: () -> Quiet, @ViewBuilder main: () -> Main) -> some View {
        safeAreaInset(edge: .bottom, spacing: Spacing.x24) { ActionBar(quiet: quiet(), main: main()) }
    }
}

/// A row that scrolls sideways past the margin (chips, faces, small tiles).
struct HRow<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { content }.scrollClipDisabled().accessibilityIdentifier("row")
    }
}

/// The green pill's measures.
enum Pill {
    static let height: CGFloat = 56
    static let padding: CGFloat = 28
    static let minWidth: CGFloat = 148
}

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// The colours of a place, from its own photo.
struct Tint: Equatable {
    var colours: [Color]
    init(_ shot: Shot?) { colours = (shot?.colours ?? []).map(Color.init(hex:)) }
    var deep: Color { colours.first ?? Kit.ink }
    /// Photo colours fading into the page.
    var fade: LinearGradient {
        LinearGradient(colors: (colours.isEmpty ? [Kit.line] : Array(colours.prefix(3))).map { $0.opacity(0.55) } + [Kit.paper],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// A place's photo from the cache, or a quiet tint while there is none.
struct Photo: View {
    var shot: Shot?
    var body: some View {
        if let shot, let image = UIImage(contentsOfFile: Photos.folder.appending(path: shot.file).path) {
            // Fill whatever frame it is given, without reporting the filled size back to the layout.
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
        } else {
            LinearGradient(colors: Tint(shot).colours.isEmpty ? [Kit.line, Kit.muted] : Tint(shot).colours, startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The one chip: a hairline capsule. Selected is shown by weight and a darker line, never by a fill.
struct KitChip: View {
    var text: String
    var on = false
    var locked = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x8) {
                if locked { Image(systemName: "lock").font(Kit.tiny) }
                Text(text).font(Kit.inter(15, on ? 700 : 400)).lineLimit(1)
            }
            .padding(.horizontal, Spacing.x16).frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(on ? Kit.ink : Kit.muted)
            .overlay { Capsule().strokeBorder(on ? Kit.ink : Kit.line, lineWidth: on ? 1.5 : 1) }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressed())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Every tap gives a small, quick press.
struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        // The whole laid-out label is the target, for touch and for VoiceOver, not only its text.
        configuration.label.contentShape([.interaction, .accessibility], .rect)
            .scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.spring(response: 0.35, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// The one filled look (dark green pill) and the one quiet look (ink text, no fill). Also for ShareLink and other labels.
struct PillLook: ViewModifier {
    var main = true
    func body(content: Content) -> some View {
        content
            .font(main ? Kit.inter(17, 600) : Kit.headline)
            .padding(.horizontal, main ? Pill.padding : 0).frame(minWidth: main ? Pill.minWidth : 44)
            .frame(height: Pill.height)
            .foregroundStyle(main ? Kit.onAccent : Kit.ink)
            .background { if main { Capsule().fill(Kit.accent) } }
            .contentShape([.interaction, .accessibility], .capsule)
    }
}

struct KitButton: View {
    enum Style { case main, quiet }
    var text: String
    var icon: String?
    var style = Style.main
    var busy = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x8) {
                if let icon { Image(systemName: icon).font(.system(size: 16, weight: .regular)) }
                Text(busy ? "One moment…" : text).lineLimit(style == .main ? 1 : 2)
            }
            .fixedSize(horizontal: style == .main, vertical: true)
            .modifier(PillLook(main: style == .main))
        }
        .buttonStyle(Pressed())
        .disabled(busy)
        .accessibilityIdentifier(style == .main ? "actionMain" : "")
    }
}

/// The bottom of a page (docs/feel.md): the quiet text button on the left margin and the green pill on the right margin,
/// centred on one line; 16 above, 12 above the home indicator; a soft fade behind. Labels never wrap or shrink: at the
/// largest text sizes the bar stacks instead, and it stops growing at accessibility size 2 so a label always fits.
struct ActionBar<Quiet: View, Main: View>: View {
    var quiet: Quiet
    var main: Main
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.x16) { quiet; Spacer(minLength: 0); main }
            VStack(spacing: Spacing.x8) { main; quiet }.frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x16).padding(.bottom, Spacing.x12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .background { LinearGradient(stops: [.init(color: Kit.paper.opacity(0), location: 0), .init(color: Kit.paper, location: 0.35)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        .accessibilityElement(children: .contain).accessibilityIdentifier("actionBar")
    }
}

struct KitField: View {
    @Binding var text: String
    var prompt: String
    var submit: () -> Void
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .regular)).foregroundStyle(Kit.ink).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Kit.ink.opacity(0.75)), axis: .vertical)
                .font(Kit.body).foregroundStyle(Kit.ink).tint(Kit.ink)
                .lineLimit(1...4).submitLabel(.go).focused($focused)
                .onSubmit(submit)
            if !text.isEmpty {
                Button { focused = false; submit() } label: {
                    Image(systemName: "arrow.right").font(Kit.headline).foregroundStyle(Kit.ink).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8).frame(minHeight: 56)
        .background(Kit.paper, in: .capsule)
        .overlay { Capsule().strokeBorder(Kit.line) }
    }
}

/// A slider drawn by Cursive.
struct KitSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var label: (Double) -> String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(label(value)).font(Kit.inter(14, 500)).foregroundStyle(Kit.ink)
            GeometryReader { g in
                let f = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
                ZStack(alignment: .leading) {
                    Capsule().fill(Kit.line).frame(height: 4)
                    Capsule().fill(Kit.ink).frame(width: max(4, g.size.width * f), height: 4)
                    Circle().fill(Kit.surface).overlay(Circle().strokeBorder(Kit.ink, lineWidth: 2)).frame(width: 26, height: 26)
                        .offset(x: (g.size.width - 26) * f)
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                    let x = min(max(0, d.location.x / g.size.width), 1)
                    value = min(range.upperBound, ((range.lowerBound + x * (range.upperBound - range.lowerBound)) / step).rounded() * step)
                })
            }
            .frame(height: 30)
        }
        .accessibilityElement().accessibilityLabel(label(value))
        .accessibilityAdjustableAction { d in value = min(range.upperBound, max(range.lowerBound, value + (d == .increment ? step : -step))) }
    }
}


/// A tall photo card with the title on the photo.
struct KitCard<Badge: View>: View {
    var shot: Shot?
    var title: String
    var subtitle: String
    var height: CGFloat = 440
    var titleSize: CGFloat = 30
    @ViewBuilder var badge: Badge
    var body: some View {
        Photo(shot: shot)
            .frame(maxWidth: .infinity).frame(height: height)
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, Tint(shot).deep.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    badge
                    Text(title).kitTitle(titleSize).foregroundStyle(Kit.onPhoto).lineLimit(2).minimumScaleFactor(0.7)
                    Text(subtitle).font(Kit.inter(14, 500)).foregroundStyle(Kit.onPhoto.opacity(0.9))
                }
                .padding(titleSize < 26 ? 16 : Kit.margin)
            }
            .clipShape(.rect(cornerRadius: Kit.radius))
            .contentShape(.rect(cornerRadius: Kit.radius))
    }
}

extension KitCard where Badge == EmptyView {
    init(shot: Shot?, title: String, subtitle: String, height: CGFloat = 440, titleSize: CGFloat = 30) {
        self.init(shot: shot, title: title, subtitle: subtitle, height: height, titleSize: titleSize) { EmptyView() }
    }
}


extension View {
    /// A sheet in Cursive's colours.
    func kitSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().presentationBackground(Kit.paper).presentationDragIndicator(.visible).presentationCornerRadius(Kit.radius + 10)
        }
    }
}


/// The page behind a place: its photo's colours fading into paper, drifting slowly so the page is never still.

/// A number that ticks to its new value.
struct Ticking: View {
    var value: String
    var unit: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(Kit.number).tracking(-2).contentTransition(.numericText()).monospacedDigit()
            if let unit { Text(unit).font(Kit.title(22)) }
        }
        .foregroundStyle(Kit.ink)
        .animation(.snappy, value: value)
    }
}

/// A line drawn along a route, growing from start to `progress`.
struct RouteLine: Shape {
    var points: [CGPoint]   // 0...1 in both axes
    var progress: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: CGPoint(x: first.x * rect.width, y: first.y * rect.height))
        for q in points.dropFirst() { p.addLine(to: CGPoint(x: q.x * rect.width, y: q.y * rect.height)) }
        return p.trimmedPath(from: 0, to: progress)
    }
    /// [lat, lon] pairs fitted into a unit square, north up.
    static func fit(_ coords: [[Double]]) -> [CGPoint] {
        guard let minLat = coords.map({ $0[0] }).min(), let maxLat = coords.map({ $0[0] }).max(),
              let minLon = coords.map({ $0[1] }).min(), let maxLon = coords.map({ $0[1] }).max() else { return [] }
        let cosine = cos((minLat + maxLat) / 2 * .pi / 180)
        let span = max((maxLat - minLat), (maxLon - minLon) * cosine, 1e-9)
        return coords.map { CGPoint(x: 0.5 + (($0[1] - (minLon + maxLon) / 2) * cosine) / span * 0.9, y: 0.5 - (($0[0] - (minLat + maxLat) / 2)) / span * 0.9) }
    }
}

/// A full-bleed photo at the top that stretches when pulled, drifts slower than the page, and folds into a small bar.
struct HeroPage<Content: View>: View {
    var shot: Shot?
    var title: String
    var subtitle: String
    var bar: String?
    var height: CGFloat = 470
    var trailing: AnyView?
    var overlay: AnyView?
    /// In a sheet the leading button closes instead of going back.
    var closes = false
    /// The frosted band where the photo meets the page (PhotoFrostFade).
    var frost: CGFloat = Kit.frost
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var scrolled = 0.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // The photo runs a quarter of the frost under the top of the content, frosting into the page.
                PhotoFrostFade(shot: shot, height: frost)
                    .frame(height: height + Spacing.underFrost(frost)).frame(maxWidth: .infinity).clipped()
                    .visualEffect { c, proxy in
                        let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                        return c.scaleEffect(y > 0 ? 1 + y / height : 1, anchor: .bottom).offset(y: y > 0 ? 0 : -y * 0.35)
                    }
                    .overlay { overlay?.mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 0.9)], startPoint: .top, endPoint: .bottom)) }
                    // Darken under the status bar and a little behind the title, above the frost.
                    .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .clear, location: 0.22),
                                                      .init(color: .clear, location: 0.45), .init(color: .black.opacity(0.22), location: 0.68), .init(color: .clear, location: 0.8)],
                                              startPoint: .top, endPoint: .bottom) }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(title).kitTitle(38).lineLimit(2).minimumScaleFactor(0.7)
                            Text(subtitle).font(Kit.inter(16, 500))
                        }
                        .foregroundStyle(Kit.onPhoto).shadow(color: .black.opacity(0.3), radius: 8, y: 1)
                        .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.aboveFrost(frost))
                    }
                    .padding(.bottom, -Spacing.underFrost(frost))
                content.padding(.horizontal, Kit.margin).padding(.top, 4).padding(.bottom, 48)
            }
        }
        .background(Kit.paper.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scrolled = y }
        .overlay(alignment: .top) {
            let folded = min(1, max(0, (scrolled - height + 150) / 60))
            HStack {
                Button { dismiss() } label: { Image(systemName: closes ? "xmark" : "chevron.left") }.buttonStyle(Circled(folded: folded)).accessibilityLabel(closes ? "Close" : "Back")
                Spacer()
                Text(folded > 0.5 ? title : (bar ?? "")).font(Kit.headline).foregroundStyle(folded > 0.5 ? Kit.ink : Kit.onPhoto).lineLimit(1)
                Spacer()
                if let trailing { trailing } else { Color.clear.frame(width: 44, height: 44) }
            }
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x8).padding(.bottom, Spacing.x8)
            .background { Rectangle().fill(.regularMaterial).opacity(folded).ignoresSafeArea(edges: .top) }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// The round frosted button over photos: matte, light, a dark line icon.
struct Circled: ButtonStyle {
    var folded = 0.0
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 17, weight: .regular)).foregroundStyle(Kit.ink)
            .frame(width: 44, height: 44)
            .contentShape([.interaction, .accessibility], .circle)
            .background(Circle().fill(.white.opacity(0.55 * (1 - folded))).background(.ultraThinMaterial.opacity(1 - folded), in: .circle))
            .overlay(Circle().strokeBorder(.white.opacity(0.5 * (1 - folded)), lineWidth: 0.5))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}

/// A line with an icon, for facts on a page.
struct KitFact: View {
    var icon: String
    var title: String
    var detail: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Image(systemName: icon).font(.system(size: 18, weight: .light)).foregroundStyle(Kit.icon).frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Kit.inter(16, 500)).foregroundStyle(Kit.ink)
                if let detail { Text(detail).font(Kit.small).foregroundStyle(Kit.muted) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
}

/// The green pill as a press-and-hold (docs/feel.md): 0.6 s, the fill runs across the pill with a rising haptic and lands
/// with a click; letting go early cancels and the fill runs back. A tap alone says how. VoiceOver activates it directly.
struct HoldButton: View {
    var text: String
    var seconds = 0.6
    var action: () -> Void
    @State private var progress = 0.0
    @State private var hint = false
    @State private var started: Date?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Text(hint ? "Hold to confirm" : text).lineLimit(1).fixedSize()
            .font(Kit.inter(17, 600)).foregroundStyle(Kit.onAccent)
            .padding(.horizontal, Pill.padding).frame(minWidth: Pill.minWidth).frame(height: Pill.height)
            .background {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Kit.accent)
                        // The hold fills in a lighter tone of the same navy, left to right.
                        Rectangle().fill(.white.opacity(0.18)).frame(width: g.size.width * progress)
                    }
                    .clipShape(.capsule)
                }
            }
            .scaleEffect(started != nil ? 0.97 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: started != nil)
            .contentShape(.capsule)
            .onLongPressGesture(minimumDuration: seconds) {
                Haptics.stopRise(); Haptics.play(.click)
                started = nil; progress = 0
                action()
            } onPressingChanged: { pressing in
                if pressing {
                    started = .now; hint = false
                    Haptics.startRise(seconds: seconds)
                    withAnimation(.linear(duration: seconds)) { progress = 1 }
                } else if let s = started {
                    // Let go early: cancel, run the fill back, and say how if it was only a tap.
                    Haptics.stopRise(); started = nil
                    withAnimation(still ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { progress = 0 }
                    if Date.now.timeIntervalSince(s) < 0.25 {
                        withAnimation { hint = true }
                        Task { try? await Task.sleep(for: .seconds(1.6)); withAnimation { hint = false } }
                    }
                }
            }
            .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel(text)
            .accessibilityHint("Press and hold")
            .accessibilityAction { action() }
            .accessibilityIdentifier("actionMain")
    }
}
