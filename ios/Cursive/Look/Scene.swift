import SwiftUI

/// What a place looks like: its photo; without one its own land at that hour. Fills whatever frame it is given.
struct Scenery: View {
    var gem: Gem
    var at: Date? = nil
    /// How finely it is drawn, in points: a photo below 200 is its small copy.
    var side: CGFloat = 440
    @State private var land: UIImage?
    /// Whose land it is: the picture stays the same view when the place changes.
    @State private var whose = ""
    /// A picture drawn from its heights is no photo: the land itself is better.
    private var photo: Shot? { gem.shot.flatMap { $0.source == .terrain ? nil : $0 } }
    private var coming: Bool { photo == nil && gem.candidate.photoFile != nil }

    var body: some View {
        ZStack {
            // Until either is here: a clear sky, never a grey box.
            LinearGradient(colors: [Color(hex: "#8FCBFF"), Color(hex: "#D9F0FF")], startPoint: .top, endPoint: .bottom)
            if photo != nil { Photo(shot: photo, small: side < 200) } else if let land, whose == gem.id { Color.clear.overlay { Image(uiImage: land).resizable().scaledToFill() }.clipped().transition(.opacity) }
        }
        .task(id: "\(gem.id) \(photo == nil) \(coming)") {
            // A photo on its way is waited for; its land would only flash before it.
            guard photo == nil, land == nil || whose != gem.id else { return }
            if coming { try? await Task.sleep(for: .seconds(6)); if Task.isCancelled { return } }
            let made = await LandStill.image(of: gem.spot, on: at ?? Clock.now, side: side)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { land = made; whose = gem.id }
        }
    }
}

/// A picture that runs up under the clock and melts into the paper below: no edge, no frame, no card. The words of the page
/// stand where it has gone.
struct Melt<Picture: View>: View {
    /// Where it begins to go, as a share of its height.
    var from = 0.44
    /// A photo softens on its way out. A map only fades: it is drawn anew as it moves.
    var soft = true
    /// A title stands on it, beside the round buttons.
    var titled = false
    @ViewBuilder var picture: Picture

    var body: some View {
        Group {
            // Drawn once and then only moved, so scrolling costs nothing.
            if soft { ZStack { picture; picture.blur(radius: 18, opaque: true).mask { Self.fade(from, [(0, 0), (0.1, 0.1), (0.42, 1)]) } }.overlay { paper }.drawingGroup() }
            else { picture.overlay { paper.allowsHitTesting(false) } }
        }
        .accessibilityHidden(soft)
    }

    /// Light enough for ink on any photo from the first line of the words on, and paper at the foot. At the top a haze under
    /// the clock, and as far down as a title: ink on a dark wood is not read.
    private var paper: some View {
        ZStack {
            Kit.paper.mask { Self.fade(from, [(0, 0), (0.1, 0.07), (0.23, 0.38), (0.36, 0.76), (0.52, 0.9), (0.76, 0.97), (1, 1)]) }
            VStack(spacing: 0) {
                LinearGradient(stops: (titled ? [(0.78, 0), (0.62, 0.3), (0.56, 0.6), (0.3, 0.8), (0, 1)] : [(0.78, 0), (0.5, 0.4), (0, 1)]).map { .init(color: Kit.paper.opacity($0.0), location: $0.1) },
                               startPoint: .top, endPoint: .bottom).frame(height: titled ? 192 : 104)
                Spacer(minLength: 0)
            }
        }
    }
    private static func fade(_ from: Double, _ stops: [(at: Double, whole: Double)]) -> LinearGradient {
        LinearGradient(stops: stops.map { .init(color: .black.opacity($0.whole), location: from + (1 - from) * $0.at) }, startPoint: .top, endPoint: .bottom)
    }
}

/// A page that opens with a picture. The picture melts under the first words, round buttons float over it and stay, and once
/// the page is scrolled paper comes up behind them.
struct ScenePage<Picture: View, Signs: View, Content: View>: View {
    /// The picture's height and where the words begin, drawn on a phone 402 by 874. Without `words` they begin right under
    /// the round buttons.
    var tall: CGFloat
    var words: CGFloat?
    @ViewBuilder var picture: Picture
    @ViewBuilder var signs: Signs
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { g in
            let full = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
            // On a small phone the picture gives way before the words do.
            let k = min(g.size.width / 402, full / 800), head = g.safeAreaInsets.top + 76, top = words.map { $0 * k } ?? head
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, top - head)
                    // With few words the page is still as long as its picture, which melts and is not cut off.
                    .frame(minHeight: tall * k - head, alignment: .top)
                    .background(alignment: .top) {
                        // Up to the top of the glass, under the signs.
                        picture.frame(height: tall * k)
                            // Pulled down it grows from its foot, so the words stay on paper.
                            .visualEffect { v, p in v.scaleEffect(1 + max(0, p.frame(in: .scrollView(axis: .vertical)).minY) / max(1, p.size.height), anchor: .bottom) }
                            .padding(.top, -head)
                    }
            }
            // The signs float in glass, and what scrolls past goes soft under them, as in Apple's own apps. No bar. The room
            // below them is where words lose their shape, before they come to the lettering.
            .safeAreaBar(edge: .top, spacing: 0) { HStack(spacing: Spacing.x8) { signs }.padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).padding(.bottom, Spacing.x24).frame(minHeight: 76).dynamicTypeSize(...DynamicTypeSize.accessibility2) }
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// The words at the foot of a picture: a place, when to be there and what the sky will do, and the arrow that opens it.
struct SceneWords: View {
    var name: String, when: String?, icon: String?, line: String?
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        HStack(alignment: .center, spacing: Spacing.x12) {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                if large { Whole(name).kitType(.title).lineHeight(.title).lineLimit(4).fixedSize(horizontal: false, vertical: true) } else {
                    // As large as can be on one line. A longer name is a size smaller: two such lines would be all of the page.
                    ViewThatFits(in: .horizontal) {
                        Text(name).kitType(.hero).lineHeight(.hero).lineLimit(1)
                        Text(name).kitType(.title).lineHeight(.title).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if large { VStack(alignment: .leading, spacing: Spacing.x4) { said() } } else {
                    // Below each other where a language needs more than the line.
                    ViewThatFits(in: .horizontal) { HStack(spacing: Spacing.x12) { said(1) }; VStack(alignment: .leading, spacing: Spacing.x4) { said() } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large { Image(systemName: "arrow.up.forward").font(.system(size: 18, weight: .medium)).foregroundStyle(Kit.accent).frame(width: 44, height: 44).background(Circle().fill(Kit.selection)).accessibilityHidden(true) }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func said(_ lines: Int? = nil) -> some View {
        if let when { Whole(when).kitType(.text, 650).lineLimit(lines) }
        if let line {
            HStack(spacing: Spacing.x4) {
                if let icon { Image(systemName: icon).font(.system(size: 16, weight: .medium)).accessibilityHidden(true) }
                Whole(line).kitType(.text).lineLimit(lines)
            }
        }
    }
}

/// The way back, on a page that opens with a picture.
struct BackSign: View {
    var closes = false
    @Environment(\.dismiss) private var dismiss
    var body: some View { RoundSign(closes ? "xmark" : "chevron.backward", closes ? tr("Close") : tr("Back")) { dismiss() } }
}

/// A round glass button over a picture, with a thin line sign.
struct RoundSign: View {
    var icon: String, name: String
    var action: () -> Void
    init(_ icon: String, _ name: String, action: @escaping () -> Void) { self.icon = icon; self.name = name; self.action = action }
    var body: some View {
        Button(action: action) { Image(systemName: icon).contentTransition(.symbolEffect(.replace)) }.buttonStyle(Circled()).accessibilityLabel(name)
    }
}

/// Words on a glass pill, beside the round buttons.
struct GlassPill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x16).frame(minHeight: 44)
            .contentShape([.interaction, .accessibility], .capsule).glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Blue words on a small pale pill, as the App Store says "Get": what a line of a list can do now, where the page has no large
/// button for it.
struct LinePill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.kitType(.secondary, 680).foregroundStyle(Kit.accent).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            .padding(.horizontal, Spacing.x16).padding(.vertical, Spacing.x8).frame(minHeight: 44).background(Capsule().fill(Kit.selection)).contentShape([.interaction, .accessibility], .capsule)
            .scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
