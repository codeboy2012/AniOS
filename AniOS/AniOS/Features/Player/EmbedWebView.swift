import SwiftUI
import WebKit

#if os(macOS)
import AppKit
#endif

/// The subset of the player's documented state AniOS mirrors when it draws its
/// own controls. Every field is optional because older payloads omit some.
struct PlayerState: Equatable, Sendable {
    var currentTime: Double = 0
    var duration: Double = 0
    var paused: Bool = true
    var volume: Double?
    var playbackRate: Double?
    var qualityHeight: Int?
    var qualities: [Int] = []
    var subtitleLabel: String?
    var subtitleTracks: [String] = []
    var hasNext: Bool?
    var hasPrevious: Bool?
    var muted: Bool?
    var theater: Bool?
    var awaitingPress: Bool?
    var buffering: Bool?

    init(currentTime: Double = 0,
         duration: Double = 0,
         paused: Bool = true,
         volume: Double? = nil,
         playbackRate: Double? = nil,
         qualityHeight: Int? = nil,
         qualities: [Int] = [],
         subtitleLabel: String? = nil,
         subtitleTracks: [String] = [],
         hasNext: Bool? = nil,
         hasPrevious: Bool? = nil,
         muted: Bool? = nil,
         theater: Bool? = nil,
         awaitingPress: Bool? = nil,
         buffering: Bool? = nil) {
        self.currentTime = currentTime
        self.duration = duration
        self.paused = paused
        self.volume = volume
        self.playbackRate = playbackRate
        self.qualityHeight = qualityHeight
        self.qualities = qualities
        self.subtitleLabel = subtitleLabel
        self.subtitleTracks = subtitleTracks
        self.hasNext = hasNext
        self.hasPrevious = hasPrevious
        self.muted = muted
        self.theater = theater
        self.awaitingPress = awaitingPress
        self.buffering = buffering
    }

    /// Returns nil when the payload carries no clock, which is the case for
    /// `loaded` and a few presentation-only events.
    init?(payload: [String: Any]) {
        guard let time = payload.aniNumber("currentTime") else { return nil }
        currentTime = time
        duration = payload.aniNumber("duration") ?? 0
        paused = (payload["paused"] as? Bool) ?? false
        volume = payload.aniNumber("volume")
        playbackRate = payload.aniNumber("playbackRate")
        theater = payload["theater"] as? Bool
        awaitingPress = payload["awaitingPress"] as? Bool
        buffering = payload["buffering"] as? Bool

        if let quality = payload["quality"] as? [String: Any],
           let height = quality.aniNumber("height"), height > 0 {
            qualityHeight = Int(height)
        }

        if let list = payload["qualities"] as? [[String: Any]] {
            qualities = list.compactMap { row in
                guard let height = row.aniNumber("height"), height > 0 else { return nil }
                return Int(height)
            }.sorted(by: >)
        }

        if let subtitles = payload["subtitles"] as? [String: Any],
           (subtitles["enabled"] as? Bool) == true {
            let label = subtitles["label"] as? String
            subtitleLabel = (label?.isEmpty == false) ? label : nil
        }

        if let tracks = payload["subtitleTracks"] as? [[String: Any]] {
            subtitleTracks = tracks.compactMap { row in
                (row["label"] as? String) ?? (row["language"] as? String)
            }
        }

        hasNext = payload["hasNext"] as? Bool
        hasPrevious = payload["hasPrevious"] as? Bool
        muted = payload["muted"] as? Bool
    }
}

private extension Dictionary where Key == String, Value == Any {
    func aniNumber(_ key: String) -> Double? {
        switch self[key] {
        case let number as NSNumber: return number.doubleValue
        case let double as Double: return double
        case let int as Int: return Double(int)
        default: return nil
        }
    }
}

/// One event relayed from the embed's documented postMessage protocol.
struct PlayerEvent: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case shellFrameLoaded
        case loaded
        case ready
        case playing
        case waiting
        case paused(paused: Bool)
        case timeUpdate(position: Double, duration: Double, paused: Bool)
        case ended
        case error(code: String, message: String)
        case sourceChanged
        case episodeChanged
        case qualityChanged
        case subtitleChanged
        case theaterChanged
        case autoplayBlocked
        case unknown
    }

    let kind: Kind
    /// Full state snapshot when the event carried one (`ready`, `play`, `pause`,
    /// `timeupdate`, `qualitychange`, `subtitlechange`, …).
    var state: PlayerState?

    init(kind: Kind, state: PlayerState? = nil) {
        self.kind = kind
        self.state = state
    }

    static func parse(json: String) -> PlayerEvent? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        guard let name = (object["event"] as? String)?.lowercased() else { return nil }
        let payload = object["data"] as? [String: Any] ?? [:]
        let state = PlayerState(payload: payload)

        let kind: Kind
        switch name {
        case "shellframeloaded":
            kind = .shellFrameLoaded
        case "loaded":
            kind = .loaded
        case "ready":
            kind = .ready
        case "play", "playing":
            kind = .playing
        case "waiting":
            kind = .waiting
        case "pause":
            kind = .paused(paused: payload["paused"] as? Bool ?? true)
        case "timeupdate":
            kind = .timeUpdate(position: state?.currentTime ?? payload.aniNumber("currentTime") ?? 0,
                               duration: state?.duration ?? payload.aniNumber("duration") ?? 0,
                               paused: state?.paused ?? false)
        case "ended":
            kind = .ended
        case "error":
            kind = .error(code: payload["code"] as? String ?? "unknown",
                          message: payload["message"] as? String ?? "The player stopped.")
        case "episodechange":
            kind = .episodeChanged
        case "languagechange":
            kind = .sourceChanged
        case "qualitychange":
            kind = .qualityChanged
        case "subtitlechange":
            kind = .subtitleChanged
        case "theaterchange":
            kind = .theaterChanged
        case "autoplayblocked":
            kind = .autoplayBlocked
        default:
            kind = .unknown
        }
        return PlayerEvent(kind: kind, state: state)
    }
}

/// Why the player asked to leave its frame. The distinction lets the UI explain
/// a sponsored popover separately from an ordinary external link, without
/// hiding either one.
enum PlayerNavigationReason: Equatable, Sendable {
    /// `window.open` from inside the player, which Ani.pm documents as its
    /// sponsored popover (at most one every five minutes).
    case popup
    /// A main-frame navigation to a page that is not an Ani.pm host.
    case externalPage
    /// A non-web scheme, such as a custom app link.
    case unsupportedScheme
}

/// Hosts the local shell page and keeps the embed inside it.
///
/// The event/navigation policy lives here once; only the view host differs
/// between UIKit and AppKit.
final class EmbedCoordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    var onEvent: (PlayerEvent) -> Void
    var onBlockedNavigation: (URL, PlayerNavigationReason) -> Void
    var allowedHosts: Set<String>
    private(set) var loadedToken = -1
    private weak var webView: WKWebView?

    init(allowedHosts: Set<String>,
         onEvent: @escaping (PlayerEvent) -> Void,
         onBlockedNavigation: @escaping (URL, PlayerNavigationReason) -> Void) {
        self.allowedHosts = allowedHosts
        self.onEvent = onEvent
        self.onBlockedNavigation = onBlockedNavigation
    }

    func load(html: String, in webView: WKWebView, baseURL: URL) {
        self.webView = webView
        loadedToken += 1
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "aniPlayer", let body = message.body as? String,
              let event = PlayerEvent.parse(json: body) else { return }
        onEvent(event)
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        // Subframes carry the embed itself and its player; they are allowed.
        guard navigationAction.targetFrame?.isMainFrame ?? true else {
            decisionHandler(.allow)
            return
        }
        if url.scheme == "about" { decisionHandler(.allow); return }
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            onBlockedNavigation(url, .unsupportedScheme)
            decisionHandler(.cancel)
            return
        }
        if let host = url.host?.lowercased(), allowedHosts.contains(host) {
            decisionHandler(.allow)
            return
        }
        onBlockedNavigation(url, .externalPage)
        decisionHandler(.cancel)
    }

    /// A `window.open` from inside the player (the documented sponsored
    /// popover). It is never loaded inside the player frame and never opened
    /// silently: the viewer decides.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if let scheme = url.scheme?.lowercased(), scheme != "https", scheme != "http" {
                onBlockedNavigation(url, .unsupportedScheme)
            } else {
                onBlockedNavigation(url, .popup)
            }
        }
        return nil
    }
}

#if os(iOS)
struct EmbedWebView: UIViewRepresentable {
    let html: String
    let reloadToken: Int
    let bridge: PlayerBridge
    let origin: URL
    let allowedHosts: Set<String>
    /// AniOS Controls mode turns off touch handling in the frame: the app's own
    /// bar is the only transport, and taps cannot reach the embedded controls.
    var isInteractive: Bool = true
    var onEvent: (PlayerEvent) -> Void
    var onBlockedNavigation: (URL, PlayerNavigationReason) -> Void

    func makeCoordinator() -> EmbedCoordinator {
        EmbedCoordinator(allowedHosts: allowedHosts,
                         onEvent: onEvent,
                         onBlockedNavigation: onBlockedNavigation)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.add(context.coordinator, name: "aniPlayer")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.backgroundColor = .black
        webView.allowsBackForwardNavigationGestures = false
        webView.isUserInteractionEnabled = isInteractive
        if #available(iOS 16.4, *) {
            webView.isInspectable = false
        }
        bridge.attach(webView)
        context.coordinator.load(html: html, in: webView, baseURL: origin)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onEvent = onEvent
        context.coordinator.onBlockedNavigation = onBlockedNavigation
        context.coordinator.allowedHosts = allowedHosts
        webView.isUserInteractionEnabled = isInteractive
        if context.coordinator.loadedToken != reloadToken {
            context.coordinator.load(html: html, in: webView, baseURL: origin)
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: EmbedCoordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "aniPlayer")
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }
}
#elseif os(macOS)
struct EmbedWebView: NSViewRepresentable {
    let html: String
    let reloadToken: Int
    let bridge: PlayerBridge
    let origin: URL
    let allowedHosts: Set<String>
    /// Kept for parity with iOS. AppKit has no per-view interaction switch, so
    /// the Mac player always stays clickable; the two control modes are still
    /// never drawn into the same frame.
    var isInteractive: Bool = true
    var onEvent: (PlayerEvent) -> Void
    var onBlockedNavigation: (URL, PlayerNavigationReason) -> Void

    func makeCoordinator() -> EmbedCoordinator {
        EmbedCoordinator(allowedHosts: allowedHosts,
                         onEvent: onEvent,
                         onBlockedNavigation: onBlockedNavigation)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.add(context.coordinator, name: "aniPlayer")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsBackForwardNavigationGestures = false
        if #available(macOS 13.3, *) {
            webView.isInspectable = false
        }
        bridge.attach(webView)
        context.coordinator.load(html: html, in: webView, baseURL: origin)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.onEvent = onEvent
        context.coordinator.onBlockedNavigation = onBlockedNavigation
        context.coordinator.allowedHosts = allowedHosts
        if context.coordinator.loadedToken != reloadToken {
            context.coordinator.load(html: html, in: webView, baseURL: origin)
        }
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: EmbedCoordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "aniPlayer")
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }
}
#endif
