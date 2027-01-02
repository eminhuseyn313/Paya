# Regression pass, Jan 2 2027 (before 1.0.2), branch claude/health-sync-fix

Logic tests run here with the Linux Swift 6.2 compiler (docker image swift:6.2). Run any with
`SWIFT_BIN=/usr/bin tools/<name>/run.sh` inside that image.

| Suite | Result |
|---|---|
| health_logic_test (new) | 24/24: one device per night, Emin's 7h11 -> 7h55, Fitbit switch, defaults + migration |
| streak_logic_test (new) | 10/10: reproduces Home flame 4 -> 0, fixed by per-week goals |
| workout_logic_test (new) | 28/28: kg/lb, volume, estimated max, records, assisted, plates, one-side sets |
| food_logic_test | 0 data issues, parser examples unchanged |
| morning_brief_test | all passed |
| daily_coach_test | all passed (1 outdated expectation fixed: "care team" -> "doctor") |
| rep_sim/physical (new runner) | 220/220 sets exact, 0/30 false sets |

Fixed on this branch (coded; the pure parts tested above, the rest needs the phone):
1. Setup had Apple Health + Fitbit OFF by default -> nothing read from Health. Default ON + one-time migration.
2. No refresh when another app (Fitbit) syncs -> HKObserverQuery + reload after opening; Home and Health redraw.
3. Health tab sleep card kept a stale copy; 16 screens loaded Health only when empty -> refreshIfStale.
4. Steps / active energy summed every device -> Apple Health daily totals.
5. Resting HR / weight kept the day's oldest value -> newest.
6. Sleep merged all devices -> one device per night (both sleep readers).
7. Week streak judged past weeks by today's plan (4 -> 0) -> per-week goal memory; one streak rule on every screen (Dashboard counted walks, Returned cards used a fixed 3).
8. Test harnesses repaired; DurationText, BiometricTypes, WeekStreak, SleepNightBuilder in their own files.

Phone checklist (TestFlight 1.0.2):
- Fresh install: go through setup tapping Next only -> allow Health -> Home shows sleep, steps, heart rate.
- Fitbit tester: after install, sleep and steps appear; Settings > How Paya knows you shows Fitbit On.
- Morning: open Paya, then sync the Fitbit app, come back -> last night's sleep updates within ~10 s on Home and Health.
- Steps on Home match Apple Health's steps for today (within a few).
- Home flame: same number on Home, Progress and the week sheet; adding a training day doesn't drop it.
- Log a workout: sets, rest timer, record badge, summary; Watch counts reps on one set.
- Body picture: Copy and open Gemini, upload front and back, Save.
- Food: log "2 eggs and toast", totals add up.
- Gym Duo, widgets, notifications, settings: open each once, nothing blank or stuck.
