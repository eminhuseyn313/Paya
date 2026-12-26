# TestFlight "What to Test" (paste into App Store Connect → TestFlight → build → What to Test)

## Build 27 (uploaded)

**New: coaching comments while you train**
- After each set, a one-line comment appears above the bottom bar and fades after ~15 s (PR, more reps than last time, reps fell, felt easy, top of rep range, first time).
- After the last set of an exercise, a small summary card: sets, volume vs last session, best set, "Next time: …".
- During rest: a short breathing/tempo tip. On the watch: one line on the rest screen.
- After the workout: "More details" in the summary lists the top notes per exercise (also when reopened from History).
- Settings → Coaching: on/off switch and Beginner / Standard / Detailed level.
CHECK: does the comment fit above the dock when it wraps to 2 lines? Does the watch rest screen stay readable? Are the comments useful or noisy?

**Also in this build (since build 25)**
- Train screen: duplicates removed, "Held back by" translated, "?" glossary for HRV/RHR/TRIMP etc.
- Live workout: new bottom dock, slimmer top bar, completed-exercises list.
- Heart-rate chart now uses HealthKit, so there is no gap when the phone locks.
- Session summary can be reopened from History; one share flow.
- "Tidy my days" (Train ⋯ menu): removes repeated, rarely used exercises from A/B/C days and orders by use, with preview and undo.
- Watch starts automatically when you start a workout on the phone.
- Original exercise illustrations for ~32 exercises without photos; Settings → Photo credits.
CHECK: Tidy my days preview/apply/undo, watch auto-start, HR chart after locking the phone.

## Build 28 (this upload)

**Gym-day fixes**
- Weekly goal now counts Monday–Sunday, gym days only (walks don't count).
- Calendar: tap a trained day to see sets, reps and the muscle map.
- Live workout: large heart rate, exercise search and filters, remove a set or skip an exercise, tap "Last time" for history. Flare moved into the ⋯ menu while training.
- Muscle map and weekly sets now include helper muscles (half a set).
CHECK: weekly count, calendar day details, removing a set, muscle map after a mixed session.

**Watch**
- Simpler log and rest screens; detected reps are only suggested, never filled in.
- Azerbaijani on the watch (close and reopen the watch app once).
- Live set cues from the wrist sensors, shown on watch and phone (Settings → Live set cues to turn off).
CHECK: Log Set button fits, heart rate readable, cues arrive on time and are not false.

**Cleaner screens**
- Home, Health, Nutrition and Progress: the key thing first, details folded into named rows.
- Rest panel redesigned.
CHECK: can you still find everything?

**New "you lifted…" pictures**
- 30 new dark, realistic pictures with a collection album (finish a workout to see one).

## Known limits
- Not verified on a real wrist yet: rep counting accuracy, rest/live cues.
- Azerbaijani strings need a native review.
- ~60 exercises still have no picture.
