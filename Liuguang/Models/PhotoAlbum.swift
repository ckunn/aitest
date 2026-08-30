import Photos

struct PhotoAlbum: Identifiable {
    let id: String
    let title: String
    let assetCount: Int
    let collection: PHAssetCollection?

    static func allPhotos(count: Int) -> PhotoAlbum {
        PhotoAlbum(
            id: "all-photos",
            title: "所有照片",
            assetCount: count,
            collection: nil
        )
    }
}
