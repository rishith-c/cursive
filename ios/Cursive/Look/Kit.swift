import SwiftUI
import UIKit

/// Cursive's own controls. The tokens are neutral on purpose: the chosen design direction fills them in.
/// Screens use only these, never Form, List, Picker, Toggle or system blue.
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
    /// The one main action on a screen: a dark green pill.
    static let accent = Color(hex: "#24382d")
    static let onAccent = Color.white
    /// Small line icons beside rows.
    static let icon = Color(hex: "#67726a")
    static let selected = Color(hex: "#24382d")
    static let radius: CGFloat = 28
    static let gap: CGFloat = 16
    static let margin: CGFloat = 24
    static let control56: CGFloat = 56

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
    static func manrope(_ size: CGFloat, _ weight: CGFloat) -> Font { font("Manrope", size, weight, size >= 28 ? .largeTitle : .title2) }
    static func inter(_ size: CGFloat, _ weight: CGFloat = 400) -> Font { font("Inter", size, weight, size >= 17 ? .headline : size >= 15 ? .body : .footnote) }
    static func title(_ size: CGFloat = 38) -> Font { manrope(size, 700) }
    static func heading(_ size: CGFloat = 22) -> Font { manrope(size, 600) }
    static let titleTracking: CGFloat = -0.025
    static let headline = inter(17, 500)
    static let body = inter(16)
    static let small = inter(14)
    static let tiny = inter(13)
    static let number = manrope(48, 700)
}

extension Text {
    /// A large heading with the tight tracking of the look.
    func kitTitle(_ size: CGFloat = 38) -> some View { font(Kit.title(size)).tracking(size * Kit.titleTracking) }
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

struct KitChip: View {
    var text: String
    var on = false
    var locked = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if locked { Image(systemName: "lock.fill").font(Kit.tiny) }
                Text(text).font(Kit.inter(14, 500))
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .foregroundStyle(on ? Kit.paper : Kit.ink)
            .background(on ? Kit.selected : Kit.surface, in: .capsule)
            .overlay { Capsule().strokeBorder(on ? .clear : Kit.line) }
        }
        .buttonStyle(Pressed())
    }
}

/// Every tap gives a small, quick press.
struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct KitButton: View {
    enum Style { case main, quiet, onPhoto }
    var text: String
    var icon: String?
    var style = Style.main
    var busy = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 16, weight: .regular)) }
                Text(busy ? "One moment…" : text)
            }
            .font(style == .main ? Kit.inter(17, 600) : Kit.headline)
            .padding(.horizontal, style == .quiet ? 12 : 30).frame(minWidth: style == .main ? 140 : nil).frame(height: Kit.control56)
            .foregroundStyle(style == .main ? Kit.onAccent : style == .onPhoto ? Kit.onPhoto : Kit.ink)
            .background {
                switch style {
                case .main: Capsule().fill(Kit.accent)
                case .quiet: Color.clear
                case .onPhoto: Capsule().fill(.ultraThinMaterial)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressed())
        .disabled(busy)
    }
}

/// The bottom of a page: a quiet text button and the one green pill.
struct KitActions<Quiet: View, Main: View>: View {
    @ViewBuilder var quiet: Quiet
    @ViewBuilder var main: Main
    var body: some View {
        HStack { quiet; Spacer(); main }
            .padding(.horizontal, Kit.margin).padding(.top, 12).padding(.bottom, 4)
            .background { LinearGradient(stops: [.init(color: Kit.paper.opacity(0), location: 0), .init(color: Kit.paper, location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }
}

struct KitField: View {
    @Binding var text: String
    var prompt: String
    var submit: () -> Void
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 10) {
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Kit.muted), axis: .vertical)
                .font(Kit.body).foregroundStyle(Kit.ink).tint(Kit.ink)
                .lineLimit(1...4).submitLabel(.go).focused($focused)
                .onSubmit(submit)
            if !text.isEmpty {
                Button { focused = false; submit() } label: {
                    Image(systemName: "arrow.up").font(Kit.headline).foregroundStyle(Kit.paper)
                        .frame(width: 36, height: 36).background(Kit.ink, in: .circle)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 8).frame(minHeight: 54)
        .background(Kit.surface, in: .rect(cornerRadius: 27))
        .overlay { RoundedRectangle(cornerRadius: 27).strokeBorder(Kit.line) }
    }
}

/// A slider drawn by Cursive.
struct KitSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var label: (Double) -> String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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

/// One of a few choices, side by side.
struct KitChoice<Value: Hashable>: View {
    var options: [(Value, String)]
    @Binding var selection: Value
    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { option in
                Button { selection = option.0 } label: {
                    Text(option.1).font(Kit.inter(14, 600)).frame(maxWidth: .infinity).padding(.vertical, 10)
                        .foregroundStyle(selection == option.0 ? Kit.paper : Kit.ink)
                        .background(selection == option.0 ? Kit.selected : .clear, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4).background(Kit.control, in: .capsule).overlay { Capsule().strokeBorder(Kit.line) }
    }
}

/// A tall photo card with the title on the photo.
struct KitCard<Badge: View>: View {
    var shot: Shot?
    var title: String
    var subtitle: String
    var height: CGFloat = 440
    @ViewBuilder var badge: Badge
    var body: some View {
        Photo(shot: shot)
            .frame(maxWidth: .infinity).frame(height: height)
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, Tint(shot).deep.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    badge
                    Text(title).kitTitle(30).foregroundStyle(Kit.onPhoto).lineLimit(2).minimumScaleFactor(0.7)
                    Text(subtitle).font(Kit.inter(14, 500)).foregroundStyle(Kit.onPhoto.opacity(0.9))
                }
                .padding(Kit.margin)
            }
            .clipShape(.rect(cornerRadius: Kit.radius))
            .contentShape(.rect(cornerRadius: Kit.radius))
    }
}

extension KitCard where Badge == EmptyView {
    init(shot: Shot?, title: String, subtitle: String, height: CGFloat = 440) {
        self.init(shot: shot, title: title, subtitle: subtitle, height: height) { EmptyView() }
    }
}

/// A line of text with an action, for lists inside a page.
struct KitRow: View {
    var title: String
    var detail: String?
    var icon: String?
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let icon { Image(systemName: icon).frame(width: 24) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Kit.body)
                    if let detail { Text(detail).font(Kit.small).foregroundStyle(Kit.muted) }
                }
                Spacer()
                Image(systemName: "chevron.right").font(Kit.small).foregroundStyle(Kit.muted)
            }
            .foregroundStyle(Kit.ink).padding(.vertical, 14).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// A sheet in Cursive's colours.
    func kitSheet<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented) {
            content().presentationBackground(Kit.paper).presentationDragIndicator(.visible).presentationCornerRadius(Kit.radius + 10)
        }
    }
}


/// The page behind a place: its photo's colours fading into paper, drifting slowly so the page is never still.
struct TintBackground: View {
    var tint: Tint
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: still)) { t in
            let phase = still ? 0 : t.date.timeIntervalSinceReferenceDate / 14
            ZStack {
                LinearGradient(colors: [Kit.warm, Kit.paper], startPoint: .top, endPoint: .bottom)
                // A slow, faint drift of the photo's own colour through the warm white.
                LinearGradient(colors: [(tint.colours.first ?? Kit.warm).opacity(0.10), .clear],
                               startPoint: UnitPoint(x: 0.5 + 0.35 * sin(phase), y: 0), endPoint: UnitPoint(x: 0.5 - 0.35 * sin(phase * 0.7), y: 0.7))
            }
        }
        .ignoresSafeArea()
    }
}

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
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var scrolled = 0.0

    var body: some View {
        let tint = Tint(shot)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Photo(shot: shot)
                    .frame(height: height).frame(maxWidth: .infinity).clipped()
                    .visualEffect { c, proxy in
                        let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                        return c.scaleEffect(y > 0 ? 1 + y / height : 1, anchor: .bottom).offset(y: y > 0 ? 0 : -y * 0.35)
                    }
                    // Darken under the status bar and behind the title, then let the photo dissolve into the page.
                    .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .clear, location: 0.22),
                                                      .init(color: .clear, location: 0.5), .init(color: .black.opacity(0.38), location: 0.82)],
                                              startPoint: .top, endPoint: .bottom) }
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(title).kitTitle(38).lineLimit(2).minimumScaleFactor(0.7)
                            Text(subtitle).font(Kit.inter(16, 500))
                        }
                        .foregroundStyle(Kit.onPhoto).shadow(color: .black.opacity(0.25), radius: 8, y: 1)
                        .padding(.horizontal, Kit.margin + 4).padding(.bottom, 84)
                    }
                content.padding(.horizontal, Kit.margin).padding(.top, 4).padding(.bottom, 40)
            }
        }
        .background(TintBackground(tint: tint))
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scrolled = y }
        .overlay(alignment: .top) {
            let folded = min(1, max(0, (scrolled - height + 150) / 60))
            HStack {
                Button { dismiss() } label: { Image(systemName: "chevron.left") }.buttonStyle(Circled(folded: folded)).accessibilityLabel("Back")
                Spacer()
                Text(folded > 0.5 ? title : (bar ?? "")).font(Kit.headline).foregroundStyle(folded > 0.5 ? Kit.ink : Kit.onPhoto).lineLimit(1)
                Spacer()
                if let trailing { trailing } else { Color.clear.frame(width: 44, height: 44) }
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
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
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Kit.inter(16, 500)).foregroundStyle(Kit.ink)
                if let detail { Text(detail).font(Kit.small).foregroundStyle(Kit.muted) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }
}
