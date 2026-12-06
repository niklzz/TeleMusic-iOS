import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var telegram: TelegramService
    @EnvironmentObject private var library: LibraryStore
    @AppStorage("streamWhileDownloading") private var streaming = true
    @AppStorage(MetadataPrivacy.artworkKey) private var onlineArtwork = false
    @AppStorage(MetadataPrivacy.lyricsKey) private var onlineLyrics = false
    @State private var confirmLogOut = false
    @State private var confirmClearDownloads = false
    @State private var downloadsSize: Int64 = 0

    var body: some View {
        Form {
            Section {
                if telegram.isReady {
                    HStack(spacing: 12) {
                        Image(systemName: "paperplane.circle.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.accentPink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(telegram.accountName.isEmpty ? "Telegram" : telegram.accountName)
                                .font(.headline)
                            Text(telegram.connection.isEmpty ? telegram.accountPhone : telegram.connection)
                                .font(.subheadline)
                                .foregroundColor(.secondaryText)
                        }
                    }
                    .padding(.vertical, 4)
                    NavigationLink {
                        ChatPickerView()
                    } label: {
                        HStack {
                            Text("Chats to Sync")
                            Spacer()
                            Text("\(library.syncedChats.count)").foregroundColor(.secondaryText)
                        }
                    }
                    Button {
                        library.syncAll()
                    } label: {
                        HStack {
                            Text("Sync Now")
                            Spacer()
                            if library.isSyncing { ProgressView() }
                        }
                    }
                    .disabled(library.isSyncing || library.syncedChats.isEmpty)
                } else {
                    NavigationLink {
                        LoginView()
                    } label: {
                        Label("Sign In to Telegram", systemImage: "paperplane.fill")
                    }
                }
            } header: {
                Text("Telegram")
            } footer: {
                if !library.syncStatus.isEmpty { Text(library.syncStatus) }
            }

            Section {
                Toggle("Play While Downloading", isOn: $streaming)
            } header: {
                Text("Playback")
            } footer: {
                Text("Songs start playing before they finish downloading from Telegram. FLAC files always download first.")
            }

            Section {
                if onlineArtwork {
                    Button("Find Missing Artwork") { library.enrichArtwork(retryMissing: true) }
                }
                HStack {
                    Text("Downloaded Songs")
                    Spacer()
                    Text(Format.bytes(downloadsSize)).foregroundColor(.secondaryText)
                }
                Button("Remove All Downloads", role: .destructive) { confirmClearDownloads = true }
                    .disabled(downloadsSize == 0)
            } header: {
                Text("Library")
            }

            Section {
                Toggle("Online Artwork", isOn: $onlineArtwork)
                Toggle("Online Lyrics", isOn: $onlineLyrics)
            } header: {
                Text("Privacy")
            } footer: {
                Text("Artwork searches send song titles and artists to iTunes and Deezer. Lyrics searches send song information to LRCLIB when you open lyrics.")
            }

            if telegram.isReady {
                Section {
                    Button("Log Out", role: .destructive) { confirmLogOut = true }
                }
            }

            Section {
                HStack {
                    Text("Version")
                    Spacer()
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                        .foregroundColor(.secondaryText)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Settings")
        .dockSpace()
        .onAppear { downloadsSize = library.downloadsSize() }
        .onChange(of: library.downloading) { _ in downloadsSize = library.downloadsSize() }
        .onChange(of: onlineArtwork) { enabled in
            if enabled { library.enrichArtwork() }
        }
        .confirmationDialog("Log out of Telegram?", isPresented: $confirmLogOut, titleVisibility: .visible) {
            Button("Log Out", role: .destructive) { telegram.logOut() }
        } message: {
            Text("Your library, playlists and downloads stay on this phone.")
        }
        .confirmationDialog("Remove all downloaded songs?", isPresented: $confirmClearDownloads, titleVisibility: .visible) {
            Button("Remove Downloads", role: .destructive) {
                library.removeAllDownloads()
                downloadsSize = library.downloadsSize()
            }
        } message: {
            Text("The songs stay in your library and play from Telegram.")
        }
    }
}
