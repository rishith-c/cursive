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
    static let ink = Color(hex: "#0B0C0E")
    /// Secondary text on paper. On a photo's glass (cards, the Sky screen) secondary text is ink, lighter in weight.
    static let muted = Color(hex: "#686e65")
    static let line = Color(hex: "#0B0C0E").opacity(0.12)
    static let control = Color(hex: "#0B0C0E").opacity(0.05)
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

    // Manrope for titles, Inter for text (pair 03, both OFL, bundled in Resources/Fonts). Both are variable fonts:
    // the weight is set on the font's weight axis, since SwiftUI's .weight() does not reach a custom variable font.
    static func uiFont(_ family: String, _ size: CGFloat, _ weight: CGFloat) -> UIFont {
        let base = UIFontDescriptor(fontAttributes: [.family: family])
        let wght = NSNumber(value: 0x77676874) // 'wght'
        let d = base.addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: NSNumber(value: Double(weight))]])
        return UIFont(descriptor: d, size: size)
    }
    /// Made by name (each weight on the axis has its own, "Inter-Regular_wght2260000"), so it grows with the text size of
    /// the view it is on and a `.dynamicTypeSize(...)` limit holds; a font from UIFontMetrics follows only the phone's.
    static func font(_ family: String, _ size: CGFloat, _ weight: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(uiFont(family, size, weight).fontName, size: size, relativeTo: style)
    }
    /// Every size asked for snaps to one of the five text styles (docs/feel.md); the weight is free.
    static func manrope(_ size: CGFloat, _ weight: CGFloat) -> Font { style(size >= 28 ? .title : size >= 18 ? .heading : TextStyle.snap(size), weight) }
    static func inter(_ size: CGFloat, _ weight: CGFloat = 400) -> Font { style(TextStyle.snap(size), weight) }
    static func style(_ t: TextStyle, _ weight: CGFloat? = nil) -> Font { font(t.family, t.size, weight ?? t.weight, t.scales) }
    static func title(_ size: CGFloat = 34) -> Font { style(size >= 28 ? .title : .heading) }
    static func heading(_ size: CGFloat = 24) -> Font { style(.heading) }
    static let headline = inter(17, 500)
    static let body = style(.text)
    static let small = style(.secondary)
    static let tiny = style(.fine)
    /// The Sky screen's chosen time (A11): Manrope 700 56/64, tracked like a title.
    static let display = font("Manrope", 56, 700, .largeTitle)
    static let displayTracking: CGFloat = 56 * TextStyle.title.tracking
    /// Results (A21): your own words as the title, 27/34, and a place's name in its row, 20/26.
    static let query = font("Manrope", 27, 700, .title), rowName = font("Manrope", 20, 700, .title3)
    /// Live numbers on a trip only: read at a glance in sunlight.
    static let number = manrope(48, 700)
}

extension Text {
    /// A large heading with the tight tracking of the look.
    /// Photo, card and page titles: Manrope 700 (TOKENS.md), at the title or heading size.
    func kitTitle(_ size: CGFloat = 34) -> some View { let t: TextStyle = size >= 28 ? .title : .heading; return font(Kit.style(t, TextStyle.title.weight)).tracking(t.size * t.tracking) }
}

extension View {
    /// A text style with its tracking (TOKENS.md, path.css): every screen sets type through this or `kitTitle`; other
    /// Inter labels get the reading tracking the app sets at its root.
    func kitType(_ t: TextStyle, _ weight: CGFloat? = nil) -> some View { font(Kit.style(t, weight)).tracking(t.size * t.tracking) }
}

/// The only gaps in Cursive (docs/feel.md): a grid of 4. Every padding and stack spacing uses one of these;
/// SpacingLintTests fails on any other number.
enum Spacing {
    static let x4: CGFloat = 4, x8: CGFloat = 8, x12: CGFloat = 12, x16: CGFloat = 16
    static let x24: CGFloat = 24, x32: CGFloat = 32, x48: CGFloat = 48, x64: CGFloat = 64
    /// How far above a caption the frost begins: the caption sits on the frost, in ink.
    static let glass: CGFloat = 128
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
    /// Two exceptions to the grid, as drawn in the approved tab bar (A18 option 3, a18.css): 6 round the grey pill, so it
    /// shares the bar's centres, and 2 between an icon and its word.
    static let tabInset: CGFloat = 6, tabGap: CGFloat = 2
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
    var weight: CGFloat { switch self { case .title: 700; case .heading: 650; default: 400 } }
    /// Letter-spacing in em: titles −0.04, reading text −0.025, small text −0.018.
    var tracking: CGFloat { switch self { case .title, .heading: -0.04; case .text: -0.025; case .secondary, .fine: -0.018 } }
    var scales: Font.TextStyle { switch self { case .title: .largeTitle; case .heading: .title2; case .text: .body; case .secondary: .subheadline; case .fine: .footnote } }
    /// The Inter style nearest a size asked for.
    static func snap(_ size: CGFloat) -> TextStyle { size >= 16 ? .text : size >= 14 ? .secondary : .fine }
}

extension View {
    /// The line height of a text style, for text that can run to more than one line.
    func lineHeight(_ t: TextStyle) -> some View {
        lineSpacing(max(0, t.lineHeight - Kit.uiFont(t.family, t.size, t.weight).lineHeight))
    }

    /// The bottom of a page: the action bar's buttons on the page, with scrolling content inset by its height + 24 so
    /// the last row can scroll clear of it. Page text scrolling under it fades into paper over 32 pt and is gone by
    /// the bar's top, so no text ever shares pixels with a bar label (audit 9). No hairline, no edge blur.
    func actionBar<Quiet: View, Main: View>(@ViewBuilder quiet: () -> Quiet, @ViewBuilder main: () -> Main) -> some View {
        floatingBar { ActionBar(quiet: quiet(), main: main()).background(alignment: .top) { PaperUnderBar() } }
    }
    /// The same bar with no paper under it: content marked `fadesUnderBar()` fades clear over `fade` points by the
    /// bar's top instead (the sky screen).
    func stackedActionBar<Quiet: View, Main: View>(fade: CGFloat? = nil, @ViewBuilder quiet: () -> Quiet, @ViewBuilder main: () -> Main) -> some View {
        floatingBar(fade: fade) { ActionBar(quiet: quiet(), main: main()) }
    }

    /// Something that floats over the bottom of a page on its own (the word bar, the action bar): content scrolls
    /// underneath it to the screen's edge, and only the thing itself has any surface. The system's scroll-edge
    /// effect is off, so there is no strip or line behind it.
    /// With `fade`, scrolling content marked `fadesUnderBar()` fades to clear over that many points and is clear by
    /// the bar's top, so no words show through the bar; photos may pass behind it (A18).
    func floatingBar<Bar: View>(fade: CGFloat? = nil, @ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(FloatingBar(fade: fade, bar: bar()))
    }

    /// Text and controls fade out above the floating bar and are clear by its top. A mask on this content only: photos
    /// and paper behind it are untouched.
    func fadesUnderBar() -> some View { modifier(FadeUnderBar()) }

    /// Scrolling content is clear behind the clock and whole 16 pt below the status area, so no text runs into it.
    /// `bar`: as far again below it, where a page's Back floats.
    func fadesUnderClock(bar: CGFloat = 0) -> some View {
        scrollEdgeEffectHidden(true, for: .top).mask {
            GeometryReader { g in
                VStack(spacing: 0) {
                    Color.clear.frame(height: g.safeAreaInsets.top + bar)
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16)
                    Color.black
                }
                .ignoresSafeArea()
            }
        }
    }
}

extension EnvironmentValues {
    /// How tall a quiet text action is: 56 in a page, 44 in the action bar's row above the filled action.
    @Entry var quietHeight: CGFloat = Pill.height
    /// Where the floating bar starts, in global points, and the length of the fade above it; nil without a fade.
    @Entry var barFade: (top: CGFloat, length: CGFloat)? = nil
}

private struct FloatingBar<Bar: View>: ViewModifier {
    var fade: CGFloat?
    var bar: Bar
    @State private var top: CGFloat?
    func body(content: Content) -> some View {
        content
            .environment(\.barFade, fade.flatMap { f in top.map { ($0, f) } })
            .scrollEdgeEffectHidden(true, for: .bottom)
            .safeAreaInset(edge: .bottom, spacing: Spacing.x24) {
                bar.onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
            }
    }
}

private struct FadeUnderBar: ViewModifier {
    @Environment(\.barFade) private var fade
    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { g in
                let f = g.frame(in: .global), h = max(1, f.height)
                let clear = (fade?.top ?? .greatestFiniteMagnitude / 4) - f.minY, length = fade?.length ?? 0
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black, location: min(1, max(0, (clear - length) / h))),
                                       .init(color: .clear, location: min(1, max(0, clear / h))),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        }
    }
}

/// A row that scrolls sideways past the margin (chips, faces, small tiles).
struct HRow<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { content }.scrollClipDisabled().accessibilityIdentifier("row")
    }
}

/// The filled action's measures.
enum Pill {
    static let height: CGFloat = 56
    static let padding: CGFloat = 28
    static let shape = RoundedRectangle(cornerRadius: Spacing.x16, style: .continuous)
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
}

/// A place's photo from the cache, or a quiet tint while there is none.
struct Photo: View {
    var shot: Shot?
    var body: some View {
        let shot = shot.map(Photos.widest)
        if let shot, !shot.waiting, let image = UIImage(contentsOfFile: shot.path) {
            // Fill whatever frame it is given, without reporting the filled size back to the layout.
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
        } else if let shot, let tiny = Photos.tinyImage(shot) {
            // Its own small copy, softened, until the sharp one comes (A25).
            Color.clear.overlay { Image(uiImage: tiny).resizable().scaledToFill().blur(radius: 2) }.clipped()
        } else {
            // No photo at all: paper and a hairline, never a made-up colour (brief 6).
            Kit.paper.overlay { Rectangle().strokeBorder(Kit.line) }
        }
    }
}

/// The one chip: a hairline capsule. Selected is shown by weight and a darker line, never by a fill.
struct KitChip: View {
    var text: String
    var on = false
    var locked = false
    /// Plain words in ink, no outline (Discover's examples, as approved).
    var plain = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x8) {
                if locked { Image(systemName: "lock").kitType(.fine) }
                Text(text).font(Kit.inter(15, on ? 700 : plain ? 500 : 400)).lineLimit(plain ? nil : 1).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, plain ? 0 : Spacing.x16).frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(on || plain ? Kit.ink : Kit.muted)
            .overlay { if !plain { Capsule().strokeBorder(on ? Kit.ink : Kit.line, lineWidth: on ? 1.5 : 1) } }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressed())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Cursive's switch: on is an ink track, off a 20 % ink track; the knob is white either way, so off reads as off and
/// never as disabled. The whole row is a 44 pt target. While `turning` the knob waits, wide, in the middle (A27).
struct KitSwitch: ToggleStyle {
    var turning = false
    /// Beside a label of several lines at the largest text: at its first line.
    var alignment = VerticalAlignment.center
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle(); Haptics.play(.click) } label: {
            HStack(alignment: alignment, spacing: Spacing.x16) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Capsule().fill(turning ? Color(hex: "#424246") : configuration.isOn ? Kit.ink : Kit.ink.opacity(0.2))
                    .frame(width: 51, height: 31)
                    .overlay(alignment: turning ? .center : configuration.isOn ? .trailing : .leading) {
                        Capsule().fill(.white).frame(width: turning ? 35 : 27, height: 27).frame(width: turning ? 39 : 31, height: 31).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: configuration.isOn)
                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: turning)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(Pressed())
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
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

/// The one filled look and the one quiet look (TOKENS.md, buttons.css, A8 column 1). Filled: ink with white text,
/// the full content width, 56 tall, 16 pt continuous corners, a single-line 17 pt label at 550; off, #E5E6E5 with
/// #404348 text. Quiet: ink text with no fill, 56 tall in a page and in the 44 pt row of the action bar. Also for
/// ShareLink and other labels.
struct PillLook: ViewModifier {
    var main = true
    var enabled = true
    @Environment(\.quietHeight) private var quietHeight
    @ViewBuilder func body(content: Content) -> some View {
        if main {
            content.font(Kit.inter(17, 550)).lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, Pill.padding).padding(.vertical, Spacing.x8)
                // 56 tall; taller only when the words are (the largest text sizes).
                .frame(maxWidth: .infinity, minHeight: Pill.height)
                .foregroundStyle(enabled ? Color.white : Color(hex: "#404348"))
                .background(Pill.shape.fill(enabled ? Kit.ink : Color(hex: "#E5E6E5")))
                .contentShape([.interaction, .accessibility], Pill.shape)
        } else {
            content.font(Kit.inter(17, 550))
                .frame(minWidth: 44).frame(minHeight: quietHeight)
                .foregroundStyle(Kit.ink)
                .contentShape([.interaction, .accessibility], .rect)
        }
    }
}

struct KitButton: View {
    /// main: the one filled action; quiet: a text action.
    enum Style { case main, quiet }
    var text: String
    var icon: String?
    var style = Style.main
    var busy = false
    var enabled = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x8) {
                if let icon { Image(systemName: icon).font(Kit.inter(16, 400)) }
                Text(busy ? "One moment…" : text).lineLimit(style == .quiet ? 2 : 1)
            }
            .fixedSize(horizontal: false, vertical: true)
            .modifier(PillLook(main: style == .main, enabled: enabled))
        }
        .buttonStyle(Pressed())
        .disabled(busy || !enabled)
        .accessibilityIdentifier(style == .quiet ? "" : "actionMain")
    }
}

/// The filled action while an answer is on its way: its shape with a light moving along a quiet line (the line shows, so
/// a still picture does not read as a dash). VoiceOver says what is
/// happening. Reduce Motion: the line stands still.
struct KitWaiting: View {
    var text: String
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        // Unseen, the words keep the button's height at every text size.
        Text(text).opacity(0).modifier(PillLook())
            .overlay {
                TimelineView(.animation(paused: still)) { t in
                    let x = still ? 0 : sin(t.date.timeIntervalSinceReferenceDate * 1.8)
                    Capsule().fill(.white.opacity(0.25)).frame(width: 96, height: 2)
                        .overlay { Capsule().fill(.white).frame(width: 32, height: 2).offset(x: x * 32) }
                }
                .frame(height: 2)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityIdentifier("actionMain")
    }
}

/// Paper behind the action bar to the screen's foot, rising from clear over the 32 pt above it.
private struct PaperUnderBar: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Kit.paper.opacity(0), Kit.paper], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x32)
            Kit.paper
        }
        .padding(.top, -Spacing.x32)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The bottom of a page (TOKENS.md, A8 column 1): the quiet text action centred in the 44 pt row above the one
/// full-width filled action; 16 above, 12 above the home indicator. It stops growing at accessibility size 2 so a
/// label always fits.
struct ActionBar<Quiet: View, Main: View>: View {
    var quiet: Quiet
    var main: Main
    var body: some View {
        VStack(spacing: 0) { quiet.environment(\.quietHeight, 44); main }
            .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x16).padding(.bottom, Spacing.x12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain).accessibilityIdentifier("actionBar")
    }
}

struct KitField: View {
    @Binding var text: String
    var prompt: String
    /// The keyboard up and the cursor in the field, as when the screen asks for something it needs.
    var ready = false
    var submit: () -> Void
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(Kit.inter(17, 400)).foregroundStyle(Kit.ink).accessibilityHidden(true)
            // The prompt is drawn under the field, not as its placeholder, so it wraps at large sizes ("What do y...").
            ZStack(alignment: .topLeading) {
                if text.isEmpty { Text(prompt).kitType(.text).foregroundStyle(Kit.ink.opacity(0.75)).accessibilityHidden(true).allowsHitTesting(false) }
                TextField("", text: $text, axis: .vertical)
                    .kitType(.text).foregroundStyle(Kit.ink).tint(Kit.ink)
                    .lineLimit(1...4).submitLabel(.go).focused($focused)
                    .accessibilityLabel(prompt)
                    // A vertical field types the Go key as a line break instead of submitting: take it as Go.
                    .onChange(of: text) { _, new in
                        guard new.contains("\n") else { return }
                        text = new.replacingOccurrences(of: "\n", with: "")
                        focused = false
                        submit()
                    }
            }
            if !text.isEmpty {
                Button { focused = false; submit() } label: {
                    // The whole 44 pt square is the target, and what VoiceOver and tests report (audit 32).
                    Image(systemName: "arrow.right").font(Kit.headline).foregroundStyle(Kit.ink).frame(width: 44, height: 44)
                        .contentShape([.interaction, .accessibility], .rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search").accessibilityIdentifier("send")
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8).frame(minHeight: 56)
        .background(Kit.paper, in: .capsule)
        .overlay { Capsule().strokeBorder(Kit.line) }
        // The whole capsule is the target: a tap anywhere on it starts typing.
        .contentShape(.capsule)
        .onTapGesture { focused = true }
        .onChange(of: ready, initial: true) { _, r in if r { focused = true } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("field")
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
struct KitCard: View {
    var shot: Shot?
    var title: String
    var subtitle: String
    var height: CGFloat = 440
    var titleSize: CGFloat = 30
    /// The height of the text at the foot, measured, so the frost is whole at its first line.
    @State private var text: CGFloat?
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let tile = titleSize < 26, pad = tile ? Spacing.x16 : Kit.margin
        // At the accessibility sizes the card grows to its text, with 160 pt of photo kept above it, instead of cutting
        // the text to "...".
        let height = type.isAccessibilitySize ? max(self.height, (text ?? 72) + pad * 2 + 160) : self.height
        // Tiles, two across, have the smaller corner.
        let radius = self.height <= 250 ? Kit.radiusSmall : Kit.radius
        CardPhoto(shot: shot, textTop: text.map { max(1, height - pad - $0) })
            .frame(maxWidth: .infinity).frame(height: height)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: tile ? Spacing.x4 : Spacing.x8) {
                    // A tile's name is reading size: at the heading's size two lines of it hid half the photo.
                    Group { if tile { Text(title).kitType(.text, 600) } else { Text(title).kitTitle(titleSize) } }
                        // A tile's long name ("Portola Discovery Site of San Francisco Bay") takes a third line and may
                        // ease to 15 pt before it is ever cut; the frost follows the text's measured height.
                        .foregroundStyle(Kit.ink).lineLimit(type.isAccessibilitySize || tile ? 3 : 2)
                        .minimumScaleFactor(type.isAccessibilitySize ? 0.5 : tile ? 15 / 17 : 0.9)
                    Text(subtitle).font(Kit.inter(14, 400)).foregroundStyle(Kit.ink)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { text = $0 }
                // The photo passes behind the floating bar; the words on it fade out above it.
                .fadesUnderBar()
                .padding(pad)
            }
            .clipShape(.rect(cornerRadius: radius))
            // Without its picture yet, the words alone on the page: no empty outlined card (coordinator, 2026-12-21).
            .overlay { if reduce, shot != nil { RoundedRectangle(cornerRadius: radius).strokeBorder(Kit.line) } }
            .contentShape(.rect(cornerRadius: radius))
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

/// A page under a photo header (`PhotoHeader`, A21): the photo stretches when pulled and leaves with the page, and the
/// title folds into a small bar before it reaches Back.
struct HeroPage<Content: View>: View {
    var shot: Shot?
    var title: String
    var subtitle = ""
    /// The header's height as drawn on a 393 pt wide screen.
    var height: CGFloat = 376
    var trailing: AnyView?
    /// In a sheet the leading button closes instead of going back.
    var closes = false
    /// The title is what the person asked for: in quotes, a size smaller.
    var quoted = false
    /// No way back: the page after Finish, which must not reopen the finished recording.
    var back = true
    /// The page's own name, in the bar from the start, when the title is what its photo shows (This weekend).
    var name: String?
    /// More lines under the title, on the photo.
    var under: AnyView?
    /// Opens what the photo shows: then the whole header is one button.
    var open: (() -> Void)?
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    /// 0 with the title in the page, 1 with it in the bar.
    @State private var folded = 0.0
    /// The bar's foot, in global points.
    @State private var bar: CGFloat = 114
    /// Taller at the largest text: with no photo the title starts below it, not half folded.
    @State private var barHeight: CGFloat = 60
    /// The status bar's height; 0 in a sheet.
    @State private var top: CGFloat = 47
    /// Where `name` stands, so the photo pales behind it no more than it must.
    @State private var nameFrame: CGRect?

    private var header: some View {
        PhotoHeader(shot: shot, height: height, bare: top + barHeight + Spacing.x24, line: shot == nil ? nil : nameFrame) {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Group { if quoted { Text("“\(title)”").font(Kit.query).tracking(27 * TextStyle.title.tracking) } else { Text(title).kitTitle() } }
                    .accessibilityIdentifier("frostCaption")
                    .onGeometryChange(for: Double.self) { [bar] in min(1, max(0, (bar + Spacing.x24 - $0.frame(in: .global).minY) / Spacing.x24)) } action: { folded = $0 }
                if !subtitle.isEmpty { Text(subtitle).kitType(.text, 480) }
                if let under { under }
            }
            .foregroundStyle(Kit.ink).opacity(1 - folded)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let open { Button(action: open) { header.contentShape(.rect) }.buttonStyle(.plain) } else { header }
                content.padding(.horizontal, Kit.margin).padding(.top, Spacing.x24).padding(.bottom, Spacing.x48)
            }
        }
        .ignoresSafeArea(edges: .top)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { top = $0 }
        .scrollEdgeEffectHidden(true, for: .top)
        .background(Kit.paper)
        .overlay(alignment: .top) {
            HStack {
                if back {
                    Button { dismiss() } label: { Image(systemName: closes ? "xmark" : "chevron.left") }.buttonStyle(Circled(folded: shot == nil ? 1 : folded)).accessibilityLabel(closes ? "Close" : "Back")
                } else { Color.clear.frame(width: 44, height: 44) }
                Spacer()
                Text(name ?? title).font(Kit.headline).foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.4).opacity(name != nil || folded > 0.5 ? 1 : 0)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if name != nil { nameFrame = $0 } }
                Spacer()
                if let trailing { trailing } else { Color.clear.frame(width: 44, height: 44) }
            }
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x8).padding(.bottom, Spacing.x8)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bar = $0 }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            // Once the title folds into the bar, paper behind it: nothing in the page is seen under it.
            .background {
                VStack(spacing: 0) {
                    Kit.paper
                    LinearGradient(colors: [Kit.paper, Kit.paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16)
                }
                .padding(.bottom, -Spacing.x16)
                .ignoresSafeArea(edges: .top)
                .opacity(folded)
                .allowsHitTesting(false)
            }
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
            Image(systemName: icon).font(Kit.inter(18, 300)).foregroundStyle(Kit.icon).frame(minWidth: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Kit.inter(16, 500)).foregroundStyle(Kit.ink)
                if let detail { Text(detail).kitType(.secondary).foregroundStyle(Kit.muted) }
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
        Text(hint ? "Hold to confirm" : text).lineLimit(1).minimumScaleFactor(0.5)
            .font(Kit.inter(17, 550)).foregroundStyle(.white)
            .padding(.horizontal, Pill.padding).frame(maxWidth: .infinity).frame(height: Pill.height)
            .background {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Pill.shape.fill(Kit.ink)
                        // The hold fills in a lighter tone of the ink, left to right.
                        Rectangle().fill(.white.opacity(0.18)).frame(width: g.size.width * progress)
                    }
                    .clipShape(Pill.shape)
                }
            }
            .scaleEffect(started != nil ? 0.97 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: started != nil)
            .contentShape(Pill.shape)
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

extension View {
    /// Moves with its twin in `space` when given one; nil (Reduce Motion) leaves a plain cross-fade.
    @ViewBuilder func matched(_ id: String, _ space: Namespace.ID?) -> some View {
        if let space { matchedGeometryEffect(id: id, in: space) } else { self }
    }
}
