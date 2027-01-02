#!/bin/bash
# Compiles the microphone format check (Jan 2 crash) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/crash_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_crash_XXXXXX")"
sed -n '/^nonisolated enum BioAgeNorms/,$p' Paya/BiologicalAgeCard.swift > "$OUT/bioage_norms.swift"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_crash" Paya/AudioTapFormat.swift Paya/IntentWeight.swift Paya/ClockText.swift "$OUT/bioage_norms.swift" tools/crash_logic_test/main.swift
"$OUT/t_crash"
rm -rf "$OUT"
