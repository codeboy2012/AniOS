#!/usr/bin/env python3
"""Check local documentation links and stale paths after repository moves.

Run from anywhere:

    python3 scripts/validation/check-docs.py

It intentionally does not fetch external URLs. Exit status is non-zero when a
local link is missing or a stale path is found in a maintained file.
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
SKIP_DIRS = {
    ".git",
    ".freebuff",
    "node_modules",
    ".astro",
    "DerivedData",
    "build",
    "build-ios",
    "build-ios-release",
    "build-tv",
    "dist",
}
SKIP_DIR_PREFIXES = ("build-", "builds-")
TEXT_SUFFIXES = {
    ".md",
    ".markdown",
    ".yml",
    ".yaml",
    ".sh",
    ".py",
    ".swift",
    ".mjs",
    ".js",
    ".ts",
    ".astro",
    ".json",
}
STALE_PATHS = (
    "AniOS/website",
    "AniOS/Brand/",
    "AniOS/docs/",
    "ANI-WRAPPER-README",
    "tools/local-test-server",
    "docs/screenshots/",
    "docs/RELEASE-1.2.md",
    "docs/SCREEN-TIME-ATTRIBUTION.md",
)
HISTORICAL_FILES = {
    ROOT / "CHANGELOG.md",
    ROOT / "docs/REPOSITORY-AUDIT.md",
    ROOT / "docs/REPOSITORY-CLEANUP.md",
    ROOT / "scripts/validation/check-docs.py",
}
LINK_RE = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
CODE_FENCE_RE = re.compile(r"```.*?```", re.DOTALL)
INLINE_CODE_RE = re.compile(r"`[^`\n]*`")
SCHEME_RE = re.compile(r"^[a-zA-Z][a-zA-Z0-9+.-]*:")


def iter_files() -> list[Path]:
    files: list[Path] = []
    for current, dirs, names in os.walk(ROOT):
        path = Path(current)
        dirs[:] = [
            d
            for d in dirs
            if d not in SKIP_DIRS
            and not d.startswith(SKIP_DIR_PREFIXES)
            and not (path / d).is_symlink()
        ]
        for name in names:
            files.append(path / name)
    return files


def link_exists(source: Path, target: str) -> bool:
    target = target.strip()
    if target.startswith("<") and target.endswith(">"):
        target = target[1:-1]
    # Markdown optional title: (path "title")
    target = target.split()[0] if target.split() else target
    if not target or target.startswith("#"):
        return True
    if target.startswith("//") or SCHEME_RE.match(target):
        return True
    if target.startswith("/"):
        # Root-relative website routes are not repository links.
        return True

    path_part = target.split("#", 1)[0].split("?", 1)[0]
    if not path_part:
        return True
    resolved = (source.parent / unquote(path_part)).resolve()
    try:
        resolved.relative_to(ROOT)
    except ValueError:
        return False
    return resolved.exists()


def check_links(files: list[Path]) -> list[str]:
    errors: list[str] = []
    checked = 0
    for path in files:
        if path.suffix.lower() not in {".md", ".markdown"}:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            errors.append(f"{path.relative_to(ROOT)}: not valid UTF-8")
            continue
        text = CODE_FENCE_RE.sub("", text)
        text = INLINE_CODE_RE.sub("", text)
        for match in LINK_RE.finditer(text):
            target = match.group(1).strip()
            checked += 1
            if not link_exists(path, target):
                errors.append(
                    f"{path.relative_to(ROOT)}: missing local link target: {target}"
                )
    print(f"checked {checked} Markdown links in {len(files)} files")
    return errors


def check_stale_paths(files: list[Path]) -> list[str]:
    errors: list[str] = []
    for path in files:
        if path in HISTORICAL_FILES or path.suffix.lower() not in TEXT_SUFFIXES:
            continue
        if path.name == "package-lock.json":
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        for stale in STALE_PATHS:
            if stale in text:
                errors.append(
                    f"{path.relative_to(ROOT)}: stale path reference: {stale}"
                )
    return errors


def main() -> int:
    files = iter_files()
    errors = check_links(files)
    errors.extend(check_stale_paths(files))
    if errors:
        print(f"\n{len(errors)} problem(s):", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1
    print("documentation links and repository paths are consistent")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
