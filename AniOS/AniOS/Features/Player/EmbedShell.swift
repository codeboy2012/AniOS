import Foundation

/// The local page that frames the ani.pm player.
///
/// ani.pm answers `302` to a *top-level* embed request (it sends the visitor to
/// the title page) and only serves the player to a framed request, so a
/// `WKWebView` cannot load the embed URL directly. This document is loaded with
/// the embed's own origin as its base URL and frames the embed; it also relays
/// the documented `postMessage` protocol to native code and exposes a command
/// hook.
///
/// The shell does three things and nothing else:
///
/// 1. Frames the embed (`/embed/ani/{id}/{episode}/{sub|dub}`) at full size.
/// 2. Sends the documented `hello` handshake once the frame loads, then flushes
///    any commands native code issued while the frame was still loading, so a
///    command sent at player-open time is never dropped.
/// 3. Relays messages from the frame to `WKScriptMessageHandler("aniPlayer")`,
///    after checking the documented `origin` and `source`.
enum EmbedShell {
    /// The origin the shell will accept messages from, derived from the embed
    /// URL so a mirror domain is handled exactly like the primary one.
    static func originString(for embedURL: URL) -> String {
        guard let scheme = embedURL.scheme, let host = embedURL.host else {
            return "https://ani.pm"
        }
        return "\(scheme)://\(host)"
    }

    static func html(embedURL: URL) -> String {
        let source = embedURL.absoluteString
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
        let origin = originString(for: embedURL)
        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
        <meta name="color-scheme" content="dark">
        <style>
          html, body { margin: 0; padding: 0; height: 100%; background: #000; overflow: hidden; }
          #stage { position: fixed; inset: 0; }
          iframe { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; background: #000; }
        </style>
        </head>
        <body>
        <div id="stage">
          <iframe id="aniPlayer"
                  src="\(source)"
                  title="Ani.pm player"
                  allow="autoplay; fullscreen; picture-in-picture; encrypted-media; screen-wake-lock"
                  allowfullscreen
                  playsinline
                  webkit-playsinline
                  referrerpolicy="unsafe-url"></iframe>
        </div>
        <script>
        (function () {
          var ORIGIN = '\(origin)';
          var frame = document.getElementById('aniPlayer');
          var seq = 0;
          var connected = false;
          var queue = [];

          function post(payload) {
            try { window.webkit.messageHandlers.aniPlayer.postMessage(JSON.stringify(payload)); } catch (e) {}
          }

          function deliver(message) {
            try { frame.contentWindow.postMessage(message, ORIGIN); } catch (e) {}
          }

          // Documented page -> embed message shape. Commands issued before the
          // frame has loaded are queued rather than lost.
          function send(command, args) {
            var message = { ns: 'anipm.player', v: 1, id: ++seq, cmd: command, args: args || {} };
            if (!connected) {
              queue.push(message);
              return 'queued';
            }
            deliver(message);
            return 'sent';
          }

          window.aniCommand = send;

          frame.addEventListener('load', function () {
            connected = true;
            send('hello', {});           // documented handshake; its reply carries the state
            var pending = queue;
            queue = [];
            for (var i = 0; i < pending.length; i++) { deliver(pending[i]); }
            post({ ns: 'anipm.player', v: 1, event: 'shellframeloaded', data: {} });
          });

          window.addEventListener('message', function (event) {
            if (event.origin !== ORIGIN) return;
            if (event.source !== frame.contentWindow) return;
            var message = event.data;
            if (!message || message.ns !== 'anipm.player') return;
            post(message);
          });

          window.addEventListener('error', function (event) {
            post({ ns: 'anipm.player', v: 1, event: 'shellerror', data: { message: String(event.message || '') } });
          });
        })();
        </script>
        </body>
        </html>
        """
    }
}
