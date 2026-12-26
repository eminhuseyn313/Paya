#!/bin/bash
# Paya App Store images (style A). Put screenshots in tools/appstore/screens/az and .../en
# named 01-home, 02-mesq, 03-library, 04-bodymap, 05-duo, watch-01 (.png). Then double-click this.
cd "$(dirname "$0")/tools/appstore" || exit 1
python3 -c "import PIL" 2>/dev/null || python3 -m pip install --user pillow
python3 compose.py
open out
echo "Done. Press any key to close."; read -n 1
