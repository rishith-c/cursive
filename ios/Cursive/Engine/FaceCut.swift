import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import SwiftUI
import UIKit
import Vision

// From a picture of a person to a round avatar, on the phone alone.

/// What an avatar stands on, from the top down: the sky, until the look somebody wears hands in its own two colours.
struct FaceGround: Equatable, Sendable {
    var top = "#7CC2FF", foot = "#DDF0FF"
    /// Letters on it: dark on a light ground, white on a dark one.
    var letters = "#0B0C0E"
    var dark: Bool { letters.uppercased() == "#FFFFFF" }
    static let sky = FaceGround()
}

enum FaceCut {
    /// How many pixels an avatar is made with. Saved, it is 512 (`Social.square`).
    static let side = 768.0
    private static let drawing = CIContext(options: [.cacheIntermediates: false])

    /// A photo somebody chose: upright, no larger than it takes, and with its face looked for. It is read small at once: whole,
    /// one from a new iPhone fills the memory.
    static func photo(_ data: Data) async -> FacePicture? {
        guard let file = CGImageSourceCreateWithData(data as CFData, nil), let about = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
              let wide = about[kCGImagePropertyPixelWidth] as? Int, let high = about[kCGImagePropertyPixelHeight] as? Int, min(wide, high) > 0 else { return nil }
        let most = min(4_096, 1_536 * max(wide, high) / min(wide, high))
        guard let image = CGImageSourceCreateThumbnailAtIndex(file, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: most] as CFDictionary) else { return nil }
        let find = VNDetectFaceRectanglesRequest(), w = CGFloat(image.width), h = CGFloat(image.height)
        try? VNImageRequestHandler(cgImage: image).perform([find])
        let face = find.results?.max { $0.boundingBox.width < $1.boundingBox.width }?.boundingBox
        return FacePicture(image: image, face: face.map { CGRect(x: $0.minX * w, y: (1 - $0.maxY) * h, width: $0.width * w, height: $0.height * h) })
    }

    /// The square round a head: hair, face and shoulders, the face a little under the middle, and nothing from outside the
    /// picture. Without a face, the middle of the picture.
    static func square(round face: CGRect?, in size: CGSize) -> CGRect {
        let most = min(size.width, size.height)
        guard let face else { return CGRect(x: (size.width - most) / 2, y: (size.height - most) / 2, width: most, height: most) }
        let side = min(most, max(face.width, face.height) * 2.2)
        return CGRect(x: min(max(0, face.midX - side / 2), size.width - side), y: min(max(0, face.midY - side * 0.53), size.height - side), width: side, height: side)
    }

    /// The picture as it is, cut to that square or to the one somebody chose.
    static func plain(_ p: FacePicture, square: CGRect? = nil) -> UIImage? {
        let cut = square ?? Self.square(round: p.face, in: p.size)
        guard let part = p.image.cropping(to: cut.integral) else { return nil }
        // One with nothing behind it stands on white.
        return draw(CIImage(cgImage: part).composited(over: .white), CGSize(width: part.width, height: part.height)).map { UIImage(cgImage: $0) }
    }

    /// The person out of the picture and in front of a softly lit ground. nil where the phone finds nobody to cut out: then
    /// the picture stays as it is.
    static func portrait(_ p: FacePicture, on ground: FaceGround) async -> UIImage? {
        let cut = square(round: p.face, in: p.size)
        guard let mask = mask(p) else { return nil }
        // Core Image counts from the foot.
        let there = CGRect(x: cut.minX, y: p.size.height - cut.maxY, width: cut.width, height: cut.height)
        let home = CGAffineTransform(translationX: -there.minX, y: -there.minY), box = CGRect(origin: .zero, size: cut.size)
        let person = CIFilter.highlightShadowAdjust()
        // A little light from the front: faces under a cap or a tree are dark.
        person.inputImage = CIImage(cgImage: p.image).cropped(to: there).transformed(by: home); person.shadowAmount = 0.35; person.highlightAmount = 1
        let edge = CIFilter.gammaAdjust()
        // The half clear edge drawn in a little, or the old ground shines round the hair.
        edge.inputImage = mask.cropped(to: there).transformed(by: home); edge.power = 1.5
        guard let clean = edge.outputImage, let lit = person.outputImage, (0.08...0.97).contains(share(clean, box)) else { return nil }
        let whole = CIFilter.blendWithMask()
        whole.inputImage = lit; whole.maskImage = clean; whole.backgroundImage = air(ground, box)
        return whole.outputImage.flatMap { draw($0.cropped(to: box), box.size) }.map { UIImage(cgImage: $0) }
    }

    /// The two colours, and light behind the head.
    private static func air(_ ground: FaceGround, _ box: CGRect) -> CIImage {
        let fall = CIFilter.linearGradient(), glow = CIFilter.radialGradient()
        fall.point0 = CGPoint(x: 0, y: box.maxY); fall.color0 = CIColor(color: UIColor(Color(hex: ground.top)))
        fall.point1 = .zero; fall.color1 = CIColor(color: UIColor(Color(hex: ground.foot)))
        glow.center = CGPoint(x: box.midX, y: box.height * 0.55); glow.radius0 = 0; glow.radius1 = Float(box.width * 0.6)
        glow.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: ground.dark ? 0.12 : 0.35); glow.color1 = CIColor(red: 1, green: 1, blue: 1, alpha: 0)
        let below = (fall.outputImage ?? CIImage.white).cropped(to: box)
        return glow.outputImage?.cropped(to: box).composited(over: below) ?? below
    }

    /// Who stands in front, white on black, as large as the picture: whatever Photos would lift out of it, or else a person.
    private static func mask(_ p: FacePicture) -> CIImage? {
        let eye = VNImageRequestHandler(cgImage: p.image), front = VNGenerateForegroundInstanceMaskRequest()
        if (try? eye.perform([front])) != nil, let found = front.results?.first, !found.allInstances.isEmpty {
            // The one whose face it is, not a friend beside them.
            let who = p.face.flatMap { label(found.instanceMask, at: CGPoint(x: $0.midX / p.size.width, y: $0.midY / p.size.height)) }.map { IndexSet(integer: $0) } ?? found.allInstances
            if let all = try? found.generateScaledMaskForImage(forInstances: who, from: eye) { return CIImage(cvPixelBuffer: all) }
        }
        let people = VNGeneratePersonSegmentationRequest(); people.qualityLevel = .accurate; people.outputPixelFormat = kCVPixelFormatType_OneComponent8
        guard (try? eye.perform([people])) != nil, let made = people.results?.first?.pixelBuffer else { return nil }
        let small = CIImage(cvPixelBuffer: made)
        return small.transformed(by: CGAffineTransform(scaleX: p.size.width / small.extent.width, y: p.size.height / small.extent.height))
    }
    /// The number of the thing at a point of the mask, a share of it from its top left corner. nil where there is none.
    private static func label(_ mask: CVPixelBuffer, at point: CGPoint) -> Int? {
        CVPixelBufferLockBaseAddress(mask, .readOnly); defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        let wide = CVPixelBufferGetWidth(mask), high = CVPixelBufferGetHeight(mask), x = Int(point.x * CGFloat(wide)), y = Int(point.y * CGFloat(high))
        guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8, x >= 0, y >= 0, x < wide, y < high, let start = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let n = Int(start.load(fromByteOffset: y * CVPixelBufferGetBytesPerRow(mask) + x, as: UInt8.self))
        return n > 0 ? n : nil
    }
    /// How much of the square the person fills, 0 to 1: next to nothing or all of it is no cut.
    private static func share(_ mask: CIImage, _ box: CGRect) -> Double {
        let mean = CIFilter.areaAverage(); mean.inputImage = mask; mean.extent = box
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let out = mean.outputImage else { return 0 }
        drawing.render(out, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return Double(pixel[0]) / 255
    }
    /// At the size an avatar is made with, never larger than what is there.
    private static func draw(_ image: CIImage, _ size: CGSize) -> CGImage? {
        let k = min(1, side / max(1, size.width)), out = CGSize(width: (size.width * k).rounded(.down), height: (size.height * k).rounded(.down))
        return drawing.createCGImage(image.transformed(by: CGAffineTransform(scaleX: k, y: k), highQualityDownsample: true), from: CGRect(origin: .zero, size: out), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }
}

/// The part of a photo that is shown, moved with a finger and made larger with two. It never leaves the photo.
struct FaceCrop: Equatable, Sendable {
    let size: CGSize
    private(set) var square: CGRect
    init(_ p: FacePicture) { size = p.size; square = FaceCut.square(round: p.face, in: p.size) }

    /// `by` in points of a square drawn `shown` points wide.
    mutating func move(by d: CGSize, shown: CGFloat) { let k = square.width / max(1, shown); put(CGPoint(x: square.midX - d.width * k, y: square.midY - d.height * k), square.width) }
    /// Above 1 comes nearer.
    mutating func zoom(by z: CGFloat) { if z > 0 { put(CGPoint(x: square.midX, y: square.midY), square.width / z) } }
    private mutating func put(_ c: CGPoint, _ side: CGFloat) {
        let most = min(size.width, size.height), side = min(most, max(min(most, 256), side))
        square = CGRect(x: min(max(0, c.x - side / 2), size.width - side), y: min(max(0, c.y - side / 2), size.height - side), width: side, height: side)
    }
}

/// One or two letters of your own in place of a photo.
enum LetterFace {
    /// Letters only, large, and two at most: "sam o" is "SA", "ß" is "SS".
    static func clean(_ s: String, in locale: Locale = Tongue.locale) -> String { String(s.uppercased(with: locale).filter(\.isLetter).prefix(2)) }

    static func picture(_ letters: String, on ground: FaceGround, side: CGFloat = 512) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { c in
            let colours = [UIColor(Color(hex: ground.top)).cgColor, UIColor(Color(hex: ground.foot)).cgColor]
            if let fall = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours as CFArray, locations: [0, 1]) { c.cgContext.drawLinearGradient(fall, start: .zero, end: CGPoint(x: 0, y: side), options: []) }
            // As large as it fits in the round.
            var size = side * 0.4, text = NSAttributedString(), wide = CGFloat.infinity
            while wide > side * 0.66, size > side * 0.1 {
                text = NSAttributedString(string: letters, attributes: [.font: Kit.uiFont("Manrope", size, 720), .foregroundColor: UIColor(Color(hex: ground.letters)), .kern: letters.count > 1 ? -size * 0.04 : 0])
                wide = text.size().width; size *= 0.92
            }
            let box = text.size()
            text.draw(at: CGPoint(x: (side - box.width) / 2, y: (side - box.height) / 2))
        }
    }
}
