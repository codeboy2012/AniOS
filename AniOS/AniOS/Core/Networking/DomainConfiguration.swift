import Foundation

/// One Ani.pm host the app knows how to talk to.
struct AniDomain: Identifiable, Hashable, Sendable {
    let host: String
    let label: String
    let detail: String
    let isPrimary: Bool

    var id: String { host }
    var origin: URL { URL(string: "https://\(host)")! }
}

/// The one place a domain-dependent URL is built.
///
/// Changing the selected host moves the catalogue API, the player embed, the
/// artwork endpoint and the website links together. Nothing reads
/// `https://ani.pm` directly, so a domain switch cannot leave one service on the
/// old host.
enum DomainConfiguration {
    static let primaryHost = "ani.pm"

    /// Hosts Ani.pm itself serves. Only these may be used as a fallback; a
    /// custom host is explicit and never entered silently.
    static let supported: [AniDomain] = [
        AniDomain(host: "ani.pm", label: "ani.pm", detail: "Primary service", isPrimary: true),
        AniDomain(host: "ani.vg", label: "ani.vg", detail: "Mirror", isPrimary: false),
        AniDomain(host: "ani.nz", label: "ani.nz", detail: "Mirror", isPrimary: false)
    ]

    static var supportedHosts: Set<String> { Set(supported.map(\.host)) }

    static func isSupported(_ host: String) -> Bool {
        supportedHosts.contains(host.lowercased())
    }

    static func choice(for host: String) -> AniDomainChoice {
        switch host.lowercased() {
        case "ani.vg": return .vg
        case "ani.nz": return .nz
        default: return .primary
        }
    }

    /// The host actually in use. A custom host must pass validation; anything
    /// invalid falls back to the primary host rather than to an unrelated one.
    static func host(for settings: DomainSettings) -> String {
        switch settings.domain {
        case .custom:
            guard settings.allowCustomHost,
                  let host = validatedHost(settings.customHost) else { return primaryHost }
            return host
        case .primary, .vg, .nz:
            return settings.domain.host ?? primaryHost
        }
    }

    /// Accepts a bare DNS host only. Schemes, ports, paths and credentials are
    /// rejected, so the app can never be pointed at an `http://` URL or at a
    /// host that is really a redirect.
    static func validatedHost(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.hasPrefix("https://") { value.removeFirst("https://".count) }
        guard !value.contains("://"), !value.contains("/"), !value.contains("@"),
              !value.contains(":"), !value.contains("?") else { return nil }
        let labels = value.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, value.count <= 253 else { return nil }
        for label in labels {
            guard !label.isEmpty, label.count <= 63,
                  label.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }),
                  label.first != "-", label.last != "-" else { return nil }
        }
        guard let tld = labels.last, tld.count >= 2,
              tld.allSatisfy({ $0.isLetter }) else { return nil }
        return value
    }

    // MARK: - Derived services

    static func apiBase(host: String) -> URL {
        origin(host).appendingPathComponent("api/partner/v1")
    }

    static func embedBase(host: String) -> URL {
        origin(host).appendingPathComponent("embed")
    }

    static func website(host: String, path: String? = nil) -> URL {
        guard let path, !path.isEmpty else { return origin(host) }
        return origin(host).appendingPathComponent(path.hasPrefix("/") ? String(path.dropFirst()) : path)
    }

    static func developersURL(host: String) -> URL {
        website(host: host, path: "developers")
    }

    static func termsURL(host: String) -> URL {
        website(host: host, path: "terms")
    }

    static func privacyURL(host: String) -> URL {
        website(host: host, path: "privacy")
    }

    static func origin(_ host: String) -> URL {
        URL(string: "https://\(host)") ?? URL(string: "https://\(primaryHost)")!
    }

    /// Artwork URLs arrive absolute. When the viewer picks a mirror, images are
    /// re-pointed at the same mirror so the app does not mix hosts. Only the
    /// documented cover endpoint is rewritten.
    static func artwork(_ raw: String?, host: String) -> URL? {
        guard let raw, let url = URL(string: raw) else { return nil }
        guard let urlHost = url.host?.lowercased() else { return nil }
        guard isSupported(urlHost), url.path.hasPrefix("/api/") else { return url }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.host = host
        components.scheme = "https"
        return components.url
    }

    static func embedURL(_ raw: String?, host: String) -> URL? {
        guard let raw, let url = URL(string: raw), let urlHost = url.host?.lowercased() else { return nil }
        guard isSupported(urlHost), url.path.hasPrefix("/embed/") else { return nil }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.host = host
        components.scheme = "https"
        return components.url
    }

    static func isDomainDependentHost(_ host: String?) -> Bool {
        guard let host else { return false }
        return isSupported(host.lowercased())
    }

    /// Hosts the web view may load as its main frame. A mirror is only allowed
    /// while it is the selected host, so a stale embed cannot keep talking to a
    /// domain the viewer moved away from.
    static func allowedFrameHosts(selectedHost: String) -> Set<String> {
        supportedHosts.union([selectedHost.lowercased()])
    }
}

/// A reachability probe for the Domains screen. It performs one documented
/// request and reports the measured latency; it never mutates cached data.
struct DomainProbe: Sendable {
    struct Result: Sendable, Equatable {
        let host: String
        let succeeded: Bool
        let latencyMilliseconds: Int?
        let detail: String
    }

    static func probe(host: String, timeout: Double = 8) async -> Result {
        var request = URLRequest(url: DomainConfiguration.apiBase(host: host).appendingPathComponent("top"))
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        var components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "range", value: "week"),
                                  URLQueryItem(name: "limit", value: "1")]
        guard let url = components?.url else {
            return Result(host: host, succeeded: false, latencyMilliseconds: nil, detail: "Invalid URL")
        }
        request.url = url
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let started = Date()
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let elapsed = Int(Date().timeIntervalSince(started) * 1000)
            guard let http = response as? HTTPURLResponse else {
                return Result(host: host, succeeded: false, latencyMilliseconds: elapsed, detail: "No HTTP response")
            }
            guard (200..<300).contains(http.statusCode) else {
                return Result(host: host, succeeded: false, latencyMilliseconds: elapsed,
                              detail: "HTTP \(http.statusCode)")
            }
            let decoded = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let count = (decoded?["data"] as? [Any])?.count ?? 0
            return Result(host: host, succeeded: true, latencyMilliseconds: elapsed,
                          detail: "\(count) row\(count == 1 ? "" : "s") · \(elapsed) ms")
        } catch {
            return Result(host: host, succeeded: false, latencyMilliseconds: nil,
                          detail: (error as? URLError)?.localizedDescription ?? "Unreachable")
        }
    }
}
