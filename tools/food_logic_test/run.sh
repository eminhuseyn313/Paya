#!/bin/bash
# Compiles the pure food logic with the Linux Swift compiler and runs real examples.
# Usage: SWIFT_BIN=/path/to/swift/usr/bin tools/food_logic_test/run.sh
set -e
cd "$(dirname "$0")/../.."
OUT="${TMPDIR:-/tmp}/paya_food_test"
mkdir -p "$OUT"
"${SWIFT_BIN:-}/swiftc" -O -o "$OUT/t_food" Paya/Tr.swift Paya/FoodQuickLogic.swift Paya/CommonFoodsData.swift Paya/ExtraFoodsData.swift tools/food_logic_test/main.swift
"$OUT/t_food"
