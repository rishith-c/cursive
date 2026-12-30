import SwiftUI
import UIKit

/// Cursive's own controls and colours: "Sky" (Mario, 2026-12-29). White paper, near-black ink, and one blue that says only
/// one thing: this can be touched, or this is done. Whatever floats over a page is Apple's Liquid Glass.
/// Screens use only these and the real Toggle (docs/feel.md, Controls); never Form, List or Picker.
enum Kit {
    // Change them here only.
    static let paper = Color(hex: "#FFFFFF")
    /// Behind a picture that is still to come.
    static let quiet = Color(hex: "#F0F2F5")
    static let surface = Color(hex: "#FFFFFF").opacity(0.93)
    static let ink = Color(hex: "#0B0C0E")
    /// The one blue: the tint of the main button (white on it 5.5:1), words and thin marks on paper, a switch that is on, the
    /// way on a map. One tinted button a page.
    static let accent = Color(hex: "#0063D9")
    static let onAccent = Color.white
    /// The same air, light: a ground for ink.
    static let sky = Color(hex: "#7CC2FF")
    /// What is chosen lies on it.
    static let selection = Color(hex: "#E6F2FF")
    /// Secondary text on paper. On a photo's glass (cards, the Sky screen) secondary text is ink, lighter in weight.
    static let muted = Color(hex: "#545C66")
    static let line = Color(hex: "#0B0C0E").opacity(0.12)
    static let control = Color(hex: "#0B0C0E").opacity(0.05)
    /// The quiet track a choice slides on, and the pill of the tab that is open.
    static let track = Color(hex: "#F0F2F5")
    /// A choice that is not taken, a tab that is not open: 7:1 on the track.
    static let soft = Color(hex: "#49515B")
    /// Small line icons beside rows.
    static let icon = Color(hex: "#5E6772")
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

    /// The bottom of a page: the action bar's glass buttons over the page, with scrolling content inset by its height + 24 so
    /// the last row can scroll clear of it.
    func actionBar<Quiet: View, Main: View>(@ViewBuilder quiet: () -> Quiet, @ViewBuilder main: () -> Main) -> some View {
        floatingBar { ActionBar(quiet: quiet(), main: main()) }
    }
    /// Glass that floats over the bottom of a page (the tab bar, the action bar): the page goes on under it to the screen's
    /// edge, where the system softens it. Nothing of our own lies behind the glass, neither paper nor a line (Apple's rules
    /// for Liquid Glass).
    func floatingBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaBar(edge: .bottom, spacing: Spacing.x24) { bar() }.scrollEdgeEffectStyle(.soft, for: .bottom)
    }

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
    /// In the bar at the foot of a page: there a quiet action is clear glass beside the blue one.
    @Entry var inBar = false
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
    static let shape = Capsule()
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

/// The system's switch, blue when it is on, in a row that is a target from end to end. While `turning` it waits, its knob in
/// the middle (A27).
struct KitSwitch: ToggleStyle {
    var turning = false
    /// Beside a label of several lines at the largest text: at its first line.
    var alignment = VerticalAlignment.center
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: alignment, spacing: Spacing.x16) {
            configuration.label.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                .onTapGesture { configuration.isOn.toggle(); Haptics.play(.click) }
            if turning { SwitchTrack(on: configuration.isOn, turning: true) }
            else { Toggle("", isOn: configuration.$isOn).labelsHidden().toggleStyle(.switch).tint(Kit.accent) }
        }
        .frame(minHeight: 44)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// The same switch as drawn, for a row that is itself the button.
struct SwitchTrack: View {
    var on: Bool
    var turning = false
    var body: some View {
        Capsule().fill(on || turning ? Kit.accent.opacity(turning ? 0.5 : 1) : Kit.ink.opacity(0.18))
            .frame(width: 63, height: 28)
            .overlay(alignment: turning ? .center : on ? .trailing : .leading) { Capsule().fill(.white).frame(width: 37, height: 24).frame(width: 41) }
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

/// The buttons with words. Main: Liquid Glass in our blue with white words, the full width, 60 tall, one a page. Clear: the
/// same glass without the tint, beside a tinted one or where the bar's Start already is. Quiet: words alone. Also for
/// ShareLink and other labels.
struct PillLook: ViewModifier {
    var main = true
    var clear = false
    var enabled = true
    @Environment(\.quietHeight) private var quietHeight
    @Environment(\.inBar) private var inBar
    @ViewBuilder func body(content: Content) -> some View {
        let clear = clear || (inBar && !main)
        if main || clear {
            content.font(Kit.inter(17, 600)).lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, Pill.padding).padding(.vertical, Spacing.x8)
                // Taller only when the words are (the largest text sizes).
                .frame(maxWidth: inBar && !main ? nil : .infinity, minHeight: Pill.height)
                .foregroundStyle(!enabled ? Kit.soft : clear ? Kit.ink : Kit.onAccent)
                .contentShape([.interaction, .accessibility], Pill.shape)
                .glassEffect(!enabled ? .regular : clear ? .regular.interactive() : .regular.tint(Kit.accent).interactive(), in: Pill.shape)
        } else {
            content.font(Kit.inter(17, 550))
                .frame(minWidth: 44).frame(minHeight: quietHeight)
                .foregroundStyle(Kit.ink)
                .contentShape([.interaction, .accessibility], .rect)
        }
    }
}

struct KitButton: View {
    /// main: the one blue action; clear: the same without the blue; quiet: a text action.
    enum Style { case main, clear, quiet }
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
            .modifier(PillLook(main: style == .main, clear: style == .clear, enabled: enabled))
        }
        .buttonStyle(.plain)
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

/// The bottom of a page: the main action in blue glass, and beside it the other one in clear glass. It stops growing at
/// accessibility size 2 so a label always fits.
struct ActionBar<Quiet: View, Main: View>: View {
    var quiet: Quiet
    var main: Main
    var body: some View {
        // Glass beside glass is drawn together.
        GlassEffectContainer(spacing: Spacing.x8) {
            if Quiet.self == EmptyView.self { main }
            // Side by side; one over the other where the words need the width.
            else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.x8) { quiet.fixedSize(); main }
                    VStack(spacing: Spacing.x8) { quiet; main }
                }
                .environment(\.inBar, true)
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
        .background(Kit.track, in: .capsule)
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
    /// A sheet as the system draws it: glass while it is half open, solid when it is whole.
    func kitSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().presentationDragIndicator(.visible)
        }
    }
}

extension EnvironmentValues {
    /// What floats here floats over a dark ground: a white sign in dark glass.
    @Entry var overDark = false
}

/// The round glass button over a page or a photo, with a dark line icon; a white one over a dark ground (`overDark`).
struct Circled: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Round(label: configuration.label) }
    private struct Round<Label: View>: View {
        var label: Label
        @Environment(\.overDark) private var dark
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            label.font(.system(size: 17, weight: .medium)).foregroundStyle(dark ? .white : Kit.ink)
                .frame(width: 44, height: 44)
                // The finger has the whole square, the eye the circle.
                .contentShape(.interaction, .rect).contentShape(.accessibility, .circle)
                .glassEffect(.regular.interactive(), in: .circle).environment(\.colorScheme, dark ? .dark : scheme)
        }
    }
}

