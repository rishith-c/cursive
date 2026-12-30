#if DEBUG
import SwiftUI
import WidgetKit

/// `-widgets`: every widget in every size on one page, drawn by the views the widgets themselves use, on made-up days. After it
/// may stand, in any order: the name of a ground ("dusk"), `tinted` or `stand` for how iOS draws it, `empty`, `closed`, `none`
/// or `again` for a face without facts, `leave` and `now` for the morning it all happens, and `one`, `year` or `zero` for the
/// days in a row.
enum GlanceFixture {
    static let words: [String]? = {
        let args = ProcessInfo.processInfo.arguments
        return args.firstIndex(of: "-widgets").map { i in Array(args[(i + 1)...].prefix { !$0.hasPrefix("-") }) }
    }()
    @MainActor static var page: AnyView? { words.map { AnyView(GlanceSheet(words: Set($0))) } }

    static let zone = TimeZone(identifier: "America/Los_Angeles")!
    private static func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        return c.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
    }
    /// A Thursday evening at the end of February, or with `now` the moment the light comes.
    static func now(_ words: Set<String> = []) -> Date { words.contains("now") ? at(2, 27, 6, 45) : words.contains("leave") ? at(2, 27, 5, 50) : at(2, 25, 18, 10) }

    static func note(_ words: Set<String> = []) -> Glances.Snapshot? {
        if words.contains("empty") { return nil }
        var n = Glances.Snapshot(written: at(2, 25, 18, 0), member: !words.contains("closed"), language: Tongue.code)
        n.look = words.first { $0 == "sky" || GlanceGround.has($0) } ?? "sky"
        // Sixty-eight outings since the end of August: a quiet autumn, and more of it after New Year.
        let today = Glances.Day(at(2, 25, 12, 0), zone), first = today.moved(-(26 * 7 + 6)), all = first.days(to: today) + 1
        let long = [2, 0, 0, 1, 0, 3, 0, 0, 2, 0, 0, 0, 4, 0, 1, 0, 2, 0, 0, 3, 5], busy = [2, 1, 3, 0, 2, 4, 5, 1, 2, 0, 3, 2, 5, 1, 0, 2, 3, 1, 4, 0]
        var steps = (0..<all).map { i in i < all - 56 ? long[(i * 5) % long.count] : busy[(i * 3) % busy.count] }
        for (k, s) in [0, 2, 1, 3, 1, 5, 2, 2, 1, 4, 1, 2, 0].enumerated() { steps[all - 1 - k] = s }
        let row = words.contains("one") ? 1 : words.contains("year") ? 365 : 12
        n.days = Glances.Days(first: first, steps: steps.map(String.init).joined(), row: row, last: today.moved(-1), until: today.moved(2), goal: 5)
        if words.contains("none") || words.contains("zero") { n.days = .init(first: first, steps: String(repeating: "0", count: all)) }
        n.mornings = .init(at: at(2, 25, 18, 0), best: words.contains("again") ? [] : [
            .init(id: "osm:node/358772160", place: "Mount Tamalpais", short: "Mt. Tamalpais", area: "Marin County", light: at(2, 27, 6, 42), zone: zone.identifier, sky: .fog, drive: 48, photo: photos[0]),
            .init(id: "osm:node/358772162", place: "Mount Diablo", short: "Mt. Diablo", area: "Clayton", light: at(3, 1, 6, 38), zone: zone.identifier, sky: .colour),
        ], each: zip(26...35, [Glances.Sky.cloud, .fog, .clear, .colour, .cloud, .rain, .clear, .clear]).map { d, sky in
            let day = Glances.Day(at(2, d, 6, 42), zone); return .init(day: day, light: at(2, d, 6, 42), sky: sky)
        })
        if !words.contains("none") {
            n.plans = [.init(id: UUID(uuidString: "5B0C1E5A-0D3B-4B4E-9E58-0A4C2B1F7D10")!, place: "Point Reyes Lighthouse", short: "Point Reyes", light: at(2, 27, 6, 42), zone: zone.identifier, name: "Sunrise",
                             leave: at(2, 27, 5, 48), drive: 45, others: 3, photo: photos[1])]
        }
        return n
    }
    /// Two of Wikimedia Commons: the view from the mountain (Frank Schulenburg, CC BY-SA 4.0) and the lighthouse.
    static let photos: [Glances.Photo] = ["Gardner Lookout plaque, wide view (cropped).jpg", "Point Reyes Lighthouse in December 2019.jpg"].map { .init(from: Photos.thumb($0, width: 960), file: Photos.key($0) + "-960.jpg") }
    /// Set by whoever draws the page without the app (a proof on a Mac).
    @MainActor static var pictures: [GlancePicture] = []
}

/// One widget as it stands on the Home Screen or the Lock Screen, at its own size.
struct GlanceTile: View {
    var kind: Glances.Kind, size: Glances.Size
    var words: Set<String> = []
    var picture: GlancePicture?
    static func area(_ size: Glances.Size) -> CGSize {
        switch size { case .small: CGSize(width: 164, height: 164); case .medium: CGSize(width: 352, height: 164); case .large: CGSize(width: 352, height: 368); case .bar: CGSize(width: 166, height: 74); case .disc: CGSize(width: 74, height: 74); case .line: CGSize(width: 220, height: 24) }
    }
    private var way: GlanceWay { !size.home ? .lock : words.contains("tinted") ? .tinted : words.contains("stand") ? .stand : .colour }

    var body: some View {
        let note = GlanceFixture.note(words), now = GlanceFixture.now(words), area = Self.area(size)
        GlanceBody(kind: kind, size: size, note: note, now: now, picture: picture)
            .frame(width: area.width, height: area.height)
            .background {
                switch way {
                case .colour: GlanceBack(kind: kind, size: size, note: note, now: now, pictured: picture != nil)
                case .tinted: Color(glance: 0x3E6F9E)
                case .stand: Color.black
                case .lock: if size == .disc { Circle().fill(.white.opacity(0.16)) }
                }
            }
            .clipShape(.rect(cornerRadius: size.home ? 26 : 0, style: .continuous))
            // On the Lock Screen iOS sets the line above the clock in its own letters and in white.
            .foregroundStyle(size == .line ? .white : .primary).environment(\.glanceWay, way).environment(\.glanceLook, note?.look ?? "sky")
            .environment(\.locale, Tongue.locale).environment(\.layoutDirection, Tongue.rightToLeft ? .rightToLeft : .leftToRight)
    }
    /// Which there are.
    static let all: [(Glances.Kind, [Glances.Size])] = [
        (.morning, Glances.Size.allCases), (.week, [.small, .medium, .bar, .disc]), (.plan, [.small, .medium, .large, .bar, .line]), (.log, [.small, .medium, .disc]), (.start, [.small, .disc]),
    ]
}

/// All of them, one under the other.
struct GlanceSheet: View {
    var words: Set<String>
    @State private var pictures: [GlancePicture] = GlanceFixture.pictures
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(GlanceTile.all, id: \.0) { kind, sizes in
                    Text(verbatim: kind.name).font(.headline)
                    ForEach(sizes, id: \.self) { size in
                        GlanceTile(kind: kind, size: size, words: words, picture: picture(kind))
                            .padding(size.home ? 0 : 16).background(size.home ? .clear : Color(glance: 0x24435E), in: .rect(cornerRadius: 20))
                            .accessibilityElement(children: .contain).accessibilityIdentifier("\(kind.rawValue) \(size.rawValue)")
                    }
                }
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(glance: 0xDFE6ED))
        .task { if pictures.isEmpty { pictures = await Self.fetch() } }
    }
    private func picture(_ kind: Glances.Kind) -> GlancePicture? { switch kind { case .morning: pictures.first; case .plan: pictures.count > 1 ? pictures[1] : nil; default: nil } }
    private static func fetch() async -> [GlancePicture] {
        var out: [GlancePicture] = []
        for photo in GlanceFixture.photos { if let (data, _) = try? await URLSession.shared.data(from: photo.from), let image = UIImage(data: data) { out.append(.init(image: image)) } }
        return out
    }
}
#endif
