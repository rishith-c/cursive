import CoreLocation
import Foundation
import MapKit
import os

/// Places worth going to where our own list has none, which is everywhere outside the United States: mountains, views, water
/// and trails from Apple's maps, each with a free photo where there is one.
@MainActor enum Abroad {
    /// What Apple's maps are asked for a kind, in English: nobody reads it. `land`: it is a part of the landscape, not a place with a sign.
    private static func ask(_ kind: Kind) -> (words: String, land: Bool, only: [MKPointOfInterestCategory])? {
        switch kind {
        case .peak: ("mountain peak", true, [])
        case .waterfall: ("waterfall", true, [])
        case .lake, .swim: ("lake", true, [])
        case .island: ("island", true, [])
        case .canyon: ("gorge", true, [])
        case .cape: ("cape", true, [])
        case .view: if #available(iOS 27, *) { ("viewpoint", false, [.scenicView]) } else { ("viewpoint", false, [.landmark]) }
        case .beach: ("beach", false, [.beach])
        case .trail: ("hiking trail", false, [.hiking])
        case .park: ("park", false, [.park])
        case .nationalPark: ("national park", false, [.nationalPark, .nationalMonument])
        case .historicSite: ("castle", false, [.castle, .fortress])
        case .lighthouse: ("lighthouse", false, [.landmark])
        default: nil
        }
    }
    /// Kinds with a page's worth of view, for the first page and the best mornings.
    static let wide: [Kind] = [.peak, .view, .beach, .waterfall, .historicSite, .lake]

    private static var kept: [String: Task<[Gem], Never>] = [:]
    private static var lands: [String: Bool] = [:]

    /// Whether a point lies outside the United States, the only country our own list knows. Without an answer: no.
    static func foreign(_ here: CLLocation) async -> Bool {
        #if DEBUG
        if PlacesAPI.fixture != nil { return false }
        #endif
        let at = here.coordinate, key = "\(Int(at.latitude * 50)) \(Int(at.longitude * 50))"
        if let known = lands[key] { return known }
        let land = await Store.answer(within: 3) { () -> String? in
            guard let r = MKReverseGeocodingRequest(location: here) else { return nil }
            return (try? await r.mapItems.first)?.addressRepresentations?.region?.identifier
        }
        guard let land else { return false }
        lands[key] = land != "US"
        return land != "US"
    }
    /// Those of ours that are not among these already.
    static func others(_ ours: [Gem], than abroad: [Gem]) -> [Gem] {
        let names = Set(abroad.map { PlaceSearch.words($0.name) })
        return ours.filter { !names.contains(PlaceSearch.words($0.name)) }
    }

    /// The nearest of these kinds, those with a photo first. The same question is asked once.
    static func places(around here: CLLocation, radius: Double, kinds: [Kind], count: Int = 20) async -> [Gem] {
        let kinds = kinds.filter { ask($0) != nil }
        guard !kinds.isEmpty else { return [] }
        let at = here.coordinate, key = "\(Int(at.latitude * 50)) \(Int(at.longitude * 50)) \(Int(radius)) \(count) \(Tongue.code) \(kinds.map(\.rawValue).joined(separator: ","))"
        if let running = kept[key] { return await running.value }
        let job = Task { await look(around: here, radius: radius, kinds: kinds, count: count) }
        kept[key] = job
        let found = await job.value
        // Nothing may only mean there was no connection.
        if found.isEmpty { kept[key] = nil }
        return found
    }

    private static func look(around here: CLLocation, radius: Double, kinds: [Kind], count: Int) async -> [Gem] {
        // Asked side by side, each by its own task.
        let asked = kinds.map { kind in Task { await search(kind, around: here, radius: radius) } }
        var lists: [[Gem]] = []
        for task in asked { lists.append(await task.value) }
        // One of each kind in turn, so that nine parks do not hide the mountain.
        var seen: Set<String> = [], all: [Gem] = []
        for i in 0..<(lists.map(\.count).max() ?? 0) { for l in lists where i < l.count { if seen.insert(PlaceSearch.words(l[i].name).joined()).inserted { all.append(l[i]) } } }
        all = Array(all.prefix(40))
        let photos = await Photos.leads(all.map(\.candidate))
        for i in all.indices { if let p = photos[all[i].id] { all[i].candidate.show(p) } }
        all = Array((all.filter { $0.candidate.photoFile != nil } + all.filter { $0.candidate.photoFile == nil }).prefix(count))
        // How high the tops are, side by side.
        await withTaskGroup(of: (Int, Double?).self) { g in
            for (i, gem) in all.enumerated() where [.peak, .volcano, .view].contains(gem.kind) { let c = gem.coordinate, top = gem.kind != .view; g.addTask { (i, await Relief.height(at: c, top: top)) } }
            for await (i, h) in g { all[i].candidate.ele = h }
        }
        return all.map { var g = $0; g.shot = Photos.cached(g.candidate); return g }
    }

    /// The large parks people know, which our own list mostly lacks: "Mission Peak Regional Preserve", "Castle Rock State Park".
    static func parks(around here: CLLocation, radius: Double) async -> [Gem] {
        #if DEBUG
        if PlacesAPI.fixture != nil { return [] }
        #endif
        let at = here.coordinate, key = "parks \(Int(at.latitude * 50)) \(Int(at.longitude * 50)) \(Int(radius)) \(Tongue.code)"
        if let running = kept[key] { return await running.value }
        let job = Task { () -> [Gem] in
            // The last one finds what no word in its name gives away: Alum Rock Park, Villa Montalvo.
            let asked = ["state park", "open space preserve", "regional park", "national park", "park with hiking trails"].map { words in
                Task { () -> [Gem] in
                    await items(words, land: false, only: [.park, .nationalPark], around: here, radius: radius).compactMap { item in
                        guard let name = item.name?.bare, says(name), item.location.distance(from: here) <= radius else { return nil }
                        let kind: Kind = Kind(named: name) == .nationalPark || item.pointOfInterestCategory == .nationalPark && name.lowercased().contains("national") ? .nationalPark : .park
                        guard !Access.closed(name, kind: kind) else { return nil }
                        var gem = GemFinder.plain(item, name: name, kind: kind, here: here)
                        // What nobody has rated: a state's own parks first, then land that is known for its trails, then any large one.
                        gem.candidate.fine = kind == .nationalPark || name.lowercased().contains("state park") ? 0.8 : words.contains("trails") ? 0.75 : large(name) ? 0.65 : 0.5
                        return gem
                    }
                }
            }
            var seen: Set<String> = [], all: [Gem] = []
            for task in asked {
                for gem in await task.value {
                    if seen.insert(PlaceSearch.words(gem.name).joined()).inserted { all.append(gem) }
                    else if let i = all.firstIndex(where: { $0.id == gem.id }) { all[i].candidate.fine = max(all[i].candidate.fine ?? 0, gem.candidate.fine ?? 0) }
                }
            }
            return all.sorted { $0.candidate.metres < $1.candidate.metres }
        }
        kept[key] = job
        let found = await job.value
        if found.isEmpty { kept[key] = nil }
        return found
    }
    /// A state's or a country's own land.
    nonisolated static func states(_ name: String) -> Bool {
        let n = PlaceSearch.words(name).joined(separator: " ")
        return ["state park", "state natural", "state beach", "state reserve", "national park", "national monument", "national seashore", "national recreation"].contains(where: n.contains)
    }
    /// Whether a park's name says that it is a large one, and not a lawn between houses.
    nonisolated static func large(_ name: String) -> Bool {
        let n = PlaceSearch.words(name).joined(separator: " ")
        return ["state park", "state natural", "state recreation", "state beach", "state reserve", "state forest", "state historic park", "national park", "national monument", "national recreation", "national seashore", "national forest", "national wildlife",
                "regional park", "regional preserve", "regional wilderness", "regional shoreline", "county park", "open space", "preserve", "wilderness", "nature reserve", "nature center", "forest preserve", "redwoods", "quicksilver", "canyon park", "mountain park"].contains(where: n.contains)
    }
    private static func items(_ words: String, land: Bool, only: [MKPointOfInterestCategory], around here: CLLocation, radius: Double) async -> [MKMapItem] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = words
        r.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: radius * 2, longitudinalMeters: radius * 2)
        r.regionPriority = .required
        r.resultTypes = land ? .physicalFeature : .pointOfInterest
        if !only.isEmpty { r.pointOfInterestFilter = MKPointOfInterestFilter(including: only) }
        return (try? await MKLocalSearch(request: r).start().mapItems) ?? []
    }

    private static func search(_ kind: Kind, around here: CLLocation, radius: Double) async -> [Gem] {
        guard let ask = ask(kind) else { return [] }
        var found = await items(ask.words, land: ask.land, only: ask.only, around: here, radius: radius)
        if found.isEmpty, !Tongue.code.hasPrefix("en") { found = await items(kind.noun, land: ask.land, only: ask.only, around: here, radius: radius) }
        return found.compactMap { item in
            guard let name = item.name?.bare, says(name), item.location.distance(from: here) <= radius, !Access.closed(name, kind: kind) else { return nil }
            return GemFinder.plain(item, kind: kind, here: here)
        }.sorted { $0.candidate.metres < $1.candidate.metres }
    }

    /// Whether a name names a place: not a kind alone ("Beach", "Hiking") and not a firm's.
    nonisolated static func says(_ name: String) -> Bool {
        let w = PlaceSearch.words(name)
        return !w.isEmpty && !(w.count == 1 && Kind.alone.contains(w[0])) && outdoors(name)
    }
    /// Words of firms, kitchens and beds.
    private nonisolated static let firms: Set<String> = Set("""
        gmbh ag ltd llc inc sa srl tours tour coaching guide guides rental rentals school shop store hotel hotels motel hostel inn resort lodge restaurant ristorante restaurante sushi hibachi grill bbq pizza pizzeria kitchen cuisine
        ramen noodle noodles bar lounge pub brewery cafe coffee bakery bistro diner deli catering apartments suites taxi parking station studio agency spa salon clinic dental realty insurance bank church academy university hospital
        """.split { $0.isWhitespace }.map(String.init))
    nonisolated static func outdoors(_ name: String) -> Bool { Set(PlaceSearch.words(name)).isDisjoint(with: firms) }
}

extension Candidate {
    /// How far it is is not known.
    static let unmeasured = 0.0
    mutating func show(_ p: CommonsImage) {
        photoFile = p.file; photoAuthor = p.author; photoLicense = p.licence; photo = max(photo, 0.7)
    }
}

extension Relief {
    /// How high the ground is at a point, in metres; `top`: the highest within a short walk, as a map's pin rarely stands on the summit itself.
    static func height(at c: CLLocationCoordinate2D, top: Bool) async -> Double? {
        guard let g = try? await grid(around: c, metres: top ? 500 : 60, zoom: 13, cells: top ? 24 : 4) else { return nil }
        return Double(top ? g.high : g.at(g.width / 2, g.height / 2)).rounded()
    }
}

extension GemFinder {
    /// A place from Apple's maps as one of ours, with what its row already says.
    static func plain(_ item: MKMapItem, name: String? = nil, kind: Kind? = nil, here: CLLocation?) -> Gem {
        let c = item.location.coordinate, name = name ?? item.name ?? "", id = item.identifier?.rawValue ?? "\(name)@\(c.latitude),\(c.longitude)"
        keep(item, id)
        var gem = Gem(candidate: Candidate(id: id, name: name, kind: kind ?? Kind(item.pointOfInterestCategory, name: name), metres: here.map { item.location.distance(from: $0) } ?? Candidate.unmeasured,
                                           latitude: c.latitude, longitude: c.longitude, zone: item.timeZone?.identifier))
        gem.area = item.addressRepresentations?.cityWithContext ?? item.addressRepresentations?.regionName
        return gem
    }
    /// The same, ready to open: with a free photo of it and how high it stands, when those come soon.
    static func whole(_ item: MKMapItem, name: String? = nil, here: CLLocation?) async -> Gem {
        var gem = plain(item, name: name, here: here)
        let c = gem.candidate, at = gem.coordinate
        async let photo = Store.answer(within: 2.5) { await Photos.lead(c) }
        if [.peak, .volcano, .view].contains(c.kind) { gem.candidate.ele = await Store.answer(within: 2) { await Relief.height(at: at, top: c.kind != .view) } }
        if let photo = await photo { gem.candidate.show(photo); gem.shot = Photos.cached(gem.candidate) }
        return gem
    }
}

// MARK: A photo of it

extension CommonsImage {
    /// The file's own name, as Commons keeps it.
    var file: String { title.replacing(/^[^:]+:/, with: "") }
    /// Free for an app that is sold: CC BY, CC BY-SA, CC0 or public domain.
    var free: Bool { licence.map { l in let l = l.lowercased(); return ["cc by", "cc0", "public domain", "pd"].contains { l.hasPrefix($0) } && !l.contains("nc") && !l.contains("nd") } ?? false }
}

extension Photos {
    /// The Wikipedia people of this language write.
    static var wiki: String {
        let code = Locale.Language(identifier: Tongue.code).languageCode?.identifier ?? "en"
        return code == "nb" ? "no" : code == "fil" ? "tl" : code
    }
    /// Wikipedia asked to wait: until then.
    private static let resting = OSAllocatedUnfairLock(initialState: Date.distantPast)
    private static func rest(_ r: HTTPURLResponse) { let wait = r.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 60; resting.withLock { $0 = .now + min(3_600, max(1, wait)) } }
    private struct Page: Decodable {
        struct Spot: Decodable { var lat: Double, lon: Double }
        var title: String, pageimage: String?, coordinates: [Spot]?
    }
    private struct Pages: Decodable {
        struct Same: Decodable { var from: String, to: String }
        struct Query: Decodable { var pages: [Page]?, redirects: [Same]?, normalized: [Same]? }
        var query: Query?
    }
    private static func ask<T: Decodable>(_ host: String, _ items: [String: String], as type: T.Type) async -> T? {
        await data(host, items).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private static func data(_ host: String, _ items: [String: String]) async -> Data? {
        var c = URLComponents(string: "https://\(host)/w/api.php")!
        c.queryItems = ([("action", "query"), ("format", "json"), ("formatversion", "2")] + items.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }).map { URLQueryItem(name: $0.0, value: $0.1) }
        return await data(c.url!)
    }
    private static func data(_ url: URL) async -> Data? {
        guard !resting.withLock({ $0 > .now }) else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 8)
        r.setValue("Cursive/1.0 (iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: r) else { return nil }
        if let http = response as? HTTPURLResponse, http.statusCode == 429 { rest(http); return nil }
        return data
    }

    /// The photo that leads the Wikipedia article of each place, by place id: free, with its author and licence. Asked for all at once.
    /// An article counts only when it stands where the place does.
    static func leads(_ places: [Candidate]) async -> [String: CommonsImage] {
        guard !places.isEmpty else { return [:] }
        var files: [String: String] = [:]
        for host in Set([wiki, "en"]).sorted(by: { a, _ in a != "en" }) {
            let left = places.filter { files[$0.id] == nil && !$0.name.contains("|") }
            guard !left.isEmpty else { break }
            let names = Array(Set(left.map(\.name))).prefix(50)
            guard let q = await ask("\(host).wikipedia.org", ["titles": names.joined(separator: "|"), "redirects": "1", "prop": "pageimages|coordinates", "piprop": "name", "pilicense": "free", "pilimit": "50", "colimit": "50"], as: Pages.self)?.query else { continue }
            var way: [String: String] = [:]
            for s in (q.normalized ?? []) + (q.redirects ?? []) { way[s.from] = s.to }
            for p in left {
                var title = p.name
                for _ in 0..<3 { if let next = way[title] { title = next } }
                if let page = q.pages?.first(where: { $0.title == title }), let file = page.pageimage, stands(page, p) { files[p.id] = file }
            }
        }
        return await credited(files)
    }
    /// One place: its article by name, else the one that stands beside it and carries its name, else a photo of it on Commons.
    static func lead(_ place: Candidate) async -> CommonsImage? {
        if let p = await leads([place])[place.id] { return p }
        for host in Set([wiki, "en"]).sorted(by: { a, _ in a != "en" }) {
            let near = await ask("\(host).wikipedia.org", ["generator": "geosearch", "ggscoord": "\(place.latitude)|\(place.longitude)", "ggsradius": "5000", "ggslimit": "50", "prop": "pageimages|coordinates",
                                                          "piprop": "name", "pilicense": "free", "pilimit": "50", "colimit": "50"], as: Pages.self)?.query?.pages ?? []
            if let page = near.first(where: { $0.pageimage != nil && PlaceSearch.fit(place.name, $0.title) == 3 }) ?? near.first(where: { $0.pageimage != nil && PlaceSearch.fit(place.name, $0.title.bare) >= 2 }),
               let p = await credited([place.id: page.pageimage!])[place.id] { return p }
        }
        guard Kind.outdoors.contains(place.kind) || place.kind == .historicSite || place.kind == .place else { return nil }
        guard let data = await data(commonsURL(place.name, lat: place.latitude, lon: place.longitude, radius: 5_000)), let images = try? parseCommons(data) else { return nil }
        return choices(images, place: place.name).first { $0.free }
    }
    /// Within thirty kilometres: a lake or a park is large, and each map marks its own middle.
    private static func stands(_ page: Page, _ place: Candidate) -> Bool {
        page.coordinates?.first.map { CLLocation(latitude: $0.lat, longitude: $0.lon).distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude)) < 30_000 } ?? false
    }
    /// Whether a file's name promises a view of the place, and not the board at its gate or the houses beside it.
    static func shows(_ file: String) -> Bool {
        let words = file.lowercased().split { !$0.isLetter }
        return !words.contains { w in (w.hasSuffix("sign") || w.hasSuffix("signs")) && !w.hasPrefix("design") || ["plaque", "townhomes", "townhouses", "apartments", "parking", "restrooms", "toilets", "building", "headquarters", "map", "interior"].contains(String(w)) }
    }
    /// Who took each and under which licence; one that is not free for us, or is no photograph, is left out.
    private static func credited(_ files: [String: String]) async -> [String: CommonsImage] {
        guard !files.isEmpty else { return [:] }
        let names = Array(Set(files.values)).prefix(50)
        guard let data = await data("commons.wikimedia.org", ["titles": names.map { "File:" + $0 }.joined(separator: "|"), "prop": "imageinfo", "iiprop": "url|size|mime|extmetadata", "iiextmetadatafilter": "Artist|LicenseShortName"]),
              let images = try? parseCommons(data) else { return [:] }
        let plain = { (s: String) in s.replacingOccurrences(of: "_", with: " ") }
        return files.compactMapValues { f in
            images.first { plain($0.file) == plain(f) }.flatMap { i in
                let name = i.title.lowercased()
                return i.free && i.mime == "image/jpeg" && max(i.width, i.height) >= 1_000 && !["map", "logo", "coat of arms", "flag", "locator", "diagram"].contains(where: name.contains) ? i : nil
            }
        }
    }
}

// MARK: What it is

extension Kind {
    /// From Apple's category, and where that says little, from the name.
    init(_ category: MKPointOfInterestCategory?, name: String) {
        let named = Kind(named: name)
        var other = Kind.place
        if #available(iOS 27, *), category == .scenicView { other = .view }
        self = switch category {
        case .some(.beach), .some(.surfing): .beach
        case .some(.cafe): .cafe
        case .some(.bakery): .bakery
        case .some(.hiking): .trail
        case .some(.nationalPark), .some(.nationalMonument): .nationalPark
        case .some(.park): named ?? .park
        case .some(.castle), .some(.fortress), .some(.museum): .historicSite
        case .some(.swimming): .swim
        default: named ?? other
        }
    }

    /// What a place's name says it is, in the languages Apple's maps answer in most. A star: the word ends so ("Bodensee").
    /// English, German and most others say it last ("Mission Peak Trail"), Spanish or French first ("Lago di Como").
    private static let last: [(Kind, [String])] = folded([
        (.nationalPark, "nationalpark 国立公園 国家公园 國家公園 국립공원"),
        (.peak, "mount mountain mountains peak peaks summit hill hills butte dome ridge pass *berg *spitze *horn *gipfel *kogel fjellet *tind *berget dagi tepesi *山 *岳 *峰 *산 *봉"),
        (.lake, "lake lakes reservoir pond lagoon loch lough *see *sjon *jarvi golu *湖 *池 *호 *호수"), (.waterfall, "fall falls waterfall waterfalls cascade cascades *wasserfall *wasserfalle *fossen selalesi *滝 *瀑布 *폭포"),
        (.beach, "beach beaches *strand *ビーチ *海水浴場 *海岸 *沙滩 *海滩 *해변 *해수욕장 plaji"), (.river, "river creek *fluss *bach *川 *河 *江 *강"), (.canyon, "canyon gorge gulch *schlucht *klamm *峡谷 *渓谷 *계곡"),
        (.island, "island islands isle *insel adasi *島 *岛 *섬 *도"), (.cave, "cave caves cavern caverns *hohle *洞 *동굴"), (.lighthouse, "lighthouse *leuchtturm *灯台 *灯塔 *등대"),
        (.trail, "trail trailhead path loop walk *wanderweg *weg"), (.view, "overlook lookout viewpoint view vista *aussichtspunkt *aussicht *展望台 *观景台 *전망대"),
        (.garden, "garden gardens *garten *庭園 *花园 *정원"), (.park, "park preserve parklands *公園 *公园 *공원"), (.bridge, "bridge *brucke koprusu *橋 *桥 *대교"), (.pier, "pier wharf boardwalk"),
        (.hotSpring, "*温泉 *온천 onsen"), (.volcano, "volcano *vulkan *火山 *화산"), (.cape, "cape point headlands head *岬"), (.wetland, "marsh slough wetlands swamp *moor"),
        (.historicSite, "castle fort fortress mission ruins temple monument cathedral abbey palace *schloss *burg *城 *寺 *神社 *성 *궁 kalesi"), (.cafe, "coffee cafe kaffee *咖啡 *カフェ *카페"), (.bakery, "bakery *backerei *ベーカリー"),
    ])
    private static let first: [(Kind, [String])] = folded([
        (.lighthouse, "faro phare farol маяк latarnia"), (.waterfall, "cascada cascata cachoeira cascade chute chutes salto водопад wodospad"), (.beach, "playa praia plage spiaggia cala пляж plaza"),
        (.lake, "lago laguna lagoa lac озеро jezioro jezero etang"), (.island, "isla ilha ile isola остров wyspa"), (.cave, "cueva gruta grotte grotta пещера jaskinia"), (.canyon, "canon gorges gola barranco"),
        (.view, "mirador miradouro belvedere"), (.volcano, "volcan vulcano вулкан"), (.hotSpring, "termas terme thermes"), (.garden, "jardin jardim giardino giardini"), (.park, "parque parc parco парк"),
        (.bridge, "puente pont ponte мост most"), (.historicSite, "castillo castelo chateau castello замок zamek templo tempio"), (.trail, "sendero sentier sentiero trilho trilha"), (.cape, "cabo cap capo мыс"),
        (.peak, "monte cerro pico mont pic montana sierra serra aiguille гора пик gora szczyt"), (.river, "rio riviere fiume река rzeka"),
    ])
    /// As names are compared: without accents.
    private static func folded(_ list: [(Kind, String)]) -> [(Kind, [String])] {
        list.map { k, all in (k, all.split(separator: " ").map { ($0.hasPrefix("*") ? "*" : "") + PlaceSearch.words(String($0)).joined() }) }
    }
    /// Words that are a kind and no name.
    static let alone: Set<String> = Set((last + first).flatMap { $0.1.map { $0.replacingOccurrences(of: "*", with: "") } } + ["hiking", "beach", "nature", "scenic", "panorama"])

    init?(named name: String) {
        let w = PlaceSearch.words(name), all = w.joined(separator: " ")
        if ["national park", "parque nacional", "parc national", "parco nazionale", "national monument", "national seashore", "national recreation area", "park narodowy", "национальныи парк"].contains(where: all.contains) { self = .nationalPark; return }
        if ["hot spring", "aguas termales"].contains(where: all.contains) { self = .hotSpring; return }
        if ["scenic view", "vista point"].contains(where: all.contains) { self = .view; return }
        func of(_ word: String, _ list: [(Kind, [String])]) -> Kind? { list.first { $0.1.contains { $0.hasPrefix("*") ? word.hasSuffix($0.dropFirst()) : word == $0 } }?.0 }
        // "Half Dome Village" is a village, "Beach Street" a street.
        if w.count > 1, let end = w.last, Self.built.contains(end) { return nil }
        if let k = w.reversed().lazy.compactMap({ of($0, Self.last) }).first ?? w.lazy.compactMap({ of($0, Self.first) }).first { self = k } else { return nil }
    }
    private static let built: Set<String> = ["village", "town", "city", "street", "road", "drive", "avenue", "boulevard", "lane", "plaza", "square", "center", "centre", "mall", "market", "estates", "heights", "valley", "crossing", "neighborhood", "district"]

    /// Its sign in a list.
    var icon: String {
        switch self {
        case .peak, .volcano, .canyon, .arch, .cave: "mountain.2"
        case .view, .cape: "binoculars"
        case .waterfall: "water.waves.and.arrow.down"
        case .hotSpring, .geyser, .spring: "drop"
        case .swim, .lake, .river, .wetland: "water.waves"
        case .beach: "beach.umbrella"
        case .trail: "figure.hiking"
        case .park, .nationalPark, .natureReserve, .garden: "tree"
        case .island: "sailboat"
        case .lighthouse: "light.beacon.max"
        case .pier: "ferry"
        case .bridge: "road.lanes"
        case .historicSite: "building.columns"
        case .cafe: "cup.and.saucer"
        case .bakery, .thrift, .records, .gear: "storefront"
        case .place: "mappin"
        }
    }
}
