import CoreGraphics
import CoreLocation
import XCTest
@testable import Cursive

final class AskTests: XCTestCase {
    func testTemplateReadsTheHeadlineSentence() {
        let w = Wish.template("I want a peak so I can post on my Insta, I want to be above the clouds.")
        XCTAssertEqual(w.want, .peak); XCTAssertEqual(w.mood, .aboveClouds); XCTAssertEqual(w.kinds, [.peak, .volcano]); XCTAssertNil(w.followUp)
        XCTAssertEqual(w.reach(), 45_000, "an hour of driving by default for peaks")
    }

    func testTemplateFields() {
        var w = Wish.template("Easy swimming hole within 40 min, tomorrow, with two friends")
        XCTAssertEqual(w.want, .water); XCTAssertEqual(w.effort, .easy); XCTAssertEqual(w.driveMinutes, 40)
        XCTAssertEqual(w.when, .tomorrow); XCTAssertEqual(w.people, 3)
        w = Wish.template("a 3 mile run somewhere pretty")
        XCTAssertEqual(w.want, .run); XCTAssertEqual(w.miles!, 3, accuracy: 0.001)
        w = Wish.template("10k run this weekend")
        XCTAssertEqual(w.miles!, 6.214, accuracy: 0.01); XCTAssertEqual(w.when, .weekend)
        w = Wish.template("Hidden beach")
        XCTAssertEqual(w.want, .beach); XCTAssertEqual(w.mood, .quiet)
        w = Wish.template("Somewhere nobody goes")
        XCTAssertEqual(w.want, .anything); XCTAssertEqual(w.mood, .quiet)
        w = Wish.template("hot springs about 2 hours away, me and my girlfriend")
        XCTAssertEqual(w.want, .hotSpring); XCTAssertEqual(w.driveMinutes, 120); XCTAssertEqual(w.people, 2)
    }

    func testOneQuestionBack() {
        var w = Wish.template("A peak with a view")
        XCTAssertEqual(w.followUp?.text, "Sunrise or sunset?")
        w.answer("Sunset")
        XCTAssertEqual(w.mood, .sunset); XCTAssertNil(w.followUp)
        XCTAssertNil(Wish.template("A peak for sunset").followUp)
    }

    func testOSMParsing() throws {
        let json = """
        {"elements":[
         {"type":"node","id":1,"lat":37.9235,"lon":-121.9142,"tags":{"natural":"peak","name":"Mount Diablo","ele":"1173","wikipedia":"en:Mount Diablo"}},
         {"type":"node","id":2,"lat":37.88,"lon":-122.58,"tags":{"natural":"peak","name":"Little Peak","ele":"2,500 ft"}},
         {"type":"way","id":3,"center":{"lat":37.80,"lon":-122.47},"tags":{"natural":"beach","name":"Quiet Cove"}},
         {"type":"node","id":4,"lat":37.7,"lon":-122.4,"tags":{"natural":"peak"}},
         {"type":"node","id":5,"lat":37.7,"lon":-122.4,"tags":{"amenity":"bench","name":"A bench"}}
        ]}
        """
        let here = CLLocation(latitude: 37.7749, longitude: -122.4194)
        let c = try OSM.parse(Data(json.utf8), from: here)
        XCTAssertEqual(c.map(\.name), ["Mount Diablo", "Little Peak", "Quiet Cove"])
        XCTAssertEqual(c[0].ele, 1173); XCTAssertTrue(c[0].famous); XCTAssertTrue(c[0].osm); XCTAssertEqual(c[0].id, "osm:node/1")
        XCTAssertEqual(c[1].ele!, 762, accuracy: 0.1); XCTAssertFalse(c[1].famous)
        XCTAssertEqual(c[2].kind, .beach); XCTAssertEqual(c[2].latitude, 37.80)
        XCTAssertEqual(c[0].metres, 48_600, accuracy: 1_500)
        XCTAssertTrue(OSM.query(lat: 37.75, lon: -122.4, radius: 25_000).contains(#"node["natural"="peak"]["name"](around:25000,37.75,-122.4);"#) && OSM.query(lat: 0, lon: 0, radius: 1).hasSuffix("out center tags qt 400;"))
        // Famous, crowded places rank lower than an unknown one like them.
        XCTAssertGreaterThan(Hidden.score(Candidate(id: "a", name: "a", kind: .peak, metres: 9_000, latitude: 0, longitude: 0, ele: 800), radius: 50_000),
                             Hidden.score(Candidate(id: "b", name: "b", kind: .peak, metres: 9_000, latitude: 0, longitude: 0, ele: 800, famous: true), radius: 50_000))
    }

    func testMapKitAndOSMCopiesMerge() {
        let maps = Candidate(id: "I123", name: "Twin Peaks", kind: .view, metres: 500, latitude: 37.7544, longitude: -122.4477, lookAround: true)
        let osm = Candidate(id: "osm:node/9", name: "Twin Peaks", kind: .peak, metres: 520, latitude: 37.7546, longitude: -122.4475, ele: 282, osm: true)
        let merged = Hidden.unique([osm, maps])
        XCTAssertEqual(merged.count, 1); XCTAssertEqual(merged[0].id, "I123"); XCTAssertEqual(merged[0].ele, 282); XCTAssertTrue(merged[0].osm)
    }

    // MARK: Above the clouds, with fixed weather

    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func hour(_ h: Int, low: Double, mid: Double, high: Double, rain: Double = 0, wind: Double = 3, day: Bool = true) -> SkyHour {
        SkyHour(date: t0 + Double(h) * 3600, low: low, mid: mid, high: high, rain: rain, wind: wind, daylight: day)
    }

    func testAboveCloudsGood() {
        let hours = [hour(0, low: 0.2, mid: 0.1, high: 0.1), hour(30, low: 0.95, mid: 0.05, high: 0.1), hour(31, low: 0.7, mid: 0.2, high: 0.3)]
        let call = Sky.aboveClouds(hours, relief: 1_100)
        XCTAssertEqual(call.chance, .good); XCTAssertEqual(call.hour, t0 + 30 * 3600)
        XCTAssertTrue(call.reason.contains("Low cloud 95%")); XCTAssertTrue(call.reason.contains("not a promise"))
    }

    func testAboveCloudsFairWhenTheLayerIsThinOrTheTopIsLow() {
        XCTAssertEqual(Sky.aboveClouds([hour(5, low: 0.65, mid: 0.25, high: 0.3)], relief: 1_100).chance, .fair)
        XCTAssertEqual(Sky.aboveClouds([hour(5, low: 0.95, mid: 0.0, high: 0.0)], relief: 400).chance, .fair)
    }

    func testAboveCloudsPoor() {
        let night = Sky.aboveClouds([hour(2, low: 0.95, mid: 0, high: 0, day: false)], relief: 1_100)
        XCTAssertEqual(night.chance, .poor); XCTAssertNil(night.hour)
        XCTAssertEqual(Sky.aboveClouds([hour(2, low: 0.95, mid: 0.8, high: 0)], relief: 1_100).chance, .poor, "cloud above too")
        XCTAssertEqual(Sky.aboveClouds([hour(2, low: 0.95, mid: 0, high: 0, rain: 0.6)], relief: 1_100).chance, .poor, "rain")
        let low = Sky.aboveClouds([hour(2, low: 0.95, mid: 0, high: 0)], relief: 120)
        XCTAssertEqual(low.chance, .poor); XCTAssertTrue(low.reason.contains(Sky.height(120)))
        XCTAssertEqual(Sky.height(1000, locale: Locale(identifier: "en_US")), "3,281 ft"); XCTAssertEqual(Sky.height(1000, locale: Locale(identifier: "en_GB")), "1,000 m")
        XCTAssertTrue(Sky.aboveClouds([hour(2, low: 0.95, mid: 0, high: 0, wind: 14)], relief: 900).reason.contains("Windy at the top"))
    }

    func testFixedSkyProvider() async throws {
        let sky: SkySource = FixedSky(list: [hour(1, low: 0.9, mid: 0.1, high: 0.1)])
        let hours = try await sky.hours(at: .init(latitude: 37, longitude: -122))
        XCTAssertEqual(Sky.aboveClouds(hours, relief: 600).chance, .good)
    }

    /// Every peak asked about keeps its own forecast for its row, and one whose forecast did not come leaves the others theirs.
    @MainActor func testEveryPeakKeepsItsOwnForecast() async {
        struct Skies: SkySource {
            var list: [Double: [SkyHour]]
            func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] {
                guard let hours = list[place.latitude] else { throw URLError(.timedOut) }
                return hours
            }
        }
        func gem(_ id: String, _ lat: Double, ele: Double? = 1_100) -> Gem {
            Gem(candidate: Candidate(id: id, name: id, kind: .peak, metres: 9_000, latitude: lat, longitude: -122, ele: ele))
        }
        // Nine in the morning there: at five nothing could be seen.
        let above = [hour(9, low: 0.95, mid: 0.05, high: 0.1)], cloudy = [hour(9, low: 0.95, mid: 0.9, high: 0.9)]
        let here = CLLocation(coordinate: .init(latitude: 37, longitude: -122), altitude: 10, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: t0)
        var a = Answer(wish: Wish.template("a peak above the clouds"), byModel: false, pick: gem("first", 1))
        a.others = [gem("silent", 2), gem("cloudy", 3), gem("second", 4), gem("no height", 5, ele: nil)]
        await Asker.sky(&a, here: here, source: Skies(list: [1: above, 3: cloudy, 4: above, 5: above]))
        XCTAssertEqual(a.sky?.chance, .good)
        XCTAssertEqual(a.skies.mapValues(\.chance), ["first": .good, "cloudy": .poor, "second": .good])
        XCTAssertNotNil(a.skies["second"]?.chance.fog); XCTAssertNil(a.skies["cloudy"]?.chance.fog, "a poor sky is not praised in its row")
        // No other wish asks for these forecasts.
        var b = Answer(wish: Wish.template("a quiet beach"), byModel: false, pick: gem("first", 1))
        await Asker.sky(&b, here: here, source: Skies(list: [1: above])); XCTAssertTrue(b.skies.isEmpty)
    }

    // MARK: Photos

    func testCommonsChoice() throws {
        func page(_ title: String, _ w: Int, _ h: Int, mime: String = "image/jpeg", cats: [String] = []) -> String {
            """
            {"title":"\(title)","categories":[\(cats.map { #"{"title":"\#($0)"}"# }.joined(separator: ","))],
             "imageinfo":[{"url":"https://upload.example/\(w)x\(h).jpg","thumburl":"https://upload.example/thumb.jpg","descriptionurl":"https://commons.example/\(w)",
             "width":\(w),"height":\(h),"mime":"\(mime)","extmetadata":{"Artist":{"value":"<a href=\\"x\\">Jane Doe</a>"},"LicenseShortName":{"value":"CC BY-SA 4.0"}}}]}
            """
        }
        let json = #"{"query":{"pages":["# + [
            page("File:Big plain.jpg", 6000, 4000),
            page("File:Featured summit.jpg", 3000, 2000, cats: ["Category:Featured pictures on Wikimedia Commons"]),
            page("File:Quality view.jpg", 2400, 1600, cats: ["Category:Quality images"]),
            page("File:Small.jpg", 1200, 800),
            page("File:Trail map.jpg", 4000, 3000),
            page("File:Logo.svg", 4000, 3000, mime: "image/svg+xml"),
            page("File:Long panorama strip.jpg", 9000, 1500),
        ].joined(separator: ",") + "]}}"
        let images = try Photos.parseCommons(Data(json.utf8))
        XCTAssertEqual(images.count, 7)
        XCTAssertEqual(images[1].author, "Jane Doe"); XCTAssertEqual(images[1].licence, "CC BY-SA 4.0")
        XCTAssertEqual(images[1].credit, "Photo: Jane Doe, CC BY-SA 4.0, Wikimedia Commons")
        XCTAssertEqual(Photos.rank(images).map(\.title), ["File:Featured summit.jpg", "File:Quality view.jpg", "File:Big plain.jpg"])
    }

    func image(_ w: Int, _ h: Int, _ colour: (Int, Int) -> (UInt8, UInt8, UInt8)) -> CGImage {
        var bytes = [UInt8](); bytes.reserveCapacity(w * h * 4)
        for y in 0..<h { for x in 0..<w { let c = colour(x, y); bytes += [c.0, c.1, c.2, 255] } }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    func testSharpBeatsBlurred() {
        let sharp = image(128, 128) { x, y in (x / 8 + y / 8) % 2 == 0 ? (255, 255, 255) : (0, 0, 0) }
        let soft = image(128, 128) { x, _ in let v = UInt8(127 + 120 * sin(Double(x) / 20)); return (v, v, v) }
        let a = Photos.pixels(sharp, side: 128), b = Photos.pixels(soft, side: 128)
        XCTAssertGreaterThan(Photos.sharpness(grey: a.grey, width: a.width, height: a.height), 50 * Photos.sharpness(grey: b.grey, width: b.width, height: b.height))
    }

    func testPaletteFindsTheMainColours() {
        // Sky blue top half, moss green third, clay bottom.
        let picture = image(60, 60) { _, y in y < 30 ? (120, 170, 220) : y < 50 ? (70, 110, 50) : (190, 110, 70) }
        let p = Photos.palette(Photos.pixels(picture, side: 60).rgb)
        XCTAssertEqual(p.count, 3)
        XCTAssertEqual(Photos.hex(p[0]), "#78aadc"); XCTAssertEqual(Photos.hex(p[1]), "#466e32"); XCTAssertEqual(Photos.hex(p[2]), "#be6e46")
        let flat = Photos.palette(Photos.pixels(image(20, 20) { _, _ in (10, 10, 10) }, side: 20).rgb)
        XCTAssertEqual(flat.count, 1)
    }

    func testPhotoChoicesSkipPeopleAnimalsAndStreets() {
        func img(_ t: String) -> CommonsImage {
            CommonsImage(title: t, url: URL(string: "https://x/\(abs(t.hashValue))")!, thumb: nil, page: nil, width: 4000, height: 3000,
                         mime: "image/jpeg", author: "A", licence: "CC BY-SA 4.0")
        }
        for t in ["File:Women's March Pacifica (32326337793).jpg", "File:Killdeer at Rodeo Beach.jpg", "File:Oysters.jpg",
                  "File:SS Grand Canyon State at Alameda, December 2018.JPG", "File:USA-Alameda-2015 San Antonio Avenue-1.jpg",
                  "File:Pacific poison oak (Toxicodendron diversilobum).jpg", "File:Brown pelican in flight at Rodeo Beach.jpg",
                  "File:Laika ac China Beach (6419558385).jpg", "File:Carlos at Fort Funston (25294885996).jpg"] {
            XCTAssertTrue(Photos.offSubject(t), t)
        }
        XCTAssertFalse(Photos.offSubject("File:Sunset (Ocean Beach).jpg"))
        XCTAssertFalse(Photos.offSubject("File:Sunset at Ocean Beach.jpg"))
        XCTAssertFalse(Photos.offSubject("File:Northern California Coast as seen from Muir Beach Overlook.jpg"))
        XCTAssertTrue(Photos.choices([img("File:Pacific Manor, Pacifica, CA.jpg")], place: "Pacifica Esplanade").isEmpty, "one shared word is not the place")
        let rodeo = [img("File:Killdeer at Rodeo Beach.jpg"), img("File:Rodeo Beach, Marin Headlands.jpg"), img("File:Marin Headlands (50849).jpg")]
        XCTAssertEqual(Photos.choices(rodeo, place: "Rodeo Beach").map(\.title), ["File:Rodeo Beach, Marin Headlands.jpg"], "a file naming the place wins")
        let none = [img("File:Oysters.jpg"), img("File:Pacific Manor, Pacifica, CA.jpg"), img("File:Northern California Coast.jpg")]
        XCTAssertTrue(Photos.choices(none, place: "Thornton State Beach").isEmpty, "scenery from somewhere else is not this place")
        var filed = img("File:Northern California Coast.jpg"); filed.categories = ["Thornton State Beach", "Daly City, California"]
        XCTAssertEqual(Photos.choices([filed], place: "Thornton State Beach").count, 1, "its category names the place")
    }

    /// Measured on real photos (2026-12-20, 256 px thumbnails): the rejected hazy aerial of a town under East Peak was contrast 0.19,
    /// colour 0.17, top 0.66; seven good views had contrast 0.15 to 0.27, colour 0.19 to 0.84 and top 0.06 to 0.35.
    /// Here: synthetic pictures with the same traits.
    func testPhotoLooksRejectFlatBusyAndGrey() {
        func picture(_ f: (Int, Int) -> SIMD3<Double>) -> (rgb: [SIMD3<Double>], grey: [Double], width: Int, height: Int) {
            var rgb: [SIMD3<Double>] = [], grey: [Double] = []
            for y in 0..<90 { for x in 0..<120 { let c = f(x, y); rgb.append(c); grey.append(0.299 * c.x + 0.587 * c.y + 0.114 * c.z) } }
            return (rgb, grey, 120, 90)
        }
        var seed: UInt64 = 7
        func noise() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        // Clear sky over a rocky green slope: calm, colourful top; busy bottom.
        let scene = picture { _, y in y < 35 ? SIMD3(0.35, 0.55, 0.9) * (0.9 + Double(y) / 350) : SIMD3(0.2, 0.45, 0.15) * (0.2 + 1.6 * noise()) }
        XCTAssertTrue(Photos.passes(Photos.looks(scene)), "\(Photos.looks(scene))")
        // A town seen from above: busy everywhere, so the top is not calm.
        let town = picture { _, _ in SIMD3(0.5, 0.45, 0.35) * (0.4 + noise()) }
        XCTAssertFalse(Photos.passes(Photos.looks(town)), "\(Photos.looks(town))")
        // Fog: flat and grey.
        let fog = picture { _, y in SIMD3(repeating: 0.75 + Double(y) / 1000) }
        XCTAssertFalse(Photos.passes(Photos.looks(fog)), "\(Photos.looks(fog))")
    }

    func testCuratedHeroMatchesByNameAndPlace() {
        XCTAssertEqual(Curated.hero(name: "East Peak", lat: 37.9290, lon: -122.5770)?.file, "File:Gardner Lookout plaque, wide view (cropped).jpg")
        XCTAssertNil(Curated.hero(name: "East Peak", lat: 36.5, lon: -118.3), "same name, other mountain")
        XCTAssertNil(Curated.hero(name: "Mission Peak", lat: 37.9290, lon: -122.5770), "right name, wrong place")
        XCTAssertEqual(Curated.heroes.count, Set(Curated.heroes.map(\.file)).count, "one file per place")
    }

    func testOpenMeteoParse() throws {
        let json = #"{"hourly":{"time":[1766300400,1766304000],"cloud_cover_low":[92,null],"cloud_cover_mid":[4,10],"cloud_cover_high":[0,50],"precipitation_probability":[0,30],"wind_speed_10m":[3.5,8.1],"is_day":[1,0]}}"#
        let hours = try OpenMeteoSky.parse(Data(json.utf8))
        XCTAssertEqual(hours.count, 2)
        XCTAssertEqual(hours[0].low, 0.92, accuracy: 1e-9); XCTAssertEqual(hours[1].low, 0); XCTAssertEqual(hours[1].rain, 0.3, accuracy: 1e-9)
        XCTAssertTrue(hours[0].daylight); XCTAssertFalse(hours[1].daylight)
        XCTAssertEqual(hours[0].date, Date(timeIntervalSince1970: 1766300400))
    }

    /// Open-Meteo's sky brings the danger with it, from the same answer: ice rain, a gust, a feels-like temperature.
    func testOpenMeteoSkyKnowsTheDanger() throws {
        func danger(_ temp: String = "10", feels: String = "10", gust: String = "5", code: String = "3") throws -> Trail.Cause? {
            let json = """
            {"hourly":{"time":[1766300400],"cloud_cover_low":[5],"cloud_cover_mid":[5],"cloud_cover_high":[5],"precipitation_probability":[0],"wind_speed_10m":[3],"is_day":[1],
            "temperature_2m":[\(temp)],"apparent_temperature":[\(feels)],"wind_gusts_10m":[\(gust)],"weather_code":[\(code)]}}
            """
            return try OpenMeteoSky.parse(Data(json.utf8), now: Date(timeIntervalSince1970: 1_766_300_400))[0].danger
        }
        XCTAssertNil(try danger()); XCTAssertEqual(try danger(code: "95"), .storm); XCTAssertEqual(try danger(code: "66"), .ice)
        XCTAssertEqual(try danger(gust: "23"), .violentWind); XCTAssertEqual(try danger("40", feels: "42"), .extremeHeat); XCTAssertEqual(try danger("-15", feels: "-24"), .extremeCold)
        XCTAssertNil(try danger("null", feels: "null", gust: "null", code: "null"), "an unknown hour is not a danger")
    }

    /// The last two days come with it: they tell of ice on the ground and are not hours one could choose.
    func testOpenMeteoSkyKnowsTheGround() throws {
        let now = Date(timeIntervalSince1970: 1_766_300_400)
        func sky(rain: Double, temp: Double) throws -> [SkyHour] {
            func all(_ v: (Int) -> String) -> String { "[" + (0..<120).map(v).joined(separator: ",") + "]" }
            let json = """
            {"hourly":{"time":\(all { "\(1_766_300_400 + ($0 - 48) * 3_600)" }),"cloud_cover_low":\(all { _ in "5" }),"cloud_cover_mid":\(all { _ in "5" }),"cloud_cover_high":\(all { _ in "5" }),
            "precipitation_probability":\(all { _ in "0" }),"wind_speed_10m":\(all { _ in "3" }),"is_day":\(all { _ in "1" }),"temperature_2m":\(all { _ in "\(temp)" }),"rain":\(all { $0 < 48 ? "\(rain)" : "0" })}}
            """
            return try OpenMeteoSky.parse(Data(json.utf8), past: 48, now: now)
        }
        let icy = try sky(rain: 0.2, temp: -2)
        XCTAssertEqual(icy.count, 72); XCTAssertEqual(icy[0].date, now); XCTAssertEqual(icy[20].danger, .icyGround); XCTAssertNil(icy[60].danger, "after two days nobody knows")
        XCTAssertNil(try sky(rain: 0.2, temp: 6)[20].danger); XCTAssertNil(try sky(rain: 0, temp: -2)[20].danger)
    }

    /// The Sky Dial colours each hour with the same rule the "above the clouds" answer uses.
    func testSkyDialChancePerHour() {
        let t = Date(timeIntervalSince1970: 1_766_300_400)
        func h(_ low: Double, _ mid: Double, _ high: Double, rain: Double = 0, day: Bool = true) -> SkyHour {
            SkyHour(date: t, low: low, mid: mid, high: high, rain: rain, wind: 3, daylight: day)
        }
        XCTAssertEqual(Sky.chance(h(0.9, 0.05, 0.1), relief: 700), .good)
        XCTAssertEqual(Sky.chance(h(0.9, 0.05, 0.1), relief: 400), .fair, "good needs 500 m of relief")
        XCTAssertEqual(Sky.chance(h(0.65, 0.25, 0.3), relief: 700), .fair)
        XCTAssertEqual(Sky.chance(h(0.9, 0.05, 0.1, day: false), relief: 700), .poor, "night")
        XCTAssertEqual(Sky.chance(h(0.9, 0.5, 0.1), relief: 700), .poor, "cloud above the top too")
        XCTAssertEqual(Sky.chance(h(0.9, 0.05, 0.1), relief: 200), .poor, "too low to clear the cloud")
        // The answer's best hour and the dial agree.
        let hours = [h(0.9, 0.05, 0.1)]
        XCTAssertEqual(Sky.aboveClouds(hours, relief: 700, now: t - 3600).chance, Sky.chance(hours[0], relief: 700))
        XCTAssertEqual(Sky.open(h(0.1, 0.1, 0.2)), .good)
        XCTAssertEqual(Sky.open(h(0.5, 0.2, 0.2)), .fair)
        XCTAssertEqual(Sky.open(h(0.9, 0.2, 0.2)), .poor)
        XCTAssertEqual(Sky.hour(near: t + 3600, in: hours)?.date, t)
        XCTAssertNil(Sky.hour(near: t + 3 * 3600, in: hours))
    }

    func testPickedHourIsNamed() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let gem = Gem(candidate: Candidate(id: "x", name: "East Peak", kind: .peak, metres: 0, latitude: 37.9293, longitude: -122.5776, ele: 784), shot: nil)
        let day = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 12))!
        let rise = Sun.rise(on: day, lat: 37.9293, lon: -122.5776, calendar: cal)!
        func name(_ t: Date) -> String { PlanMath.name(for: t, gem: gem, sky: nil, hours: [], lat: 37.9293, lon: -122.5776, calendar: cal) }
        XCTAssertEqual(name(rise), "Sunrise"); XCTAssertEqual(name(rise + 600), "Golden hour")
        // The time offered without a summit is the start of golden hour, some 40 minutes before the sunset: never "Sunset".
        let set = Sun.set(on: day, lat: 37.9293, lon: -122.5776, calendar: cal)!, golden = Sun.golden(on: day, lat: 37.9293, lon: -122.5776, calendar: cal).evening!.lowerBound
        XCTAssertGreaterThan(set.timeIntervalSince(golden), 35 * 60)
        XCTAssertEqual(name(set - 60), "Sunset"); XCTAssertEqual(name(golden), "Golden hour"); XCTAssertEqual(name(golden - 59), "Golden hour")
        // After it the way back is dark, whatever the hour is called.
        let late = PlanMath.make(place: gem, wish: Wish(), moment: set + 1_500, momentName: name(set + 1_500), legs: Legs(), sky: nil, hours: [])
        XCTAssertTrue(late.bring.contains("A headlamp"))
        XCTAssertEqual(PlanMath.name(for: day + 3600, gem: gem, sky: nil, hours: [], lat: 37.9293, lon: -122.5776, calendar: cal), "Afternoon")
    }

    func testTerrariumDecode() {
        XCTAssertEqual(Relief.decode(128, 0, 0), 0)
        XCTAssertEqual(Relief.decode(131, 16, 128), 784.5, "East Peak is about 784 m")
        XCTAssertEqual(Relief.decode(127, 255, 0), -1)
        let p = Relief.pixel(.init(latitude: 0, longitude: 0), zoom: 1)
        XCTAssertEqual(p.x, 256, accuracy: 1e-9); XCTAssertEqual(p.y, 256, accuracy: 1e-9)
        XCTAssertEqual(Relief.metresPerPixel(lat: 0, zoom: 0), 156_543.034, accuracy: 0.001)
    }

    func testCloudSeaHeight() {
        let good = Relief.cloudTop(chance: .good, low: 0.9, ground: 0, summit: 784)!
        let fair = Relief.cloudTop(chance: .fair, low: 0.7, ground: 0, summit: 784)!
        let poor = Relief.cloudTop(chance: .poor, low: 0.9, ground: 0, summit: 784)!
        XCTAssertLessThan(good, fair); XCTAssertLessThan(fair, 784); XCTAssertGreaterThan(poor, 784)
        XCTAssertNil(Relief.cloudTop(chance: .good, low: 0.1, ground: 0, summit: 784), "no low cloud, no sea")
    }

    func testLongNumbersAndHoursWithMinutes() {
    XCTAssertEqual(Request.workout("1,500 meter run")?.metres, 1_500); XCTAssertEqual(Request.workout("10,000 meter run")?.metres, 10_000)
    for s in ["1h 30m run", "1h30 run", "1 hour 30 min run"] { XCTAssertEqual(Request.workout(s)?.seconds, 5_400, s) }
    XCTAssertEqual(Request.workout("eighty minute run")?.seconds, 4_800); XCTAssertEqual(Request.workout("seventy five minute ride")?.seconds, 4_500)
    XCTAssertEqual(Request.workout("2 hours 10 km run")?.metres, 10_000)
    }
}

final class OSMRemarkTests: XCTestCase {
    func testABusyServerIsAFailureNotAnEmptyMap() {
        let busy = #"{"elements":[],"remark":"runtime error: Query timed out in \"query\" at line 1 after 26 seconds."}"#
        XCTAssertThrowsError(try OSM.parse(Data(busy.utf8), from: CLLocation(latitude: 0, longitude: 0)))
        XCTAssertEqual(try OSM.parse(Data(#"{"elements":[]}"#.utf8), from: CLLocation(latitude: 0, longitude: 0)).count, 0)
    }

    /// Words that name a kind of place never wait for the phone's language model.
    func testPlainWordsAreReadAtOnce() async {
        let from = ContinuousClock.now
        let (wish, byModel) = await Wish.read("a peak above the clouds")
        XCTAssertEqual(wish.want, .peak); XCTAssertEqual(wish.mood, .aboveClouds); XCTAssertFalse(byModel)
        XCTAssertLessThan(from.duration(to: .now), .milliseconds(100))
    }
}
