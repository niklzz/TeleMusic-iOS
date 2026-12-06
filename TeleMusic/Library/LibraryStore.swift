import Foundation
import UIKit

/// The songs, playlists and synced chats, kept in SQLite and mirrored here for the UI.
@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published private(set) var songs: [Song] = []
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var syncedChats: [SyncedChat] = []
    @Published private(set) var syncStatus = ""
    @Published private(set) var isSyncing = false
    @Published private(set) var downloading: Set<String> = []
    @Published var downloadError: String?

    private let db: SQLiteDB
    private var positions: [String: Int] = [:]
    private var enriching = false

    static let musicFolder: URL = {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Music", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        db = SQLiteDB(path: support.appendingPathComponent("library.sqlite").path)
        createSchema()
        reloadSongs()
        reloadPlaylists()
        reloadChats()
    }

    private func createSchema() {
        db.exec("""
        CREATE TABLE IF NOT EXISTS songs(
            id TEXT PRIMARY KEY, chat_id INTEGER, message_id INTEGER, title TEXT, artist TEXT, album TEXT,
            duration INTEGER, file_name TEXT, mime TEXT, size INTEGER, date INTEGER, added_at REAL,
            artwork_url TEXT, artwork_checked INTEGER DEFAULT 0, liked INTEGER DEFAULT 0, liked_at REAL DEFAULT 0,
            local_file TEXT);
        CREATE INDEX IF NOT EXISTS songs_chat ON songs(chat_id);
        CREATE TABLE IF NOT EXISTS lyrics(song_id TEXT PRIMARY KEY, synced TEXT, plain TEXT, fetched_at REAL);
        CREATE TABLE IF NOT EXISTS playlists(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, created_at REAL);
        CREATE TABLE IF NOT EXISTS playlist_songs(playlist_id INTEGER, song_id TEXT, position INTEGER,
            PRIMARY KEY(playlist_id, song_id));
        CREATE TABLE IF NOT EXISTS chats(chat_id INTEGER PRIMARY KEY, title TEXT, last_sync REAL DEFAULT 0);
        """)
    }

    // MARK: Reading

    private func reloadSongs() {
        var loaded: [Song] = []
        db.query("""
        SELECT id, chat_id, message_id, title, artist, album, duration, file_name, mime, size, date, added_at,
               artwork_url, artwork_checked, liked, liked_at, local_file
        FROM songs ORDER BY added_at DESC, message_id DESC
        """) { row in
            loaded.append(Song(
                id: row.string(0) ?? "", chatId: row.int64(1), messageId: row.int64(2),
                title: row.string(3) ?? "", artist: row.string(4) ?? "", album: row.string(5) ?? "",
                duration: row.int(6), fileName: row.string(7) ?? "", mime: row.string(8) ?? "",
                size: row.int64(9), date: row.int(10), addedAt: row.double(11),
                artworkURL: row.string(12), artworkChecked: row.bool(13), liked: row.bool(14),
                likedAt: row.double(15), localFile: row.string(16)))
        }
        songs = loaded
        rebuildPositions()
    }

    private func rebuildPositions() {
        var map: [String: Int] = [:]
        for (index, song) in songs.enumerated() { map[song.id] = index }
        positions = map
    }

    private func reloadPlaylists() {
        var lists: [Playlist] = []
        db.query("SELECT id, name, created_at FROM playlists ORDER BY created_at DESC") { row in
            lists.append(Playlist(id: row.int64(0), name: row.string(1) ?? "", songIds: [], createdAt: row.double(2)))
        }
        for index in lists.indices {
            var ids: [String] = []
            db.query("SELECT song_id FROM playlist_songs WHERE playlist_id = ? ORDER BY position", [lists[index].id]) { row in
                if let id = row.string(0) { ids.append(id) }
            }
            lists[index].songIds = ids
        }
        playlists = lists
    }

    private func reloadChats() {
        var chats: [SyncedChat] = []
        db.query("SELECT chat_id, title, last_sync FROM chats ORDER BY title") { row in
            chats.append(SyncedChat(id: row.int64(0), title: row.string(1) ?? "", lastSync: row.double(2)))
        }
        syncedChats = chats
    }

    func song(_ id: String) -> Song? {
        guard let index = positions[id], songs.indices.contains(index) else { return nil }
        return songs[index]
    }

    func songs(in collection: SongCollection) -> [Song] {
        switch collection {
        case .all, .telegram:
            return songs
        case .liked:
            return songs.filter { $0.liked }.sorted { $0.likedAt > $1.likedAt }
        case .downloaded:
            return songs.filter { $0.isDownloaded }
        case .playlist(let id):
            guard let playlist = playlists.first(where: { $0.id == id }) else { return [] }
            return playlist.songIds.compactMap { song($0) }
        }
    }

    func playlist(_ id: Int64) -> Playlist? { playlists.first { $0.id == id } }

    nonisolated static func sorted(_ songs: [Song], by sort: SongSort) -> [Song] {
        switch sort {
        case .recent: return songs
        case .title: return songs.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return songs.sorted {
                let order = $0.displayArtist.localizedCaseInsensitiveCompare($1.displayArtist)
                return order == .orderedSame
                    ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                    : order == .orderedAscending
            }
        }
    }

    nonisolated static func filter(_ songs: [Song], query: String) -> [Song] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return songs }
        return songs.filter { song in
            let haystack = "\(song.title) \(song.artist) \(song.album)".lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    private func mutate(_ id: String, _ change: (inout Song) -> Void) {
        guard let index = positions[id], songs.indices.contains(index) else { return }
        change(&songs[index])
    }

    // MARK: Likes

    func toggleLike(_ id: String) {
        guard let current = song(id) else { return }
        let liked = !current.liked
        let now = Date().timeIntervalSince1970
        db.run("UPDATE songs SET liked = ?, liked_at = ? WHERE id = ?", [liked, now, id])
        mutate(id) {
            $0.liked = liked
            $0.likedAt = now
        }
    }

    func isLiked(_ id: String) -> Bool { song(id)?.liked ?? false }

    // MARK: Playlists

    @discardableResult
    func createPlaylist(_ name: String) -> Int64 {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        db.run("INSERT INTO playlists(name, created_at) VALUES(?, ?)",
               [trimmed.isEmpty ? "New Playlist" : trimmed, Date().timeIntervalSince1970])
        let id = db.lastInsertId
        reloadPlaylists()
        return id
    }

    func renamePlaylist(_ id: Int64, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        db.run("UPDATE playlists SET name = ? WHERE id = ?", [trimmed, id])
        reloadPlaylists()
    }

    func deletePlaylist(_ id: Int64) {
        db.run("DELETE FROM playlist_songs WHERE playlist_id = ?", [id])
        db.run("DELETE FROM playlists WHERE id = ?", [id])
        reloadPlaylists()
    }

    func add(_ songIds: [String], to playlistId: Int64) {
        var position = 0
        db.query("SELECT COALESCE(MAX(position), -1) FROM playlist_songs WHERE playlist_id = ?", [playlistId]) { row in
            position = row.int(0) + 1
        }
        db.transaction {
            for id in songIds {
                if db.run("INSERT OR IGNORE INTO playlist_songs(playlist_id, song_id, position) VALUES(?, ?, ?)",
                          [playlistId, id, position]) {
                    position += 1
                }
            }
        }
        reloadPlaylists()
    }

    func remove(_ songId: String, from playlistId: Int64) {
        db.run("DELETE FROM playlist_songs WHERE playlist_id = ? AND song_id = ?", [playlistId, songId])
        reloadPlaylists()
    }

    // MARK: Chats and sync

    /// Saves which chats are synced. Songs of chats taken off the list leave the library.
    func setSyncedChats(_ chats: [TGChat]) {
        let keep = Set(chats.map { $0.id })
        let removed = syncedChats.filter { !keep.contains($0.id) }
        db.transaction {
            for chat in removed {
                removeSongFiles(chatId: chat.id)
                db.run("DELETE FROM playlist_songs WHERE song_id IN (SELECT id FROM songs WHERE chat_id = ?)", [chat.id])
                db.run("DELETE FROM lyrics WHERE song_id IN (SELECT id FROM songs WHERE chat_id = ?)", [chat.id])
                db.run("DELETE FROM songs WHERE chat_id = ?", [chat.id])
                db.run("DELETE FROM chats WHERE chat_id = ?", [chat.id])
            }
            for chat in chats {
                db.run("INSERT INTO chats(chat_id, title, last_sync) VALUES(?, ?, 0) ON CONFLICT(chat_id) DO UPDATE SET title = excluded.title",
                       [chat.id, chat.title])
            }
        }
        reloadChats()
        if !removed.isEmpty {
            reloadSongs()
            reloadPlaylists()
        }
    }

    private func removeSongFiles(chatId: Int64) {
        for song in songs where song.chatId == chatId {
            if let file = song.localFile {
                try? FileManager.default.removeItem(at: Self.musicFolder.appendingPathComponent(file))
            }
        }
    }

    /// Reads new audio from every synced chat.
    func syncAll() {
        guard !isSyncing, TelegramService.shared.isReady, !syncedChats.isEmpty else { return }
        isSyncing = true
        syncStatus = "Syncing…"
        let chats = syncedChats
        Task {
            let background = UIApplication.shared.beginBackgroundTask(withName: "library-sync")
            var added = 0
            var failed = false
            for chat in chats {
                syncStatus = "Reading \(chat.title)…"
                do {
                    let count = try await syncChat(chat)
                    added += count
                    if count > 0 { reloadSongs() }
                } catch {
                    failed = true
                }
            }
            isSyncing = false
            if failed {
                syncStatus = "Some chats couldn't be read. Try again later."
            } else {
                syncStatus = added == 0 ? "Up to date" : "Added \(Format.songCount(added))"
            }
            UIApplication.shared.endBackgroundTask(background)
            enrichArtwork()
        }
    }

    private func syncChat(_ chat: SyncedChat) async throws -> Int {
        var known = Set<Int64>()
        db.query("SELECT message_id FROM songs WHERE chat_id = ?", [chat.id]) { row in known.insert(row.int64(0)) }
        let incremental = chat.lastSync > 0
        var added = 0
        for documents in [false, true] {
            var from: Int64 = 0
            while true {
                let page = try await TGApi.audioPage(chatId: chat.id, from: from, documents: documents)
                if page.rawCount == 0 { break }
                let fresh = page.items.filter { !known.contains($0.messageId) }
                if !fresh.isEmpty {
                    insert(fresh)
                    fresh.forEach { known.insert($0.messageId) }
                    added += fresh.count
                    syncStatus = "\(chat.title): \(Format.songCount(added)) new"
                }
                // After the first full read, stop once we reach songs we already have.
                if incremental && fresh.count < page.items.count { break }
                if page.next == 0 || page.next == from { break }
                from = page.next
            }
        }
        db.run("UPDATE chats SET last_sync = ? WHERE chat_id = ?", [Date().timeIntervalSince1970, chat.id])
        if let index = syncedChats.firstIndex(where: { $0.id == chat.id }) {
            syncedChats[index].lastSync = Date().timeIntervalSince1970
        }
        return added
    }

    private func insert(_ items: [TGAudio]) {
        db.transaction {
            for item in items {
                db.run("""
                INSERT OR IGNORE INTO songs(id, chat_id, message_id, title, artist, album, duration, file_name, mime, size, date, added_at)
                VALUES(?, ?, ?, ?, ?, '', ?, ?, ?, ?, ?, ?)
                """, [Song.makeId(chatId: item.chatId, messageId: item.messageId), item.chatId, item.messageId,
                      item.title, item.artist, item.duration, item.fileName, item.mime, item.size, item.date,
                      Double(item.date)])
            }
        }
    }

    func removeFromLibrary(_ id: String) {
        if let file = song(id)?.localFile {
            try? FileManager.default.removeItem(at: Self.musicFolder.appendingPathComponent(file))
        }
        db.run("DELETE FROM playlist_songs WHERE song_id = ?", [id])
        db.run("DELETE FROM lyrics WHERE song_id = ?", [id])
        db.run("DELETE FROM songs WHERE id = ?", [id])
        reloadSongs()
        reloadPlaylists()
    }

    // MARK: Downloads

    func localURL(for song: Song) -> URL? {
        guard let file = song.localFile else { return nil }
        let url = Self.musicFolder.appendingPathComponent(file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func download(_ id: String) {
        guard let song = song(id), !song.isDownloaded, !downloading.contains(id) else { return }
        downloading.insert(id)
        Task {
            defer { downloading.remove(id) }
            do {
                let file = try await TGApi.audioFile(chatId: song.chatId, messageId: song.messageId)
                let fileId = file.int("id")
                let path = try await TGApi.downloadWhole(fileId: fileId)
                let name = "\(song.id).\(song.fileExtension)"
                let target = Self.musicFolder.appendingPathComponent(name)
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: target)
                db.run("UPDATE songs SET local_file = ? WHERE id = ?", [name, id])
                mutate(id) { $0.localFile = name }
                // The song now lives in Music; Telegram's copy would only take the space twice.
                // Not while it's playing from that copy: the cache limit removes it later.
                if PlayerController.shared.current?.id != id {
                    await TGApi.deleteLocalFile(fileId: fileId)
                }
            } catch {
                downloadError = "Couldn't download \(song.title): \(TelegramService.friendly(error))"
            }
        }
    }

    func removeDownload(_ id: String) {
        guard let file = song(id)?.localFile else { return }
        try? FileManager.default.removeItem(at: Self.musicFolder.appendingPathComponent(file))
        db.run("UPDATE songs SET local_file = NULL WHERE id = ?", [id])
        mutate(id) { $0.localFile = nil }
    }

    func removeAllDownloads() {
        for song in songs where song.isDownloaded { removeDownload(song.id) }
    }

    func downloadsSize() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.musicFolder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(Int64(0)) { total, url in
            total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    // MARK: Artwork

    /// Looks up artwork for one song if it has none yet, and returns its URL.
    func artwork(for id: String) async -> String? {
        guard let current = song(id) else { return nil }
        if let url = current.artworkURL { return url }
        if current.artworkChecked { return nil }
        switch await ArtworkService.find(title: current.title, artist: current.artist) {
        case .found(let match):
            apply(match, to: id)
            return match.artwork
        case .notFound:
            apply(nil, to: id)
            return nil
        case .failed:
            return nil
        }
    }

    private func apply(_ match: ArtworkService.Match?, to id: String) {
        let album = match?.album ?? ""
        db.run("UPDATE songs SET artwork_url = ?, artwork_checked = 1, album = CASE WHEN album = '' THEN ? ELSE album END WHERE id = ?",
               [match?.artwork, album, id])
        mutate(id) {
            $0.artworkURL = match?.artwork
            $0.artworkChecked = true
            if $0.album.isEmpty { $0.album = album }
        }
    }

    /// Finds artwork for songs that have none, one at a time, in the background.
    func enrichArtwork(retryMissing: Bool = false) {
        guard MetadataPrivacy.artworkAllowed, !enriching else { return }
        if retryMissing {
            db.run("UPDATE songs SET artwork_checked = 0 WHERE artwork_url IS NULL")
            for index in songs.indices where songs[index].artworkURL == nil { songs[index].artworkChecked = false }
        }
        let pending = songs.filter { $0.artworkURL == nil && !$0.artworkChecked }.map { $0.id }
        guard !pending.isEmpty else { return }
        enriching = true
        Task {
            var failures = 0
            for id in pending {
                guard MetadataPrivacy.artworkAllowed else { break }
                guard let current = song(id), current.artworkURL == nil, !current.artworkChecked else { continue }
                switch await ArtworkService.find(title: current.title, artist: current.artist) {
                case .found(let match):
                    apply(match, to: id)
                    failures = 0
                case .notFound:
                    apply(nil, to: id)
                    failures = 0
                case .failed:
                    // Several failures in a row means no connection: stop, and try again next time.
                    failures += 1
                    if failures >= 5 {
                        enriching = false
                        return
                    }
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            enriching = false
        }
    }

    // MARK: Lyrics

    struct LyricsRecord {
        let synced: String?
        let plain: String?
    }

    func cachedLyrics(_ id: String) -> LyricsRecord? {
        var record: LyricsRecord?
        db.query("SELECT synced, plain FROM lyrics WHERE song_id = ?", [id]) { row in
            record = LyricsRecord(synced: row.string(0), plain: row.string(1))
        }
        return record
    }

    func saveLyrics(_ id: String, synced: String?, plain: String?) {
        db.run("INSERT OR REPLACE INTO lyrics(song_id, synced, plain, fetched_at) VALUES(?, ?, ?, ?)",
               [id, synced, plain, Date().timeIntervalSince1970])
    }

    func forgetLyrics(_ id: String) {
        db.run("DELETE FROM lyrics WHERE song_id = ?", [id])
    }
}
