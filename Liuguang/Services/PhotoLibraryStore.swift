import Photos
import SwiftUI
import UIKit

@MainActor
final class PhotoLibraryStore: ObservableObject {
    @Published private(set) var authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var albums: [PhotoAlbum] = []
    @Published private(set) var isLoading = false

    private let imageManager = PHCachingImageManager()

    var canReadPhotos: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }

    func requestAccess() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        authorizationStatus = status
        if canReadPhotos {
            loadAlbums()
        }
    }

    func refreshAuthorization() {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if canReadPhotos {
            loadAlbums()
        }
    }

    func loadAlbums() {
        guard canReadPhotos else { return }
        isLoading = true

        let allAssets = PHAsset.fetchAssets(with: Self.photoFetchOptions)
        var loadedAlbums: [PhotoAlbum] = [.allPhotos(count: allAssets.count)]
        var seenIdentifiers = Set<String>()

        let collections = [
            PHAssetCollection.fetchAssetCollections(
                with: .album,
                subtype: .any,
                options: nil
            ),
            PHAssetCollection.fetchAssetCollections(
                with: .smartAlbum,
                subtype: .any,
                options: nil
            )
        ]

        for result in collections {
            result.enumerateObjects { collection, _, _ in
                guard !seenIdentifiers.contains(collection.localIdentifier) else { return }
                let assets = PHAsset.fetchAssets(in: collection, options: Self.photoFetchOptions)
                guard assets.count > 0 else { return }

                seenIdentifiers.insert(collection.localIdentifier)
                loadedAlbums.append(
                    PhotoAlbum(
                        id: collection.localIdentifier,
                        title: collection.localizedTitle ?? "未命名相册",
                        assetCount: assets.count,
                        collection: collection
                    )
                )
            }
        }

        albums = loadedAlbums
        isLoading = false
    }

    func assets(in album: PhotoAlbum) -> [PHAsset] {
        let result: PHFetchResult<PHAsset>
        if let collection = album.collection {
            result = PHAsset.fetchAssets(in: collection, options: Self.photoFetchOptions)
        } else {
            result = PHAsset.fetchAssets(with: Self.photoFetchOptions)
        }

        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        return assets
    }

    func coverAsset(for album: PhotoAlbum) -> PHAsset? {
        let result: PHFetchResult<PHAsset>
        if let collection = album.collection {
            result = PHAsset.fetchAssets(in: collection, options: Self.photoFetchOptions)
        } else {
            result = PHAsset.fetchAssets(with: Self.photoFetchOptions)
        }
        return result.firstObject
    }

    func image(
        for asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode = .aspectFit
    ) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = true

            var didResume = false
            imageManager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: contentMode,
                options: options
            ) { image, info in
                let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                guard !isDegraded, !didResume else { return }
                didResume = true
                continuation.resume(returning: image)
            }
        }
    }

    static var photoFetchOptions: PHFetchOptions {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return options
    }
}
