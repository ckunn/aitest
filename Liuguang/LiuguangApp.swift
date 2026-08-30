import SwiftUI

@main
struct LiuguangApp: App {
    @StateObject private var photoLibrary = PhotoLibraryStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(photoLibrary)
                .preferredColorScheme(.dark)
        }
    }
}
