import Foundation

struct Song: Identifiable, Hashable {
    let id: String
    let chatId: Int64
    let messageId: Int64
    var title: String
    var artist: String
    var album: String
    var duration: Int
    var fileName: String
    var mime: String
    var size: Int64
    var date: Int
    var addedAt: Double
    var artworkURL: String?
    var artworkChecked: Bool
    var liked: Bool
    var likedAt: Double
    var localFile: String?

    static func makeId(chatId: Int64, messageId: Int64) -> String { "\(chatId)_\(messageId)" }

    var displayArtist: String { artist.isEmpty ? "Unknown Artist" : artist }

    var isDownloaded: Bool { localFile != nil }

    /// The file extension the audio is in.
    var fileExtension: String {
        let ext = (fileName as NSString).pathExtension.lowercased()
        if !ext.isEmpty { return ext }
        switch mime.lowercased() {
        case "audio/mp4", "audio/x-m4a", "audio/m4a", "audio/aac": return "m4a"
        case "audio/flac", "audio/x-flac": return "flac"
        case "audio/wav", "audio/x-wav": return "wav"
        default: return "mp3"
        }
    }
}

struct Playlist: Identifiable, Hashable {
    let id: Int64
    var name: String
    var songIds: [String]
    var createdAt: Double
}

struct SyncedChat: Identifiable, Hashable {
    let id: Int64
    var title: String
    var lastSync: Double
}

enum SongCollection: Hashable {
    case all
    case telegram
    case liked
    case downloaded
    case playlist(Int64)
}

enum SongSort: String, CaseIterable, Identifiable {
    case recent = "Recently Added"
    case title = "Title"
    case artist = "Artist"
    var id: String { rawValue }
}
