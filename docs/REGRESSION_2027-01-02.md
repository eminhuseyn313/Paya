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

## Standing rule: Paya is for everybody (Emin, Jan 2 2027)
"if you are thinking about make the application for everybody, we should consider all such cases in the whole
application. Therefore, in the test cases, in regression and everything, I was expecting you to focus on those
nuances as well."

Every regression pass runs the main flows as these people: a new person with no condition (guest), a person with a
condition, a woman, a person using pounds, a person with no Apple Health and no Watch. Condition features (flare,
joint pain, stiffness, pre-flare alerts, condition wording) show only when the person turned them on: one switch,
Paya/ConditionGate.swift. Checked by tools/persona_logic_test (Linux) and PayaUITests/PayaPersonaChecks (simulator).

Findings (audit Jan 2 2027), all CODED, not compiled until the next cloud run:
1. Home "Flare risk" ring shown to everyone: hidden unless condition tracking is on.
2. Readiness "why" sheet "Flare risk" row for everyone: hidden.
3. Flare risk computed for everyone, pre-flare notification possible: not computed, alert blocked.
4. Flare switch defaulted ON before the profile loaded and before setup: default OFF.
5. Supplement advice AI was told every user has rheumatoid arthritis: prompt now neutral without a condition
   (also fixed a possible crash on an energy value of 0 in the same prompt).
6. Weekly report "Zero flare days, great week" for everyone: only with a condition.
7. Progress "Flare & correlations" section and flare factors card: shown as "Correlations" without the flare card.
8. Health "Condition analysis" row: only with a condition.
9. Settings "Pre-flare Alerts" and the "Flare-risk alerts" notification type: only with a condition.
10. Daily check-in "Morning stiffness": only with a condition.
11. Wording: medicines (biologic, DMARD), doctor report (rheumatology) and its PDF flare section, wearable intro,
    custom workout caption, weekly AI digest, Watch check-in "Flare or unwell": neutral without a condition.
12. Siri "Flare risk" answer: says tracking is off and where to turn it on.
13. Pounds: Home weight and record were always in kg: now follow the pounds setting.
14. OPEN, needs Emin: Apple shows the "Log a Flare" and "Flare Risk" shortcuts in Spotlight and Shortcuts to every
    user (Apple's list is the same for everybody). Option: take them off the automatic list; they stay in Shortcuts.
