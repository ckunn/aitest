import Photos
import SwiftUI

struct AlbumGridView: View {
    @EnvironmentObject private var photoLibrary: PhotoLibraryStore

    private let columns = [
        GridItem(.adaptive(minimum: 158, maximum: 240), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header

                    if photoLibrary.isLoading && photoLibrary.albums.isEmpty {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    } else {
                        LazyVGrid(columns: columns, spacing: 24) {
                            ForEach(photoLibrary.albums) { album in
                                NavigationLink {
                                    PlayerView(album: album)
                                } label: {
                                    AlbumCard(album: album)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .background(Color.liuguangBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .task {
                if photoLibrary.albums.isEmpty {
                    photoLibrary.loadAlbums()
                }
            }
            .refreshable {
                photoLibrary.loadAlbums()
            }
        }
        .tint(.white)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Color.liuguangTerracotta)
                    Text("流光")
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .tracking(4)
                }

                Spacer()

                Label("仅本机读取", systemImage: "lock.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
            }

            Text("今天，想重温\n哪个相册？")
                .font(.system(size: 38, weight: .semibold, design: .serif))
                .lineSpacing(4)
                .padding(.top, 22)

            Text("选择后将以随机顺序播放，完整一轮内不会重复。")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 34)
    }
}

private struct AlbumCard: View {
    @EnvironmentObject private var photoLibrary: PhotoLibraryStore
    let album: PhotoAlbum

    @State private var cover: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.liuguangSurface)

                if let cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [
                            Color.liuguangOlive,
                            Color.liuguangTerracotta.opacity(0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: "photo")
                            .font(.system(size: 30, weight: .ultraLight))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "shuffle")
                    .font(.system(size: 12, weight: .bold))
                    .padding(10)
                    .background(.ultraThinMaterial, in: Circle())
                    .padding(10)
            }

            Text(album.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text("\(album.assetCount) 张照片")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
        .task(id: album.id) {
            guard let asset = await photoLibrary.coverAsset(for: album) else { return }
            cover = await photoLibrary.image(
                for: asset,
                targetSize: CGSize(width: 420, height: 420),
                contentMode: .aspectFill
            )
        }
    }
}
