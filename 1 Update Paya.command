#!/bin/bash
# Double-click me. Gets the newest Paya code. Close Xcode first.
cd "$(dirname "$0")" || exit 1
BR=feature/health-tracking-and-ux-falxux
osascript -e 'tell application "Xcode" to quit' >/dev/null 2>&1
git fetch origin "$BR" && git checkout "$BR" && git reset --hard "origin/$BR"
# New build number for every new code version, so the Apple Watch takes the new watch app
# (it keeps the old one when the number is the same). Only goes up, never down.
CUR=$(grep -m1 -o 'CURRENT_PROJECT_VERSION = [0-9]*' Paya.xcodeproj/project.pbxproj | grep -o '[0-9]*$')
NEWB=$(git rev-list --count HEAD)
if [ "$NEWB" -gt "$CUR" ]; then
  sed -i '' -E "s/CURRENT_PROJECT_VERSION = [0-9]+;/CURRENT_PROJECT_VERSION = $NEWB;/" Paya.xcodeproj/project.pbxproj
fi
# Warns if a Swift table has the same key twice (it builds fine, then crashes the app on open).
python3 scripts/check_duplicate_keys.py || echo "⚠️  Send this message to Claude before you build."
echo ""
echo "✅ Up to date: $(git log -1 --oneline)"
echo "✅ Build number: $(grep -m1 -o 'CURRENT_PROJECT_VERSION = [0-9]*' Paya.xcodeproj/project.pbxproj | grep -o '[0-9]*$')"
echo ""
echo "Now open Xcode and press Cmd+R (scheme: Paya, your iPhone). Only if Xcode shows strange errors: Shift+Cmd+K first."
echo "Watch not updated after a minute? Pick scheme 'Paya Watch' + your Apple Watch at the top, Cmd+R."
open Paya.xcodeproj
read -n 1 -s -r -p "Press any key to close"
