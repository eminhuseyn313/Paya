#!/bin/bash
# Week streak rule (Home flame, Progress, share cards) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/streak_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_st_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_st" Paya/WeekStreak.swift tools/streak_logic_test/main.swift
"$OUT/t_st"
rm -rf "$OUT"
