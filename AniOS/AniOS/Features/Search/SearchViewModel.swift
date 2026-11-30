import Foundation
import Observation

@MainActor
@Observable
final class SearchViewModel {
    enum State: Equatable {
        case idle
        case loading
        case results
        case empty
        case failed(String)
    }

    private let catalog: CatalogProviding
    private var debounceOverride: UInt64?
    private var settings = SearchSettings()
    private var pending: Task<Void, Never>?
    private var page = 1

    var query: String = ""
    private(set) var state: State = .idle
    private(set) var results: [AnimeTitle] = []
    private(set) var hasMore = false
    private(set) var isLoadingMore = false

    init(catalog: CatalogProviding = AppServices.catalog, debounceNanoseconds: UInt64? = nil) {
        self.catalog = catalog
        self.debounceOverride = debounceNanoseconds
    }

    /// Applies the viewer's search preferences. An in-flight search keeps its
    /// own snapshot; the next keystroke uses the new values.
    func apply(_ settings: SearchSettings) {
        self.settings = settings
    }

    /// Called on every keystroke. Replaces the in-flight request so a slow
    /// response for an old query can never overwrite a newer one.
    func update(query newValue: String, includeAdult: Bool) {
        query = newValue
        pending?.cancel()
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmed.count >= settings.minimumQueryLength else {
            results = []
            hasMore = false
            state = .idle
            return
        }

        state = .loading
        let delay = debounceOverride
            ?? UInt64(max(0, settings.debounceMilliseconds)) * 1_000_000
        pending = Task { [weak self] in
            guard let self else { return }
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard !Task.isCancelled else { return }
            await self.run(trimmed: trimmed, page: 1, includeAdult: includeAdult)
        }
    }

    func loadMore(includeAdult: Bool) async {
        guard hasMore, !isLoadingMore, !query.isEmpty else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        await run(trimmed: query.trimmingCharacters(in: .whitespacesAndNewlines),
                  page: page + 1,
                  includeAdult: includeAdult,
                  appending: true)
    }

    func retry(includeAdult: Bool) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= settings.minimumQueryLength else { return }
        state = .loading
        await run(trimmed: trimmed, page: 1, includeAdult: includeAdult)
    }

    func reset() {
        pending?.cancel()
        query = ""
        results = []
        hasMore = false
        page = 1
        state = .idle
    }

    private func run(trimmed: String, page requestedPage: Int, includeAdult: Bool, appending: Bool = false) async {
        do {
            let response = try await catalog.search(trimmed,
                                                    page: requestedPage,
                                                    includeAdult: includeAdult,
                                                    limit: settings.pageSize)
            guard !Task.isCancelled else { return }
            let incoming = refined(response.data)
            if appending {
                let existing = Set(results.map(\.anilistId))
                results.append(contentsOf: incoming.filter { !existing.contains($0.anilistId) })
            } else {
                results = incoming
            }
            page = response.page
            hasMore = response.hasMore
            state = results.isEmpty ? .empty : .results
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed(APIError.map(error).localizedDescription)
        }
    }

    /// Client-side format filter and ordering, applied to every page so a later
    /// page cannot reintroduce an excluded title or break the chosen order.
    private func refined(_ titles: [AnimeTitle]) -> [AnimeTitle] {
        var filtered = titles
        if !settings.filterFormat.isEmpty {
            filtered = filtered.filter { $0.format == settings.filterFormat }
        }
        switch settings.sort {
        case .relevance:
            break
        case .score:
            filtered.sort { ($0.score ?? 0) > ($1.score ?? 0) }
        case .newest:
            filtered.sort { ($0.year ?? 0) > ($1.year ?? 0) }
        case .title:
            filtered.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
        return filtered
    }
}
