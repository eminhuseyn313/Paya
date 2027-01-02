#!/bin/bash
# Set maths (units, volume, estimated max, records, plates) with the Linux Swift compiler.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/workout_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/paya_wl_XXXXXX")"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_wl" Paya/Tr.swift Paya/ExerciseLoadLogic.swift tools/workout_logic_test/main.swift
"$OUT/t_wl"
rm -rf "$OUT"
