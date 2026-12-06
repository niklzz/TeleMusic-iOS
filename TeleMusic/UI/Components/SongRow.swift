import SwiftUI

struct SongRow: View {
    let song: Song
    var isCurrent = false
    var showArtwork = true
    var number: Int? = nil

    @EnvironmentObject private var library: LibraryStore

    var body: some View {
        HStack(spacing: 12) {
            if let number {
                Text("\(number)")
                    .font(.system(size: 15))
                    .foregroundColor(.secondaryText)
                    .frame(width: 26)
            }
            if showArtwork {
                ArtworkView(url: song.artworkURL, size: 48, corner: 6)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 16))
                    .foregroundColor(isCurrent ? .accentPink : .white)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if song.isDownloaded {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.secondaryText)
                    }
                    Text(song.displayArtist)
                        .font(.system(size: 13))
                        .foregroundColor(.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if library.downloading.contains(song.id) {
                ProgressView().scaleEffect(0.7)
            }
            if isCurrent { PlayingIndicator() }
            if song.liked {
                Image(systemName: "heart.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.accentPink)
            }
        }
        .contentShape(Rectangle())
    }
}

/// The actions every song offers, for context menus and "…" buttons.
struct SongMenuItems: View {
    let song: Song
    var onAddToPlaylist: (Song) -> Void
    var removeFromPlaylist: (() -> Void)? = nil

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController

    var body: some View {
        Button { player.playNext(song) } label: { Label("Play Next", systemImage: "text.insert") }
        Button { player.addToQueue(song) } label: { Label("Play Last", systemImage: "text.append") }
        Divider()
        Button { library.toggleLike(song.id) } label: {
            Label(song.liked ? "Unlike" : "Like", systemImage: song.liked ? "heart.slash" : "heart")
        }
        Button { onAddToPlaylist(song) } label: { Label("Add to Playlist…", systemImage: "text.badge.plus") }
        if song.isDownloaded {
            Button(role: .destructive) { library.removeDownload(song.id) } label: {
                Label("Remove Download", systemImage: "trash")
            }
        } else {
            Button { library.download(song.id) } label: { Label("Download", systemImage: "arrow.down.circle") }
        }
        if let removeFromPlaylist {
            Button(role: .destructive, action: removeFromPlaylist) {
                Label("Remove from Playlist", systemImage: "minus.circle")
            }
        }
    }
}

/// Picks a playlist to add songs to, or makes a new one.
struct AddToPlaylistSheet: View {
    let songs: [Song]

    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Button {
                    newName = ""
                    naming = true
                } label: {
                    Label("New Playlist…", systemImage: "plus")
                        .foregroundColor(.accentPink)
                }
                .listRowBackground(Color.card)
                ForEach(library.playlists) { playlist in
                    Button {
                        library.add(songs.map { $0.id }, to: playlist.id)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            PlaylistCover(playlist: playlist, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name).foregroundColor(.white)
                                Text(Format.songCount(playlist.songIds.count))
                                    .font(.footnote).foregroundColor(.secondaryText)
                            }
                        }
                    }
                    .listRowBackground(Color.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .alert("New Playlist", isPresented: $naming) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    let id = library.createPlaylist(newName)
                    library.add(songs.map { $0.id }, to: id)
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A playlist's cover: its first song's artwork, or a note on a dark square.
struct PlaylistCover: View {
    let playlist: Playlist
    var size: CGFloat? = nil
    var corner: CGFloat = 6
    var small = true

    @EnvironmentObject private var library: LibraryStore

    var body: some View {
        let art = playlist.songIds.lazy.compactMap { library.song($0)?.artworkURL }.first
        if let art {
            ArtworkView(url: art, size: size, corner: corner, small: small)
        } else {
            ZStack {
                LinearGradient(colors: [Color(white: 0.25), Color(white: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note.list")
                    .font(.system(size: (size ?? 120) * 0.36, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
            }
            .frame(width: size, height: size)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
    }
}

/// The Liked Songs cover.
struct LikedCover: View {
    var size: CGFloat? = nil
    var corner: CGFloat = 6

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.accentPink, Color(red: 0.55, green: 0.12, blue: 0.3)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "heart.fill")
                .font(.system(size: (size ?? 120) * 0.38, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}
