#!/bin/bash
# Double-click me. Gets the newest Paya code. Close Xcode first.
cd "$(dirname "$0")" || exit 1
BR=feature/health-tracking-and-ux-falxux
osascript -e 'tell application "Xcode" to quit' >/dev/null 2>&1
git fetch origin "$BR" && git checkout "$BR" && git reset --hard "origin/$BR"
echo ""
echo "✅ Up to date: $(git log -1 --oneline)"
echo "✅ Build number: $(grep -m1 -o 'CURRENT_PROJECT_VERSION = [0-9]*' Paya.xcodeproj/project.pbxproj | grep -o '[0-9]*$')"
echo ""
echo "Now open Xcode, press Shift+Cmd+K, then Cmd+R."
open Paya.xcodeproj
read -n 1 -s -r -p "Press any key to close"
