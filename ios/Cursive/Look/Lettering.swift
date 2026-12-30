import SwiftUI

/// "cursive" in one line of the pen, thick and round, beginning with the very c of the app's icon (Astra's design,
/// 2026-12-29). It can be written on, from the c to the end of the tail, and the dot of its i can come up like the sun.
/// Always the same word, whatever the language; what is read aloud is up to the page.
struct Lettering: View {
    /// How much the pen has written, 0 to 1.
    var written = 1.0
    var ink = Kit.ink
    var dot: Dot? = .up
    /// The dot's own colour; the word's without one.
    var sun: Color?

    /// The dot of the i, in the measure of the icon, whose picture is 1024 wide.
    struct Dot: Equatable { var x: Double, y: Double, wide: Double; static let up = Dot(x: 2840, y: -16, wide: 160) }
    /// In the same measure: the line's width, and what the word fills.
    static let line = 140.0, box = CGRect(x: 137, y: -96, width: 4248, height: 943)

    var body: some View {
        GeometryReader { g in
            let k = g.size.width / Self.box.width
            // Behind the word: it comes up from behind the i, as the sun does from behind a ridge.
            if let dot {
                Circle().fill(sun ?? ink).frame(width: dot.wide * k, height: dot.wide * k)
                    .position(x: (dot.x - Self.box.minX) * k, y: (dot.y - Self.box.minY) * k)
            }
            Pen(part: written).fill(ink)
        }
        .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
        // Written from left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private struct Pen: Shape {
        var part: Double
        var animatableData: Double { get { part } set { part = newValue } }
        func path(in r: CGRect) -> Path {
            guard part > 0 else { return Path() }
            let k = r.width / Lettering.box.width
            let whole = Lettering.word.applying(CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: r.minX - Lettering.box.minX * k, ty: r.minY - Lettering.box.minY * k))
            return (part < 1 ? whole.trimmedPath(from: 0, to: part) : whole).strokedPath(StrokeStyle(lineWidth: Lettering.line * k, lineCap: .round, lineJoin: .round))
        }
    }

    /// The line itself: where the pen goes, in curves of three points each.
    static let word: Path = {
        var p = Path(); p.move(to: CGPoint(x: 676, y: 343))
        for c in curves { p.addCurve(to: CGPoint(x: c[4], y: c[5]), control1: CGPoint(x: c[0], y: c[1]), control2: CGPoint(x: c[2], y: c[3])) }
        return p
    }()
    private static let curves: [[Double]] = [
        [649, 274, 592, 237, 516, 237], [356, 237, 207, 410, 207, 580], [207, 698, 283, 777, 405, 777],
        [644, 777, 869, 462, 972, 237], [889.6, 417, 807, 550, 807, 648], [807, 726, 850, 777, 916, 777],
        [1058, 777, 1213, 447, 1297, 237], [1197, 487, 1137, 556, 1137, 651], [1137, 728, 1178, 777, 1243, 777],
        [1389, 777, 1519, 454, 1605, 237], [1605, 361, 1692, 293, 1754, 293], [1832, 293, 1864, 365, 1826, 449],
        [1793.7, 520.4, 1736, 582, 1736, 657], [1736, 731, 1780, 777, 1844, 777], [2002, 777, 2063, 460, 2162, 311],
        [2196.65, 258.85, 2256, 237, 2321, 237], [2402, 237, 2457, 275, 2474, 339], [2457, 275, 2402, 237, 2321, 237],
        [2256, 237, 2196.65, 258.85, 2162, 311], [2150.12, 328.88, 2143, 346, 2143, 367], [2143, 493, 2370, 479, 2370, 619],
        [2370, 715, 2282, 777, 2167, 777], [2079, 777, 2017, 725, 2004, 651], [2017, 725, 2079, 777, 2167, 777],
        [2443, 777, 2656, 509, 2754, 237], [2675.6, 454.6, 2595, 556, 2595, 650], [2595, 728, 2637, 777, 2702, 777],
        [2847, 777, 2993, 458, 3052, 237], [3012, 471, 2991, 777, 3086, 777], [3187, 777, 3375, 419, 3421, 237],
        [3375, 419, 3483, 548, 3683, 532], [3845.5, 519, 3976, 452, 3976, 350], [3976, 281, 3925, 237, 3849, 237],
        [3706, 237, 3581, 410, 3581, 580], [3581, 698, 3657, 777, 3779, 777], [3973, 777, 4108.2, 538, 4315, 406],
    ]
}
