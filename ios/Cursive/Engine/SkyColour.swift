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

    /// Clear-sky keys: sun elevation in degrees, zenith and horizon in sRGB 0…1.
    static let keys: [(elevation: Double, zenith: SIMD3<Double>, horizon: SIMD3<Double>)] = [
        (-18, [0.035, 0.055, 0.13], [0.06, 0.09, 0.18]),   // night navy
        (-12, [0.06, 0.10, 0.24], [0.14, 0.17, 0.38]),     // deep blue twilight
        (-6, [0.12, 0.15, 0.36], [0.66, 0.42, 0.56]),      // blue hour above, dusky pink at the horizon
        (-3, [0.22, 0.22, 0.48], [0.90, 0.50, 0.50]),      // indigo above, rose at the horizon
        (0, [0.34, 0.40, 0.66], [0.98, 0.56, 0.30]),       // sunrise or sunset: orange horizon
        (3, [0.50, 0.63, 0.86], [1.00, 0.68, 0.38]),       // gold horizon, pale blue above
        (6, [0.45, 0.64, 0.90], [0.99, 0.78, 0.52]),       // peach horizon
        (10, [0.36, 0.59, 0.90], [0.76, 0.85, 0.94]),      // day
        (30, [0.26, 0.51, 0.88], [0.66, 0.80, 0.94]),
        (60, [0.22, 0.47, 0.86], [0.62, 0.78, 0.94]),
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
        let greyL = 0.5 + 0.35 * smooth((e + 6) / 16)
        func overcast(_ c: SIMD3<Double>, chromaKeep: Double) -> SIMD3<Double> {
            [c.x + (greyL - c.x) * 0.7 * cover, c.y * chromaKeep, c.z * chromaKeep]
        }
        z = overcast(z, chromaKeep: 1 - 0.75 * cover)
        h = overcast(h, chromaKeep: (1 - 0.75 * cover) * (1 + 0.6 * broken))
        // Rain: darker and greyer.
        for i in [0, 1] {
            var c = i == 0 ? z : h
            c.x *= 1 - 0.3 * rain; c.y *= 1 - 0.6 * rain; c.z *= 1 - 0.6 * rain
            if i == 0 { z = c } else { h = c }
        }
        return Sky(zenith: OKLab.to(z), horizon: OKLab.to(h))
    }

    /// The sun-path panel's colour: the horizon toward the sun while it is within 6° of the horizon (warm, orange to
    /// pink, as clear as the horizon is), the zenith above 10° and below -10°, eased between.
    static func band(_ s: Sky, elevation e: Double) -> SIMD3<Double> { OKLab.mix(s.horizon, s.zenith, smooth((abs(e) - 6) / 4)) }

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

    private static func unit(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func smooth(_ t: Double) -> Double { let t = unit(t); return t * t * (3 - 2 * t) }
}
