#!/bin/bash
# Compiles the pure Apple Health logic (sleep night per device, source switches, data types) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/health_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_hl_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_hl" Paya/Tr.swift Paya/DurationText.swift Paya/BiometricTypes.swift Paya/SleepNightBuilder.swift Paya/AdaptiveCore.swift Paya/SourcePrefs.swift Paya/ConditionGate.swift Paya/UITestFakeHealth.swift tools/health_logic_test/main.swift
"$OUT/t_hl"
rm -rf "$OUT"
