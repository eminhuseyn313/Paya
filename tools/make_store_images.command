#!/bin/bash
# Double-click me on your Mac. Makes the App Store screenshots from your captures.
cd "$(dirname "$0")/../release_prep/store_visuals" || { echo "Cannot find store_visuals folder."; read -n 1 -s -r -p "Press any key"; exit 1; }

echo "Paya store images"
echo "-----------------"
if ! command -v node >/dev/null 2>&1; then
  echo "Node is not installed."
  echo "1) Open https://nodejs.org  2) Download the LTS installer  3) Install it  4) Double-click me again."
  open "https://nodejs.org" 2>/dev/null
  read -n 1 -s -r -p "Press any key to close"; exit 1
fi

# Playwright lives in a private folder here, so nothing else on your Mac changes.
TOOLS="$(pwd)/.tools"
if [ ! -d "$TOOLS/node_modules/playwright" ]; then
  echo "First run: installing the image tool (about 2 minutes)..."
  mkdir -p "$TOOLS" && (cd "$TOOLS" && npm init -y >/dev/null 2>&1 && npm install playwright) || { echo "Install failed. Send me the red text."; read -n 1 -s -r -p "Press any key"; exit 1; }
  (cd "$TOOLS" && npx playwright install chromium) || { echo "Browser install failed. Send me the red text."; read -n 1 -s -r -p "Press any key"; exit 1; }
fi

echo "Checking your captures..."
for id in 01_home 02_train 03_nutrition 04_watch 05_sleep 06_progress 07_health 08_coach 09_lockscreen 10_privacy; do
  if [ -f "captures/$id.png" ]; then echo "  found   $id.png"; else echo "  MISSING $id.png (a PLACEHOLDER will be drawn)"; fi
done

echo "Rendering..."
NODE_PATH="$TOOLS/node_modules" node render.js "$@" || { echo "Render failed. Send me the red text."; read -n 1 -s -r -p "Press any key"; exit 1; }

echo ""
echo "Done. Opening the finished images."
open out
read -n 1 -s -r -p "Press any key to close"
