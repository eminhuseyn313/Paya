#!/bin/bash
# Compiles the pure Daily coach logic (summary rounding + no-AI templates) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/daily_coach_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_dc_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_dc" Paya/Tr.swift Paya/DurationText.swift Paya/DailyCoachSummary.swift Paya/DailyCoachTemplates.swift Paya/RoadmapSummary.swift Paya/AIDiagnostics.swift tools/daily_coach_test/main.swift
"$OUT/t_dc"
rm -rf "$OUT"
