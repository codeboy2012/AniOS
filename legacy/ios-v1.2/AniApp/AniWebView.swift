import SwiftUI
import UIKit
import WebKit

/// A full-screen WKWebView for Ani with validated page loads.
///
/// A page only counts as loaded when the *final* main-frame response (after
/// redirects) is HTTP 200. Anything else — a non-200 status, a navigation error, a
/// moved-domain placeholder — shows the native screen instead, and the other live
/// Ani domains are tried before the failure is reported.
struct AniWebView: UIViewRepresentable {
    let loadGeneration: Int
    let networkSnapshot: () -> AniNetworkSnapshot
    let onPageReady: (URL) -> Void
    let onPageFailure: (AniFailure) -> Void
    let onAdBlockerStatus: (String) -> Void
    let onCreate: (WKWebView) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            networkSnapshot: networkSnapshot,
            onPageReady: onPageReady,
            onPageFailure: onPageFailure,
            onAdBlockerStatus: onAdBlockerStatus,
            onCreate: onCreate
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let coordinator = context.coordinator
        let configuration = Self.makeConfiguration()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        coordinator.attach(webView)
        DispatchQueue.main.async { onCreate(webView) }
        coordinator.start()
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.setGeneration(loadGeneration)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.tearDown()
    }

    /// The only way Ani creates its web view configuration.
    ///
    /// `WKAppBoundDomains` in `Info.plist` restricts *every* web view in the app by
    /// default (JavaScript injection, custom content, cookies and message handlers are
    /// denied). Opting this web view into `limitsNavigationsToAppBoundDomains` does
    /// two things at once:
    ///
    /// 1. It grants Ani's own pages the WebKit APIs they already use — injected user
    ///    scripts, content rule lists (ad blocking and cosmetic hiding), cookies and
    ///    `evaluateJavaScript` — because they load from an app-bound domain.
    /// 2. It makes WebKit itself refuse a top-level navigation away from those
    ///    domains, below the app's delegates, so redirects and `window.open` cannot
    ///    sidestep the allowlist.
    ///
    /// The flag must be set before the web view is created; it cannot be changed later.
    ///
    /// The configuration deliberately keeps the default **persistent** website data
    /// store: Ani's logins, cookies and local storage must survive relaunches. Do not
    /// switch to `WKWebsiteDataStore.nonPersistent()` to influence Screen Time. On
    /// iOS 26 WebKit installs a Screen Time webpage controller for every web view and
    /// suppresses its web-usage recording only for non-persistent stores, so such a
    /// change would not attribute browsing to Ani — it would suppress the record and
    /// log the user out. Attribution is Apple's; see `docs/platform-support/SCREEN-TIME-ATTRIBUTION.md`.
    static func makeConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.limitsNavigationsToAppBoundDomains = true
        configuration.userContentController.addUserScript(pageScript)

        if #available(iOS 18.6, *) {
            configuration.webExtensionController = WKWebExtensionController()
        }

        return configuration
    }

    /// Keeps video inline and neutralises Ani's transparent `#dontfoid` tap trap.
    /// Cosmetic hiding itself uses WebKit's content rule lists, not this script.
    private static let pageScript = WKUserScript(
        source: """
        (() => {
          const setInline = video => {
            if (!(video instanceof HTMLVideoElement)) return;
            video.setAttribute('playsinline', '');
            video.setAttribute('webkit-playsinline', '');
          };
          const passTouchesThroughKnownTrap = node => {
            if (!(node instanceof Element)) return;
            const traps = [];
            if (node.id === 'dontfoid') traps.push(node);
            if (node.querySelectorAll) traps.push(...node.querySelectorAll('#dontfoid'));
            for (const trap of traps) {
              if (trap.style.getPropertyValue('pointer-events') !== 'none' || trap.style.getPropertyPriority('pointer-events') !== 'important') {
                trap.style.setProperty('pointer-events', 'none', 'important');
              }
            }
          };
          document.querySelectorAll('video').forEach(setInline);
          document.querySelectorAll('#dontfoid').forEach(passTouchesThroughKnownTrap);
          document.addEventListener('play', event => setInline(event.target), true);
          new MutationObserver(records => {
            for (const record of records) {
              for (const node of record.addedNodes) {
                if (node instanceof HTMLVideoElement) setInline(node);
                else if (node.querySelectorAll) node.querySelectorAll('video').forEach(setInline);
                passTouchesThroughKnownTrap(node);
              }
              if (record.type === 'attributes') passTouchesThroughKnownTrap(record.target);
            }
          }).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['id', 'style'] });
        })();
        """,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: false
    )

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let networkSnapshot: () -> AniNetworkSnapshot
        private let onPageReady: (URL) -> Void
        private let onPageFailure: (AniFailure) -> Void
        private let onAdBlockerStatus: (String) -> Void
        private let onCreate: (WKWebView) -> Void

        private weak var webView: WKWebView?
        private var uBlockRuntime: AnyObject?
        private var contentRuleLists: [WKContentRuleList] = []

        private var didStart = false
        private var lastGeneration = 0
        private var currentRequestURL = AniDomains.startURL
        private var attemptedHosts: Set<String> = []
        /// Whether a validated page has been shown. Before that, an intentional start
        /// load outside the allowlist is left to WebKit so its app-bound rejection can
        /// be explained, instead of being cancelled silently.
        private var hasLoadedPage = false
        private var provisionalStarted = false
        private var responseAccepted = false
        private var handlingFailure = false
        private var appCancellationAt: Date?

        init(
            networkSnapshot: @escaping () -> AniNetworkSnapshot,
            onPageReady: @escaping (URL) -> Void,
            onPageFailure: @escaping (AniFailure) -> Void,
            onAdBlockerStatus: @escaping (String) -> Void,
            onCreate: @escaping (WKWebView) -> Void
        ) {
            self.networkSnapshot = networkSnapshot
            self.onPageReady = onPageReady
            self.onPageFailure = onPageFailure
            self.onAdBlockerStatus = onAdBlockerStatus
            self.onCreate = onCreate
        }

        // MARK: Lifecycle

        func attach(_ webView: WKWebView) {
            self.webView = webView
        }

        func start() {
            guard !didStart else { return }
            didStart = true
            let initial = AniLaunchOptions.startURL ?? AniDomains.startURL
            currentRequestURL = initial

            Task { @MainActor in
                await installCosmeticFilters()
                await installAdBlocker()

                if let simulated = AniLaunchOptions.simulatedFailure {
                    onPageFailure(AniFailure.make(kind: simulated, context: makeContext()))
                    return
                }
                // Let the freshly installed rule lists reach the web content process
                // before the first request, otherwise that request can slip through.
                try? await Task.sleep(nanoseconds: 250_000_000)
                load(initial)
            }
        }

        func setGeneration(_ generation: Int) {
            guard generation != lastGeneration else { return }
            lastGeneration = generation
            guard didStart else { return }
            attemptedHosts.removeAll()
            // Retry the page the user was on, on Ani's primary domain. A host outside
            // the app-bound domains is never retried, so a restricted navigation cannot
            // turn into a retry loop.
            let target = AniDomains.isAniURL(currentRequestURL)
                ? AniDomains.primaryURL(matching: currentRequestURL)
                : AniDomains.startURL
            load(target)
        }

        func tearDown() {
            appCancellationAt = Date()
            webView?.stopLoading()
            webView?.navigationDelegate = nil
            webView?.configuration.userContentController.removeAllContentRuleLists()
            contentRuleLists.removeAll()
            uBlockRuntime = nil
            webView = nil
        }

        // MARK: Loading

        private func load(_ url: URL) {
            guard let webView else { return }
            appCancellationAt = Date()
            webView.stopLoading()
            currentRequestURL = url
            provisionalStarted = false
            responseAccepted = false
            handlingFailure = false
            webView.isHidden = false
            var request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 25)
            request.timeoutInterval = 25
            webView.load(request)
        }

        // MARK: Content filtering

        private func installCosmeticFilters() async {
            guard let list = await AniContentFilters.compileCosmeticRuleList() else {
                NSLog("Ani cosmetic hiding is off: no rule list could be compiled")
                return
            }
            contentRuleLists.append(list)
            webView?.configuration.userContentController.add(list)
            NSLog("Ani cosmetic rule list installed")
        }

        private func installAdBlocker() async {
            // The host-scoped rules run on every iOS version: uBlock Origin Lite's
            // declarative rules are not reliably applied to an app-embedded web view,
            // and these rules cannot match Ani's own hosts.
            await installBasicAdBlocker()
            if #available(iOS 18.6, *) {
                let started = await startUBlock()
                if !started {
                    onAdBlockerStatus("Basic ad blocking is on")
                }
            }
        }

        private func installBasicAdBlocker() async {
            do {
                let list = try await AniContentFilters.compileBasicRuleList()
                contentRuleLists.append(list)
                webView?.configuration.userContentController.add(list)
                NSLog("Ani basic ad blocker installed (%d hosts)", AniContentFilters.blockedThirdPartyHosts.count)
                onAdBlockerStatus("Basic ad blocking is on")
            } catch {
                NSLog("Ani basic ad blocker failed to compile: %@", String(describing: error))
                onAdBlockerStatus("Ad blocking couldn’t start")
            }
        }

        @available(iOS 18.6, *)
        private func startUBlock() async -> Bool {
            guard let webView,
                  let controller = webView.configuration.webExtensionController else { return false }
            guard let extensionURL = Bundle.main.url(forResource: "uBOLite", withExtension: "zip") else {
                onAdBlockerStatus("uBlock couldn’t be found")
                return false
            }
            do {
                let loadedExtension = try await WKWebExtension(resourceBaseURL: extensionURL)
                let context = WKWebExtensionContext(for: loadedExtension)
                let requiredPermissions: [WKWebExtension.Permission] = [
                    .activeTab,
                    .alarms,
                    .declarativeNetRequest,
                    .declarativeNetRequestWithHostAccess,
                    .scripting,
                    .storage,
                    .unlimitedStorage
                ]
                for permission in requiredPermissions {
                    context.setPermissionStatus(.grantedExplicitly, for: permission)
                }
                context.setPermissionStatus(
                    .grantedExplicitly,
                    for: WKWebExtension.MatchPattern.allURLs()
                )
                try controller.load(context)
                uBlockRuntime = UBlockRuntime(controller: controller, webExtension: loadedExtension, context: context)
                onAdBlockerStatus("uBlock is on")
                return true
            } catch {
                NSLog("uBlock Origin Lite failed to load: %@", String(describing: error))
                onAdBlockerStatus("uBlock couldn’t start")
                return false
            }
        }

        // MARK: Navigation delegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                decisionHandler(.allow) // about:blank, data/blob URLs and app links
                return
            }

            // A missing target frame is a `target="_blank"` request, which is also a
            // top-level intent. Subframes (the video player, ad frames) are always
            // allowed: app-bound domains restrict top-level navigation only.
            let isTopLevel = navigationAction.targetFrame?.isMainFrame
                ?? (navigationAction.targetFrame == nil)
            guard isTopLevel else {
                decisionHandler(.allow)
                return
            }

            if AniDomains.isAniURL(url) {
                if navigationAction.targetFrame == nil {
                    // A new-window link to another Ani page: open it in place, because
                    // the app has a single web view.
                    decisionHandler(.cancel)
                    DispatchQueue.main.async { [weak self] in self?.load(url) }
                    return
                }
                // A new top-level navigation starts a fresh validation cycle.
                currentRequestURL = url
                decisionHandler(.allow)
                return
            }

            // Outside `WKAppBoundDomains`. WebKit would refuse it; refusing it here as
            // well keeps the loaded page intact, never loads an outside site in this
            // restricted web view, and never retries the blocked host.
            if navigationAction.navigationType == .linkActivated {
                // An explicit tap on an outside link belongs in the user's browser.
                openExternally(url)
                decisionHandler(.cancel)
                return
            }
            if !hasLoadedPage {
                // The page Ani was asked to load is outside the allowlist (a test hook,
                // for example). Let WebKit reject it so the failure screen can name
                // the app-bound restriction instead of showing a silent blank view.
                currentRequestURL = url
                decisionHandler(.allow)
                return
            }
            appCancellationAt = Date()
            NSLog("Ani ignored a navigation outside its app-bound domains (host: %@)", url.host ?? "unknown")
            decisionHandler(.cancel)
        }

        /// Opens a link in the system browser. The restricted web view never loads the
        /// outside page itself; only the host is logged, never the full address.
        private func openExternally(_ url: URL) {
            appCancellationAt = Date()
            NSLog("Ani opened an outside link in the browser (host: %@)", url.host ?? "unknown")
            UIApplication.shared.open(url)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            // Subresources (images, scripts, styles, fonts, media, iframes) are never
            // validated here and are always allowed.
            guard navigationResponse.isForMainFrame else {
                decisionHandler(.allow)
                return
            }

            let responseURL = navigationResponse.response.url

            guard let http = navigationResponse.response as? HTTPURLResponse else {
                if let scheme = responseURL?.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                    appCancellationAt = Date()
                    decisionHandler(.cancel)
                    finish(.unknown, context: makeContext(status: nil, url: responseURL),
                           sourceURL: responseURL ?? currentRequestURL)
                } else {
                    decisionHandler(.allow) // about:blank and other non-web frames
                }
                return
            }

            if http.statusCode == 200 {
                responseAccepted = true
                decisionHandler(.allow)
            } else {
                let diagnosis = AniFailure.diagnose(status: http.statusCode)
                appCancellationAt = Date()
                decisionHandler(.cancel)
                finish(diagnosis.kind,
                       context: makeContext(status: http.statusCode, url: responseURL, note: diagnosis.note),
                       sourceURL: responseURL ?? currentRequestURL)
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            provisionalStarted = true
            responseAccepted = false
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Same-document navigations (in-page anchors, SPA history changes) do not
            // produce a new main-frame response. They keep the current page valid.
            guard provisionalStarted else { return }
            guard responseAccepted else {
                finish(.unknown,
                       context: makeContext(note: "The main frame finished without a validated HTTP 200 response."),
                       sourceURL: webView.url ?? currentRequestURL)
                return
            }
            confirmLoadedPage(in: webView)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            handleNavigationError(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleNavigationError(error)
        }

        // MARK: Failure handling

        private func handleNavigationError(_ error: Error) {
            let nsError = error as NSError
            if isExpectedCancellation(nsError) { return }

            // An app-bound-domain rejection is deliberate and final: it says nothing
            // about the network, and the rejected host must not be retried or replaced
            // with an Ani fallback domain.
            if AniFailure.isAppBoundDomainError(nsError), isMainFrameFailure(nsError) {
                finish(.appBoundDomain,
                       context: makeContext(url: failingURL(nsError), error: nsError,
                                            note: "WebKit refused a top-level navigation outside the app-bound domains."),
                       sourceURL: failingURL(nsError) ?? currentRequestURL,
                       allowDomainFallback: false)
                return
            }

            guard isMainFrameFailure(nsError) else { return }

            let network = networkSnapshot()
            let diagnosis = AniFailure.diagnose(error: nsError, network: network)
            finish(diagnosis.kind,
                   context: makeContext(url: nil, error: nsError, note: diagnosis.note),
                   sourceURL: failingURL(nsError) ?? currentRequestURL)
        }

        /// Cancellations the app itself causes: policy cancels for non-200 responses,
        /// stopLoading for retries, domain fallback and teardown.
        private func isExpectedCancellation(_ error: NSError) -> Bool {
            let isCancellation = (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled)
                || (error.domain == "WebKitErrorDomain" && (error.code == 101 || error.code == 102))
            guard isCancellation else { return false }
            guard let cancelledAt = appCancellationAt else { return false }
            return Date().timeIntervalSince(cancelledAt) < 3
        }

        /// WebKit reports subframe failures through the same delegate. Only the main
        /// frame may replace the page with the native screen.
        private func isMainFrameFailure(_ error: NSError) -> Bool {
            if responseAccepted { return false }
            guard let failing = failingURL(error), let failingHost = failing.host?.lowercased() else {
                return true
            }
            guard let requestedHost = currentRequestURL.host?.lowercased() else { return true }
            return failingHost == requestedHost || AniDomains.isAniHost(failingHost)
        }

        private func failingURL(_ error: NSError) -> URL? {
            if let url = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL { return url }
            return (error.userInfo[NSURLErrorFailingURLStringErrorKey] as? String)
                .flatMap(URL.init(string:))
        }

        private func confirmLoadedPage(in webView: WKWebView) {
            webView.evaluateJavaScript("document.title") { [weak self] result, _ in
                Task { @MainActor [weak self] in
                    guard let self, !self.handlingFailure else { return }
                    let title = (result as? String) ?? ""
                    let host = webView.url?.host?.lowercased() ?? ""

                    // ani.pm serves a 200 "moved" page instead of the site; Ani's own
                    // script usually redirects first, so only treat a page that is
                    // still on ani.pm as a move notice.
                    if host == "ani.pm", AniDomains.looksLikeMoveNotice(title: title) {
                        self.finish(.domainMoved,
                                    context: self.makeContext(url: webView.url,
                                                              note: "The page is Ani’s domain move notice, not the site."),
                                    sourceURL: webView.url)
                        return
                    }

                    self.currentRequestURL = webView.url ?? self.currentRequestURL
                    self.attemptedHosts.removeAll()
                    self.hasLoadedPage = true
                    self.handlingFailure = false
                    self.onPageReady(webView.url ?? self.currentRequestURL)
                }
            }
        }

        /// Reports a failure, first trying the remaining live Ani domains. Each host
        /// is tried at most once per load attempt, so fallback cannot loop.
        private func finish(
            _ kind: AniFailureKind,
            context: AniFailureContext,
            sourceURL: URL?,
            allowDomainFallback: Bool = true
        ) {
            guard !handlingFailure else { return }
            handlingFailure = true

            let failedHost = sourceURL?.host?.lowercased() ?? currentRequestURL.host?.lowercased()
            // A redirect can fail on a different host than the one requested, so mark
            // both: neither may be tried twice, and fallback continues after the host
            // that was actually requested.
            for host in [currentRequestURL.host, failedHost] {
                if let base = AniDomains.baseHost(for: host) { attemptedHosts.insert(base) }
            }

            webView?.stopLoading()
            webView?.isHidden = true

            let fallbackAllowed = allowDomainFallback
                && (AniLaunchOptions.startURL == nil || AniLaunchOptions.allowsDomainFallback)
            if fallbackAllowed,
               let next = AniDomains.nextFallbackHost(after: currentRequestURL.host, attempted: attemptedHosts) {
                load(fallbackURL(for: next, like: sourceURL))
                return
            }

            var context = context
            context.attemptedHosts = AniDomains.liveHosts.filter { attemptedHosts.contains($0) }
            onPageFailure(AniFailure.make(kind: kind, context: context))
        }

        private func fallbackURL(for host: String, like url: URL?) -> URL {
            guard let url,
                  AniDomains.isAniURL(url),
                  var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                return AniDomains.url(host: host)
            }
            components.scheme = "https"
            components.host = host
            return components.url ?? AniDomains.url(host: host)
        }

        private func makeContext(
            status: Int? = nil,
            url: URL? = nil,
            error: NSError? = nil,
            note: String? = nil
        ) -> AniFailureContext {
            AniFailureContext(
                requestedURL: url ?? currentRequestURL,
                attemptedHosts: [],
                network: networkSnapshot(),
                statusCode: status,
                error: error,
                note: note
            )
        }
    }
}

@available(iOS 18.6, *)
private final class UBlockRuntime {
    let controller: WKWebExtensionController
    let webExtension: WKWebExtension
    let context: WKWebExtensionContext

    init(controller: WKWebExtensionController, webExtension: WKWebExtension, context: WKWebExtensionContext) {
        self.controller = controller
        self.webExtension = webExtension
        self.context = context
    }
}
