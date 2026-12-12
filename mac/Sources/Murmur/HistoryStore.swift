import Foundation

/// The last dictations, so a paste that lands nowhere (focus moved, a password
/// field, the wrong window) never loses the text. Text only, no audio.
/// Stored at ~/.murmur/history.json, owner-readable only, capped at `limit`.
@MainActor
final class HistoryStore {
    static let shared = HistoryStore()

    struct Entry: Codable, Equatable {
        let date: Date
        let text: String
        /// The app the dictation was pasted into, if known.
        let app: String?
    }

    private(set) var entries: [Entry] = []  // newest first
    private let limit = 50
    private let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".murmur/history.json")

    private init() {
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? decoder.decode([Entry].self, from: data)) ?? []
    }

    var last: Entry? { entries.first }

    func add(_ text: String, app: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        entries.insert(Entry(date: Date(), text: text, app: app), at: 0)
        if entries.count > limit { entries.removeLast(entries.count - limit) }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(entries) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Dictations can be private: write atomically, then owner-only (0600),
        // same as config.json.
        guard (try? data.write(to: url, options: .atomic)) != nil else { return }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
