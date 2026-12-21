import Foundation
import simd
import SwiftUI

/// One hour at one place, as every sky-screen direction draws it: where the sun is, the light it throws on the model,
/// the sky colour, the height of the cloud sea and the verdict. Pure: the same inputs always give the same moment.
struct SkyMoment: Equatable {
    var date: Date
    /// Sun height and compass bearing, degrees.
    var sunAltitude: Double
    var sunAzimuth: Double
    /// The direction light travels, in model space: x east, y up, z south.
    var light: SIMD3<Float>
    /// 0 at night to 1 in full sun.
    var lightStrength: Float
    /// Warm near the horizon, white by day, blue at night (RGB 0 to 1).
    var lightColour: SIMD3<Float>
    /// The sky, top and bottom (RGB 0 to 1).
    var skyTop: SIMD3<Float>
    var skyBottom: SIMD3<Float>
    /// Low cloud cover, 0 to 1; nil when the forecast does not reach this hour.
    var low: Double?
    /// The verdict for this hour; nil when the forecast does not reach it.
    var verdict: SkyCall.Chance?

    /// The words for the verdict.
    var words: String {
        switch verdict { case .good: "Good sky"; case .fair: "Fair sky"; case .poor: "Poor sky"; case nil: "No forecast" }
    }

    /// The top of the cloud sea in metres above sea level over ground that rises from `ground` to `summit`;
    /// nil when there is no low cloud to draw.
    func cloudTop(ground: Double, summit: Double) -> Double? { Relief.cloudTop(chance: verdict, low: low, ground: ground, summit: summit) }

    /// The moment at `date`. `relief` is set for a summit (judged on standing above the clouds), nil for open sky.
    static func at(_ date: Date, lat: Double, lon: Double, hours: [SkyHour], relief: Double?) -> SkyMoment {
        let sun = Sun.position(at: date, lat: lat, lon: lon)
        let alt = sun.altitude * .pi / 180, az = sun.azimuth * .pi / 180
        // Towards the sun: east is +x, south is +z (bearing 180), up is +y. Light travels the other way.
        let toSun = SIMD3<Float>(Float(cos(alt) * sin(az)), Float(sin(alt)), Float(-cos(alt) * cos(az)))
        let day = sun.altitude > -6
        let strength = Float(max(0, min(1, (sun.altitude + 6) / 36)))
        let low = sun.altitude < 12
        let colour: SIMD3<Float> = !day ? [0.55, 0.63, 0.85] : low ? [1, 0.74, 0.52] : [1, 0.97, 0.92]
        let sky = skyColours(altitude: sun.altitude)
        let hour = Sky.hour(near: date, in: hours)
        let verdict = hour.map { h in relief.map { Sky.chance(h, relief: $0) } ?? Sky.open(h, lat: lat, lon: lon) }
        return SkyMoment(date: date, sunAltitude: sun.altitude, sunAzimuth: sun.azimuth, light: -simd_normalize(toSun), lightStrength: strength,
                         lightColour: colour, skyTop: sky.top, skyBottom: sky.bottom, low: hour?.low, verdict: verdict)
    }

    /// The moment an answer already judged: its hour, its verdict and plenty of low cloud.
    static func judged(_ call: SkyCall, lat: Double, lon: Double) -> SkyMoment {
        var m = at(call.hour ?? .now, lat: lat, lon: lon, hours: [], relief: nil)
        m.verdict = call.chance; m.low = 0.8
        return m
    }

    /// How the hour grades a photo: a colour laid over it (soft light), how strongly, and how much darker.
    /// Dawn blue, sunrise orange, noon neutral, night dim navy.
    var grade: (colour: Color, strength: Double, dim: Double) {
        let a = sunAltitude
        switch a {
        case ..<(-8): return (Color(red: 0.10, green: 0.16, blue: 0.32), 0.85, 0.45)
        case ..<(-1): return (Color(red: 0.25, green: 0.38, blue: 0.66), 0.7, 0.18)
        case ..<10: return (Color(red: 1.0, green: 0.55, blue: 0.22), 0.6 - 0.02 * max(0, a), 0.04)
        case ..<25: return (Color(red: 1.0, green: 0.82, blue: 0.6), 0.35 * (25 - a) / 15, 0)
        default: return (.white, 0, 0)
        }
    }

    /// The strip's colour for an hour, by the sun's height: navy night, dusty dawn, orange sunrise, peach, pale, then
    /// a deepening day blue.
    static func stripColour(altitude a: Double) -> SIMD3<Float> {
        let stops: [(Double, SIMD3<Float>)] = [
            (-12, [0.18, 0.23, 0.33]), (-6, [0.36, 0.40, 0.51]), (-2, [0.62, 0.53, 0.52]), (2, [0.89, 0.60, 0.38]),
            (7, [0.98, 0.78, 0.50]), (13, [0.93, 0.83, 0.73]), (22, [0.73, 0.83, 0.91]), (35, [0.56, 0.73, 0.87]), (55, [0.37, 0.58, 0.79]),
        ]
        guard a > stops[0].0 else { return stops[0].1 }
        for n in 1..<stops.count where a <= stops[n].0 {
            let u = Float((a - stops[n - 1].0) / (stops[n].0 - stops[n - 1].0))
            return stops[n - 1].1 + (stops[n].1 - stops[n - 1].1) * u
        }
        return stops[stops.count - 1].1
    }

    /// Night, twilight, golden, day: by the sun's height, so it follows the real sunrise and sunset.
    static func skyColours(altitude a: Double) -> (top: SIMD3<Float>, bottom: SIMD3<Float>) {
        switch a {
        case ..<(-6): ([0.11, 0.16, 0.25], [0.23, 0.29, 0.39])
        case ..<0: ([0.35, 0.33, 0.47], [0.94, 0.66, 0.53])
        case ..<10: ([0.66, 0.72, 0.82], [0.97, 0.78, 0.60])
        default: ([0.56, 0.72, 0.86], [0.85, 0.91, 0.95])
        }
    }
}
