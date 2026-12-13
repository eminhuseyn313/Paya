# Exercise logging audit (weights, sides, volume)

Written in plain words. Nothing here was compiled on Mac. The pure maths was run on Linux (see the end). Please build and paste any red errors.

## The big idea (one weight rule)

Paya now stores ONE thing: the number you typed, in kg. The app works out the real load from the exercise type.

| Exercise type | What you type | Real load used for volume |
|---|---|---|
| Barbell, smith | Total on the bar (bar + plates) | what you typed |
| Two dumbbells | ONE dumbbell | typed x 2 |
| One implement (goblet squat, kettlebell swing, one-arm row, pullover) | the one weight | what you typed |
| Machine stack, plate-loaded | the stack or plates | what you typed |
| Cable 1:1 | stack | what you typed |
| Cable 2:1 pulley | stack | half of what you typed |
| Pull-up, dip, push-up (bodyweight) | nothing, or ONLY the extra belt weight | body weight share + extra |
| Assisted pull-up / dip | the help weight | body weight minus help |
| Band | nothing | 0 (reps only) |
| Warm-up set | anything | 0, never counts |

Body weight shares: pull-up, chin-up, dip 100%. Push-up 64%. Inverted row 50%.

## What was wrong

1. Dumbbells counted x2 only on the live Train screen. About 66 other places (charts, PDF report, share cards, dashboards, watch total) counted ONE dumbbell. Your totals did not match across screens.
2. Goblet squats, kettlebell swings and pullovers were wrongly doubled. Every kettlebell not named "single-arm" was doubled.
3. Warm-ups were saved with no flag. They inflated volume, "last time", progression and the "all sets done" check.
4. Assisted pull-ups and dips: more help looked stronger. Volume, 1RM, PR and progression all went the wrong way.
5. One-sided work had no model. 6 left + 6 right was one set of 6.
6. "Next time" used a fixed +2.5 kg while the next session used the real step. They disagreed.
7. 1RM maths differed per screen (some capped reps at 12, some did not, 1 rep got +3%).
8. Pounds: the display could show "135.0" or "132.28". The kg-to-lb number was typed in 89 places. Suggestions for lb users landed on odd jumps (5.5 lb).
9. The Live Activity and the watch PR text always said "kg".
10. Plate calculator was kg only. No lb plates, no 45 lb bar, no "plates per side" typing.
11. "Repeat and complete" copied warm-up weights and skipped rest time, completed time and undo.
12. Drop sets used 80% with no rounding (odd weights).
13. Exercises added from the library started at 20 kg, even bodyweight ones.
14. After an app restart, the saved session lost set times and rest times.
15. The warm-up ramp could go below the empty bar.
16. Volume alerts added bodyweight reps as if they were kg.

## Worked examples (before then after)

| Case | Before | After |
|---|---|---|
| Barbell 60 kg total x 8 | 480 | 480 |
| Dumbbells 20 kg each x 10 | 200 in charts, 400 on Train | 400 everywhere |
| One-arm cable 15 kg, 6 left + 6 right | one set, 90 | one set, 180 (1:1) or 90 (2:1 pulley) |
| One-arm row 30 kg, 10 + 10 | 300 | 600 |
| Dumbbell lunges 15 kg, 8 + 8 | 240 or 120 | 480 |
| Assisted pull-up, help 30 kg, body 80 kg, 8 reps | 240 (help counted as load) | load 50 kg, 400 |
| Same, help 20 kg | 160, looked WORSE | load 60 kg, 480, better |
| Weighted dip +20, body 80, 8 reps | 160 | 800 |
| Push-up x 10, body 80 | 0 | 512 |
| Goblet squat 24 kg x 10 | 480 (wrong x2) | 240 |
| Warm-up 20 kg x 10 | counted | 0 |
| 60 kg shown in lb | 132.28 | 132.3, and snaps to 130 lb jumps of 5 |
| 134.99997 lb | "135.0" | "135" |
| 100 kg bar, 20 kg empty bar | no helper | 40 kg per side |
| 135 lb, 45 lb bar | not possible | 45 lb per side |
| 1RM 100 x 1 | 103 | 100 |
| 1RM 100 x 5 | 116.7 | 116.7 |
| 1RM 100 x 20 | 166 | 140 (reps capped at 12) |

## One-sided work (what you asked for)

- One set = both sides. Left reps and right reps are saved apart.
- Hero screen shows L and R chips (44 pt). Tap to change which side starts. Tap the finished chip to undo it.
- Number pad goes: left reps, then right reps, then Log Set. The other side follows when the numbers are equal, so you rarely type twice.
- Dock button reads "Log Left side". After the first side: "Left side done. Now the Right side." No rest timer between sides.
- Rest starts after BOTH sides. The rest card says "Next: Left side · 12 kg".
- Volume counts both sides. Progression and PR use the WEAKER side. A 8 L + 6 R set is treated as 6.
- Watch: first tap saves one side with no rest. Second tap finishes the set. The watch shows the side note.
- Exercise menu > "How you load it" > "One side at a time" turns it on or off for any exercise. About 90 library names are guessed one-sided (one-arm, single-arm, lunge, split squat, step-up, concentration curl and so on). You can override.

### Why the start side does not alternate
We looked at swapping the start side each set (L, R, L, R...). The side that goes first then gets a longer rest than the other side every second set, so the sides get unequal rest. Fixed order (left first by default, you can swap) gives both sides the same rest every set. So the order is fixed per exercise.

## Equipment-aware entry

Under the weight you see a small hint: "per hand", "total on bar", "plates + sled", "stack", "stack · 2:1 pulley", "added weight", "help you get (less is harder)". The number pad has a one-line sentence too. For barbells the pad has two chips: "Total on bar" and "Plates per side". With plates per side you type one side and the pad shows "Bar 20 + 2 × 40 = 100 kg total". The bar weight comes from your plate-calculator setting.

## Pounds

One constant is used everywhere. Values tidy to at most 2 decimals and lose the ".0". In pounds, weight steps are 5 lb (2.5 lb for light dumbbells). Plate calculator works in lb with 45/35/25 lb bars.

## Old data and safety

- New fields all have defaults. SwiftData adds them without wiping anything. No schema reset.
- Old dumbbell sets now count x2 everywhere (decided by exercise name). Your past dumbbell totals will go UP. This is the fix, not a bug.
- Old bodyweight and assisted sets have no saved body weight, so they still count 0, as before. New ones save body weight at the time.
- Old warm-up sets cannot be told apart (no flag was saved), so they stay in old totals. New sessions flag them.
- Backup export/import has the new fields as optional, so old backups still open and new backups carry sides, warm-ups, equipment.
- CSV export has a new "SETS" block with one line per set (weight typed, left reps, right reps, body weight, volume).
- Cloud sync is NOT changed. It sends only the old columns. The server would reject new ones and I may not touch the database. So after a cloud restore, right-side reps, warm-up flags and equipment are lost (the weight and left reps stay). Local backups keep everything. To fix later: add columns on the server, then send them.
- Apple Watch offline sessions (watch without phone) still use plain weight x reps. The watch does not know the exercise type. When the phone imports them the phone totals are correct.
- Retro-added workouts and the edit screen save sets as before (no sides, no body weight).

## What you should test on the phone

1. Barbell bench: type 60. Hint says "total on bar". Tap "Plates per side", type 20: shows "Bar 20 + 2 × 20 = 60 kg total". Complete 8 reps. Volume 480.
2. Dumbbell curl 20 kg x 10: Train total shows 400. Same number in Progress, the PDF report and the share card.
3. Goblet squat 24 x 10: 240 (not 480).
4. One-arm cable curl: turn "One side at a time" on (More > How you load it). Do 6 left, 6 right. Check: no rest between sides, rest starts after right, rest card says which side is next, history shows "6 + 6".
5. Cable with 2:1 pulley: set 2:1 in More. Volume is half.
6. Assisted pull-up with 30 kg help, then 20 kg help: the second one must show as better (PR), not worse.
7. Pull-up with a belt: More > "I add extra weight". Type 10. Volume uses body weight + 10. Needs your body weight saved in Profile.
8. Warm-up chip on a set: it must not add to volume or PR.
9. Switch to pounds. Type 135. See "135" not "135.0". Plate calculator shows 45 lb bar.
10. Watch: finish one side from the watch, then the other.
11. Close and reopen the app mid-workout: sides, rest and set times are still there.
12. Settings > Export CSV: new SETS block. Settings > backup then restore: right-side reps are back.
13. Look at the Live Activity (lock screen): unit follows your setting and shows the side.

## Open questions for you

- Dumbbell step in kg is 1 kg now. Your gym jumps 2.5 kg. Say so and I set it.
- Walking lunges are now logged per side (left + right). OK?
- Push-up uses 64% of body weight. Fine for you?

## Tests that were run (Linux, pure maths only)

Files: `Paya/ExerciseLoadLogic.swift` and `Paya/ExerciseSetupStore.swift`. All worked examples above passed. 873 library exercises were classified and checked by eye. A few odd ones remain (for example "Leverage Deadlift" reads as barbell, "Weighted Crunches" has no entry type). Run again: compile `ExerciseLoadLogic.swift` with a main file using the Linux swiftc.

## Files changed (short)

New: ExerciseLoadLogic, ExerciseSetupStore, SetLogMath, LoadHintText. Changed: Models, ProgramData, TrainViewModel, ActiveSessionStore, ExerciseCardView, NumberPad, LiveDock, PlateCalculator(+View), WatchSessionManager, watch Connectivity and ContentView, both Live Activity files, CoachFeedback (3 files), ProgressAnalytics, VolumeAlertEngine, SessionVerdict (2), TrainView, DataBackupManager, SettingsView, about 55 volume sites (all now use `SetLog.volumeKg` and `.e1RMKg`), Localizable (38 az/tr strings, needs_review).
