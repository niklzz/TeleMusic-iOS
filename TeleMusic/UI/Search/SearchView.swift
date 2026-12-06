import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @State private var query = ""
    @State private var playlistTarget: Song?

    var body: some View {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let songs = trimmed.isEmpty ? [] : Array(LibraryStore.filter(library.songs, query: trimmed).prefix(200))
        let playlists = trimmed.isEmpty ? [] : library.playlists.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
        let currentId = player.current?.id

        List {
            if trimmed.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 36)).foregroundColor(.secondaryText)
                    Text("Search your songs, artists, albums and playlists.")
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
                .listRowBackground(Color.black)
                .listRowSeparator(.hidden)
            }
            if !playlists.isEmpty {
                Section {
                    ForEach(playlists) { playlist in
                        NavigationLink {
                            CollectionDetailView(collection: .playlist(playlist.id))
                        } label: {
                            HStack(spacing: 12) {
                                PlaylistCover(playlist: playlist, size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name).lineLimit(1)
                                    Text("Playlist").font(.system(size: 13)).foregroundColor(.secondaryText)
                                }
                            }
                        }
                        .listRowBackground(Color.black)
                    }
                } header: {
                    Text("Playlists").font(.headline).foregroundColor(.white)
                }
            }
            if !songs.isEmpty {
                Section {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { offset, song in
                        Button { player.play(songs, startAt: offset) } label: {
                            SongRow(song: song, isCurrent: song.id == currentId)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.black)
                        .listRowSeparatorTint(Color.hairline)
                        .contextMenu { SongMenuItems(song: song, onAddToPlaylist: { playlistTarget = $0 }) }
                    }
                } header: {
                    Text("Songs").font(.headline).foregroundColor(.white)
                }
            }
            if !trimmed.isEmpty && songs.isEmpty && playlists.isEmpty {
                Text("Nothing matches “\(trimmed)”.")
                    .foregroundColor(.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                    .listRowBackground(Color.black)
                    .listRowSeparator(.hidden)
            }
        }
        .darkList()
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Songs, artists, playlists")
        .autocorrectionDisabled()
        .dockSpace()
        .sheet(item: $playlistTarget) { AddToPlaylistSheet(songs: [$0]) }
    }
}
