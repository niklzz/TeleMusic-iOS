import SwiftUI

/// Square cover art with a placeholder note while it loads (or when there is none).
struct ArtworkView: View {
    let url: String?
    var size: CGFloat? = nil
    var corner: CGFloat = 6
    var small = true

    @State private var image: UIImage?

    private var address: String? {
        guard let url else { return nil }
        return small ? ArtworkService.small(url) : url
    }

    var body: some View {
        Rectangle()
            .fill(Color.raised)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: (size ?? 120) * 0.38, weight: .medium))
                        .foregroundColor(.white.opacity(0.35))
                }
            }
            .frame(width: size, height: size)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .task(id: address) {
            guard let address else {
                image = nil
                return
            }
            if let cached = ImageCache.shared.cached(address) {
                image = cached
                return
            }
            image = nil
            let loaded = await ImageCache.shared.load(address)
            if !Task.isCancelled { image = loaded }
        }
    }
}

/// A page background coloured from artwork: the artwork's colour at the top, fading to black.
struct TintBackground: View {
    let url: String?
    var height: CGFloat = 520
    var fallback: Color = Color(white: 0.16)

    @State private var tint: Color?

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [tint ?? fallback, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: height)
            Color.black
        }
        .animation(.easeOut(duration: 0.35), value: tint)
        .task(id: url) {
            guard let url else {
                tint = nil
                return
            }
            if let cached = ImageCache.shared.cachedTint(url) {
                tint = Color(cached)
                return
            }
            if let found = await ImageCache.shared.tint(url), !Task.isCancelled { tint = Color(found) }
        }
    }
}

/// Small animated bars shown next to the song that is playing.
struct PlayingIndicator: View {
    var body: some View {
        Image(systemName: "speaker.wave.2.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.accentPink)
    }
}
