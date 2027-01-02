#!/bin/bash
# Compiles the condition gate (who sees flare and condition features) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/persona_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_persona_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_persona" Paya/Tr.swift Paya/DurationText.swift Paya/BiometricTypes.swift Paya/SleepNightBuilder.swift Paya/AdaptiveCore.swift Paya/SourcePrefs.swift Paya/ConditionGate.swift Paya/PublicFeatureGate.swift tools/persona_logic_test/main.swift
"$OUT/t_persona"
rm -rf "$OUT"
