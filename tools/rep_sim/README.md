# Rep counter simulator
Feeds simulated wrist motion (known rep counts) into the watch's real RepDetector and prints how many it counted.
Needs the Swift toolchain (macOS or Linux). Run from repo root:
  swiftc -O tools/rep_sim/main.swift tools/rep_sim/feat.swift "PayaWatch Watch App/RepDetector.swift" -o /tmp/rep_sim && /tmp/rep_sim
Result at build 48: 160/160 simulated sets exact, 0/30 false detections on random movement.
Limit: this is simulated motion, not a real wrist. Real accuracy still needs real sets.
