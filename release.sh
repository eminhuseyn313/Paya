#!/bin/bash
# One-command TestFlight release: bumps build number, archives, uploads.
# Usage: ./release.sh
set -euo pipefail
cd "$(dirname "$0")"
PBX=Paya.xcodeproj/project.pbxproj
CUR=$(grep -m1 -o 'CURRENT_PROJECT_VERSION = [0-9]*' "$PBX" | grep -o '[0-9]*$')
NEW=$((CUR + 1))
echo "Build $CUR -> $NEW"
sed -i '' "s/CURRENT_PROJECT_VERSION = $CUR;/CURRENT_PROJECT_VERSION = $NEW;/" "$PBX"
W=$(mktemp -d)
cat > "$W/ExportOptions.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>XYY5Y3F4W5</string>
<key>signingStyle</key><string>automatic</string>
<key>uploadSymbols</key><true/>
<key>manageAppVersionAndBuildNumber</key><true/>
</dict></plist>
PL
echo "Archiving (a few minutes)..."
xcodebuild archive -project Paya.xcodeproj -scheme Paya -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$W/Paya.xcarchive" \
  -allowProvisioningUpdates -quiet
echo "Uploading to App Store Connect..."
xcodebuild -exportArchive -archivePath "$W/Paya.xcarchive" \
  -exportOptionsPlist "$W/ExportOptions.plist" -exportPath "$W/export" \
  -allowProvisioningUpdates
rm -rf "$W"
echo "Done: build $NEW uploaded. Wait for the processing email, then add it to your TestFlight group."
