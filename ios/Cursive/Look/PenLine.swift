import SwiftUI

/// A drawing made with a pen, kept as the path it was drawn in (SVG, absolute M, L, C and Z).
struct Pen: Sendable {
    let path: Path, size: CGSize
    init(_ d: String, _ size: CGSize) {
        self.size = size
        var path = Path(), op: Character = "M", n: [Double] = [], word = ""
        func number() { if let v = Double(word) { n.append(v) }; word = "" }
        func p(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
        func draw() {
            switch op {
            case "M" where n.count == 2: path.move(to: p(0)); op = "L"
            case "L" where n.count == 2: path.addLine(to: p(0))
            case "C" where n.count == 6: path.addCurve(to: p(4), control1: p(0), control2: p(2))
            default: return
            }
            n = []
        }
        for c in d {
            if c.isLetter { number(); draw(); op = c; if c == "Z" { path.closeSubpath() } }
            else if c == " " { number(); draw() } else { if c == "-", !word.isEmpty { number(); draw() }; word.append(c) }
        }
        number(); draw()
        self.path = path
    }
}

/// It, as large as the room it is given.
struct PenLine: Shape {
    var pen: Pen
    func path(in r: CGRect) -> Path {
        pen.path.applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width / pen.size.width, y: r.height / pen.size.height))
    }
}
