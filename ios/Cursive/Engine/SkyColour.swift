import Foundation

/// The colour of the real sky at a place and moment, from the sun's height and the forecast cloud: the zenith (straight
/// up) and the horizon toward the sun. Pure; no UI. Clear-sky colours are keyed to the sun's elevation and mixed in
/// OKLab, so every change is smooth (no step between minutes). Cloud pales the sky by cover, middle cloud most: from a
/// summit, fog below the ridge hides little of the sky above it (A11 prototype, daylight.js). Around
/// sunrise and sunset, broken middle or high cloud over little low cloud makes the horizon richer, the same idea as the
/// above-the-clouds score (low - mid - half high - rain); rain darkens and greys. Cloud keeps the hour's own hue, paler
/// and weaker, never a neutral grey: a foggy sunrise is a pale peach, not grey.
enum SkyColour {
    struct Sky: Equatable { var zenith: SIMD3<Double>; var horizon: SIMD3<Double> }

    /// Clear-sky keys: sun elevation in degrees, zenith and horizon in sRGB 0…1. The upper sky stays a muted slate blue
    /// through twilight (never violet: hue 250–320° keeps chroma under 0.08); the horizon carries the warmth.
    static let keys: [(elevation: Double, zenith: SIMD3<Double>, horizon: SIMD3<Double>)] = [
        (-18, rgb(10, 20, 38), rgb(16, 28, 48)),        // night navy
        (-12, rgb(20, 38, 66), rgb(46, 56, 78)),        // deep slate twilight
        (-6, rgb(46, 68, 98), rgb(168, 118, 112)),      // blue hour above, dusky rose at the horizon
        (-3, rgb(72, 96, 128), rgb(230, 144, 124)),     // slate above, rose at the horizon
        (0, rgb(98, 124, 156), rgb(250, 150, 72)),      // sunrise or sunset: orange horizon
        (3, rgb(118, 148, 180), rgb(255, 184, 90)),     // gold horizon, pale slate above
        (6, rgb(112, 158, 200), rgb(252, 212, 148)),    // peach horizon
        (10, rgb(88, 158, 212), rgb(240, 222, 196)),    // cream horizon, day blue above
        (30, rgb(58, 146, 210), rgb(176, 210, 232)),
        (60, rgb(50, 140, 208), rgb(158, 202, 232)),
    ]

    /// The sun-path panel's keys, from the approved A14 sheet (prototype daylight.js): navy night, slate dawn, rose,
    /// orange at the crossing, a pale cream step, then light blue deepening toward noon.
    static let panelKeys: [(elevation: Double, colour: SIMD3<Double>)] = [
        (-18, rgb(9, 23, 46)), (-10, rgb(19, 48, 91)), (-7, rgb(48, 91, 151)), (-5, rgb(124, 150, 183)),
        (-3.5, rgb(234, 144, 135)), (-0.8, rgb(255, 150, 67)), (2, rgb(255, 184, 78)), (5, rgb(255, 216, 141)),
        (9, rgb(247, 224, 193)), (13, rgb(172, 210, 234)), (19, rgb(105, 181, 227)), (31, rgb(52, 145, 210)),
    ]

    /// The sky at a place and moment. Cloud and rain are 0…1.
    static func at(lat: Double, lon: Double, date: Date, low: Double = 0, mid: Double = 0, high: Double = 0, rain: Double = 0) -> Sky {
        sky(elevation: Sun.altitude(at: date, lat: lat, lon: lon), low: low, mid: mid, high: high, rain: rain)
    }

    /// The sky for a sun elevation in degrees.
    static func sky(elevation e: Double, low: Double = 0, mid: Double = 0, high: Double = 0, rain: Double = 0) -> Sky {
        var z = OKLab.from(clear(e, \.zenith)), h = OKLab.from(clear(e, \.horizon))
        let low = unit(low), mid = unit(mid), high = unit(high), rain = unit(rain)
        // Overcast: the hue stays, chroma falls to a quarter and lightness settles toward a pale cloud.
        let cover = Self.cover(low: low, mid: mid, high: high)
        // Around the sun's crossing, broken (half-covering) middle and high cloud over little low cloud lights up.
        let near = max(0, 1 - abs(e) / 6)
        let broken = (4 * mid * (1 - mid) * 0.6 + 4 * high * (1 - high) * 0.4) * (1 - low) * near
        z = weather(z, elevation: e, cover: cover, rain: rain)
        h = weather(h, elevation: e, cover: cover, rain: rain, boost: 1 + 0.6 * broken)
        return Sky(zenith: OKLab.to(z), horizon: OKLab.to(h))
    }

    /// The sun-path panel's colour for a sun elevation: the A14 keys blended in sRGB (as the sheet's gradient is), then
    /// the same cloud and rain as the sky, so a cloudy hour is a paler, weaker version of its own colour.
    static func panel(elevation e: Double, low: Double = 0, mid: Double = 0, high: Double = 0, rain: Double = 0) -> SIMD3<Double> {
        var clear = panelKeys[panelKeys.count - 1].colour
        if e <= panelKeys[0].elevation { clear = panelKeys[0].colour }
        else if let i = panelKeys.firstIndex(where: { $0.elevation >= e }) {
            let a = panelKeys[i - 1], b = panelKeys[i]
            clear = a.colour + (b.colour - a.colour) * ((e - a.elevation) / (b.elevation - a.elevation))
        }
        return OKLab.to(weather(OKLab.from(clear), elevation: e, cover: cover(low: low, mid: mid, high: high), rain: unit(rain)))
    }

    /// Overcast keeps the hue: chroma falls to a quarter and lightness settles toward a pale cloud. Rain darkens and greys.
    private static func weather(_ c: SIMD3<Double>, elevation e: Double, cover: Double, rain: Double, boost: Double = 1) -> SIMD3<Double> {
        let greyL = 0.5 + 0.35 * smooth((e + 6) / 16), keep = (1 - 0.75 * cover) * boost
        return [(c.x + (greyL - c.x) * 0.7 * cover) * (1 - 0.3 * rain), c.y * keep * (1 - 0.6 * rain), c.z * keep * (1 - 0.6 * rain)]
    }

    /// How much of the sky a summit sees covered, 0…1.
    static func cover(low: Double, mid: Double, high: Double) -> Double { min(1, 0.16 * unit(low) + 0.74 * unit(mid) + 0.42 * unit(high)) }

    /// The kind of light: what a photo must show to stand for a moment.
    enum Light: String { case night, golden, day, overcast }
    static func light(elevation e: Double, cover: Double = 0) -> Light { e < -6 ? .night : cover > 0.7 ? .overcast : e < 8 ? .golden : .day }
    /// The light a photo shows, from its most common colours: dark is night, warm and coloured is golden, else day.
    static func light(of colours: [SIMD3<Double>]) -> Light? {
        guard !colours.isEmpty else { return nil }
        let top = Array(colours.prefix(3)), lab = top.map(OKLab.from).reduce(.zero, +) / Double(top.count)
        let c = (lab.y * lab.y + lab.z * lab.z).squareRoot(), h = (atan2(lab.z, lab.y) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        if lab.x < 0.38 { return .night }
        if c < 0.02, lab.x > 0.55 { return .overcast }
        return c > 0.09 && (h < 95 || h > 320) ? .golden : .day
    }

    /// OKLab lightness and chroma of an sRGB colour, and its hue in degrees (0…360).
    static func lch(_ c: SIMD3<Double>) -> (l: Double, c: Double, h: Double) {
        let lab = OKLab.from(c)
        let h = atan2(lab.z, lab.y) * 180 / .pi
        return (lab.x, (lab.y * lab.y + lab.z * lab.z).squareRoot(), h < 0 ? h + 360 : h)
    }

    /// The clear sky between keys, interpolated in OKLab with an eased step so the colour has no corners.
    private static func clear(_ e: Double, _ part: KeyPath<(elevation: Double, zenith: SIMD3<Double>, horizon: SIMD3<Double>), SIMD3<Double>>) -> SIMD3<Double> {
        guard e > keys[0].elevation else { return keys[0][keyPath: part] }
        for i in 1..<keys.count where e <= keys[i].elevation {
            let a = keys[i - 1], b = keys[i]
            let t = (e - a.elevation) / (b.elevation - a.elevation)
            return OKLab.mix(a[keyPath: part], b[keyPath: part], t)
        }
        return keys[keys.count - 1][keyPath: part]
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> SIMD3<Double> { [r, g, b] / 255 }
    private static func unit(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func smooth(_ t: Double) -> Double { let t = unit(t); return t * t * (3 - 2 * t) }

    /// The top's colours from zenith to horizon, mixed in OKLab. A blue zenith over a coral horizon passes through a
    /// grey mauve on the way (318° on Rodeo Beach at sunset). Any step with a hue from 275° to 345° loses its colour
    /// (same lightness, no chroma): turning it to slate blue still left a mauve between it and the next warm step,
    /// since any blend of a blue and a rose crosses purple; a grey between them does not.
    static func ramp(_ zenith: SIMD3<Double>, _ horizon: SIMD3<Double>, steps: Int = 16) -> [SIMD3<Double>] {
        let a = OKLab.from(zenith), b = OKLab.from(horizon)
        return (0...steps).map { i in
            var c = a + (b - a) * (Double(i) / Double(steps))
            let chroma = (c.y * c.y + c.z * c.z).squareRoot()
            var hue = atan2(c.z, c.y) * 180 / .pi
            if hue < 0 { hue += 360 }
            if chroma > 0, (275...345).contains(hue) { c.y = 0; c.z = 0 }
            return OKLab.to(c)
        }
    }
}
