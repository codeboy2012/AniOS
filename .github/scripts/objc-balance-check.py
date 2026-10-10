#!/usr/bin/env python3
"""Balance check for hand-edited Objective-C sources.

Catches the realistic failure mode of scripted/large edits — a dropped or extra
brace, paren or bracket — without needing a compiler on the host.

A single character scanner (not regexes) walks the file so comments, string
literals and character literals are removed exactly; regex stripping gets the
order wrong for text like @"https://ani.pm/" and reports phantom imbalances.
"""
import sys

FILES = [
    "LeanIOS/LEANWebViewController.m",
    "LeanIOS/LEANWindowsManager.m",
    "LeanIOS/LEANWindowsManager.h",
    "LeanIOS/LEANRegexRulesManager.m",
    "LeanIOS/LEANMenuViewController.m",
    "LeanIOS/LEANWebViewPool.m",
    "LeanIOSTests/LEANCustomInterferenceRemovalDiagnostics.m",
    "LeanIOSTests/LEANPopupNavigationDiagnostics.m",
    "LeanIOSTests/LEANSafeAreaDiagnostics.m",
    "LeanIOSTests/WKWebViewCompatibilityDiagnostics.m",
]


def strip_code(text):
    """Return the source with comments and literals replaced by spaces."""
    out = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if c == "/" and nxt == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i = min(n, i + 2)
            continue
        if c == '"':
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            out.append(" ")
            continue
        if c == "'":
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == "'":
                    i += 1
                    break
                i += 1
            out.append(" ")
            continue
        out.append(c)
        i += 1
    return "".join(out)


PAIRS = [("{", "}", "brace"), ("(", ")", "paren"), ("[", "]", "bracket")]

failed = False
for path in FILES:
    with open(path, encoding="utf-8") as handle:
        code = strip_code(handle.read())
    report = []
    for opener, closer, label in PAIRS:
        if code.count(opener) != code.count(closer):
            failed = True
            report.append("%s %d/%d" % (label, code.count(opener), code.count(closer)))
    print("%-58s %s" % (path, ", ".join(report) if report else "balanced"))

sys.exit(1 if failed else 0)
