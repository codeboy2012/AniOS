import Foundation

/// Timeout and retry behaviour, derived from the viewer's network settings.
///
/// The policy travels with each request instead of being frozen into a
/// `URLSessionConfiguration`, so changing a timeout takes effect on the next
/// request without rebuilding the app's networking stack.
struct NetworkPolicy: Sendable, Equatable {
    var requestTimeout: TimeInterval = 20
    var resourceTimeout: TimeInterval = 45
    var retryCount = 2
    var retryDelay: TimeInterval = 0.6
    var retryOnTimeout = true

    static let `default` = NetworkPolicy()

    init() {}

    init(settings: NetworkSettings) {
        requestTimeout = settings.requestTimeout
        resourceTimeout = settings.resourceTimeout
        retryCount = settings.retryCount
        retryDelay = settings.retryDelay
        retryOnTimeout = settings.retryOnTimeout
    }

    /// Backoff grows linearly with the attempt and is capped, so a failing host
    /// is not hammered.
    func delay(forAttempt attempt: Int) -> TimeInterval {
        guard retryDelay > 0 else { return 0 }
        return min(retryDelay * Double(attempt + 1), 8)
    }
}
