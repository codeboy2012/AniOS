import Foundation

/// ani.pm has no `/genres` endpoint (it answers 404), so genres are derived from
/// the titles the API returns. Discover merges the genres of a broad `/top`
/// response with the newest episodes' titles, which keeps the list grounded in
/// data the service actually publishes.
enum GenreCatalog {
    static func merge(_ lists: [[String]]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for genre in lists.flatMap({ $0 }) {
            let trimmed = genre.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted { result.append(trimmed) }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func genres(from titles: [AnimeTitle]) -> [String] {
        merge(titles.map(\.genres))
    }

    /// Genres that appear often enough to be useful as browse chips.
    static func popular(from titles: [AnimeTitle], minimumCount: Int = 2) -> [String] {
        var counts: [String: (name: String, count: Int)] = [:]
        for title in titles {
            for genre in title.genres {
                let key = genre.lowercased()
                let current = counts[key]?.count ?? 0
                counts[key] = (counts[key]?.name ?? genre, current + 1)
            }
        }
        return counts.values
            .filter { $0.count >= minimumCount }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
            .map(\.name)
    }
}
