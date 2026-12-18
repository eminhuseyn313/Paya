Physical lift model for the watch rep detector (Dec 18).
Models wrist acceleration (A*w^2), tilt and rotation for bench, squat, curls, raises, rows, fast reps, slow tempo, heavy triples.
Run (Linux or Mac): copy RepDetector.swift, ../feat.swift and sim.swift into one folder with a main.swift that calls simulate(...) and the detector.
Result Dec 18: old detector missed bench/squat/fast/slow-tempo 100%; new one is within 1 rep on all 11 lifts (220/220), 0 false sets from fidgeting. Real wrists are messier: still needs one real set + debug log.
