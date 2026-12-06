import SwiftUI

struct LibraryHomeView: View {
    var openSettings: () -> Void

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @EnvironmentObject private var telegram: TelegramService
    @State private var playlistTarget: Song?

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    row("Playlists", "music.note.list") { PlaylistsView() }
                    row("Liked Songs", "heart") { CollectionDetailView(collection: .liked) }
                    row("Songs", "music.note") { SongsListView() }
                    row("Downloaded", "arrow.down.circle", last: true) { CollectionDetailView(collection: .downloaded) }
                }
                .padding(.top, 4)

                if library.isSyncing || !library.syncStatus.isEmpty && library.songs.isEmpty {
                    HStack(spacing: 8) {
                        if library.isSyncing { ProgressView().tint(.secondaryText) }
                        Text(library.syncStatus).font(.footnote).foregroundColor(.secondaryText)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                }

                if library.songs.isEmpty {
                    emptyState
                } else {
                    Text("Recently Added")
                        .font(.system(size: 22, weight: .bold))
                        .padding(.horizontal, 20)
                        .padding(.top, 28)
                        .padding(.bottom, 12)
                    let recent = Array(library.songs.prefix(24))
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(Array(recent.enumerated()), id: \.element.id) { offset, song in
                            Button { player.play(recent, startAt: offset) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ArtworkView(url: song.artworkURL, corner: 8, small: false)
                                    Text(song.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                    Text(song.displayArtist).font(.system(size: 13)).foregroundColor(.secondaryText).lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu { SongMenuItems(song: song, onAddToPlaylist: { playlistTarget = $0 }) }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .background(Color.black)
        .navigationTitle("Library")
        .refreshable { library.syncAll() }
        .dockSpace()
        .sheet(item: $playlistTarget) { AddToPlaylistSheet(songs: [$0]) }
    }

    private func row<Destination: View>(_ title: String, _ icon: String, last: Bool = false,
                                        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundColor(.accentPink)
                        .frame(width: 28)
                    Text(title).font(.system(size: 20))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.3))
                }
                .padding(.vertical, 12)
                if !last {
                    Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.leading, 42)
                }
            }
            .padding(.horizontal, 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "paperplane.fill")
                .font(.system(size: 40))
                .foregroundColor(.accentPink)
            if !telegram.isReady {
                Text("Connect Telegram").font(.title3.bold())
                Text("Sign in and pick the chats and channels that hold your music.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondaryText)
                Button("Open Settings", action: openSettings)
                    .buttonStyle(.borderedProminent)
            } else if library.syncedChats.isEmpty {
                Text("No chats picked yet").font(.title3.bold())
                Text("Choose the chats and channels to read music from.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondaryText)
                NavigationLink("Choose Chats") { ChatPickerView() }
                    .buttonStyle(.borderedProminent)
            } else if library.isSyncing {
                Text("Reading your chats…").font(.title3.bold())
            } else {
                Text("No songs found").font(.title3.bold())
                Text("The chats you picked have no audio yet.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondaryText)
                Button("Sync Again") { library.syncAll() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 36)
        .padding(.top, 60)
    }
}
