import SwiftUI

/// Cursive's own controls. The tokens are neutral on purpose: the chosen design direction fills them in.
/// Screens use only these, never Form, List, Picker, Toggle or system blue.
enum Kit {
    // Look A (light), values from prototypes/gems/style.css until TOKENS.md lands. Change them here only.
    static let paper = Color(hex: "#fffefa")
    static let surface = Color(hex: "#fffef7").opacity(0.93)
    static let ink = Color(hex: "#20221e")
    static let muted = Color(hex: "#57554d")
    static let line = Color(hex: "#29271e").opacity(0.14)
    static let control = Color(hex: "#252a24").opacity(0.063)
    static let onPhoto = Color.white
    /// The one bright element on a screen: the main button.
    static let accent = Color(hex: "#ff7029")
    static let onAccent = Color(hex: "#22170d")
    /// Small icons beside rows.
    static let icon = Color(hex: "#ab3800")
    static let selected = Color(hex: "#20221e")
    static let radius: CGFloat = 28
    static let gap: CGFloat = 16
    static let margin: CGFloat = 24
    static let control56: CGFloat = 56

    static func title(_ size: CGFloat = 38) -> Font { .system(size: size, weight: .bold) }
    static let titleTracking: CGFloat = -0.045
    static let headline = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 16)
    static let small = Font.system(size: 14)
    static let tiny = Font.system(size: 12)
    static let number = Font.system(size: 48, weight: .bold)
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
            Image(uiImage: image).resizable().scaledToFill()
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
                Text(text).font(Kit.small.weight(.medium))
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
                if let icon { Image(systemName: icon) }
                Text(busy ? "One moment…" : text)
            }
            .font(Kit.headline)
            .frame(maxWidth: style == .main ? .infinity : nil)
            .padding(.horizontal, 22).frame(height: Kit.control56)
            .foregroundStyle(style == .main ? Kit.onAccent : style == .onPhoto ? Kit.onPhoto : Kit.ink)
            .background {
                switch style {
                case .main: Capsule().fill(Kit.accent)
                case .quiet: Capsule().fill(Kit.control).overlay(Capsule().strokeBorder(Kit.line))
                case .onPhoto: Capsule().fill(.ultraThinMaterial)
                }
            }
        }
        .buttonStyle(Pressed())
        .disabled(busy)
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
            Text(label(value)).font(Kit.small.weight(.medium)).foregroundStyle(Kit.ink)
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
                    Text(option.1).font(Kit.small.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 10)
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
                    Text(subtitle).font(Kit.small.weight(.medium)).foregroundStyle(Kit.onPhoto.opacity(0.9))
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
            let wash = tint.colours.isEmpty ? [Kit.line] : Array(tint.colours.prefix(3))
            LinearGradient(colors: wash.map { $0.opacity(0.38) } + [Kit.paper, Kit.paper],
                           startPoint: UnitPoint(x: 0.5 + 0.35 * sin(phase), y: 0), endPoint: UnitPoint(x: 0.5 - 0.35 * sin(phase * 0.7), y: 0.85))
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
    var height: CGFloat = 460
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
                    .overlay { LinearGradient(colors: [.black.opacity(0.45), .clear, .clear, tint.deep.opacity(0.75)], startPoint: .top, endPoint: .bottom) }
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.75), .init(color: .clear, location: 0.97)], startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .bottom) {
                        VStack(spacing: 4) {
                            Text(title).kitTitle(38).multilineTextAlignment(.center)
                            Text(subtitle).font(Kit.body.weight(.medium))
                        }
                        .foregroundStyle(Kit.onPhoto).shadow(color: .black.opacity(0.3), radius: 10).padding(.horizontal, Kit.margin).padding(.bottom, 64)
                    }
                content.padding(.horizontal, Kit.margin).padding(.top, -8).padding(.bottom, 40)
            }
        }
        .background(TintBackground(tint: tint))
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scrolled = y }
        .overlay(alignment: .top) {
            let folded = min(1, max(0, (scrolled - height + 150) / 60))
            HStack {
                Button { dismiss() } label: { Image(systemName: "chevron.left") }.buttonStyle(Circled(folded: folded))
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

/// The round frosted button over photos.
struct Circled: ButtonStyle {
    var folded = 0.0
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Kit.headline).foregroundStyle(folded > 0.5 ? Kit.ink : Kit.onPhoto)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color(hex: "#131914").opacity(0.4 * (1 - folded))).background(.ultraThinMaterial.opacity(1 - folded), in: .circle))
            .overlay(Circle().strokeBorder(.white.opacity(0.25 * (1 - folded))))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}

/// A line with an icon, for facts on a page.
struct KitFact: View {
    var icon: String
    var title: String
    var detail: String?
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(Kit.headline).foregroundStyle(Kit.icon).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Kit.headline).foregroundStyle(Kit.ink)
                if let detail { Text(detail).font(Kit.small).foregroundStyle(Kit.muted) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }
}
