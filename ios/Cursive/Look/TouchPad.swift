import SwiftUI
import UIKit

/// The fingers on the land, one gesture at a time. The first finger decides by where it lands: on the line it draws along
/// it, beside it turns the land. A second finger always makes it a pinch, and the one that stays after a pinch turns: it
/// never picks up the line by accident.
struct TouchPad: UIViewRepresentable {
    enum Touch { case down, draw(CGPoint), drawn, turn(CGPoint), pinch(Double), leave(CGPoint), twice
        /// Two fingers together: moved so far, and turned by so many degrees.
        case slide(CGPoint), twist(Double)
    }
    /// Is this place on the line?
    var draws: (CGPoint) -> Bool
    var on: (Touch) -> Void
    /// How far away the land is held, where a pinch starts.
    var reach: () -> Double
    /// In a page that scrolls: a finger that sets off up or down moves the page, not the land.
    var pages = false

    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.isMultipleTouchEnabled = true; v.backgroundColor = .clear; v.isAccessibilityElement = false
        v.addGestureRecognizer(context.coordinator)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.pad = self }
    func makeCoordinator() -> Hand { Hand(pad: self) }

    final class Hand: UIGestureRecognizer {
        var pad: TouchPad
        private enum Doing { case nothing, drawing, turning, pinching }
        private var doing = Doing.nothing
        private var fingers: [UITouch] = [], from = CGPoint.zero, last = CGPoint.zero
        private var wide: CGFloat = 1, reach = 1.0, middle = CGPoint.zero, lean = 0.0
        /// Where and when it was, for the speed it is let go with.
        private var trail: [(p: CGPoint, t: TimeInterval)] = []
        private var tapped: (at: CGPoint, time: TimeInterval)?
        /// A finger moves this far before it means anything.
        private static let slop: CGFloat = 4

        init(pad: TouchPad) { self.pad = pad; super.init(target: nil, action: nil) }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if fingers.isEmpty { pad.on(.down) }
            for t in touches { if fingers.count < 2 { fingers.append(t) } else { ignore(t, for: event) } }
            if fingers.count == 2, doing != .pinching {
                if doing == .drawing { pad.on(.drawn) }
                doing = .pinching; wide = max(20, gap); reach = pad.reach(); middle = between; lean = angle; begin()
            } else if doing == .nothing { from = place(fingers[0]); last = from }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let one = fingers.first else { return }
            if doing == .pinching {
                // Fingers apart bring it nearer.
                if fingers.count == 2 {
                    pad.on(.pinch(reach * Double(wide / max(20, gap))))
                    let m = between, a = angle
                    pad.on(.slide(CGPoint(x: m.x - middle.x, y: m.y - middle.y))); pad.on(.twist(remainder(a - lean, 360)))
                    middle = m; lean = a; state = .changed
                }
                return
            }
            let p = place(one)
            if doing == .nothing {
                guard hypot(p.x - from.x, p.y - from.y) > Self.slop else { return }
                if pad.pages, abs(p.y - from.y) > abs(p.x - from.x) { pad.on(.leave(.zero)); state = .failed; return }
                doing = pad.draws(from) ? .drawing : .turning; begin()
            }
            if doing == .drawing { pad.on(.draw(p)) } else { turn(to: p, one.timestamp) }
            if state == .began || state == .changed { state = .changed }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches, cancelled: false) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches, cancelled: true) }

        private func turn(to p: CGPoint, _ t: TimeInterval) {
            pad.on(.turn(CGPoint(x: p.x - last.x, y: p.y - last.y))); last = p
            trail = trail.filter { t - $0.t < 0.08 } + [(p, t)]
        }
        private func lift(_ touches: Set<UITouch>, cancelled: Bool) {
            guard touches.contains(where: fingers.contains) else { return }
            let now = touches.first!.timestamp, p = place(touches.first!)
            fingers.removeAll(where: touches.contains)
            if let stays = fingers.first {
                pad.on(.leave(.zero)); doing = .turning; last = place(stays); trail = []
                return
            }
            switch doing {
            case .drawing: pad.on(.drawn)
            case .turning:
                // A finger that rested before it left leaves the land at rest.
                let old = trail.first, v = old.map { now - $0.t > 0.012 && now - $0.t < 0.12 ? CGPoint(x: (p.x - $0.p.x) / (now - $0.t), y: (p.y - $0.p.y) / (now - $0.t)) : .zero } ?? .zero
                pad.on(.leave(cancelled ? .zero : v))
            case .pinching: pad.on(.leave(.zero))
            case .nothing:
                // One tap changes nothing, but it is over: what waits for the hand to be gone goes on.
                if !cancelled, let t = tapped, now - t.time < 0.35, hypot(t.at.x - p.x, t.at.y - p.y) < 40 { pad.on(.twice); tapped = nil } else { tapped = cancelled ? nil : (p, now); pad.on(.leave(.zero)) }
            }
            if doing != .nothing { tapped = nil }
            state = state == .possible ? .failed : cancelled ? .cancelled : .ended
        }
        private func begin() { if state == .possible { state = .began } }
        private func place(_ t: UITouch) -> CGPoint { t.location(in: view) }
        private var gap: CGFloat { let a = place(fingers[0]), b = place(fingers[1]); return hypot(a.x - b.x, a.y - b.y) }
        private var between: CGPoint { let a = place(fingers[0]), b = place(fingers[1]); return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        private var angle: Double { let a = place(fingers[0]), b = place(fingers[1]); return atan2(b.y - a.y, b.x - a.x) * 180 / .pi }
        override func reset() { super.reset(); fingers = []; doing = .nothing; trail = [] }
    }
}
