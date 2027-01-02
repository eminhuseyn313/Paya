#!/bin/bash
# Compiles the Watch start rules with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/watch_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_watch_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_watch" "PayaWatch Watch App/WatchStartRules.swift" tools/watch_logic_test/main.swift
"$OUT/t_watch"
rm -rf "$OUT"
