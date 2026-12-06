import Foundation

/// Finds cover art on iTunes, then Deezer.
enum ArtworkService {
    struct Match {
        let artwork: String
        let album: String?
    }

    static func find(title: String, artist: String) async -> Match? {
        let cleanTitle = clean(title)
        guard !cleanTitle.isEmpty else { return nil }
        if let match = await iTunes(title: cleanTitle, artist: artist) { return match }
        return await deezer(title: cleanTitle, artist: artist)
    }

    /// A smaller copy of the same artwork, for rows.
    static func small(_ url: String) -> String {
        if url.contains("600x600bb") { return url.replacingOccurrences(of: "600x600bb", with: "200x200bb") }
        if url.contains("/1000x1000-") { return url.replacingOccurrences(of: "/1000x1000-", with: "/250x250-") }
        return url
    }

    private static func iTunes(title: String, artist: String) async -> Match? {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: artist.isEmpty ? title : "\(artist) \(title)"),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "8")
        ]
        guard let url = components.url, let object = await fetch(url) as? TDObject else { return nil }
        let results = object.objects("results")
        let best = results.first { matches($0.string("trackName"), title, $0.string("artistName"), artist) }
        guard let pick = best, !pick.string("artworkUrl100").isEmpty else { return nil }
        let art = pick.string("artworkUrl100").replacingOccurrences(of: "100x100bb", with: "600x600bb")
        let album = pick.string("collectionName")
        return Match(artwork: art, album: album.isEmpty ? nil : album)
    }

    private static func deezer(title: String, artist: String) async -> Match? {
        var components = URLComponents(string: "https://api.deezer.com/search")!
        let query = artist.isEmpty ? "track:\"\(title)\"" : "artist:\"\(artist)\" track:\"\(title)\""
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "limit", value: "8")]
        guard let url = components.url, let object = await fetch(url) as? TDObject else { return nil }
        let results = object.objects("data")
        let best = results.first {
            matches($0.string("title"), title, $0.object("artist")?.string("name") ?? "", artist)
        }
        guard let album = best?.object("album") else { return nil }
        let art = album.string("cover_xl").isEmpty ? album.string("cover_big") : album.string("cover_xl")
        guard !art.isEmpty else { return nil }
        let name = album.string("title")
        return Match(artwork: art, album: name.isEmpty ? nil : name)
    }

    private static func fetch(_ url: URL) async -> Any? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let result = try? await URLSession.shared.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return JSON.parse(result.0)
    }

    private static func matches(_ foundTitle: String, _ title: String, _ foundArtist: String, _ artist: String) -> Bool {
        let a = normalize(clean(foundTitle)), b = normalize(title)
        guard !a.isEmpty, !b.isEmpty, a.contains(b) || b.contains(a) else { return false }
        if artist.isEmpty { return true }
        let x = normalize(foundArtist), y = normalize(artist)
        return x.contains(y) || y.contains(x) || x.isEmpty
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }

    /// Drops "(Official Video)", "[Lyrics]", "feat. …" and file-name noise from a title.
    static func clean(_ title: String) -> String {
        var text = title
        for pattern in ["\\([^)]*\\)", "\\[[^\\]]*\\]", "(?i)\\s(feat|ft)\\.?\\s.*$", "(?i)\\.(mp3|m4a|flac|wav)$"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
