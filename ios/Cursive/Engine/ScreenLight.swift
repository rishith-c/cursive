import UIKit

/// The screen as bright as it goes while a code is held out to a camera, and as it was afterwards. What somebody set in the
/// meantime stays.
@MainActor final class ScreenLight {
    private let read: () -> CGFloat, write: (CGFloat) -> Void
    private var before: CGFloat?
    init(read: @escaping () -> CGFloat = { ScreenLight.screen?.brightness ?? 1 }, write: @escaping (CGFloat) -> Void = { ScreenLight.screen?.brightness = $0 }) { self.read = read; self.write = write }
    private static var screen: UIScreen? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first }

    func up() { guard before == nil else { return }; before = read(); write(1) }
    func back() {
        guard let old = before else { return }
        before = nil
        if read() > 0.98 { write(old) }
    }
}
