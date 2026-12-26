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
        #if DEBUG
        // -photofixture: three pictures from the app itself, as if taken a quarter, half and three quarters along.
        if ProcessInfo.processInfo.arguments.contains("-photofixture") {
            all = ["sky-mist", "sky-sun", "sky-walk"].enumerated().compactMap { k, name in
                let i = (run.samples.count - 1) * (k + 1) / 4
                guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"), let image = UIImage(contentsOfFile: url.path()) else { return nil }
                return One(id: name, date: run.spot(i).date, index: i, pinned: true, image: image)
            }
            return
        }
        #endif
        asks = status == .notDetermined
        var found: [One] = []
        for (a, date, index, pinned) in Self.taken(on: run) {
            if let image = await Self.image(a) { found.append(One(id: a.localIdentifier, date: date, index: index, pinned: pinned, image: image)) }
        }
        all = found
    }

    /// One photo for a small picture of the outing: rather one that was surely taken there. Never asks.
    static func first(_ run: Run) async -> UIImage? {
        let all = taken(on: run)
        guard let one = all.first(where: \.pinned) ?? all.first else { return nil }
        return await image(one.asset)
    }

    private static func taken(on run: Run) -> [(asset: PHAsset, date: Date, index: Int, pinned: Bool)] {
        guard [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) else { return [] }
        let o = PHFetchOptions()
        o.predicate = NSPredicate(format: "mediaType == %d AND creationDate >= %@ AND creationDate <= %@", PHAssetMediaType.image.rawValue, run.start as NSDate, (run.start + run.elapsed) as NSDate)
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        o.fetchLimit = 60
        var assets: [PHAsset] = []
        PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in assets.append(a) }
        return assets.compactMap { a in
            guard !a.mediaSubtypes.contains(.photoScreenshot), let date = a.creationDate,
                  let at = run.photo(taken: date, at: a.location.map { Point(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }) else { return nil }
            return (a, date, at.index, at.pinned)
        }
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
