import Foundation
import Observation

/// Local search history: the terms this device searched for, capped and
/// disableable. It is never uploaded and is separate from Ani.pm, which has no
/// viewer accounts for a third-party app to sync with.
@MainActor
@Observable
final class SearchHistoryStore {
    private enum Names {
        static let terms = "search-history"
    }

    private let store: FileStore
    private var isEnabled = true
    private var limit = 10

    private(set) var terms: [String] = []

    init(store: FileStore) {
        self.store = store
        terms = store.load(Names.terms, as: [String].self) ?? []
    }

    func configure(isEnabled: Bool, limit: Int) {
        self.isEnabled = isEnabled
        self.limit = max(1, limit)
        if !isEnabled {
            clear()
        } else if terms.count > self.limit {
            terms = Array(terms.prefix(self.limit))
            save()
        }
    }

    func record(_ raw: String) {
        guard isEnabled else { return }
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else { return }
        terms.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
        terms.insert(term, at: 0)
        if terms.count > limit { terms = Array(terms.prefix(limit)) }
        save()
    }

    func remove(_ term: String) {
        terms.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
        save()
    }

    func clear() {
        terms = []
        store.remove(Names.terms)
    }

    /// Completions for the current prefix, most recent first.
    func suggestions(for prefix: String) -> [String] {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return terms }
        return terms.filter { $0.localizedCaseInsensitiveContains(trimmed) }
    }

    private func save() {
        store.save(terms, as: Names.terms)
    }
}
