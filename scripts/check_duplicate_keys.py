#!/usr/bin/env python3
"""Stops a release if any Swift dictionary literal has the same key twice.

Swift compiles such a literal, then crashes the app the first time it is read
("Fatal error: Dictionary literal contains duplicate keys"). That is what froze
build 24 Dec on the Həftən sheet (NoopL10n "Normal" twice). Run: python3 scripts/check_duplicate_keys.py
"""
import collections, glob, os, re, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
files = [f for pat in ("Paya/**/*.swift", "PayaWidgets/**/*.swift", "PayaWatch*/**/*.swift", "LocalPackages/**/*.swift")
         for f in glob.glob(os.path.join(root, pat), recursive=True)]
problems = []
for f in files:
    s = open(f, encoding="utf-8").read()
    for m in re.finditer(r"=\s*\[", s):
        i = m.end(); depth = 1; j = i
        while j < len(s) and depth:
            c = s[j]
            if c in "[(": depth += 1
            elif c in "])": depth -= 1
            elif c == '"':
                k = j + 1
                while k < len(s) and s[k] != '"':
                    if s[k] == "\\": k += 1
                    k += 1
                j = k
            j += 1
        body = s[i:j - 1]
        keys, d = [], 0
        for t in re.finditer(r'"((?:[^"\\]|\\.)*)"\s*:(?!:)|[\[\(]|[\]\)]', body):
            g = t.group(0)
            if g in "[(": d += 1
            elif g in "])": d -= 1
            elif d == 0: keys.append(t.group(1))
        dup = [k for k, n in collections.Counter(keys).items() if n > 1]
        if dup:
            problems.append(f"{os.path.relpath(f, root)}:{s[:m.start()].count(chr(10)) + 1}: same key twice: {', '.join(dup)}")
if problems:
    print("STOP: these tables would crash Paya when opened:")
    print("\n".join(problems))
    sys.exit(1)
print(f"Duplicate-key check OK ({len(files)} Swift files).")
