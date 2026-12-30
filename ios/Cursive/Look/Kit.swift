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
    /// The one bright colour: sea glass, daylight on water. On land, black and photos; `deep` is the same for words and thin
    /// marks on paper (6.7:1). At most once or twice on a page.
    static let sea = Color(hex: "#86E4D5")
    static let deep = Color(hex: "#006858")
    /// Quiet words on sea glass.
    static let pine = Color(hex: "#173D37")
    /// Secondary text on paper. On a photo's glass (cards, the Sky screen) secondary text is ink, lighter in weight.
    static let muted = Color(hex: "#686e65")
    static let line = Color(hex: "#0B0C0E").opacity(0.12)
    static let control = Color(hex: "#0B0C0E").opacity(0.05)
    /// The quiet track a choice slides on, and the pill of the tab that is open.
    static let track = Color(hex: "#efefea")
    /// A choice that is not taken, a tab that is not open: 7:1 on the track.
    static let soft = Color(hex: "#4b534b")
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
    /// Added to every weight while Bold Text is on in Settings: a font made for one weight does not hear of it. The app sets it.
    nonisolated(unsafe) static var bolder: CGFloat = 0
    /// Made by name (each weight on the axis has its own, "Inter-Regular_wght2260000"), so it grows with the text size of
    /// the view it is on and a `.dynamicTypeSize(...)` limit holds; a font from UIFontMetrics follows only the phone's.
    static func font(_ family: String, _ size: CGFloat, _ weight: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(uiFont(family, size, min(800, weight + bolder)).fontName, size: size, relativeTo: style)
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
    static let allowed: Set<CGFloat> = [0, 4, 8, 12, 16, 24, 32, 48, 64]
    /// The side margin on every screen: one left edge.
    static let margin = x24
    /// A heading to its text.
    static let heading = x12
    /// Row to row; rows are at least `rowHeight` tall.
    static let row = x16
    static let rowHeight: CGFloat = 56
    /// Two exceptions to the grid, as drawn in the approved tab bar (A18 option 3, a18.css): 6 round the grey pill, so it
    /// shares the bar's centres, and 2 between an icon and its word.
    static let tabInset: CGFloat = 6, tabGap: CGFloat = 2
}

/// The six text styles, and no others: size / line height.
enum TextStyle: CaseIterable {
    /// 44/50 Manrope bold: the one place a page opens on.
    case hero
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

    var size: CGFloat { switch self { case .hero: 44; case .title: 34; case .heading: 24; case .text: 17; case .secondary: 15; case .fine: 13 } }
    var lineHeight: CGFloat { switch self { case .hero: 50; case .title: 40; case .heading: 30; case .text: 24; case .secondary: 20; case .fine: 18 } }
    var family: String { self == .hero || self == .title || self == .heading ? "Manrope" : "Inter" }
    var weight: CGFloat { switch self { case .hero: 760; case .title: 720; case .heading: 650; default: 400 } }
    /// Letter-spacing in em: titles −0.04, reading text −0.025, small text −0.018.
    /// None in alphabets whose letters join or carry marks.
    var tracking: CGFloat {
        guard Tongue.latin else { return 0 }
        return switch self { case .hero: -0.052; case .title, .heading: -0.044; case .text: -0.025; case .secondary, .fine: -0.018 }
    }
    var scales: Font.TextStyle { switch self { case .hero, .title: .largeTitle; case .heading: .title2; case .text: .body; case .secondary: .subheadline; case .fine: .footnote } }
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
    static let height: CGFloat = 60
    static let padding: CGFloat = 28
    static let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
}

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
    /// A colour of the land and its sky, as the drawing holds it.
    init(_ c: SIMD3<Float>) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
}

/// A place's photo from the cache, or a quiet tint while there is none.
struct Photo: View {
    var shot: Shot?
    /// In a row of a list: its small copy is sharp enough there, and stays in memory.
    var small = false
    var body: some View {
        let shot = shot.map(Photos.widest)
        if small, let shot, !shot.waiting, let image = Photos.tinyImage(shot) {
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
        } else if let shot, !shot.waiting, let image = UIImage(contentsOfFile: shot.path) {
            // Fill whatever frame it is given, without reporting the filled size back to the layout.
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
        } else if let shot, let tiny = Photos.tinyImage(shot) {
            // Its own small copy, softened, until the sharp one comes (A25).
            Color.clear.overlay { Image(uiImage: tiny).resizable().scaledToFill().blur(radius: 1) }.clipped()
        } else {
            // No photo at all: paper and a hairline, never a made-up colour (brief 6).
            Kit.paper.overlay { Rectangle().strokeBorder(Kit.line) }
        }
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
                SwitchTrack(on: configuration.isOn, turning: turning)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(Pressed())
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// The switch as drawn, for a row that is itself the button.
struct SwitchTrack: View {
    var on: Bool
    var turning = false
    var body: some View {
        Capsule().fill(turning ? Color(hex: "#424246") : on ? Kit.ink : Kit.ink.opacity(0.2))
            .frame(width: 51, height: 31)
            .overlay(alignment: turning ? .center : on ? .trailing : .leading) {
                Capsule().fill(.white).frame(width: turning ? 35 : 27, height: 27).frame(width: turning ? 39 : 31, height: 31).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: on)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: turning)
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
                // Taller only when the words are (the largest text sizes).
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
                if let icon { Image(systemName: icon).font(Kit.inter(16, 400)).accessibilityHidden(true) }
                Text(busy ? tr("One moment…") : text).lineLimit(style == .quiet ? 2 : 1)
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
struct PaperUnderBar: View {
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
        Group {
            if Quiet.self == EmptyView.self { main }
            // Side by side; one over the other where the words need the width.
            else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.x24) { quiet.fixedSize(); main }
                    VStack(spacing: 0) { quiet.environment(\.quietHeight, 44); main }
                }
            }
        }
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
    /// Told when the cursor comes and goes.
    var typing: Binding<Bool>?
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
                    Image(systemName: "arrow.forward").font(Kit.headline).foregroundStyle(Kit.ink).frame(width: 44, height: 44)
                        .contentShape([.interaction, .accessibility], .rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Search")).accessibilityIdentifier("send")
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8).frame(minHeight: 56)
        .background(Kit.paper, in: .capsule)
        .overlay { Capsule().strokeBorder(Kit.line) }
        // The whole capsule is the target: a tap anywhere on it starts typing.
        .contentShape(.capsule)
        .onTapGesture { focused = true }
        .onChange(of: ready, initial: true) { _, r in if r { focused = true } }
        .onChange(of: focused) { typing?.wrappedValue = $1 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("field")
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

/// The round frosted button over photos: matte, light, a dark line icon, and only as much shadow as lifts it off the picture.
struct Circled: ButtonStyle {
    var folded = 0.0
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 17, weight: .medium)).foregroundStyle(Kit.ink)
            .frame(width: 44, height: 44)
            // The finger has the whole square, the eye the circle.
            .contentShape(.interaction, .rect).contentShape(.accessibility, .circle)
            .background(Circle().fill(Kit.paper.opacity(0.66 * (1 - folded))).background(.ultraThinMaterial.opacity(1 - folded), in: .circle).shadow(color: .black.opacity(0.06 * (1 - folded)), radius: 6, y: 2))
            .overlay(Circle().strokeBorder(.white.opacity(0.6 * (1 - folded)), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.92 : 1).animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

