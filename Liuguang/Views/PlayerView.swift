import Photos
import SwiftUI
import UIKit

struct PlayerView: View {
    @EnvironmentObject private var photoLibrary: PhotoLibraryStore
    @Environment(\.dismiss) private var dismiss

    let album: PhotoAlbum

    @State private var assets: [PHAsset] = []
    @State private var deck = ShuffleDeck()
    @State private var displayedImage: UIImage?
    @State private var isPlaying = true
    @State private var fillsScreen = false
    @State private var interval = 5.0
    @State private var progress = 0.0
    @State private var isShowingControls = true

    private var currentAsset: PHAsset? {
        guard let index = deck.currentIndex, assets.indices.contains(index) else { return nil }
        return assets[index]
    }

    private var playbackToken: PlaybackToken {
        PlaybackToken(
            position: deck.position,
            assetCount: assets.count,
            isPlaying: isPlaying,
            interval: interval
        )
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.ignoresSafeArea()
                ambientBackground
                photoContent
                chrome

                if displayedImage == nil {
                    ProgressView()
                        .tint(.white)
                        .controlSize(.large)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeOut(duration: 0.2)) {
                    isShowingControls.toggle()
                }
            }
            .task {
                guard assets.isEmpty else { return }
                let loadedAssets = await photoLibrary.assets(in: album)
                guard !Task.isCancelled else { return }

                let shuffledOrder = await Task.detached(priority: .userInitiated) {
                    Array(loadedAssets.indices).shuffled()
                }.value
                guard !Task.isCancelled else { return }

                assets = loadedAssets
                deck.reset(order: shuffledOrder)
            }
            .task(id: currentAsset?.localIdentifier) {
                await loadCurrentImage(in: proxy.size)
            }
            .task(id: playbackToken) {
                await runPlaybackTimer()
            }
        }
        .background(Color.black)
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden(!isShowingControls)
        .persistentSystemOverlays(isShowingControls ? .automatic : .hidden)
    }

    @ViewBuilder
    private var ambientBackground: some View {
        if let displayedImage {
            Image(uiImage: displayedImage)
                .resizable()
                .scaledToFill()
                .blur(radius: 55)
                .saturation(0.72)
                .brightness(-0.48)
                .scaleEffect(1.2)
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var photoContent: some View {
        if let displayedImage {
            Group {
                if fillsScreen {
                    Image(uiImage: displayedImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(uiImage: displayedImage)
                        .resizable()
                        .scaledToFit()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 84)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.35), value: currentAsset?.localIdentifier)
        }
    }

    private var chrome: some View {
        VStack {
            topBar
            Spacer()
            bottomControls
        }
        .opacity(isShowingControls ? 1 : 0)
        .allowsHitTesting(isShowingControls)
        .background {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.62), location: 0),
                    .init(color: .clear, location: 0.28),
                    .init(color: .clear, location: 0.62),
                    .init(color: .black.opacity(0.78), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("返回相册")

            VStack(alignment: .leading, spacing: 3) {
                Text(album.title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                Text("随机播放")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.3)) {
                    fillsScreen.toggle()
                }
            } label: {
                Image(systemName: fillsScreen ? "rectangle.arrowtriangle.2.outward" : "rectangle.arrowtriangle.2.inward")
                    .font(.system(size: 16, weight: .medium))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(fillsScreen ? "完整显示照片" : "填满屏幕")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private var bottomControls: some View {
        VStack(spacing: 20) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(photoTitle)
                        .font(.system(size: 14, weight: .semibold))
                    Text(photoSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Picker("每张停留", selection: $interval) {
                        Text("3 秒").tag(3.0)
                        Text("5 秒").tag(5.0)
                        Text("8 秒").tag(8.0)
                        Text("12 秒").tag(12.0)
                        Text("20 秒").tag(20.0)
                    }
                } label: {
                    Label("\(Int(interval)) 秒", systemImage: "timer")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }

            HStack(spacing: 28) {
                Button(action: previous) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 20))
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel("上一张")

                Button {
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .offset(x: isPlaying ? 0 : 2)
                        .frame(width: 64, height: 64)
                        .background(Color.white, in: Circle())
                        .foregroundStyle(.black)
                }
                .accessibilityLabel(isPlaying ? "暂停" : "播放")

                Button(action: next) {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 20))
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel("下一张")
            }
            .foregroundStyle(.white)

            GeometryReader { proxy in
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.82))
                            .frame(width: proxy.size.width * progress)
                    }
            }
            .frame(height: 3)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }

    private var photoTitle: String {
        guard let asset = currentAsset else { return "正在准备照片…" }
        guard let date = asset.creationDate else { return "一段珍藏的回忆" }
        return date.formatted(.dateTime.year().month(.wide).day())
    }

    private var photoSubtitle: String {
        guard !assets.isEmpty else { return "" }
        return "\(deck.position + 1) / \(assets.count)"
    }

    private func loadCurrentImage(in size: CGSize) async {
        guard let asset = currentAsset else { return }
        let scale = UIScreen.main.scale
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let image = await photoLibrary.image(for: asset, targetSize: targetSize)

        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            displayedImage = image
        }
    }

    private func runPlaybackTimer() async {
        progress = 0
        guard isPlaying, assets.count > 1 else { return }

        withAnimation(.linear(duration: interval)) {
            progress = 1
        }

        do {
            try await Task.sleep(for: .seconds(interval))
        } catch {
            return
        }

        guard !Task.isCancelled else { return }
        next()
    }

    private func next() {
        withAnimation(.easeInOut(duration: 0.2)) {
            deck.moveNext()
        }
    }

    private func previous() {
        withAnimation(.easeInOut(duration: 0.2)) {
            deck.movePrevious()
        }
    }
}

private struct PlaybackToken: Hashable {
    let position: Int
    let assetCount: Int
    let isPlaying: Bool
    let interval: Double
}
