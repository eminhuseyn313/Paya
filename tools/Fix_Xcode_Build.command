#!/bin/bash
# Fixes "The Xcode build system has terminated due to an error".
cd "$(dirname "$0")/.." || exit 1
echo "Closing Xcode..."
osascript -e 'quit app "Xcode"' 2>/dev/null
sleep 4
pkill -x Xcode 2>/dev/null
pkill -f XCBBuildService 2>/dev/null
pkill -f SWBBuildService 2>/dev/null
echo "Cleaning old build files..."
rm -rf ~/Library/Developer/Xcode/DerivedData/Paya-*
rm -rf Paya.xcodeproj/project.xcworkspace/xcuserdata Paya.xcodeproj/xcuserdata
echo "Opening Paya..."
open Paya.xcodeproj
echo "Done. In Xcode press Cmd+B (wait for packages to finish first)."
read -n 1 -s -r -p "Press any key to close"
