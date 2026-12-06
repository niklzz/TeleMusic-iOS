import SwiftUI

@main
struct TeleMusicApp: App {
    @StateObject private var telegram = TelegramService.shared
    @StateObject private var library = LibraryStore.shared
    @StateObject private var player = PlayerController.shared

    init() {
        URLCache.shared = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 300 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(telegram)
                .environmentObject(library)
                .environmentObject(player)
                .onAppear {
                    telegram.startIfPossible()
                    library.enrichArtwork()
                }
        }
    }
}
