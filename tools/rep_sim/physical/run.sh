#!/bin/bash
# Physical lift model vs the watch's real RepDetector (Jan 2 2027 runner).
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/rep_sim/physical/run.sh
set -e
cd "$(dirname "$0")/../../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_rep_XXXXXX")"
cat tools/rep_sim/physical/sim.swift tools/rep_sim/physical/driver.swift > "$OUT/main.swift"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_rep" "$OUT/main.swift" tools/rep_sim/feat.swift "PayaWatch Watch App/RepDetector.swift" tools/rep_sim/physical/RepDetectorOld.swift
"$OUT/t_rep"
rm -rf "$OUT"
