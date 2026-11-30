import WebKit
import XCTest
@testable import AniOS

/// Opt-in integration check. It talks to the live ani.pm API and player, so it
/// is skipped unless `ANiOS_LIVE_CHECK=1` is present in the test environment.
/// Everything else in this bundle runs without a network.
@MainActor
final class LiveIntegrationTests: XCTestCase {
    private static var live: Bool {
        ProcessInfo.processInfo.environment["ANiOS_LIVE_CHECK"] == "1"
    }

    func testPublicEndpointsAnswerWithDocumentedShapes() async throws {
        try XCTSkipUnless(Self.live, "Set ANiOS_LIVE_CHECK=1 to run live checks")

        let api = AniAPI(client: URLSessionHTTPClient())
        let page = try await api.search(query: "frieren", page: 1, limit: 5)
        XCTAssertFalse(page.data.isEmpty, "search returned no titles")
        XCTAssertEqual(page.page, 1)
        print("LIVE search total=\(page.total) first=\(page.data.first?.title ?? "?")")

        let series = try await api.series(anilistId: page.data[0].anilistId)
        XCTAssertGreaterThan(series.episodes.count, 0)
        print("LIVE series=\(series.title.title) episodes=\(series.episodes.count)")

        let top = try await api.top(range: .week, limit: 5)
        XCTAssertFalse(top.isEmpty)
        print("LIVE top-week=\(top.map(\.title).joined(separator: " | "))")
    }

    func testEmbedShellReachesThePlayerInsideWebKit() async throws {
        try XCTSkipUnless(Self.live, "Set ANiOS_LIVE_CHECK=1 to run live checks")

        let api = AniAPI(client: URLSessionHTTPClient())
        let series = try await api.series(anilistId: 154587)
        guard let episode = series.episodes.first(where: { $0.available.sub }) else {
            return XCTFail("Frieren has no subtitled episode in the live catalogue")
        }
        let url = try XCTUnwrap(EmbedURLBuilder.url(anilistId: series.title.anilistId,
                                                    episode: episode.number,
                                                    source: PlaybackSource(language: .sub, hardsub: false),
                                                    autoplay: true))
        print("LIVE embed url=\(url.absoluteString)")

        let recorder = EventRecorder()
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.add(recorder, name: "aniPlayer")

        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700),
                                configuration: configuration)
        let window = UIWindow(frame: webView.frame)
        window.rootViewController = UIViewController()
        window.isHidden = false
        window.rootViewController?.view.addSubview(webView)

        webView.loadHTMLString(EmbedShell.html(embedURL: url), baseURL: URL(string: "https://ani.pm/"))

        let deadline = Date().addingTimeInterval(75)
        while Date() < deadline {
            if recorder.events.contains(where: { $0.contains("\"timeupdate\"") }) { break }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }

        print("LIVE events:\n" + recorder.events.joined(separator: "\n"))
        XCTAssertFalse(recorder.events.isEmpty, "the embed never posted a message to the shell")
        XCTAssertTrue(recorder.events.contains { $0.contains("shellframeloaded") || $0.contains("\"loaded\"") || $0.contains("\"ready\"") },
                      "the embed frame loaded but the player never signalled readiness")
    }

    private final class EventRecorder: NSObject, WKScriptMessageHandler {
        private(set) var events: [String] = []

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? String else { return }
            events.append(body)
        }

        /// The most recent `paused`/`currentTime` pair, or nil when the player
        /// has not reported a time update yet.
        func latestTimeState() -> (paused: Bool, time: Double)? {
            for event in events.reversed() where event.contains("\"event\":\"timeupdate\"") || event.contains("\"event\":\"pause\"") || event.contains("\"event\":\"play\"") {
                guard let data = event.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let payload = object["data"] as? [String: Any] else { continue }
                let time = (payload["currentTime"] as? Double) ?? 0
                let paused = (payload["paused"] as? Bool) ?? true
                return (paused, time)
            }
            return nil
        }
    }

    /// Confirms that the documented `postMessage` command names drive the embed.
    func testPlayerCommandsAreAccepted() async throws {
        try XCTSkipUnless(Self.live, "Set ANiOS_LIVE_CHECK=1 to run live checks")

        let url = try XCTUnwrap(EmbedURLBuilder.url(anilistId: 154587,
                                                    episode: 1,
                                                    source: PlaybackSource(language: .sub, hardsub: false),
                                                    autoplay: true))
        let recorder = EventRecorder()
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.add(recorder, name: "aniPlayer")

        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: configuration)
        let window = UIWindow(frame: webView.frame)
        window.rootViewController = UIViewController()
        window.isHidden = false
        window.rootViewController?.view.addSubview(webView)
        webView.loadHTMLString(EmbedShell.html(embedURL: url), baseURL: URL(string: "https://ani.pm/"))

        func wait(seconds: Double) async throws {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }

        var deadline = Date().addingTimeInterval(75)
        while Date() < deadline, recorder.latestTimeState() == nil { try await wait(seconds: 1) }
        try await wait(seconds: 3)
        let playing = try XCTUnwrap(recorder.latestTimeState(), "player never reported a time update")
        print("LIVE before commands paused=\(playing.paused) time=\(playing.time)")

        _ = try await webView.evaluateJavaScript("window.aniCommand('pause')")
        try await wait(seconds: 4)
        let paused = try XCTUnwrap(recorder.latestTimeState())
        print("LIVE after pause paused=\(paused.paused) time=\(paused.time)")

        _ = try await webView.evaluateJavaScript("window.aniCommand('seek', { time: 60 })")
        try await wait(seconds: 4)
        let sought = try XCTUnwrap(recorder.latestTimeState())
        print("LIVE after seek time=\(sought.time)")

        _ = try await webView.evaluateJavaScript("window.aniCommand('play')")
        try await wait(seconds: 4)
        let resumed = try XCTUnwrap(recorder.latestTimeState())
        print("LIVE after play paused=\(resumed.paused) time=\(resumed.time)")

        XCTAssertTrue(paused.paused, "the pause command did not pause the player")
        XCTAssertGreaterThan(sought.time, 40, "the seek command did not move the playhead")
        XCTAssertFalse(resumed.paused, "the play command did not resume the player")
    }
}
