import Foundation

/// Online artwork and lyrics lookups: on until the user turns them off in Settings.
enum MetadataPrivacy {
    static let artworkKey = "allowOnlineArtwork"
    static let lyricsKey = "allowOnlineLyrics"

    static var artworkAllowed: Bool { UserDefaults.standard.object(forKey: artworkKey) as? Bool ?? true }
    static var lyricsAllowed: Bool { UserDefaults.standard.object(forKey: lyricsKey) as? Bool ?? true }
}
