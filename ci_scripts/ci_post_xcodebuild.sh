#!/bin/sh
# After an archive: write TestFlight's "What to Test" from the newest commits, so testers see what changed.
# Xcode Cloud reads ci_scripts/TestFlight/WhatToTest.<language>.txt (4,000 characters at most).
if [ -n "$CI_ARCHIVE_PATH" ]; then
  cd "$CI_PRIMARY_REPOSITORY_PATH"
  mkdir -p ci_scripts/TestFlight
  {
    echo "Paya · build $CI_BUILD_NUMBER"
    git log -8 --pretty='• %s' 2>/dev/null | cut -c1-180
  } | head -c 3900 > ci_scripts/TestFlight/WhatToTest.en-US.txt
fi
