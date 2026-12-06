import Foundation

struct TGChat: Identifiable, Hashable {
    let id: Int64
    let title: String
    let kind: String
}

struct TGAudio {
    let chatId: Int64
    let messageId: Int64
    let title: String
    let artist: String
    let duration: Int
    let fileName: String
    let mime: String
    let size: Int64
    let date: Int
}

struct TGAudioPage {
    let items: [TGAudio]
    let rawCount: Int
    let next: Int64
}

/// Telegram requests the library and the player need. Nothing here touches UI state.
enum TGApi {
    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "flac", "wav", "alac", "aiff", "aif", "mp4"]

    static func send(_ request: TDObject) async throws -> TDObject {
        try await TDClient.shared.send(request)
    }

    // MARK: Account

    static func me() async -> (name: String, phone: String)? {
        guard let user = try? await send(["@type": "getMe"]) else { return nil }
        let name = [user.string("first_name"), user.string("last_name")].filter { !$0.isEmpty }.joined(separator: " ")
        let phone = user.string("phone_number")
        return (name, phone.isEmpty ? "" : "+" + phone)
    }

    // MARK: Chats

    static func loadChats() async -> [TGChat] {
        // getChats only returns chats TDLib already has, so ask it to load the list first.
        for _ in 0..<6 {
            do {
                _ = try await send(["@type": "loadChats", "chat_list": ["@type": "chatListMain"], "limit": 200])
            } catch {
                break // 404: everything is loaded
            }
        }
        guard let result = try? await send(["@type": "getChats", "chat_list": ["@type": "chatListMain"], "limit": 1000]) else {
            return []
        }
        let myId = (try? await send(["@type": "getMe"]))?.int64("id") ?? 0
        var chats: [TGChat] = []
        for id in result.int64s("chat_ids") {
            guard let chat = try? await send(["@type": "getChat", "chat_id": id]) else { continue }
            guard let type = chat.object("type") else { continue }
            let kind: String
            switch type.tdType {
            case "chatTypeSupergroup": kind = type.bool("is_channel") ? "Channel" : "Group"
            case "chatTypeBasicGroup": kind = "Group"
            case "chatTypePrivate": kind = type.int64("user_id") == myId ? "Saved Messages" : "Chat"
            default: continue
            }
            let title = kind == "Saved Messages" ? "Saved Messages" : chat.string("title")
            chats.append(TGChat(id: id, title: title.isEmpty ? "Untitled" : title, kind: kind))
        }
        return chats
    }

    // MARK: Audio

    static func audioPage(chatId: Int64, from: Int64, documents: Bool, limit: Int = 100) async throws -> TGAudioPage {
        let filter = documents ? "searchMessagesFilterDocument" : "searchMessagesFilterAudio"
        let found = try await send([
            "@type": "searchChatMessages",
            "chat_id": chatId,
            "query": "",
            "from_message_id": from,
            "offset": 0,
            "limit": limit,
            "filter": ["@type": filter]
        ])
        let messages = found.objects("messages")
        let items = messages.compactMap { parseAudio($0, chatId: chatId) }
        return TGAudioPage(items: items, rawCount: messages.count, next: found.int64("next_from_message_id"))
    }

    static func parseAudio(_ message: TDObject, chatId: Int64) -> TGAudio? {
        guard let content = message.object("content") else { return nil }
        let messageId = message.int64("id")
        let date = message.int("date")
        switch content.tdType {
        case "messageAudio":
            guard let audio = content.object("audio"), let file = audio.object("audio") else { return nil }
            let fileName = audio.string("file_name")
            let ext = (fileName as NSString).pathExtension.lowercased()
            if ext == "ogg" || ext == "opus" || ext == "wma" { return nil }
            var title = audio.string("title").trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty { title = (fileName as NSString).deletingPathExtension }
            if title.isEmpty { title = "Untitled" }
            return TGAudio(chatId: chatId, messageId: messageId, title: title,
                           artist: audio.string("performer").trimmingCharacters(in: .whitespacesAndNewlines),
                           duration: audio.int("duration"), fileName: fileName, mime: audio.string("mime_type"),
                           size: max(file.int64("size"), file.int64("expected_size")), date: date)
        case "messageDocument":
            guard let document = content.object("document"), let file = document.object("document") else { return nil }
            let fileName = document.string("file_name")
            let ext = (fileName as NSString).pathExtension.lowercased()
            guard audioExtensions.contains(ext) else { return nil }
            let base = (fileName as NSString).deletingPathExtension
            // "Artist - Title" is the usual way audio files are named.
            var title = base, artist = ""
            if let range = base.range(of: " - ") {
                artist = String(base[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                title = String(base[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            }
            return TGAudio(chatId: chatId, messageId: messageId, title: title.isEmpty ? base : title, artist: artist,
                           duration: 0, fileName: fileName, mime: document.string("mime_type"),
                           size: max(file.int64("size"), file.int64("expected_size")), date: date)
        default:
            return nil
        }
    }

    static func fileOf(message: TDObject) -> TDObject? {
        guard let content = message.object("content") else { return nil }
        switch content.tdType {
        case "messageAudio": return content.object("audio")?.object("audio")
        case "messageDocument": return content.object("document")?.object("document")
        default: return nil
        }
    }

    /// The song's file as Telegram has it now (file ids are only valid for this session).
    static func audioFile(chatId: Int64, messageId: Int64) async throws -> TDObject {
        _ = try? await send(["@type": "getChat", "chat_id": chatId])
        let message = try await send(["@type": "getMessage", "chat_id": chatId, "message_id": messageId])
        guard let file = fileOf(message: message) else {
            throw TDError(code: 404, message: "This song is no longer in the chat.")
        }
        await FileHub.shared.update(file)
        return file
    }

    // MARK: Files

    static func getFile(_ fileId: Int) async -> TDObject? {
        guard let file = try? await send(["@type": "getFile", "file_id": fileId]) else { return nil }
        await FileHub.shared.update(file)
        return file
    }

    /// Starts (or moves) the download of a file so it continues from `offset`.
    static func startDownload(fileId: Int, offset: Int64) async {
        let request: TDObject = ["@type": "downloadFile", "file_id": fileId, "priority": 32,
                                 "offset": offset, "limit": 0, "synchronous": false]
        if let file = try? await send(request) { await FileHub.shared.update(file) }
    }

    /// How many bytes are ready to read from `offset` onwards.
    static func downloadedPrefix(fileId: Int, offset: Int64) async -> Int64 {
        let request: TDObject = ["@type": "getFileDownloadedPrefixSize", "file_id": fileId, "offset": offset]
        return (try? await send(request))?.int64("size") ?? 0
    }

    /// Removes Telegram's own copy of a file.
    static func deleteLocalFile(fileId: Int) async {
        _ = try? await send(["@type": "deleteFile", "file_id": fileId])
    }

    /// Keeps Telegram's cache of played songs under `limit` bytes, oldest first. Files used in the
    /// last hour are kept, so the song playing now is never removed.
    static func trimCache(limit: Int64) async {
        _ = try? await send([
            "@type": "optimizeStorage",
            "size": limit,
            "ttl": 60 * 24 * 60 * 60,
            "count": 100_000,
            "immunity_delay": 3600,
            "file_types": [["@type": "fileTypeAudio"], ["@type": "fileTypeDocument"]],
            "chat_ids": [Int64](),
            "exclude_chat_ids": [Int64](),
            "return_deleted_file_statistics": false,
            "chat_limit": 0
        ])
    }

    static func cancelDownload(fileId: Int) async {
        _ = try? await send(["@type": "cancelDownloadFile", "file_id": fileId, "only_if_pending": false])
    }

    static func isComplete(_ file: TDObject) -> Bool {
        guard let local = file.object("local"), local.bool("is_downloading_completed") else { return false }
        return FileManager.default.fileExists(atPath: local.string("path"))
    }

    /// Downloads the whole file and returns its path. Gives up after a minute without progress.
    static func downloadWhole(fileId: Int) async throws -> String {
        var file = try await send(["@type": "downloadFile", "file_id": fileId, "priority": 32,
                                   "offset": 0, "limit": 0, "synchronous": false])
        await FileHub.shared.update(file)
        var lastSize: Int64 = -1
        var stalledSince = Date()
        while !isComplete(file) {
            try Task.checkCancellation()
            let local = file.object("local")
            let size = local?.int64("downloaded_size") ?? 0
            if size != lastSize {
                lastSize = size
                stalledSince = Date()
            } else if Date().timeIntervalSince(stalledSince) > 60 {
                throw TDError(code: 408, message: "The download stopped. Check the connection and try again.")
            }
            if local?.bool("is_downloading_active") == false, local?.bool("can_be_downloaded") == true {
                await startDownload(fileId: fileId, offset: 0)
            } else if local?.bool("can_be_downloaded") == false {
                throw TDError(code: 403, message: "Telegram doesn't allow downloading this file.")
            }
            await FileHub.shared.waitForChange(fileId, timeout: 5)
            if let fresh = await getFile(fileId) { file = fresh }
        }
        return file.object("local")?.string("path") ?? ""
    }
}
