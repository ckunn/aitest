import Photos
import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var photoLibrary: PhotoLibraryStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if photoLibrary.canReadPhotos {
                AlbumGridView()
            } else {
                PhotoLibraryAccessView(status: photoLibrary.authorizationStatus)
            }
        }
        .background(Color.liuguangBackground.ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                photoLibrary.refreshAuthorization()
            }
        }
    }
}

private struct PhotoLibraryAccessView: View {
    @EnvironmentObject private var photoLibrary: PhotoLibraryStore
    let status: PHAuthorizationStatus

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 190, height: 230)
                    .rotationEffect(.degrees(-7))

                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.liuguangTerracotta, .liuguangOlive],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 190, height: 230)
                    .rotationEffect(.degrees(5))
                    .overlay {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 52, weight: .thin))
                            .foregroundStyle(.white.opacity(0.86))
                    }
            }
            .padding(.bottom, 52)

            Text("让照片再次与你相遇")
                .font(.system(size: 33, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)

            Text(accessMessage)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.top, 16)
                .padding(.horizontal, 42)

            Button(action: primaryAction) {
                Label(buttonTitle, systemImage: buttonIcon)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(Color.white)
                    .foregroundStyle(Color.liuguangBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .padding(.top, 34)
            .padding(.horizontal, 28)

            Label("照片仅在这台设备上读取", systemImage: "lock.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.tertiary)
                .padding(.top, 20)

            Spacer()
        }
        .foregroundStyle(.white)
    }

    private var accessMessage: String {
        switch status {
        case .denied, .restricted:
            "需要照片访问权限才能读取你的相册。\n请前往系统设置允许访问。"
        default:
            "选择一个相册，流光会随机播放其中的照片。\n无需上传，也没有云端。"
        }
    }

    private var buttonTitle: String {
        switch status {
        case .denied, .restricted:
            "前往系统设置"
        default:
            "允许访问照片"
        }
    }

    private var buttonIcon: String {
        switch status {
        case .denied, .restricted:
            "gear"
        default:
            "photo.stack"
        }
    }

    private func primaryAction() {
        switch status {
        case .denied, .restricted:
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        default:
            Task {
                await photoLibrary.requestAccess()
            }
        }
    }
}

extension Color {
    static let liuguangBackground = Color(red: 0.075, green: 0.078, blue: 0.068)
    static let liuguangSurface = Color(red: 0.12, green: 0.125, blue: 0.11)
    static let liuguangTerracotta = Color(red: 0.73, green: 0.38, blue: 0.24)
    static let liuguangOlive = Color(red: 0.31, green: 0.36, blue: 0.28)
}
