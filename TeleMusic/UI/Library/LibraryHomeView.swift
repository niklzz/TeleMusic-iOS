import SwiftUI

private enum LibraryFilter: String, CaseIterable {
    case playlists = "Playlists"
    case artists = "Artists"
    case albums = "Albums"
}

private enum LibraryOrder: String, CaseIterable {
    case standard = "Default"
    case recent = "Recently added"
    case alphabetical = "Alphabetical"
    case creator = "Creator"
}

/// One row (or tile) of the Library. Its id is also its pin key.
private struct LibraryEntry: Identifiable {
    enum Kind { case playlist, artist, album }

    let id: String
    let title: String
    let subtitle: String
    let kind: Kind
    let icon: String
    let tint: [Color]?
    let covers: [String]
    let creator: String
    let addedAt: Double
    let collection: SongCollection
    let playlistId: Int64?
}

/// The Library tab: one list of everything kept, built-in playlists too, with filters along the
/// top, a sort line, and a switch between a list and a grid. Pinned items come first.
struct LibraryHomeView: View {
    var openSearch: () -> Void

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerController
    @EnvironmentObject private var telegram: TelegramService
    @AppStorage("libraryFilter") private var filterRaw = ""
    @AppStorage("libraryOrder") private var orderRaw = LibraryOrder.standard.rawValue
    @AppStorage("libraryGrid") private var grid = false
    @AppStorage("libraryPins") private var pinsRaw = ""
    @State private var creating = false
    @State private var newName = ""
    @State private var renaming: Playlist?
    @State private var renameText = ""
    @State private var deleting: Playlist?
    @State private var showSettings = false

    private var filter: LibraryFilter? { LibraryFilter(rawValue: filterRaw) }
    private var order: LibraryOrder { LibraryOrder(rawValue: orderRaw) ?? .standard }
    private var pins: [String] { pinsRaw.split(separator: "\n").map(String.init) }

    var body: some View {
        let shown = shownEntries()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                header
                Section {
                    sortLine
                    if shown.isEmpty {
                        Text(emptyText)
                            .font(.system(size: 15))
                            .foregroundColor(Color.white.opacity(0.55))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 18)
                    }
                    if grid {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 16) {
                            ForEach(shown) { entry in
                                entryLink(entry) { tile(entry) }
                            }
                        }
                        .padding(.horizontal, 18)
                    } else {
                        ForEach(shown) { entry in
                            entryLink(entry) { row(entry) }
                        }
                    }
                } header: {
                    filterRow
                }
            }
        }
        .background(Color.black)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showSettings) { SettingsView() }
        .dockSpace()
        .alert("New Playlist", isPresented: $creating) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { library.createPlaylist(newName) }
        }
        .alert("Rename Playlist", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let renaming { library.renamePlaylist(renaming.id, to: renameText) }
            }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "this playlist")?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Playlist", role: .destructive) {
                if let deleting {
                    unpin("playlist:\(deleting.id)")
                    library.deletePlaylist(deleting.id)
                }
            }
        } message: {
            Text("The songs stay in your library.")
        }
    }

    // MARK: Entries

    private func entries() -> [LibraryEntry] {
        let all = library.songs
        let liked = all.filter { $0.liked }.sorted { $0.likedAt > $1.likedAt }
        let downloaded = all.filter { $0.isDownloaded }
        var list: [LibraryEntry] = [
            LibraryEntry(id: "page:songs", title: "Songs", subtitle: Format.songCount(all.count), kind: .playlist,
                         icon: "music.note", tint: [Color(hex: 0x6A5CFF), Color(hex: 0x2B1F8F)], covers: [],
                         creator: "You", addedAt: .greatestFiniteMagnitude, collection: .all, playlistId: nil),
            LibraryEntry(id: "smart:liked", title: "Liked Songs", subtitle: Format.songCount(liked.count), kind: .playlist,
                         icon: "heart.fill", tint: [Color(hex: 0xFF5F7E), Color(hex: 0x9C1F4A)], covers: [],
                         creator: "You", addedAt: 0, collection: .liked, playlistId: nil),
            LibraryEntry(id: "smart:telegram", title: "Telegram", subtitle: Format.songCount(all.count), kind: .playlist,
                         icon: "paperplane.fill", tint: [Color(hex: 0x2AA3DF), Color(hex: 0x1C4F7A)],
                         covers: Self.covers(all), creator: "Telegram", addedAt: 0, collection: .telegram, playlistId: nil),
            LibraryEntry(id: "smart:downloaded", title: "Downloads", subtitle: Format.songCount(downloaded.count), kind: .playlist,
                         icon: "arrow.down", tint: [Color(hex: 0x2FB39A), Color(hex: 0x11604F)], covers: [],
                         creator: "You", addedAt: 0, collection: .downloaded, playlistId: nil)
        ]
        for playlist in library.playlists.sorted(by: { $0.createdAt > $1.createdAt }) {
            let songs = playlist.songIds.compactMap { library.song($0) }
            list.append(LibraryEntry(id: "playlist:\(playlist.id)", title: playlist.name, subtitle: "Playlist", kind: .playlist,
                                     icon: "music.note.list", tint: nil, covers: Self.covers(songs), creator: "You",
                                     addedAt: playlist.createdAt, collection: .playlist(playlist.id), playlistId: playlist.id))
        }
        return list
    }

    /// Up to four different artworks, for a 2x2 cover.
    private static func covers(_ songs: [Song]) -> [String] {
        var seen = Set<String>()
        var picked: [String] = []
        for song in songs {
            guard let url = song.artworkURL, seen.insert(url).inserted else { continue }
            picked.append(url)
            if picked.count == 4 { break }
        }
        return picked
    }

    private func shownEntries() -> [LibraryEntry] {
        let picked = entries().filter { entry in
            switch filter {
            case nil: return true
            case .playlists: return entry.kind == .playlist
            case .artists: return entry.kind == .artist
            case .albums: return entry.kind == .album
            }
        }
        let sorted: [LibraryEntry]
        switch order {
        case .standard: sorted = picked
        case .recent: sorted = picked.sorted { $0.addedAt > $1.addedAt }
        case .alphabetical: sorted = picked.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .creator:
            sorted = picked.sorted {
                let byCreator = $0.creator.localizedCaseInsensitiveCompare($1.creator)
                return byCreator == .orderedSame
                    ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                    : byCreator == .orderedAscending
            }
        }
        let pinOrder = Dictionary(uniqueKeysWithValues: pins.enumerated().map { ($0.element, $0.offset) })
        let pinned = sorted.filter { pinOrder[$0.id] != nil }.sorted { pinOrder[$0.id]! < pinOrder[$1.id]! }
        return pinned + sorted.filter { pinOrder[$0.id] == nil }
    }

    private var emptyText: String {
        switch filter {
        case .artists: return "Artists you follow appear here."
        case .albums: return "Albums you add appear here."
        default: return "Songs and playlists you add appear here."
        }
    }

    private func togglePin(_ key: String) {
        var list = pins
        if let index = list.firstIndex(of: key) { list.remove(at: index) } else { list.append(key) }
        pinsRaw = list.joined(separator: "\n")
    }

    private func unpin(_ key: String) {
        pinsRaw = pins.filter { $0 != key }.joined(separator: "\n")
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { showSettings = true } label: { AccountBadge(name: telegram.accountName) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            HStack(spacing: 10) {
                Text("Library").font(.system(size: 34, weight: .bold))
                Spacer()
                headerButton("magnifyingglass", "Search Library", action: openSearch)
                headerButton("plus", "Create Playlist") {
                    newName = ""
                    creating = true
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 4)
        }
    }

    private func headerButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Every filter stays: tapping another switches to it, tapping the picked one again shows everything.
    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryFilter.allCases, id: \.self) { option in
                    let selected = filter == option
                    Button {
                        filterRaw = selected ? "" : option.rawValue
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(selected ? Color.accentPink : Color.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
        }
        .background(Color.black)
    }

    private var sortLine: some View {
        HStack {
            Menu {
                Picker("Sort by", selection: $orderRaw) {
                    ForEach(LibraryOrder.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(option.rawValue)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 14, weight: .semibold))
                    Text(order.rawValue).font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.vertical, 8)
            }
            Spacer()
            Button { grid.toggle() } label: {
                Image(systemName: grid ? "list.bullet" : "square.grid.2x2")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(grid ? "Show as list" : "Show as grid")
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
    }

    // MARK: Rows and tiles

    private func entryLink<Content: View>(_ entry: LibraryEntry, @ViewBuilder label: () -> Content) -> some View {
        NavigationLink {
            if entry.collection == .all {
                SongsListView()
            } else {
                CollectionDetailView(collection: entry.collection)
            }
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .contextMenu { menu(entry) }
    }

    private func row(_ entry: LibraryEntry) -> some View {
        HStack(spacing: 13) {
            EntryCover(entry: entry, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                subtitle(entry, size: 13)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }

    private func tile(_ entry: LibraryEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            EntryCover(entry: entry, size: nil)
            Text(entry.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .padding(.top, 7)
            subtitle(entry, size: 11.5)
                .padding(.top, 2)
        }
        .contentShape(Rectangle())
    }

    private func subtitle(_ entry: LibraryEntry, size: CGFloat) -> some View {
        HStack(spacing: 4) {
            if pins.contains(entry.id) {
                Image(systemName: "pin.fill")
                    .font(.system(size: size))
                    .foregroundColor(.accentPink)
                    .accessibilityLabel("Pinned")
            }
            Text(entry.subtitle)
                .font(.system(size: size))
                .foregroundColor(Color.white.opacity(0.55))
                .lineLimit(1)
        }
    }

    // MARK: Long-press menu

    @ViewBuilder
    private func menu(_ entry: LibraryEntry) -> some View {
        let songs = library.songs(in: entry.collection)
        if !songs.isEmpty {
            Button { player.play(songs) } label: { Label("Play", systemImage: "play.fill") }
            Button { player.playShuffled(songs) } label: { Label("Shuffle", systemImage: "shuffle") }
            Button {
                if player.current == nil {
                    player.play(songs)
                } else {
                    songs.reversed().forEach { player.playNext($0) }
                }
            } label: { Label("Add to Queue", systemImage: "text.insert") }
            Divider()
        }
        Button { togglePin(entry.id) } label: {
            Label(pins.contains(entry.id) ? "Unpin" : "Pin to Top", systemImage: pins.contains(entry.id) ? "pin.slash" : "pin")
        }
        if let id = entry.playlistId, let playlist = library.playlist(id) {
            Button {
                renameText = playlist.name
                renaming = playlist
            } label: { Label("Rename", systemImage: "pencil") }
            Divider()
            Button(role: .destructive) { deleting = playlist } label: {
                Label("Delete Playlist", systemImage: "trash")
            }
        }
    }
}

/// An entry's picture: a 2x2 grid of four covers, or one, or an icon on a coloured tile for the built-in ones.
private struct EntryCover: View {
    let entry: LibraryEntry
    let size: CGFloat?

    private var corner: CGFloat { size == nil ? 9 : 6 }

    var body: some View {
        Group {
            if entry.covers.count >= 4 {
                VStack(spacing: 0) {
                    HStack(spacing: 0) { cell(0); cell(1) }
                    HStack(spacing: 0) { cell(2); cell(3) }
                }
            } else if let first = entry.covers.first {
                ArtworkView(url: first, corner: 0, small: size != nil)
            } else {
                Rectangle()
                    .fill(entry.tint.map { LinearGradient(colors: $0, startPoint: .topLeading, endPoint: .bottomTrailing) }
                          ?? LinearGradient(colors: [Color.white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        GeometryReader { geometry in
                            Image(systemName: entry.icon)
                                .font(.system(size: geometry.size.width * 0.38, weight: .semibold))
                                .foregroundColor(entry.tint == nil ? .accentPink : .white)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
            }
        }
        .frame(width: size, height: size)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private func cell(_ index: Int) -> some View {
        ArtworkView(url: entry.covers[index], corner: 0)
    }
}

/// The round badge that opens Settings: the account's first letter.
struct AccountBadge: View {
    let name: String

    var body: some View {
        ZStack {
            Circle().fill(Color.accentPink)
            if let first = name.first {
                Text(String(first).uppercased())
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.white)
            }
        }
        .frame(width: 32, height: 32)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
