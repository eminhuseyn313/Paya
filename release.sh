#!/bin/bash
# One-command TestFlight release using an App Store Connect API key (no Xcode login needed).
set -euo pipefail
cd "$(dirname "$0")"
CFG="$HOME/.paya_asc"
B="$HOME/.paya-build"; mkdir -p "$B"

if [ ! -f "$CFG" ]; then
  echo "ONE-TIME SETUP (2 minutes). In your browser open:"
  echo "  https://appstoreconnect.apple.com/access/integrations/api"
  echo "Click + (Generate API Key), name it Paya, access: Admin. Then Download the .p8 file."
  echo "Copy the Issuer ID (top of page) and the Key ID (in the row)."
  echo ""
  read -r -p "Key ID: " KID
  read -r -p "Issuer ID: " ISS
  read -r -p "Drag the .p8 file here, press Enter: " P8
  P8=$(echo "$P8" | sed "s/\\\\ / /g; s/^'//; s/'$//; s/ *$//")
  cp "$P8" "$HOME/.paya_asc_key.p8"
  printf 'KID=%s\nISS=%s\n' "$KID" "$ISS" > "$CFG"
fi
source "$CFG"
AUTH=(-authenticationKeyPath "$HOME/.paya_asc_key.p8" -authenticationKeyID "$KID" -authenticationKeyIssuerID "$ISS")

PBX=Paya.xcodeproj/project.pbxproj
cat > "$B/ExportOptions.plist" <<PL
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

# Stop before building if a Swift table has the same key twice (it compiles, then crashes the app).
python3 scripts/check_duplicate_keys.py || { echo "Fix the lines above, then run again."; exit 1; }

HEAD_NOW=$(git rev-parse HEAD)
if [ -d "$B/Paya.xcarchive" ] && [ -f "$B/pending" ] && [ "$(cat "$B/pending_commit" 2>/dev/null)" = "$HEAD_NOW" ]; then
  echo "Re-using the finished build of THIS code (no rebuild needed)."
else
  rm -rf "$B/Paya.xcarchive" "$B/pending" "$B/pending_commit"
  CUR=$(grep -m1 -o 'CURRENT_PROJECT_VERSION = [0-9]*' "$PBX" | grep -o '[0-9]*$')
  NEW=$((CUR + 1))
  echo "Build $CUR -> $NEW"
  sed -i '' "s/CURRENT_PROJECT_VERSION = $CUR;/CURRENT_PROJECT_VERSION = $NEW;/" "$PBX"
  rm -rf "$B/Paya.xcarchive"
  echo "Archiving (a few minutes)..."
  xcodebuild archive -project Paya.xcodeproj -scheme Paya -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$B/Paya.xcarchive" \
    -allowProvisioningUpdates "${AUTH[@]}" -quiet
  echo "$NEW" > "$B/pending"
  echo "$HEAD_NOW" > "$B/pending_commit"
fi

echo "Uploading to App Store Connect..."
xcodebuild -exportArchive -archivePath "$B/Paya.xcarchive" \
  -exportOptionsPlist "$B/ExportOptions.plist" -exportPath "$B/export" \
  -allowProvisioningUpdates "${AUTH[@]}"
echo "Done: build $(cat "$B/pending") uploaded. Wait for Apple's processing email, then add it to your TestFlight group."
rm -rf "$B/Paya.xcarchive" "$B/pending" "$B/pending_commit"
