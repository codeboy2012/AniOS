#!/usr/bin/env python3
"""Local test server for the Ani iOS app's page validation and error screen.

Error handling must not depend on Ani actually being down, so the app accepts a
debug launch URL (`-AniStartURL`) and this server provides the responses to test.

Usage:
    python3 tools/local-test-server.py 8765

    # HTTP status handling
    xcrun simctl launch <udid> com.anipm.app -AniStartURL http://127.0.0.1:8765/403

    # a redirect that ends in 200 (must load, not fail)
    xcrun simctl launch <udid> com.anipm.app -AniStartURL http://127.0.0.1:8765/redirect

    # a closed port (connection refused)
    xcrun simctl launch <udid> com.anipm.app -AniStartURL http://127.0.0.1:9/

The page also reports whether the app's injected page script ran: it contains a
`#dontfoid` tap trap that the script neutralises. A third check embeds the player
host (`embed.settlar.io`) in an iframe to show that a non-app-bound subframe still
loads. Ani's own pages are still checked
on the live site, because a cross-site request from 127.0.0.1 would test hotlink
policy rather than the app's ad blocker.
"""
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ani local test page</title>
<style>
  body { font: 16px/1.5 -apple-system, system-ui, sans-serif; margin: 0; padding: 28px;
         background: #fff; color: #111; }
  @media (prefers-color-scheme: dark) { body { background: #111; color: #eee; } }
  h1 { font-size: 22px; }
  ul { padding-left: 20px; }
  li { margin: 6px 0; }
  .ok { color: #0a7a3d; } .bad { color: #b00020; }
</style></head>
<body>
<h1>Ani local test page</h1>
<p>If this page is visible, the app accepted an HTTP 200 main-frame response.</p>
<ul>
  <li id="ad">ad script: waiting…</li>
  <li id="injected">Ani page script: waiting…</li>
  <li id="frame">third-party iframe (embed.settlar.io): waiting…</li>
</ul>
<iframe id="player" src="https://embed.settlar.io/" title="third-party player frame"
        style="width: 1px; height: 1px; border: 0"></iframe>
<!-- The app's injected page script neutralises this tap trap by setting
     pointer-events: none, so its computed style shows whether the user script ran. -->
<div id="dontfoid" style="position: fixed; inset: 0; pointer-events: auto; background: transparent"></div>
<!-- Ani's own pages are checked on the live site: this page is on 127.0.0.1, so a
     cross-site asset from anipm.pk would test the CDN's hotlink policy, not the
     app's ad blocker. -->
<script src="https://acscdn.com/script/aclib.js"></script>
<script>
  function mark(id, text, ok) {
    var el = document.getElementById(id);
    el.textContent = text;
    el.className = ok ? 'ok' : 'bad';
  }
  setTimeout(function () {
    var blocked = typeof aclib === 'undefined';
    mark('ad', 'ad script (acscdn.com): ' + (blocked ? 'BLOCKED' : 'LOADED'), blocked);
    var trap = document.getElementById('dontfoid');
    var ran = !!trap && getComputedStyle(trap).pointerEvents === 'none';
    mark('injected', 'Ani page script: ' + (ran ? 'RAN' : 'did not run'), ran);
  }, 2000);
  document.getElementById('player').addEventListener('load', function () {
    // App-bound domains restrict top-level navigation, not subframes, so a player
    // frame on a host that is not in WKAppBoundDomains must still load.
    mark('frame', 'third-party iframe (embed.settlar.io): LOADED', true);
  });
</script>
</body></html>
"""

BODY_ONLY = "<!doctype html><html><head><meta charset='utf-8'><title>status</title></head><body>status page</body></html>"


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        path = self.path.split("?")[0]
        if path in ("/", "/index.html"):
            self.respond(200, PAGE)
            return
        if path == "/redirect":
            self.send_response(302)
            self.send_header("Location", "/")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if path == "/slow":
            time.sleep(3)
            self.respond(200, PAGE)
            return
        if path in ("/200", "/403", "/404", "/429", "/451", "/500", "/503"):
            code = int(path[1:])
            self.respond(code, PAGE if code == 200 else BODY_ONLY)
            return
        self.respond(404, BODY_ONLY)

    def respond(self, code, body):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):
        sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    print(f"Ani test server on http://127.0.0.1:{port}/", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
