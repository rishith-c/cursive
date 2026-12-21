import Observation
import Photos
import UIKit

/// The photos the person took during an outing, from their own library. Read only when they ask for it, shown only here,
/// never copied or sent.
@MainActor @Observable final class OutingPhotos {
    struct One: Identifiable, Equatable {
        var id: String, date: Date
        /// The sample of the recording it belongs to, and whether it was taken at that place or only at that time.
        var index: Int, pinned: Bool
        var image: UIImage
    }
    private(set) var all: [One] = []
    /// Not asked yet. Once refused, the page says nothing about photos.
    private(set) var asks = false

    private var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }

    func ask(_ run: Run) async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        await load(run)
    }

    func load(_ run: Run) async {
        asks = status == .notDetermined
        guard status == .authorized || status == .limited else { return }
        let o = PHFetchOptions()
        o.predicate = NSPredicate(format: "mediaType == %d AND creationDate >= %@ AND creationDate <= %@", PHAssetMediaType.image.rawValue, run.start as NSDate, (run.start + run.elapsed) as NSDate)
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        o.fetchLimit = 60
        var assets: [PHAsset] = []
        PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in assets.append(a) }
        var found: [One] = []
        for a in assets where !a.mediaSubtypes.contains(.photoScreenshot) {
            guard let date = a.creationDate, let at = run.photo(taken: date, at: a.location.map { Point(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }),
                  let image = await Self.image(a) else { continue }
            found.append(One(id: a.localIdentifier, date: date, index: at.index, pinned: at.pinned, image: image))
        }
        all = found
    }

    private static func image(_ a: PHAsset) async -> UIImage? {
        let o = PHImageRequestOptions()
        o.deliveryMode = .highQualityFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
        return await withCheckedContinuation { go in
            // `highQualityFormat` answers once.
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 480, height: 480), contentMode: .aspectFill, options: o) { image, _ in go.resume(returning: image) }
        }
    }
}
