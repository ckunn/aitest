import Foundation
import Photos
import SwiftUI
import UIKit

@MainActor
final class PhotoLibraryStore: ObservableObject {
    @Published private(set) var authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var albums: [PhotoAlbum] = []
    @Published private(set) var isLoading = false

    private let imageManager = PHCachingImageManager()
    private var loadGeneration = UUID()
    private var albumLoadTask: Task<Void, Never>?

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
        } else {
            albumLoadTask?.cancel()
            albums = []
            isLoading = false
        }
    }

    func loadAlbums() {
        guard canReadPhotos else { return }
        let generation = UUID()
        loadGeneration = generation
        isLoading = true

        albumLoadTask?.cancel()
        let query = Task.detached(priority: .userInitiated) {
            Self.fetchAlbums()
        }
        albumLoadTask = Task {
            let loadedAlbums = await withTaskCancellationHandler {
                await query.value
            } onCancel: {
                query.cancel()
            }

            guard !Task.isCancelled, generation == loadGeneration, canReadPhotos else { return }
            albums = loadedAlbums
            isLoading = false
        }
    }

    func assets(in album: PhotoAlbum) async -> [PHAsset] {
        let query = Task.detached(priority: .userInitiated) {
            let result: PHFetchResult<PHAsset>
            if let collection = album.collection {
                result = PHAsset.fetchAssets(in: collection, options: Self.photoFetchOptions)
            } else {
                result = PHAsset.fetchAssets(with: Self.photoFetchOptions)
            }

            var assets: [PHAsset] = []
            assets.reserveCapacity(result.count)
            result.enumerateObjects { asset, _, stop in
                guard !Task.isCancelled else {
                    stop.pointee = true
                    return
                }
                assets.append(asset)
            }
            return Task.isCancelled ? [] : assets
        }

        return await withTaskCancellationHandler {
            await query.value
        } onCancel: {
            query.cancel()
        }
    }

    func coverAsset(for album: PhotoAlbum) async -> PHAsset? {
        let query = Task.detached(priority: .utility) {
            let result: PHFetchResult<PHAsset>
            if let collection = album.collection {
                result = PHAsset.fetchAssets(in: collection, options: Self.photoFetchOptions)
            } else {
                result = PHAsset.fetchAssets(with: Self.photoFetchOptions)
            }
            return result.firstObject
        }

        return await withTaskCancellationHandler {
            await query.value
        } onCancel: {
            query.cancel()
        }
    }

    func image(
        for asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode = .aspectFit
    ) async -> UIImage? {
        let requestState = ImageRequestState(manager: imageManager)

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard requestState.install(continuation) else { return }

                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.resizeMode = .fast
                options.isNetworkAccessAllowed = true

                let requestID = imageManager.requestImage(
                    for: asset,
                    targetSize: targetSize,
                    contentMode: contentMode,
                    options: options
                ) { image, info in
                    let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                    let isCancelled = info?[PHImageCancelledKey] as? Bool ?? false
                    let error = info?[PHImageErrorKey] as? Error

                    if isCancelled || error != nil {
                        requestState.finish(with: nil)
                    } else if !isDegraded {
                        requestState.finish(with: image)
                    }
                }
                requestState.setRequestID(requestID)
            }
        } onCancel: {
            requestState.cancel()
        }
    }

    nonisolated private static func fetchAlbums() -> [PhotoAlbum] {
        let allAssets = PHAsset.fetchAssets(with: photoFetchOptions)
        var loadedAlbums: [PhotoAlbum] = [.allPhotos(count: allAssets.count)]
        var seenIdentifiers = Set<String>()

        let collections = [
            PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil),
            PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .any, options: nil)
        ]

        for result in collections {
            guard !Task.isCancelled else { break }

            result.enumerateObjects { collection, _, stop in
                guard !Task.isCancelled else {
                    stop.pointee = true
                    return
                }
                guard !seenIdentifiers.contains(collection.localIdentifier) else { return }
                let assets = PHAsset.fetchAssets(in: collection, options: photoFetchOptions)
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

        return loadedAlbums
    }

    nonisolated static var photoFetchOptions: PHFetchOptions {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return options
    }
}

private final class ImageRequestState: @unchecked Sendable {
    private let manager: PHImageManager
    private let lock = NSLock()
    private var requestID = PHInvalidImageRequestID
    private var continuation: CheckedContinuation<UIImage?, Never>?
    private var isFinished = false

    init(manager: PHImageManager) {
        self.manager = manager
    }

    func install(_ continuation: CheckedContinuation<UIImage?, Never>) -> Bool {
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            continuation.resume(returning: nil)
            return false
        }
        self.continuation = continuation
        lock.unlock()
        return true
    }

    func setRequestID(_ requestID: PHImageRequestID) {
        lock.lock()
        self.requestID = requestID
        let shouldCancel = isFinished
        lock.unlock()

        if shouldCancel {
            manager.cancelImageRequest(requestID)
        }
    }

    func finish(with image: UIImage?) {
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            return
        }
        isFinished = true
        let continuation = continuation
        self.continuation = nil
        lock.unlock()

        continuation?.resume(returning: image)
    }

    func cancel() {
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            return
        }
        isFinished = true
        let requestID = requestID
        let continuation = continuation
        self.continuation = nil
        lock.unlock()

        if requestID != PHInvalidImageRequestID {
            manager.cancelImageRequest(requestID)
        }
        continuation?.resume(returning: nil)
    }
}
