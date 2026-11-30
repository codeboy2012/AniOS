import Foundation

/// Ani's live domains and the official pages the app links to.
enum AniDomains {
    /// Ani's primary site. The old `ani.pm` entry point now only shows a move notice.
    static let primaryHost = "anipm.pk"

    /// Live content domains in fallback order. Verified against Ani's own domain
    /// notice (`/assets/domainsNotice-*.js`) on 2026-11-25. `anipm.net`, `anipm.org`,
    /// `anipm.xyz`, `anipm.live` and `anipm.online` are listed there as inactive
    /// backups, so they are deliberately not used.
    ///
    /// These are the same four domains declared under `WKAppBoundDomains` in
    /// `AniApp/Info.plist`. Apple matches app-bound domains by registrable domain, so
    /// subdomains such as the `mcdn.ani.pm` asset host are covered. Adding a domain
    /// here does not allow it in the web view: both lists have to change together.
    static let liveHosts = ["anipm.pk", "ani.nz", "ani.vg", "ani.pm"]

    /// The official domain page linked from Ani's own announcement ("anipm.pk is our
    /// new domain, click here to see list of all domains"). The site publishes no
    /// separate domain-list URL that could be verified, so this is its root address.
    static let domainInfoURL = URL(string: "https://anipm.pk/")!

    /// Ani's official system status page (verified reachable on 2026-11-25).
    static let statusURL = URL(string: "https://anipm.tv/")!

    static var startURL: URL { url(host: primaryHost) }

    static func url(host: String, path: String = "/") -> URL {
        URL(string: "https://\(host)\(path)") ?? URL(string: "https://\(primaryHost)/")!
    }

    /// The Ani live domain a host belongs to, including its subdomains such as the
    /// `mcdn.ani.pm` asset host.
    static func baseHost(for host: String?) -> String? {
        guard let host = host?.lowercased() else { return nil }
        return liveHosts.first { host == $0 || host.hasSuffix("." + $0) }
    }

    static func isAniHost(_ host: String?) -> Bool { baseHost(for: host) != nil }

    static func isAniURL(_ url: URL?) -> Bool { isAniHost(url?.host) }

    /// The next untried live domain after `host`, so one failing domain cannot make
    /// the app loop: each host is only tried once per load attempt.
    static func nextFallbackHost(after host: String?, attempted: Set<String>) -> String? {
        let startIndex = baseHost(for: host)
            .flatMap { liveHosts.firstIndex(of: $0) }
            .map { $0 + 1 } ?? 0
        guard startIndex < liveHosts.count else { return nil }
        return liveHosts[startIndex...].first { !attempted.contains($0) }
    }

    /// The same path and query on the primary host. Used when retrying a page that a
    /// fallback domain served, and when a fallback domain should be replaced.
    static func primaryURL(matching url: URL?) -> URL {
        guard let url, isAniURL(url) else { return startURL }
        var components = URLComponents()
        components.scheme = "https"
        components.host = primaryHost
        components.path = url.path.isEmpty ? "/" : url.path
        components.query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.query
        return components.url ?? startURL
    }

    /// `ani.pm` now serves a small page titled "ani.pm is now anipm.pk" instead of
    /// the site, so a 200 response from it is a move notice rather than Ani.
    static func looksLikeMoveNotice(title: String) -> Bool {
        let title = title.lowercased()
        guard title.contains("anipm.pk") else { return false }
        return title.contains("is now") || title.contains("moved")
    }
}

/// Test hooks. These are only read from launch arguments / the NSArgumentDomain, so
/// an installed App Store build never sees them unless a test harness passes them.
enum AniLaunchOptions {
    static var startURL: URL? {
        guard let raw = UserDefaults.standard.string(forKey: "AniStartURL"),
              let url = URL(string: raw), url.scheme != nil else { return nil }
        return url
    }

    static var simulatedFailure: AniFailureKind? {
        guard let raw = UserDefaults.standard.string(forKey: "AniSimulateFailure") else { return nil }
        switch raw.lowercased() {
        case "nowifi": return .noWiFi
        case "cellular": return .cellularUnavailable
        case "offline": return .noNetwork
        case "network": return .networkRestricted
        case "screentime": return .screenTimeRestriction
        case "tls": return .secureConnectionFailed
        case "server": return .serverUnavailable
        case "denied": return .accessDenied
        case "notfound": return .pageNotFound
        case "moved": return .domainMoved
        case "appbound": return .appBoundDomain
        case "unknown": return .unknown
        default: return nil
        }
    }

    /// Test hook: lets a test start URL fail and still exercise the live-domain
    /// fallback chain.
    static var allowsDomainFallback: Bool {
        UserDefaults.standard.bool(forKey: "AniAllowFallback")
    }

    static var simulatedNetwork: AniNetworkSnapshot? {
        guard let raw = UserDefaults.standard.string(forKey: "AniSimulateNetwork") else { return nil }
        switch raw.lowercased() {
        case "nowifi":
            return AniNetworkSnapshot(isSatisfied: false, usesWiFi: false, usesCellular: true,
                                      availableInterfaces: ["cellular"])
        case "cellular":
            return AniNetworkSnapshot(isSatisfied: false, usesWiFi: false, usesCellular: true,
                                      availableInterfaces: ["cellular"], cellularRestricted: true,
                                      cellularStateKnown: true)
        case "offline":
            return AniNetworkSnapshot(isSatisfied: false)
        case "wifi":
            return AniNetworkSnapshot(isSatisfied: true, usesWiFi: true, availableInterfaces: ["wifi"])
        case "slow":
            return AniNetworkSnapshot(isSatisfied: true, usesWiFi: true, availableInterfaces: ["wifi"],
                                      isConstrained: true)
        default:
            return nil
        }
    }
}
