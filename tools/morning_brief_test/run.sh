#!/bin/bash
# Compiles the pure Morning Brief logic (WakeDetector, brief rules, My journey maths) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/morning_brief_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_mb_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_mb" Paya/Tr.swift Paya/DurationText.swift Paya/DailyCoachSummary.swift Paya/DailyCoachTemplates.swift Paya/RoadmapSummary.swift Paya/AIDiagnostics.swift Paya/WakeDetector.swift Paya/MorningBriefLogic.swift Paya/JourneyEngine.swift tools/morning_brief_test/main.swift
"$OUT/t_mb"
rm -rf "$OUT"
