#if DEBUG
import UIKit

/// The scan on a simulator, which has no camera: a drawn oval turns its head as a person would. Never a picture of somebody.
/// `-screen scan` walks through it; `-ticks 47` stops at that many marks, for a picture; `-nocamera` and `-deniedcamera`
/// are a phone without one and one that was told no; `-playground` draws the looks as where Apple's own maker is there.
/// `-screen reader` is the page that reads a friend's code, before a drawn one. `-face`: both, from wherever they are opened.
enum FaceDump {
    private static let args = ProcessInfo.processInfo.arguments
    static let without = args.contains("-nocamera"), denied = args.contains("-deniedcamera"), playground = args.contains("-playground")
    static var acts: Bool { args.contains("-face") || screen == "scan" || screen == "looks" }
    /// A friend's code to read, and whether it only stands there.
    static var reads: Bool { args.contains("-face") || stands }
    static var stands: Bool { screen == "reader" }
    static var stop: Int? { args.firstIndex(of: "-ticks").flatMap { $0 + 1 < args.count ? Int(args[$0 + 1]) : nil } }
    private static var screen: String? { args.firstIndex(of: "-screen").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

    /// Head and shoulders out of three ovals, before a wall.
    static var drawn: FacePicture? {
        let side = 900.0, format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { c in
            func fill(_ hex: UInt32, _ box: CGRect, round: Bool = true) {
                UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1).setFill()
                if round { c.cgContext.fillEllipse(in: box) } else { c.fill(box) }
            }
            fill(0xC9D2DA, CGRect(x: 0, y: 0, width: side, height: side), round: false)
            fill(0x2F5D50, CGRect(x: 130, y: 690, width: 640, height: 480))
            fill(0xB98A6A, CGRect(x: 385, y: 560, width: 130, height: 200))
            fill(0x3A2A22, CGRect(x: 268, y: 170, width: 364, height: 420))
            fill(0xCF9F7D, CGRect(x: 300, y: 230, width: 300, height: 400))
        }
        return image.cgImage.map { FacePicture(image: $0, face: CGRect(x: 300, y: 250, width: 300, height: 360)) }
    }
}
#endif
