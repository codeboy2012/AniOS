import Foundation
import WebKit

/// Why Ani could not be shown.
enum AniFailureKind: String, Equatable {
    case noWiFi
    case cellularUnavailable
    case noNetwork
    case networkRestricted
    case screenTimeRestriction
    case secureConnectionFailed
    case serverUnavailable
    case accessDenied
    case pageNotFound
    case domainMoved
    case appBoundDomain
    case unknown
}

/// A diagnosed failure plus the copy and small amount of diagnostic detail the
/// offline screen shows. Copy is deliberately hedged where the app cannot be sure
/// (network filters, Screen Time, DNS) instead of claiming a cause it cannot see.
struct AniFailure: Identifiable {
    let id = UUID()
    let kind: AniFailureKind
    let title: String
    let message: String
    let suggestions: [String]
    let symbolName: String
    let categoryLabel: String
    let statusCode: Int?
    let attemptedHosts: [String]
    let diagnosticLines: [String]
    let offersSettings: Bool
    let offersStatusPage: Bool
    let offersDomainInfo: Bool
}

extension AniFailure: Equatable {
    static func == (lhs: AniFailure, rhs: AniFailure) -> Bool {
        lhs.kind == rhs.kind && lhs.diagnosticLines == rhs.diagnosticLines
    }
}

/// The evidence a failure was diagnosed from.
struct AniFailureContext {
    var requestedURL: URL?
    var attemptedHosts: [String] = []
    var network: AniNetworkSnapshot
    var statusCode: Int?
    var error: NSError?
    var note: String?
}

// MARK: - Diagnosis

extension AniFailure {
    /// Maps an `NSURLError` to the most likely explanation. The live network path
    /// separates "no connection" from "this network blocks Ani".
    static func diagnose(error: NSError, network: AniNetworkSnapshot) -> (kind: AniFailureKind, note: String?) {
        // Checked first: an app-bound rejection is the app's own navigation policy and
        // must never be reported as a network or offline condition, whatever the
        // network path looks like.
        if isAppBoundDomainError(error) {
            return (.appBoundDomain, "WebKit refused a top-level navigation outside the app-bound domains.")
        }

        if !network.isSatisfied {
            return (network.offlineFailureKind(), nil)
        }

        if error.domain == NSURLErrorDomain {
            switch error.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return (.networkRestricted, "The connection dropped while loading.")
            case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
                return (.networkRestricted, "The host name could not be resolved while online.")
            case NSURLErrorTimedOut:
                return (.serverUnavailable, "The request timed out.")
            case NSURLErrorCannotConnectToHost:
                return (.serverUnavailable, "The connection was refused or unreachable.")
            case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateUntrusted,
                 NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid,
                 NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorClientCertificateRejected,
                 NSURLErrorClientCertificateRequired:
                return (.secureConnectionFailed, nil)
            case NSURLErrorAppTransportSecurityRequiresSecureConnection,
                 NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
                 NSURLErrorCallIsActive:
                return (.screenTimeRestriction, "iOS blocked the request because of a device policy.")
            case NSURLErrorCancelled:
                // Outside our own navigation, WebKit cancels a frame for policy
                // reasons — Screen Time web-content restrictions do exactly this.
                return (.screenTimeRestriction, "WebKit cancelled the load with no network error.")
            default:
                return (.networkRestricted, "Unhandled URL loading error \(error.code).")
            }
        }

        if error.domain == "WebKitErrorDomain", error.code == 102 {
            return (.screenTimeRestriction, "WebKit interrupted the frame before it loaded.")
        }

        return (.unknown, nil)
    }

    /// `WKError.Code.navigationAppBoundDomain` (WKErrorDomain 13) is raised when a
    /// web view that limits navigations to app-bound domains tries to navigate away
    /// from them. The string is also checked because older iOS releases have
    /// reported the same failure without the public error code.
    static func isAppBoundDomainError(_ error: NSError) -> Bool {
        if error.domain == WKErrorDomain,
           error.code == WKError.Code.navigationAppBoundDomain.rawValue {
            return true
        }
        let description = error.localizedDescription.lowercased()
        return description.contains("app-bound domain")
    }

    /// The final main-frame HTTP response decides whether a page is loaded, so any
    /// status other than 200 is a failure.
    static func diagnose(status: Int) -> (kind: AniFailureKind, note: String?) {
        switch status {
        case 200:
            return (.unknown, nil) // 200 never reaches here; the page is accepted instead.
        case 401, 403, 407:
            return (.accessDenied, nil)
        case 451:
            return (.accessDenied, "Unavailable for legal reasons (HTTP 451).")
        case 404, 410:
            return (.pageNotFound, nil)
        case 429:
            return (.accessDenied, "The request was rate-limited.")
        case 500...599:
            return (.serverUnavailable, nil)
        case 300...399:
            return (.unknown, "Redirects should have been followed; the final response was \(status).")
        default:
            return (.unknown, "Unexpected HTTP status.")
        }
    }

    static func failingURL(_ error: NSError) -> URL? {
        if let url = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL { return url }
        return (error.userInfo[NSURLErrorFailingURLStringErrorKey] as? String)
            .flatMap(URL.init(string:))
    }

    /// Diagnostics show the address without its query or fragment, so search terms,
    /// tokens and other personal data never reach the detail view.
    static func displayURL(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.host ?? "unknown host"
        }
        components.query = nil
        components.fragment = nil
        return components.string ?? url.host ?? "unknown host"
    }
}

// MARK: - Copy and diagnostics

extension AniFailure {
    static func make(kind: AniFailureKind, context: AniFailureContext) -> AniFailure {
        let status = context.statusCode
        let codeText = status.map { "HTTP \($0)" } ?? "no HTTP response"
        var title: String
        var message: String
        var suggestions: [String]
        var symbol = "questionmark.circle"
        var category = "Connection"
        var settings = false
        var statusPage = false
        var domainInfo = false

        switch kind {
        case .noWiFi:
            title = "No Wi-Fi connection"
            message = "Wi-Fi is turned off or this device isn’t joined to a network, and Ani has no other connection it can use."
            suggestions = [
                "Join a Wi-Fi network in Settings → Wi-Fi.",
                "Check that Airplane Mode is off.",
                "Ani retries by itself as soon as a connection comes back."
            ]
            symbol = "wifi.slash"
            settings = true
        case .cellularUnavailable:
            title = "Cellular data is unavailable"
            message = "This device isn’t on Wi-Fi, and cellular data is turned off, restricted, or has no usable signal."
            suggestions = [
                "Turn on Cellular Data in Settings → Cellular.",
                "Check Airplane Mode and your signal strength.",
                "Or join a Wi-Fi network in Settings → Wi-Fi."
            ]
            symbol = "cellularbars"
            settings = true
        case .noNetwork:
            title = "You’re offline"
            message = "This device isn’t connected to the internet. Wi-Fi and cellular data both appear to be unavailable."
            suggestions = [
                "Turn on Wi-Fi or Cellular Data in Settings.",
                "Turn Airplane Mode off, then try again.",
                "Ani retries automatically every few seconds."
            ]
            symbol = "wifi.slash"
            settings = true
        case .networkRestricted:
            title = "This network may be blocking Ani"
            message = "Ani couldn’t connect. A Wi-Fi network, DNS provider, firewall, router or filtering service may be blocking \(AniDomains.primaryHost)."
            suggestions = [
                "Turn off VPNs, DNS filters or content filters, then try again.",
                "Try another network — cellular data instead of Wi-Fi, or the reverse.",
                "Some schools and workplaces block streaming sites."
            ]
            symbol = "network"
            category = "Restrictions"
            statusPage = true
        case .screenTimeRestriction:
            title = "Ani may be restricted on this device"
            message = "A Screen Time or web-content restriction may be preventing Ani from loading. The app can’t see or change those restrictions."
            suggestions = [
                "Open Settings → Screen Time → Content & Privacy Restrictions.",
                "Check Allowed Apps and Web Content for a restriction.",
                "If this is a shared device, ask whoever manages Screen Time."
            ]
            symbol = "hand.raised.slash"
            category = "Restrictions"
            settings = true
        case .secureConnectionFailed:
            title = "A secure connection failed"
            message = "Ani’s encrypted (HTTPS) connection couldn’t be established. A VPN, proxy, captive portal or network filter may be intercepting it."
            suggestions = [
                "Open Safari and load \(AniDomains.primaryHost) to look for a sign-in or warning page.",
                "Turn off the VPN or local proxy and try again.",
                "Joining a different Wi-Fi network may avoid the interception."
            ]
            symbol = "lock.shield"
            statusPage = true
        case .serverUnavailable:
            title = "Ani is temporarily unavailable"
            message = "Ani’s server answered \(codeText). That usually means a short outage, a restart or very heavy load — not a problem with this device."
            suggestions = [
                "Ani retries automatically in a few seconds.",
                "Check Ani’s status page for a known outage.",
                "If it lasts, try a different network in case yours is being rate-limited."
            ]
            symbol = "server.rack"
            category = "Server"
            statusPage = true
        case .accessDenied:
            title = "Ani refused the request"
            message = "Ani answered \(codeText). That can come from a network filter, a regional restriction, or the site’s abuse protection."
            suggestions = [
                "Try another network — cellular data instead of Wi-Fi, or the reverse.",
                "Turn off VPNs and content filters.",
                "Check Ani’s status page before assuming the site is down."
            ]
            symbol = "exclamationmark.shield"
            category = "Server"
            statusPage = true
        case .pageNotFound:
            title = "This page isn’t available"
            message = "Ani answered \(codeText), so this page doesn’t exist on \(context.requestedURL?.host ?? AniDomains.primaryHost). It may have moved or been removed."
            suggestions = [
                "Go back to the home page and browse from there.",
                "Ani’s primary domain is \(AniDomains.primaryHost).",
                "If you followed an old link, the address may be out of date."
            ]
            symbol = "magnifyingglass"
            category = "Server"
            domainInfo = true
        case .domainMoved:
            title = "Ani has a new home"
            message = "\(context.requestedURL?.host ?? "ani.pm") is showing a move notice instead of Ani. \(AniDomains.primaryHost) is Ani’s primary domain."
            suggestions = [
                "Ani opens \(AniDomains.primaryHost) when you try again.",
                "Use \(AniDomains.primaryHost) for the current address."
            ]
            symbol = "safari"
            category = "Domain"
            domainInfo = true
            statusPage = true
        case .appBoundDomain:
            title = "Ani stays inside its own sites"
            message = "This address is outside Ani’s trusted (app-bound) domains, so WebKit wouldn’t open it in the app. Ani’s domains are \(AniDomains.liveHosts.joined(separator: ", ")), and their subdomains."
            suggestions = [
                "Links to other websites open in your browser instead.",
                "Ani returns to \(AniDomains.primaryHost) when it retries.",
                "Only Ani’s own domains are allowed inside the app."
            ]
            symbol = "hand.raised.fill"
            category = "Security"
            domainInfo = true
        case .unknown:
            title = "Ani couldn’t be reached"
            message = "The page didn’t load and the app couldn’t identify a specific cause. The connection, the network, or the site itself may be having trouble."
            suggestions = [
                "Ani retries automatically in a few seconds.",
                "If it keeps happening, try another network.",
                "Screen Time or a network filter can also block Ani."
            ]
            symbol = "questionmark.circle"
        }

        var lines: [String] = []
        if let requested = context.requestedURL {
            lines.append("Requested   \(displayURL(requested))")
        }
        if !context.attemptedHosts.isEmpty {
            lines.append("Tried       \(context.attemptedHosts.joined(separator: ", "))")
        }
        if let status {
            lines.append("HTTP        \(status)")
        } else {
            lines.append("HTTP        none (no main-frame response)")
        }
        if let error = context.error {
            lines.append("Error       \(error.domain) \(error.code)")
            if let failing = AniFailure.failingURL(error) {
                lines.append("Failed URL  \(displayURL(failing))")
            }
        }
        lines.append("Network     \(context.network.summary)")
        if let note = context.note {
            lines.append("Note        \(note)")
        }

        return AniFailure(
            kind: kind,
            title: title,
            message: message,
            suggestions: suggestions,
            symbolName: symbol,
            categoryLabel: category,
            statusCode: status,
            attemptedHosts: context.attemptedHosts,
            diagnosticLines: lines,
            offersSettings: settings,
            offersStatusPage: statusPage,
            offersDomainInfo: domainInfo
        )
    }
}

extension AniNetworkSnapshot {
    /// The explanation to show when no usable network path exists. The app can see
    /// which interfaces exist but not which radios the user switched off, so the copy
    /// stays hedged where it cannot be certain.
    func offlineFailureKind() -> AniFailureKind {
        guard !isSatisfied else { return .unknown }
        let hasWiFi = usesWiFi || availableInterfaces.contains("wifi")
        let hasCellular = usesCellular || availableInterfaces.contains("cellular")
        switch (hasWiFi, hasCellular) {
        case (true, false):
            return .networkRestricted      // on Wi-Fi, but it has no internet access
        case (false, true):
            return .cellularUnavailable    // Wi-Fi off, cellular has no usable connection
        case (true, true):
            return .noNetwork
        case (false, false):
            if cellularStateKnown && cellularRestricted { return .cellularUnavailable }
            return .noWiFi
        }
    }
}
