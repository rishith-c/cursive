import SwiftUI

/// Cursive's own controls. The tokens are neutral on purpose: the chosen design direction fills them in.
/// Screens use only these, never Form, List, Picker, Toggle or system blue.
enum Kit {
    static let paper = Color(white: 0.965)
    static let surface = Color.white
    static let ink = Color(white: 0.07)
    static let muted = Color(white: 0.42)
    static let line = Color(white: 0.86)
    static let onPhoto = Color.white
    static let accent = Color(white: 0.07)
    static let radius: CGFloat = 22
    static let gap: CGFloat = 16
    static let margin: CGFloat = 20

    static func title(_ size: CGFloat = 34) -> Font { .system(size: size, weight: .bold) }
    static let headline = Font.system(size: 19, weight: .semibold)
    static let body = Font.system(size: 17)
    static let small = Font.system(size: 14)
    static let tiny = Font.system(size: 12)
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
            .background(on ? Kit.ink : Kit.surface, in: .capsule)
            .overlay { Capsule().strokeBorder(on ? .clear : Kit.line) }
        }
        .buttonStyle(.plain)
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
            .padding(.horizontal, 20).padding(.vertical, 15)
            .foregroundStyle(style == .main ? Kit.paper : style == .onPhoto ? Kit.onPhoto : Kit.ink)
            .background {
                switch style {
                case .main: Capsule().fill(Kit.accent)
                case .quiet: Capsule().fill(Kit.surface).overlay(Capsule().strokeBorder(Kit.line))
                case .onPhoto: Capsule().fill(.ultraThinMaterial)
                }
            }
        }
        .buttonStyle(.plain)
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
                        .background(selection == option.0 ? Kit.ink : .clear, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4).background(Kit.surface, in: .capsule).overlay { Capsule().strokeBorder(Kit.line) }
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
                    Text(title).font(Kit.title(30)).foregroundStyle(Kit.onPhoto).lineLimit(2).minimumScaleFactor(0.7)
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
