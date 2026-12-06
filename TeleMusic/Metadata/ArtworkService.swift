import Foundation

/// Finds cover art on iTunes, then Deezer.
enum ArtworkService {
    struct Match {
        let artwork: String
        let album: String?
    }

    /// A failed lookup (no connection, a refused request) is told apart from "no artwork exists",
    /// so only the second one is remembered.
    enum Lookup {
        case found(Match)
        case notFound
        case failed
    }

    private enum Response {
        case ok(Any)
        case refused(Int)
        case failed
    }

    private static let gate = NSLock()
    private static var iTunesPausedUntil = Date.distantPast

    static func find(title: String, artist: String) async -> Lookup {
        guard MetadataPrivacy.artworkAllowed else { return .failed }
        let cleanTitle = clean(title)
        guard !cleanTitle.isEmpty else { return .notFound }
        var incomplete = false
        if gate.withLock({ Date() >= iTunesPausedUntil }) {
            switch await iTunes(title: cleanTitle, artist: artist) {
            case .found(let match): return .found(match)
            case .failed: incomplete = true
            case .notFound: break
            }
        } else {
            incomplete = true
        }
        switch await deezer(title: cleanTitle, artist: artist) {
        case .found(let match): return .found(match)
        case .failed: return .failed
        case .notFound: return incomplete ? .failed : .notFound
        }
    }

    /// A smaller copy of the same artwork, for rows.
    static func small(_ url: String) -> String {
        if url.contains("600x600bb") { return url.replacingOccurrences(of: "600x600bb", with: "200x200bb") }
        if url.contains("/1000x1000-") { return url.replacingOccurrences(of: "/1000x1000-", with: "/250x250-") }
        return url
    }

    private static func iTunes(title: String, artist: String) async -> Lookup {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: artist.isEmpty ? title : "\(artist) \(title)"),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "8")
        ]
        guard let url = components.url else { return .failed }
        let object: TDObject
        switch await fetch(url) {
        case .ok(let body):
            guard let parsed = body as? TDObject else { return .failed }
            object = parsed
        case .refused(let status):
            // iTunes allows about 20 searches a minute; past that it refuses for a while.
            if status == 403 || status == 429 {
                gate.withLock { iTunesPausedUntil = Date().addingTimeInterval(60) }
            }
            return .failed
        case .failed:
            return .failed
        }
        let results = object.objects("results")
        let best = results.first { matches($0.string("trackName"), title, $0.string("artistName"), artist) }
        guard let pick = best, !pick.string("artworkUrl100").isEmpty else { return .notFound }
        let art = pick.string("artworkUrl100").replacingOccurrences(of: "100x100bb", with: "600x600bb")
        let album = pick.string("collectionName")
        return .found(Match(artwork: art, album: album.isEmpty ? nil : album))
    }

    private static func deezer(title: String, artist: String) async -> Lookup {
        var components = URLComponents(string: "https://api.deezer.com/search")!
        let query = artist.isEmpty ? "track:\"\(title)\"" : "artist:\"\(artist)\" track:\"\(title)\""
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "limit", value: "8")]
        guard let url = components.url, case .ok(let body) = await fetch(url), let object = body as? TDObject else {
            return .failed
        }
        // Deezer reports its own limit as an error inside a normal answer.
        if object.object("error") != nil { return .failed }
        let results = object.objects("data")
        let best = results.first {
            matches($0.string("title"), title, $0.object("artist")?.string("name") ?? "", artist)
        }
        guard let album = best?.object("album") else { return .notFound }
        let art = album.string("cover_xl").isEmpty ? album.string("cover_big") : album.string("cover_xl")
        guard !art.isEmpty else { return .notFound }
        let name = album.string("title")
        return .found(Match(artwork: art, album: name.isEmpty ? nil : name))
    }

    private static func fetch(_ url: URL) async -> Response {
        guard MetadataPrivacy.artworkAllowed else { return .failed }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let result = try? await URLSession.shared.data(for: request),
              let http = result.1 as? HTTPURLResponse else { return .failed }
        guard http.statusCode == 200 else { return .refused(http.statusCode) }
        guard let body = JSON.parse(result.0) else { return .failed }
        return .ok(body)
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
