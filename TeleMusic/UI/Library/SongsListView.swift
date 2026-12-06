import SwiftUI

/// Every song in the library, with search and sorting.
struct SongsListView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @AppStorage("songSort") private var sortRaw = SongSort.recent.rawValue
    @State private var query = ""
    @State private var playlistTarget: Song?

    private var sort: SongSort { SongSort(rawValue: sortRaw) ?? .recent }

    var body: some View {
        let shown = LibraryStore.filter(LibraryStore.sorted(library.songs, by: sort), query: query)
        let currentId = player.current?.id
        List {
            if query.isEmpty && !shown.isEmpty {
                PlayShuffleButtons(songs: shown)
                    .listRowBackground(Color.black)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 10, trailing: 20))
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { offset, song in
                Button { player.play(shown, startAt: offset) } label: {
                    SongRow(song: song, isCurrent: song.id == currentId)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.black)
                .listRowSeparatorTint(Color.hairline)
                .contextMenu { SongMenuItems(song: song, onAddToPlaylist: { playlistTarget = $0 }) }
                .swipeActions(edge: .leading) {
                    Button { library.toggleLike(song.id) } label: {
                        Image(systemName: song.liked ? "heart.slash" : "heart.fill")
                    }
                    .tint(.accentPink)
                }
                .swipeActions(edge: .trailing) {
                    Button { player.playNext(song) } label: { Image(systemName: "text.insert") }
                        .tint(.indigo)
                    Button { playlistTarget = song } label: { Image(systemName: "text.badge.plus") }
                        .tint(.gray)
                }
            }
            if shown.isEmpty {
                Text(query.isEmpty ? "No songs yet." : "No songs match “\(query)”.")
                    .foregroundColor(.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                    .listRowBackground(Color.black)
                    .listRowSeparator(.hidden)
            }
        }
        .darkList()
        .navigationTitle("Songs")
        .searchable(text: $query, prompt: "Find in Songs")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("Sort By", selection: $sortRaw) {
                        ForEach(SongSort.allCases) { option in
                            Text(option.rawValue).tag(option.rawValue)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
            }
        }
        .dockSpace()
        .sheet(item: $playlistTarget) { AddToPlaylistSheet(songs: [$0]) }
    }
}

/// The Play and Shuffle buttons at the top of a list of songs.
struct PlayShuffleButtons: View {
    let songs: [Song]
    @EnvironmentObject private var player: PlayerController

    var body: some View {
        HStack(spacing: 14) {
            button("Play", "play.fill") { player.play(songs) }
            button("Shuffle", "shuffle") { player.playShuffled(songs) }
        }
    }

    private func button(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.accentPink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .disabled(songs.isEmpty)
    }
}
