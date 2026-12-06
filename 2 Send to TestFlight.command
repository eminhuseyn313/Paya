#!/bin/bash
# Double-click me. Builds and uploads Paya to TestFlight (new build number each time).
cd "$(dirname "$0")" || exit 1
./release.sh
echo ""
read -n 1 -s -r -p "Press any key to close"
