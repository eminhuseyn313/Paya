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

# After a UI test run (workflow "Paya UI Tests", Jan 2 2027): copy every screenshot out of the test result
# and, when the secret PAYA_SHOTS_TOKEN is set in the workflow, push them to the branch ui-test-shots so
# Claude can read them without a Mac. Without the token the pictures stay in the build's artifacts only.
# This branch is never built: only the TestFlight branch starts an archive.
if [ "$CI_XCODEBUILD_ACTION" = "test-without-building" ] && [ -n "$CI_RESULT_BUNDLE_PATH" ]; then
  # Run 1018: CI_PRIMARY_REPOSITORY_PATH is empty in the test step, so find the repo from this script's folder.
  REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
  cd "$REPO_ROOT"
  RUN="$(date -u +%Y%m%d-%H%M)-b${CI_BUILD_NUMBER:-0}-$(echo "${CI_TEST_DESTINATION_DEVICE_TYPE:-sim}" | tr ' ' '_')"
  OUT="${TMPDIR:-/tmp}/paya-ui-shots/$RUN"
  mkdir -p "$OUT/raw"
  xcrun xcresulttool export attachments --path "$CI_RESULT_BUNDLE_PATH" --output-path "$OUT/raw" || echo "No attachments exported"
  xcrun xcresulttool get test-results summary --path "$CI_RESULT_BUNDLE_PATH" > "$OUT/summary.json" 2>/dev/null || true
  xcrun xcresulttool get test-results tests --path "$CI_RESULT_BUNDLE_PATH" > "$OUT/tests.json" 2>/dev/null || true
  python3 "$REPO_ROOT/tools/ui_shots/collect.py" "$OUT" || true
  if [ -n "$PAYA_SHOTS_TOKEN" ]; then
    REPO="https://x-access-token:${PAYA_SHOTS_TOKEN}@github.com/eminhuseyn313/Paya.git"
    W="${TMPDIR:-/tmp}/paya-shots-branch"
    rm -rf "$W"
    if ! git clone --quiet --depth 1 --branch ui-test-shots "$REPO" "$W" 2>/dev/null; then
      mkdir -p "$W" && cd "$W" && git init --quiet && git checkout --quiet -b ui-test-shots && git remote add origin "$REPO"
    fi
    cd "$W"
    mkdir -p runs && rm -rf "runs/$RUN" && mkdir -p "runs/$RUN"
    cp -R "$OUT/shots" "$OUT/summary.json" "$OUT/tests.json" "$OUT/index.md" "runs/$RUN/" 2>/dev/null || true
    # Keep the newest 6 runs so the branch stays small.
    for old in $(ls -1d runs/*/ 2>/dev/null | sort -r | tail -n +7); do rm -rf "$old"; done
    git add -A runs
    git -c user.name="Paya UI tests" -c user.email="ui-tests@users.noreply.github.com" commit --quiet -m "UI test shots $RUN" || true
    git push --quiet origin ui-test-shots || echo "Could not push the screenshots"
  fi
fi
