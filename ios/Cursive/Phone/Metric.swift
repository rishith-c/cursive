/// A number a screen can show. LiveRun supplies the value, or nil when the phone does not know it.
enum Metric: Sendable {
    case distance, pace, time, heart, climb, remaining, cadence, averagePace, lastSplit, gps   // during an outing
    case sleep, resting, week                                                                  // before it
}

/// The height profile of an outing and where you are on it.
struct Terrain: Sendable {
    var time = 0.0              // radians, drifts slowly
    var heights: [Double] = []  // evenly spaced along the way, in feet
    var at = 0                  // where you are in `heights`
}
