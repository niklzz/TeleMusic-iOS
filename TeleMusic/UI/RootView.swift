import SwiftUI

enum AppTab: Hashable {
    case library, search, settings
}

struct RootView: View {
    @EnvironmentObject private var telegram: TelegramService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @AppStorage("didFinishSetup") private var didFinishSetup = false

    var body: some View {
        Group {
            if didFinishSetup {
                MainView()
            } else {
                WelcomeFlow { didFinishSetup = true }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.accentPink)
        .onChange(of: telegram.step) { step in
            if step == .ready { library.syncAll() }
        }
        .onReceive(library.$songs) { _ in player.refresh(from: library) }
    }
}

struct MainView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @State private var tab: AppTab = .library
    @State private var showPlayer = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                page(.library) { LibraryHomeView(openSettings: { tab = .settings }) }
                page(.search) { SearchView() }
                page(.settings) { SettingsView() }
            }
            FloatingDock(tab: $tab, showPlayer: $showPlayer)
        }
        .background(Color.black.ignoresSafeArea())
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .fullScreenCover(isPresented: $showPlayer) {
            NowPlayingView()
        }
        .alert("Download failed", isPresented: Binding(
            get: { library.downloadError != nil },
            set: { if !$0 { library.downloadError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.downloadError ?? "")
        }
    }

    /// Every tab keeps its own navigation history while another tab is showing.
    private func page<Content: View>(_ which: AppTab, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack { content() }
            .opacity(tab == which ? 1 : 0)
            .allowsHitTesting(tab == which)
            .accessibilityHidden(tab != which)
    }
}
