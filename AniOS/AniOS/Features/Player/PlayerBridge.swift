import Foundation
import WebKit

/// Anything that can forward a documented player command into the web view.
///
/// The whole command channel is main-actor confined: the only sink in the app
/// evaluates JavaScript on a `WKWebView`, which must happen on the main actor,
/// and every caller (`PlayerViewModel`) already lives there.
@MainActor
protocol PlayerCommandSink: AnyObject {
    func send(_ command: String, arguments: [String: Any])
}

/// Holds the live `WKWebView` so the player model can drive the embed without
/// knowing about WebKit.
@MainActor
final class PlayerBridge: PlayerCommandSink {
    private weak var webView: WKWebView?

    func attach(_ webView: WKWebView) {
        self.webView = webView
    }

    func send(_ command: String, arguments: [String: Any] = [:]) {
        guard let webView else { return }
        let payload = (try? JSONSerialization.data(withJSONObject: arguments))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let script = "window.aniCommand && window.aniCommand('\(command)', \(payload));"
        webView.evaluateJavaScript(script, completionHandler: nil)
    }
}
