import Foundation

enum MetadataPrivacy {
    static let artworkKey = "allowOnlineArtwork"
    static let lyricsKey = "allowOnlineLyrics"

    static var artworkAllowed: Bool { UserDefaults.standard.bool(forKey: artworkKey) }
    static var lyricsAllowed: Bool { UserDefaults.standard.bool(forKey: lyricsKey) }
}
