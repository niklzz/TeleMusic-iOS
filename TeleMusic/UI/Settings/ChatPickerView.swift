import SwiftUI

/// Pick the chats and channels whose audio goes into the library.
struct ChatPickerView: View {
    var onDone: (() -> Void)? = nil

    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var chats: [TGChat] = []
    @State private var selected: Set<Int64> = []
    @State private var loading = true
    @State private var query = ""
    @State private var confirmRemoval = false

    private var removedCount: Int {
        library.syncedChats.filter { !selected.contains($0.id) }.count
    }

    var body: some View {
        let shown = query.isEmpty ? chats : chats.filter { $0.title.localizedCaseInsensitiveContains(query) }
        List {
            if loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading your chats…").foregroundColor(.secondaryText)
                }
                .listRowBackground(Color.black)
            }
            Section {
                ForEach(shown) { chat in
                    Button {
                        if selected.contains(chat.id) { selected.remove(chat.id) } else { selected.insert(chat.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selected.contains(chat.id) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundColor(selected.contains(chat.id) ? .accentPink : Color.white.opacity(0.3))
                            ChatAvatar(title: chat.title, kind: chat.kind)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(chat.title).lineLimit(1)
                                Text(chat.kind).font(.system(size: 13)).foregroundColor(.secondaryText)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.black)
                    .listRowSeparatorTint(Color.hairline)
                }
            } footer: {
                if !loading {
                    Text("Songs and audio files from the chats you pick are added to your library. Nothing is sent or changed in Telegram.")
                }
            }
        }
        .darkList()
        .navigationTitle("Chats to Sync")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find a chat")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(onDone == nil ? "Save" : "Continue") {
                    if removedCount > 0 { confirmRemoval = true } else { save() }
                }
                .fontWeight(.semibold)
                .disabled(loading)
            }
        }
        .confirmationDialog("Remove songs from \(removedCount == 1 ? "1 chat" : "\(removedCount) chats")?",
                            isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remove Songs", role: .destructive) { save() }
        } message: {
            Text("Songs from chats you unticked leave your library and playlists.")
        }
        .task {
            selected = Set(library.syncedChats.map { $0.id })
            let loaded = await TGApi.loadChats()
            // Chats already picked come first, then channels, then the rest.
            let rank: (TGChat) -> Int = { chat in
                if selected.contains(chat.id) { return 0 }
                switch chat.kind {
                case "Saved Messages": return 1
                case "Channel": return 2
                case "Group": return 3
                default: return 4
                }
            }
            chats = loaded.enumerated().sorted { a, b in
                let ra = rank(a.element), rb = rank(b.element)
                return ra == rb ? a.offset < b.offset : ra < rb
            }.map { $0.element }
            loading = false
        }
    }

    private func save() {
        library.setSyncedChats(chats.filter { selected.contains($0.id) })
        library.syncAll()
        if let onDone { onDone() } else { dismiss() }
    }
}

struct ChatAvatar: View {
    let title: String
    let kind: String

    var body: some View {
        let initial = title.first.map { String($0).uppercased() } ?? "?"
        ZStack {
            Circle().fill(kind == "Saved Messages" ? Color.blue : Color.accentPink.opacity(0.75))
            if kind == "Saved Messages" {
                Image(systemName: "bookmark.fill").foregroundColor(.white)
            } else {
                Text(initial).font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
            }
        }
        .frame(width: 40, height: 40)
    }
}
