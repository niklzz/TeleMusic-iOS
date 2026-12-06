import SwiftUI

/// A playlist, Liked Songs or Downloaded: a centred cover on a page coloured from it, then the songs.
struct CollectionDetailView: View {
    let collection: SongCollection

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @Environment(\.dismiss) private var dismiss
    @State private var playlistTarget: Song?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmDelete = false

    private var playlist: Playlist? {
        if case .playlist(let id) = collection { return library.playlist(id) }
        return nil
    }

    private var title: String {
        switch collection {
        case .all: return "Songs"
        case .telegram: return "Telegram"
        case .liked: return "Liked Songs"
        case .downloaded: return "Downloads"
        case .playlist: return playlist?.name ?? "Playlist"
        }
    }

    var body: some View {
        let songs = library.songs(in: collection)
        let currentId = player.current?.id
        let tintURL: String? = collection == .liked ? nil : songs.lazy.compactMap { $0.artworkURL }.first

        ScrollView {
            VStack(spacing: 0) {
                header(songs: songs)
                LazyVStack(spacing: 0) {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { offset, song in
                        Button { player.play(songs, startAt: offset) } label: {
                            SongRow(song: song, isCurrent: song.id == currentId)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            SongMenuItems(song: song, onAddToPlaylist: { playlistTarget = $0 },
                                          removeFromPlaylist: removeAction(for: song))
                        }
                    }
                }
                if songs.isEmpty {
                    Text(emptyText)
                        .foregroundColor(.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(40)
                }
            }
        }
        .background(
            TintBackground(url: tintURL, fallback: collection == .liked ? Color.accentPink.opacity(0.7) : Color(white: 0.16))
                .ignoresSafeArea()
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if let playlist {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            newName = playlist.name
                            renaming = true
                        } label: { Label("Rename", systemImage: "pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete Playlist", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .dockSpace()
        .sheet(item: $playlistTarget) { AddToPlaylistSheet(songs: [$0]) }
        .alert("Rename Playlist", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { if let playlist { library.renamePlaylist(playlist.id, to: newName) } }
        }
        .confirmationDialog("Delete this playlist?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Playlist", role: .destructive) {
                if let playlist {
                    dismiss()
                    library.deletePlaylist(playlist.id)
                }
            }
        } message: {
            Text("The songs stay in your library.")
        }
    }

    private var emptyText: String {
        switch collection {
        case .liked: return "Songs you like show up here.\nTap ♥ in the player, or hold a song."
        case .downloaded: return "Downloaded songs play without a connection.\nHold a song and choose Download."
        case .playlist: return "This playlist is empty.\nHold a song and choose Add to Playlist."
        case .all: return "No songs yet."
        case .telegram: return "Songs from the chats you sync show up here."
        }
    }

    private func removeAction(for song: Song) -> (() -> Void)? {
        guard let playlist else { return nil }
        return { library.remove(song.id, from: playlist.id) }
    }

    @ViewBuilder
    private func header(songs: [Song]) -> some View {
        VStack(spacing: 6) {
            Group {
                switch collection {
                case .liked:
                    LikedCover(size: 240, corner: 12)
                case .playlist:
                    if let playlist { PlaylistCover(playlist: playlist, size: 240, corner: 12, small: false) }
                default:
                    ArtworkView(url: songs.first?.artworkURL, size: 240, corner: 12, small: false)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 10)

            Text(title)
                .font(.system(size: 22, weight: .bold))
                .multilineTextAlignment(.center)
            Text(subtitle(songs))
                .font(.system(size: 14))
                .foregroundColor(Color.white.opacity(0.65))
            PlayShuffleButtons(songs: songs)
                .padding(.top, 12)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private func subtitle(_ songs: [Song]) -> String {
        let seconds = songs.reduce(0) { $0 + $1.duration }
        let minutes = seconds / 60
        if minutes == 0 { return Format.songCount(songs.count) }
        let length = minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min"
        return "\(Format.songCount(songs.count)), \(length)"
    }
}

struct PlaylistsView: View {
    @EnvironmentObject private var library: LibraryStore
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        List {
            Button {
                newName = ""
                naming = true
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.raised)
                        Image(systemName: "plus").font(.system(size: 22, weight: .medium)).foregroundColor(.accentPink)
                    }
                    .frame(width: 56, height: 56)
                    Text("New Playlist…").font(.system(size: 17)).foregroundColor(.accentPink)
                }
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.black)
            .listRowSeparatorTint(Color.hairline)

            ForEach(library.playlists) { playlist in
                NavigationLink {
                    CollectionDetailView(collection: .playlist(playlist.id))
                } label: {
                    HStack(spacing: 14) {
                        PlaylistCover(playlist: playlist, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name).font(.system(size: 17)).lineLimit(1)
                            Text(Format.songCount(playlist.songIds.count))
                                .font(.system(size: 13)).foregroundColor(.secondaryText)
                        }
                    }
                }
                .listRowBackground(Color.black)
                .listRowSeparatorTint(Color.hairline)
                .swipeActions {
                    Button(role: .destructive) { library.deletePlaylist(playlist.id) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .darkList()
        .navigationTitle("Playlists")
        .dockSpace()
        .alert("New Playlist", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { library.createPlaylist(newName) }
        }
    }
}
