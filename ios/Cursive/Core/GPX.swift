import Foundation

/// One outing as a GPX 1.1 file, the format other map and training apps read.
extension Run {
    /// A pause longer than this starts a new segment, so no app draws or times a line across it.
    static let gap = 30.0

    var gpx: String {
        let time = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        func safe(_ s: String) -> String {
            s.filter { c in c.unicodeScalars.allSatisfy { $0.value >= 32 || $0 == "\n" || $0 == "\t" } }
                .replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
        }
        var out = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="Cursive" xmlns="http://www.topografix.com/GPX/1/1">
        <metadata><time>\(start.formatted(time))</time></metadata>
        <trk><name>\(safe(name))</name><type>\(safe(mode))</type>
        <trkseg>

        """
        let long = pauses.filter { $0.upperBound - $0.lowerBound > Self.gap }
        var last: Double?
        for s in samples {
            guard let p = s.point else { continue }
            let at = s.at ?? s.t
            if let last, long.contains(where: { $0.lowerBound >= last - 0.01 && $0.upperBound <= at + 0.01 }) { out += "</trkseg>\n<trkseg>\n" }
            last = at
            // Only heights above the sea: a barometer's shape alone would put the hill in the wrong place.
            let ele = aboveSea ? s.height.map { String(format: "<ele>%.1f</ele>", $0) } ?? "" : ""
            out += String(format: "<trkpt lat=\"%.6f\" lon=\"%.6f\">", p.lat, p.lon) + ele + "<time>\((start + at).formatted(time))</time></trkpt>\n"
        }
        return out + "</trkseg>\n</trk>\n</gpx>\n"
    }
}
