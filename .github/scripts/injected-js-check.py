#!/usr/bin/env python3
"""Local pre-check for test_45_injectedScriptsNeverTakeOverPageNavigation.

Emulates -[LEANCustomInterferenceRemovalDiagnostics javascriptCodeOnly:] (strip
// and /* */ comments) and asserts none of the forbidden navigation-taking-over
patterns survive in the scripts the shell injects into pages. Also scans the RAW
file, so a match hidden inside a string literal still shows up as evidence.
"""
import sys

FILES = [
    "LeanIOS/customJS.js",
    "LeanIOS/iosCustomJS.js",
    "LeanIOS/GoNativeJSBridgeLibrary.js",
]

FORBIDDEN = [
    "window.open",
    "window['open']",
    'window["open"]',
    "defineProperty(window",
    "elementFromPoint",
    "preventDefault",
    ".remove()",
    "querySelectorAll",
]


def javascript_code_only(source):
    out = []
    i = 0
    n = len(source)
    while i < n:
        c = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if c == "/" and nxt == "/":
            while i < n and source[i] != "\n":
                i += 1
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (source[i] == "*" and source[i + 1] == "/"):
                i += 1
            i = min(n, i + 2)
            continue
        out.append(c)
        i += 1
    return "".join(out)


failed = False
for path in FILES:
    with open(path, encoding="utf-8") as handle:
        raw = handle.read()
    code = javascript_code_only(raw)
    hits = {p: raw.find(p) for p in FORBIDDEN if p in code}
    raw_hits = {p: raw.find(p) for p in FORBIDDEN if p in raw}
    if hits:
        failed = True
        print("FAIL %s: forbidden pattern in code: %s" % (path, hits))
    else:
        print("ok   %-46s (raw hits, comments only: %s)"
              % (path, raw_hits if raw_hits else "none"))

sys.exit(1 if failed else 0)
