import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Where a hero photo meets the page (docs/gems.md, "Fade"): the photo runs on, and over its last `height` points a
/// progressive blur takes over, from none at the top of that band to heavy at its foot, with the warm white of the page
/// rising through it. No hard line and no plain gradient to white. The blurred band is rendered once per photo, size and
/// height (Core Image's masked variable blur) and cached, so scrolling only moves bitmaps.
struct PhotoFrostFade: View {
    var shot: Shot?
    /// The frosted band at the bottom of the frame, in points. Rishith is choosing between about 120 and a taller one.
    var height: CGFloat = 120
    @State private var frost: UIImage?

    var body: some View {
        GeometryReader { g in
            let band = min(height, g.size.height)
            ZStack(alignment: .bottom) {
                Photo(shot: shot)
                if let frost {
                    // The blurred band, faded in over its first fifth so the sharp photo hands over without a seam.
                    Image(uiImage: frost).resizable().frame(width: g.size.width, height: band)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2)], startPoint: .top, endPoint: .bottom))
                }
                // The page's warm white rising with the blur: none at the top of the band, the page itself at its foot.
                LinearGradient(stops: [.init(color: Kit.paper.opacity(0), location: 0), .init(color: Kit.paper.opacity(0.3), location: 0.4),
                                       .init(color: Kit.paper.opacity(0.78), location: 0.75), .init(color: Kit.paper, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: band)
            }
            .frame(width: g.size.width, height: g.size.height)
            .task(id: "\(shot?.file ?? "")|\(Int(g.size.width))x\(Int(g.size.height))|\(Int(band))") {
                frost = await Self.render(shot, size: g.size, band: band)
            }
        }
        .accessibilityHidden(true)
    }

    private static let cache = NSCache<NSString, UIImage>()
    nonisolated(unsafe) private static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// The bottom `band` points of the photo as it fills `size`, blurred from 0 at the top to 40 pt at the foot.
    static func render(_ shot: Shot?, size: CGSize, band: CGFloat) async -> UIImage? {
        guard let shot, size.width > 0, band > 0 else { return nil }
        let key = "\(shot.file)|\(Int(size.width))x\(Int(size.height))|\(Int(band))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let path = Photos.folder.appending(path: shot.file).path
        let image: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let ui = UIImage(contentsOfFile: path), let cg = ui.cgImage else { return nil }
            let source = CIImage(cgImage: cg)
            let iw = source.extent.width, ih = source.extent.height
            // Where the frame's bottom band falls on the photo, as scaledToFill centres it.
            let s = max(size.width / iw, size.height / ih)
            let ox = (size.width - iw * s) / 2, oy = (size.height - ih * s) / 2
            let x0 = -ox / s, top = (size.height - band - oy) / s, w = size.width / s, h = band / s
            let crop = CGRect(x: x0, y: ih - top - h, width: w, height: h)
            // Down to one point per pixel: the band is blurred, so more is wasted.
            let k = band / h
            let part = source.cropped(to: crop).transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY).concatenating(CGAffineTransform(scaleX: k, y: k)))
            let extent = CGRect(x: 0, y: 0, width: size.width, height: band)
            let mask = CIFilter.linearGradient()
            mask.point0 = CGPoint(x: 0, y: band); mask.color0 = CIColor(red: 0, green: 0, blue: 0)
            mask.point1 = CGPoint(x: 0, y: band * 0.2); mask.color1 = CIColor(red: 1, green: 1, blue: 1)
            let blur = CIFilter.maskedVariableBlur()
            blur.inputImage = part.clampedToExtent()
            blur.mask = mask.outputImage?.cropped(to: extent)
            blur.radius = 40
            guard let out = blur.outputImage?.cropped(to: extent), let made = context.createCGImage(out, from: extent) else { return nil }
            return UIImage(cgImage: made)
        }.value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}
