#!/bin/sh
# Xcode Cloud runs this right after it clones Paya (Emin, Dec 30: builds go to TestFlight without his Mac).
# Same checks as "1 Update Paya" / "2 Send to TestFlight": stop the build early if a check fails.
# Build numbers: Xcode Cloud sets them itself (App Store Connect > Xcode Cloud > Settings > Build Number).
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"
echo "Paya cloud build · $(git log -1 --oneline 2>/dev/null || echo "$CI_COMMIT")"
# A Swift table with the same key twice compiles, then crashes the app on open.
python3 scripts/check_duplicate_keys.py
# Banned crash patterns and translation placeholders (CLAUDE.md rule 5).
python3 scripts/preflight.py
