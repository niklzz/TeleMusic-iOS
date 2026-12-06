import AVKit
import MediaPlayer
import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject private var player: PlayerController
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var dragOffset: CGFloat = 0
    @State private var playlistTarget: Song?

    var body: some View {
        ZStack {
            TintBackground(url: player.current?.artworkURL, height: 900)
                .ignoresSafeArea()
            if let song = player.current {
                content(song)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .offset(y: dragOffset)
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in dragOffset = max(0, value.translation.height) }
                .onEnded { value in
                    if value.translation.height > 140 || value.predictedEndTranslation.height > 380 {
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { dragOffset = 0 }
                    }
                },
            // While lyrics scroll, only the handle at the top closes the player.
            including: showLyrics ? .subviews : .all
        )
        .sheet(item: $playlistTarget) { AddToPlaylistSheet(songs: [$0]) }
        .sheet(isPresented: $showQueue) { QueueSheet() }
    }

    @ViewBuilder
    private func content(_ song: Song) -> some View {
        let liked = library.isLiked(song.id)
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: 38, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 18)
                .onTapGesture { dismiss() }

            if showLyrics {
                HStack(spacing: 12) {
                    ArtworkView(url: song.artworkURL, size: 56, corner: 6)
                    titleBlock(song)
                    likeButton(song, liked: liked)
                }
                .padding(.bottom, 8)
                LyricsView(song: song, clock: player.clock)
                    .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                ArtworkView(url: song.artworkURL, corner: 12, small: false)
                    .scaleEffect(player.isPlaying ? 1 : 0.86)
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: player.isPlaying)
                    .padding(.horizontal, 6)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    titleBlock(song)
                    likeButton(song, liked: liked)
                    Menu {
                        SongMenuItems(song: song, onAddToPlaylist: { playlistTarget = $0 })
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .bold))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                }
                .padding(.bottom, 18)
            }

            if let error = player.errorText {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.accentPink.opacity(0.8)))
                    .padding(.bottom, 8)
            }

            PlaybackProgress(clock: player.clock)
            controls
                .padding(.vertical, 18)
            VolumeSlider()
                .frame(height: 34)
            bottomRow
                .padding(.top, 12)
                .padding(.bottom, 8)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 26)
    }

    private func titleBlock(_ song: Song) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(song.title)
                .font(.system(size: 20, weight: .semibold))
                .lineLimit(1)
            Text(song.displayArtist)
                .font(.system(size: 18))
                .foregroundColor(Color.white.opacity(0.65))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func likeButton(_ song: Song, liked: Bool) -> some View {
        Button { library.toggleLike(song.id) } label: {
            Image(systemName: liked ? "heart.fill" : "heart")
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(liked ? .accentPink : .white)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
    }

    private var controls: some View {
        HStack {
            Spacer()
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 32))
            }
            Spacer()
            Button { player.togglePlay() } label: {
                ZStack {
                    if player.isLoading && !player.isPlaying {
                        ProgressView().tint(.white).scaleEffect(1.6)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 46))
                    }
                }
                .frame(width: 70, height: 70)
            }
            Spacer()
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 32))
            }
            .disabled(!player.hasNext)
            .opacity(player.hasNext ? 1 : 0.4)
            Spacer()
        }
        .buttonStyle(.plain)
    }

    private var bottomRow: some View {
        HStack {
            toggle(icon: "shuffle", on: player.shuffle) { player.toggleShuffle() }
            Spacer()
            toggle(icon: showLyrics ? "quote.bubble.fill" : "quote.bubble", on: showLyrics) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showLyrics.toggle() }
            }
            Spacer()
            RoutePicker().frame(width: 36, height: 36)
            Spacer()
            toggle(icon: "list.bullet", on: false) { showQueue = true }
            Spacer()
            toggle(icon: player.repeatMode == .one ? "repeat.1" : "repeat", on: player.repeatMode != .off) {
                player.cycleRepeat()
            }
        }
    }

    private func toggle(icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(on ? .accentPink : Color.white.opacity(0.7))
                .frame(width: 36, height: 36)
                .background(Circle().fill(on ? Color.white.opacity(0.14) : Color.clear))
        }
        .buttonStyle(.plain)
    }
}

/// The scrubber with elapsed and remaining time.
struct PlaybackProgress: View {
    @ObservedObject var clock: PlaybackClock
    @EnvironmentObject private var player: PlayerController
    @State private var scrubbing: Double?

    var body: some View {
        let duration = max(player.duration, 1)
        let time = scrubbing ?? clock.time
        let fraction = min(max(time / duration, 0), 1)
        VStack(spacing: 6) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25))
                    Capsule().fill(Color.white.opacity(scrubbing == nil ? 0.85 : 1))
                        .frame(width: geometry.size.width * fraction)
                }
                .frame(height: scrubbing == nil ? 6 : 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let x = min(max(value.location.x / max(geometry.size.width, 1), 0), 1)
                            scrubbing = x * duration
                        }
                        .onEnded { _ in
                            if let target = scrubbing { player.seek(to: target) }
                            scrubbing = nil
                        }
                )
                .animation(.easeOut(duration: 0.15), value: scrubbing == nil)
            }
            .frame(height: 22)
            HStack {
                Text(Format.time(time))
                Spacer()
                Text("-" + Format.time(max(duration - time, 0)))
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundColor(Color.white.opacity(0.6))
        }
    }
}

/// The system volume slider.
struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.tintColor = .white
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

/// AirPlay and Bluetooth output picker.
struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor.white.withAlphaComponent(0.7)
        view.activeTintColor = UIColor(red: 0xE6 / 255, green: 0x43 / 255, blue: 0x66 / 255, alpha: 1)
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

/// What plays next.
struct QueueSheet: View {
    @EnvironmentObject private var player: PlayerController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.offset) { offset, song in
                    Button { player.play(at: offset) } label: {
                        SongRow(song: song, isCurrent: offset == player.index)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.black)
                    .listRowSeparatorTint(Color.hairline)
                }
            }
            .darkList()
            .navigationTitle("Playing Next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
