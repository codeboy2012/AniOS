#!/usr/bin/env python3
"""Cheap structural sanity check for a hand-edited Ani.xcodeproj/project.pbxproj.

Not a substitute for Xcode, but it catches the realistic failure modes of
scripted edits: unbalanced braces/parens, CRLF contamination, duplicated
object ids, and dangling file references.
"""
import re
import sys
from collections import Counter

PBX = "Ani.xcodeproj/project.pbxproj"

with open(PBX, encoding="utf-8", newline="") as handle:
    text = handle.read()

problems = []

if "\r\n" in text:
    problems.append("file contains CRLF line endings")

no_comments = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', no_comments)
for opener, closer, label in (("{", "}", "braces"), ("(", ")", "parens")):
    if stripped.count(opener) != stripped.count(closer):
        problems.append("%s unbalanced: %d vs %d"
                        % (label, stripped.count(opener), stripped.count(closer)))

ids = re.findall(r"^\s*([A-Fa-f0-9]{24}) /\*.*?\*/ = \{", text, flags=re.M)
dupes = [i for i, n in Counter(ids).items() if n > 1]
if dupes:
    problems.append("duplicate object ids: %s" % ", ".join(sorted(dupes)))

# Every PBXBuildFile fileRef must have a PBXFileReference definition.
refs = set(re.findall(r"fileRef = ([A-F0-9]{24})", text))
defined = set(ids)
missing = sorted(refs - defined)
if missing:
    problems.append("fileRef targets with no definition: %s" % ", ".join(missing))

# Every Sources/Resources phase id must have a PBXBuildFile definition.
phases = re.findall(r"\n\t\t\t\t([A-F0-9]{24}) /\*.*? in (?:Sources|Resources) \*/,", text)
orphans = sorted({p for p in phases if p not in set(re.findall(r"^\s*([A-F0-9]{24}) /\*.*? in (?:Sources|Resources) \*/", text, flags=re.M))})
if orphans:
    problems.append("phase entries with no PBXBuildFile: %s" % ", ".join(orphans))

print("objects: %d, build files: %d, lines: %d"
      % (len(ids), len(re.findall(r"isa = PBXBuildFile", text)), text.count("\n")))
if problems:
    for problem in problems:
        print("FAIL: " + problem)
    sys.exit(1)
print("pbxproj structure OK")
