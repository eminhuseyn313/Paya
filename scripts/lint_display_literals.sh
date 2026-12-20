#!/bin/bash
# Lists English string literals returned from display-style properties without Tr.t(...).
# Run:  bash scripts/lint_display_literals.sh   (read-only; prints file:line)
cd "$(dirname "$0")/../Paya" || exit 1
grep -n -E 'case \.[a-zA-Z0-9_]+(, \.[a-zA-Z0-9_]+)*: *return "[A-Z][^"]*"' *.swift \
  | grep -v 'Tr\.' | grep -v -E 'systemName|icon|Icon|color|Color|hex|Key|key|id:' \
  | head -400
