import SwiftData
import SwiftUI

/// The stamp on its way from its page to the book, which opens for it.
@MainActor enum BookDoor {
    #if DEBUG
    /// -arriving ID: a stamp on its way, for the test of the You tab.
    static var arriving: String? = Dump.args.firstIndex(of: "-arriving").map { Dump.args[$0 + 1] }
    #else
    static var arriving: String?
    #endif
}

/// Where each stamp lies on a page `width` wide: only sums, so every count can be checked.
enum BookLayout {
    struct Spot: Equatable { var x: CGFloat, y: CGFloat, width: CGFloat, angle: Double, z: Double
        /// The box round the turned stamp.
        var box: CGRect {
            let h = width / StampMath.ratio, a = abs(angle) * .pi / 180, w = width * cos(a) + h * sin(a), t = h * cos(a) + width * sin(a)
            return CGRect(x: x - w / 2, y: y - t / 2, width: w, height: t)
        }
    }
    struct Head: Equatable { var year: Int, count: Int, x: CGFloat, y: CGFloat, width: CGFloat }
    struct Page: Equatable { var spots: [Spot], height: CGFloat; var heads: [Head] = []; var middle: CGPoint = .zero; var clear: CGFloat = 0 }
    static let gap: CGFloat = 12
    private static let lean = 2.2

    /// 4 across, 3 on a small phone, 2 at the largest text; a young book has fewer, larger stamps.
    static func columns(_ count: Int, width: CGFloat, large: Bool) -> Int { large ? 2 : count <= 2 ? 2 : count <= 6 ? 3 : width < 340 ? 3 : 4 }

    /// `tilt` is each stamp's own, -1 to 1. `caption` is the room for a name under each.
    static func grid(_ tilt: [Double], width: CGFloat, columns c: Int, caption: CGFloat = 0) -> Page {
        let cell = (width - gap * CGFloat(c - 1)) / CGFloat(c), a = lean * .pi / 180
        let w = tilt.count == 1 ? min(230, width * 0.66) : cell / (cos(a) + sin(a) / StampMath.ratio), h = w / StampMath.ratio, tall = h + gap + 6 + caption
        let spots = tilt.enumerated().map { i, t in
            Spot(x: tilt.count == 1 ? width / 2 : CGFloat(i % c) * (cell + gap) + cell / 2, y: CGFloat(i / c) * tall + h / 2 + 4, width: w, angle: t * lean, z: 0)
        }
        return Page(spots: spots, height: CGFloat((tilt.count + c - 1) / c) * tall)
    }

    /// Round the count, in the order given. More than 18 lie in two rings and more than 72 in three, so each still shows.
    static func ring(_ tilt: [Double], width: CGFloat) -> Page {
        let n = tilt.count, half = width / 2
        // One or two do not make a ring: they lie over their count.
        guard n > 2 else {
            let w = n == 1 ? min(200, width * 0.6) : min(180, width * 0.45), h = w / StampMath.ratio, top: CGFloat = 12
            return Page(spots: tilt.enumerated().map { i, t in Spot(x: n == 1 ? half : half + (i == 0 ? -0.53 : 0.53) * w, y: top + h / 2 + CGFloat(i) * 6, width: w, angle: n == 1 ? t * lean : i == 0 ? -3 : 3, z: Double(i)) },
                        height: top + h + 132, middle: CGPoint(x: half, y: top + h + 84), clear: 48)
        }
        let rings = n <= 18 ? 1 : n <= 72 ? 2 : 3, reach: CGFloat = 0.78
        func radii(_ w: CGFloat) -> [CGFloat] { (0..<rings).map { half - reach * w - CGFloat($0) * w * 1.12 } }
        var w: CGFloat = n <= 8 ? 92 : 78
        while w > 16 {
            let r = radii(w), round = 2 * .pi * r.reduce(0, +)
            if r.last! - reach * w >= 46, round / CGFloat(n) >= w * (rings == 1 ? 0.74 : 0.62) { break }
            w -= 1
        }
        // Fewer stamps than would close the ring are still spread all the way round it.
        let r = radii(w), all = r.reduce(0, +)
        var ring = [Int](repeating: 0, count: n), have = [CGFloat](repeating: 0, count: rings)
        for i in 0..<n { let j = (0..<rings).max { r[$0] / all * CGFloat(i + 1) - have[$0] < r[$1] / all * CGFloat(i + 1) - have[$1] }!; ring[i] = j; have[j] += 1 }
        var seen = [CGFloat](repeating: 0, count: rings)
        let spots = (0..<n).map { i -> Spot in
            let j = ring[i], a = 2 * .pi * (seen[j] / have[j]) - .pi / 2; seen[j] += 1
            return Spot(x: half + r[j] * cos(a), y: half + r[j] * sin(a), width: w, angle: 13 * cos(a) + tilt[i] * 2, z: Double(i) + Double(j) * 1000)
        }
        return Page(spots: spots, height: width, middle: CGPoint(x: half, y: half), clear: r.last! - reach * w)
    }

    /// A strip for each year, the newest first, each stamp over the foot of the one above. A full year takes more strips.
    static func years(_ years: [(year: Int, tilt: [Double])], width: CGFloat, large: Bool, head: CGFloat) -> Page {
        let c = large ? 2 : width < 340 ? 3 : 4, cell = (width - gap * CGFloat(c - 1)) / CGFloat(c), a = lean * .pi / 180
        let w = cell / (cos(a) + sin(a) / StampMath.ratio) * 0.97, h = w / StampMath.ratio, step = h * 0.46
        var page = Page(spots: [], height: 0), column = 0, top: CGFloat = 0, low: CGFloat = 0
        // As short as fits side by side on one row, so a book of one year fills the page; else 8 in a strip.
        let most = (3...8).first { m in years.reduce(0) { $0 + ($1.tilt.count + m - 1) / m } <= c } ?? 8
        for (year, tilt) in years where !tilt.isEmpty {
            let strips = min(c, (tilt.count + most - 1) / most), each = (tilt.count + strips - 1) / strips
            if column + strips > c { column = 0; top = low + Spacing.x48; low = top }
            page.heads.append(Head(year: year, count: tilt.count, x: CGFloat(column) * (cell + gap), y: top, width: CGFloat(strips) * (cell + gap) - gap))
            for (i, t) in tilt.enumerated() {
                let s = i / each, k = i % each, x = CGFloat(column + s) * (cell + gap) + cell / 2 + CGFloat(t) * cell * 0.012
                page.spots.append(Spot(x: x, y: top + head + h / 2 + CGFloat(k) * step, width: w, angle: t * lean * 0.8, z: Double(k)))
                low = max(low, top + head + h + CGFloat(k) * step + 4)
            }
            column += strips
        }
        page.height = low
        return page
    }

    /// Round the colour wheel; pictures with hardly any colour come last, dark to light by nothing but their order.
    static func byHue(_ all: [(hue: Double, chroma: Double)]) -> [Int] {
        func key(_ i: Int) -> Double { all[i].chroma < 0.018 ? 2 : all[i].hue }
        return all.indices.sorted { key($0) == key($1) ? $0 < $1 : key($0) < key($1) }
    }
    /// A stamp's own lean, from its name, the same every time.
    static func tilt(_ id: String) -> Double {
        var h: UInt64 = 0xcbf29ce484222325
        for b in id.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        h ^= h >> 29; h = h &* 0xbf58476d1ce4e5b9; h ^= h >> 32
        return Double(h % 2001) / 1000 - 1
    }
}

/// Every place you have been, each as its stamp. It holds only what can be compared: the You tab opens it by
/// `navigationDestination(isPresented:)`, which makes it anew on every pass, and a page with a query in it then never
/// compares equal and is drawn for ever.
struct BookPage: View {
    enum Look: String, CaseIterable { case grid = "Grid", colour = "Colour", year = "Year"
        var name: String { switch self { case .grid: tr("Grid"); case .colour: tr("Colour"); case .year: tr("Year") } }
    }
    var finder: Finder
    var look = Look.grid
    var body: some View { BookStamps(finder: finder, look: look) }
}

/// The same stamps move between the grid, the colour ring and the years.
private struct BookStamps: View {
    @Query(filter: #Predicate<Place> { $0.lastVisit != nil }, sort: \Place.lastVisit, order: .reverse) private var visited: [Place]
    var finder: Finder
    @State var look: BookPage.Look
    @State private var width: CGFloat = 0
    /// Each picture's hue, once it is printed.
    @State private var hues: [String: (hue: Double, chroma: Double)] = [:]
    @State private var lands: [String: UIImage] = [:]
    @State private var here = false
    @State private var arriving: String?
    @Environment(\.goHome) private var goHome
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        PaperPage(title: tr("Your book"), under: visited.isEmpty ? nil : count, signs: {}) {
            if visited.isEmpty { empty } else {
                VStack(alignment: .leading, spacing: Spacing.x24) {
                    Words(all: BookPage.Look.allCases, chosen: $look) { $0.name }.frame(maxWidth: .infinity, alignment: .leading).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                    if width > 0 { page }
                }
            }
        }
        .task {
            // The stamps come in printed: they wait a moment for the pictures of the first screen.
            let first = visited.prefix(12).compactMap { StampPrint.Source(shot: $0.gem.shot, land: nil) }
            let ready = Task { for s in first { _ = await StampPrint.make(s, large: false) }; here = true }
            Task { try? await Task.sleep(for: .seconds(1.2)); here = true }
            await ready.value
            // The new one is laid down among the others.
            if arriving != nil {
                try? await Task.sleep(for: .seconds(0.45))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.68)) { arriving = nil } completion: { Haptics.play(.click) }
            }
            await fill()
        }
        .onAppear {
            arriving = BookDoor.arriving; BookDoor.arriving = nil
            if still { here = true; arriving = nil }
        }
    }

    private var count: String {
        let n = visited.count, all = visited.reduce(0) { $0 + $1.visits.count }
        return (n == 1 ? tr("1 stamp") : tr("\(n) stamps")) + (all > n ? " · " + tr("\(all) visits") : "")
    }

    private var page: some View {
        let order = order, page = layout(order), base = grid.spots.first?.width ?? 80, rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return ZStack(alignment: .topLeading) {
            ForEach(page.heads, id: \.year) { h in
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(h.year)).kitType(.text, 650).foregroundStyle(Kit.ink)
                    Text(h.count == 1 ? tr("1 stamp") : tr("\(h.count) stamps")).kitType(.secondary).foregroundStyle(Kit.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.5).frame(width: h.width, alignment: .leading).offset(x: h.x, y: h.y)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).transition(.opacity)
            }
            if look == .colour {
                VStack(spacing: 0) {
                    Text("\(visited.count)").font(Kit.display).tracking(-2.2).foregroundStyle(Kit.ink)
                    Text(visited.count == 1 ? tr("stamp") : tr("stamps")).kitType(.secondary).foregroundStyle(Kit.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.3).frame(width: page.clear * 1.5, height: page.clear * 1.7)
                .position(page.middle).accessibilityHidden(true).transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            // Always one view for each place, so a stamp moves and never fades into its twin.
            ForEach(visited) { p in
                let r = rank[p.id] ?? 0, s = page.spots[r], new = arriving == p.id
                NavigationLink { PlaceView(gem: p.gem, sky: nil, finder: finder) } label: {
                    Stamp(shot: p.gem.shot, land: lands[p.id], name: base >= 140 ? p.name : nil, date: p.lastVisit ?? .now, postmark: base >= 140 ? 1 : 0).frame(width: base, height: base / StampMath.ratio)
                }
                .buttonStyle(Pressed())
                .accessibilityLabel(told(p)).accessibilityIdentifier("stamp \(p.name)").accessibilitySortPriority(Double(-r))
                .scaleEffect(s.width / base * (new ? 1.9 : here ? 1 : 0.8)).rotationEffect(.degrees(s.angle + (new ? -12 : 0)))
                .opacity(new || !here ? 0 : 1)
                .position(x: s.x, y: s.y + (new ? 60 : here ? 0 : 24)).zIndex(new ? 9999 : s.z)
                .animation(still ? nil : .spring(response: 0.52, dampingFraction: 0.8).delay(min(0.3, Double(r) * 0.014)), value: s)
                .animation(still ? nil : .spring(response: 0.5, dampingFraction: 0.82).delay(min(0.45, Double(r) * 0.03)), value: here)
            }
            if caption > 0, look == .grid {
                ForEach(visited) { p in
                    let s = page.spots[rank[p.id] ?? 0]
                    Text(p.name).kitType(.secondary, 550).foregroundStyle(Kit.ink).lineLimit(3).minimumScaleFactor(0.6)
                        .frame(width: s.width, height: caption - Spacing.x8, alignment: .topLeading).position(x: s.x, y: s.y + s.width / StampMath.ratio / 2 + caption / 2 + Spacing.x4).accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: page.height, alignment: .topLeading)
        .animation(still ? nil : .spring(response: 0.5, dampingFraction: 0.9), value: look)
        .accessibilityElement(children: .contain).accessibilityIdentifier("book")
    }

    // MARK: Order and place

    /// Under the stamps at the largest text: their names, in type that can be read.
    private var caption: CGFloat { type.isAccessibilitySize ? 148 : 0 }
    private func tilt(_ id: String) -> Double { BookLayout.tilt(id) }
    private var grid: BookLayout.Page {
        BookLayout.grid(visited.map { tilt($0.id) }, width: width, columns: BookLayout.columns(visited.count, width: width, large: type.isAccessibilitySize), caption: caption)
    }
    /// The places as the chosen look tells them: latest first, or round the colour wheel.
    private var order: [String] {
        let ids = visited.map(\.id)
        return look == .colour ? BookLayout.byHue(ids.map { hues[$0] ?? (0, 0) }).map { ids[$0] } : ids
    }
    private func layout(_ order: [String]) -> BookLayout.Page {
        switch look {
        case .grid: return grid
        case .colour: return BookLayout.ring(order.map(tilt), width: width)
        case .year:
            let by = Dictionary(grouping: visited) { Calendar.current.component(.year, from: $0.lastVisit ?? .now) }
            return BookLayout.years(by.keys.sorted(by: >).map { y in (y, by[y]!.map { tilt($0.id) }) }, width: width, large: type.isAccessibilitySize, head: type.isAccessibilitySize ? 136 : 56)
        }
    }
    /// "East Peak, peak, Dec 14, 2 visits".
    private func told(_ p: Place) -> String {
        [p.name, p.gem.kind.name, p.lastVisit?.formatted(date: .abbreviated, time: .omitted), p.visits.count > 1 ? tr("\(p.visits.count) visits") : nil].compactMap { $0 }.joined(separator: ", ")
    }

    /// Prints the pictures, and draws the land of a place that has no photo.
    private func fill() async {
        // All hues at once: one after another would send the ring round again for each.
        var found = hues
        for p in visited {
            guard !Task.isCancelled else { return }
            let id = p.id, shot = p.gem.shot
            if StampPrint.Source(shot: shot, land: nil) == nil, lands[id] == nil { lands[id] = await LandStill.image(of: Point(lat: p.latitude, lon: p.longitude), on: p.lastVisit ?? .now, side: 120) }
            if let s = StampPrint.Source(shot: shot, land: lands[id]), let made = await StampPrint.make(s, large: false) { found[id] = (made.hue, made.chroma) }
        }
        hues = found
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Spacing.x24) {
            Stamp(date: .now, ink: 0).frame(width: 150, height: 150 / StampMath.ratio).rotationEffect(.degrees(-3)).accessibilityHidden(true)
            Text(tr("Reach a place on an outing and its stamp is printed here.")).kitType(.text).lineHeight(.text).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
            KitButton(text: tr("Find a place")) { goHome(.home) }
        }
    }
}

/// One place's stamp in a row; without a photo, its own land.
struct SmallStamp: View {
    var place: Place
    @State private var land: UIImage?
    var body: some View {
        Stamp(shot: place.gem.shot, land: land, date: place.lastVisit ?? .now)
            .task(id: place.id) {
                guard StampPrint.Source(shot: place.gem.shot, land: nil) == nil else { return }
                land = await LandStill.image(of: Point(lat: place.latitude, lon: place.longitude), on: place.lastVisit ?? .now, side: 120)
            }
    }
}
