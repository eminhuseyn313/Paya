#!/bin/bash
# Compiles Tidy my days and the Gym Brain statistics with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/gym_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_gym_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_gym" Paya/Tr.swift Paya/TidyDaysEngine.swift Paya/GymBrainMath.swift tools/gym_logic_test/main.swift
"$OUT/t_gym"
rm -rf "$OUT"
