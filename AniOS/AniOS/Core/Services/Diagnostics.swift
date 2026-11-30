import Foundation

/// A bounded, on-device log of API and player activity.
///
/// Nothing leaves the device: the log exists so the viewer (and support) can see
/// what the app actually did. It never records a token, a cookie, a password or
/// a full page URL — the app has no credentials to record in the first place.
actor Diagnostics {
    static let shared = Diagnostics()

    struct Entry: Identifiable, Codable, Sendable {
        let id: UUID
        let date: Date
        let category: String
        let level: String
        let message: String
    }

    private var entries: [Entry] = []
    private var limit = 300
    private var apiLogging = false
    private var playerLogging = false
    private var redactTitles = true

    func configure(apiLogging: Bool,
                   playerLogging: Bool,
                   limit: Int,
                   redactTitles: Bool) {
        self.apiLogging = apiLogging
        self.playerLogging = playerLogging
        self.limit = max(50, min(limit, 2000))
        self.redactTitles = redactTitles
        if entries.count > self.limit {
            entries.removeFirst(entries.count - self.limit)
        }
    }

    func log(_ category: String, _ message: String, level: String = "info") {
        if category == "api", !apiLogging { return }
        if category == "player", !playerLogging { return }
        entries.append(Entry(id: UUID(), date: .now, category: category, level: level, message: message))
        if entries.count > limit {
            entries.removeFirst(entries.count - limit)
        }
    }

    func snapshot() -> [Entry] { entries }

    func clear() { entries.removeAll() }

    func exportJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }
}
