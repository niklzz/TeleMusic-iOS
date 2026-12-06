import SwiftUI

/// The floating bottom dock: the mini player over the tabs, on one rounded glass card.
struct FloatingDock: View {
    @Binding var tab: AppTab
    @Binding var showPlayer: Bool
    @EnvironmentObject private var player: PlayerController
    @Namespace private var indicator

    var body: some View {
        VStack(spacing: 0) {
            if player.current != nil {
                MiniPlayerBar { showPlayer = true }
                Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.horizontal, 14)
            }
            HStack(spacing: 6) {
                tabButton(.library, "Library", "square.stack.fill")
                tabButton(.search, "Search", "magnifyingglass")
                tabButton(.settings, "Settings", "gearshape.fill")
            }
            .padding(5)
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black.opacity(0.25)))
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.5))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.current != nil)
    }

    private func tabButton(_ which: AppTab, _ label: String, _ icon: String) -> some View {
        let selected = tab == which
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) { tab = which }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(label).font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundColor(selected ? .white : Color.white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background {
                if selected {
                    Capsule().fill(Color.white.opacity(0.14))
                        .matchedGeometryEffect(id: "tab", in: indicator)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct MiniPlayerBar: View {
    var onOpen: () -> Void
    @EnvironmentObject private var player: PlayerController

    var body: some View {
        if let song = player.current {
            HStack(spacing: 10) {
                ArtworkView(url: song.artworkURL, size: 40, corner: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(player.errorText ?? song.displayArtist)
                        .font(.system(size: 13))
                        .foregroundColor(player.errorText == nil ? .secondaryText : .accentPink)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { player.togglePlay() } label: {
                    ZStack {
                        if player.isLoading && !player.isPlaying {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 21))
                        }
                    }
                    .frame(width: 40, height: 40)
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 19))
                        .frame(width: 40, height: 40)
                }
                .disabled(!player.hasNext)
            }
            .foregroundColor(.white)
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .gesture(DragGesture(minimumDistance: 20).onEnded { value in
                if value.translation.height < -30 { onOpen() }
            })
        }
    }
}
