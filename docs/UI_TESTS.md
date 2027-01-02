# Paya automatic phone checks (UI tests) · Jan 2 2027

Emin: "Can we expand the testing and can we build the logic that you can do manual testing as well".

## What runs
- `PayaUITests` (new Xcode target, in the Paya scheme's Test action). A simulated iPhone opens Paya, taps and
  scrolls like a person, and keeps a screenshot of every screen it passes.
- Test mode (Paya/UITestMode.swift) starts only with the launch argument `-PayaUITest`, which only the tests pass.
  Real users, TestFlight and the App Store never see it. It gives the test its own database, English, no Health
  pop-up, and fake Apple Health data (Paya/UITestFakeHealth.swift): a 7 h 11 min Apple Watch night, 7,000 steps,
  heart rate, HRV and weight for 30 days. `PAYA_UITEST_FITBIT_SYNC_AFTER=45` makes a Fitbit band "sync" a
  7 h 55 min night 45 s after launch, through the same refresh a real Health change takes.
- `-PayaUITestSeed` adds 21 finished workouts (Mon to Fri for 4 weeks, 1 this week) for the week flame checks.

## The 9 phone checks, automated
| # | Phone check | Test | What the simulator proves |
|---|---|---|---|
| 1 | Fresh install, setup tapping Continue only, Home shows Health | test01 | Sign in as guest, every setup step, the plan, Home shows 7 h 11 min |
| 2 | Fitbit tester sees data, Fitbit On | test02 | Health tab, How Paya knows you lists Fitbit |
| 3 | Fitbit sync while Paya is open updates sleep | test03 | 7 h 11 on Home, then 7 h 55 on Home and Health with no tap |
| 4 | Steps on Home | test04 | 7,000 steps shown |
| 5 | Week flame same on Home and Progress, not 0 | test05 | Reads the "N week streak" label on both |
| 6 | Log a workout | test06 | Start, log a set, rest timer, finish, summary (pictures of each) |
| 7 | Body picture wizard | test07 | Step 1 buttons, Copy only, step 2 upload screen |
| 8 | Food "2 eggs and toast" | test08 | Typing and the result screen |
| 9 | Every screen opens | test09 | Every tab scrolled, up to 10 buttons per tab tapped one level deep: no crash, nothing blank |

## Personas (Jan 2 2027, Emin: the app is for everybody)
`-PayaUITestPersona condition | woman | lbs`, plus no persona (new person, no condition) and `health: false`.
PayaPersonaChecks test10 to test14 walk every tab as each person and fail if condition words (Flare, arthritis,
DMARD, Morning stiffness, Condition analysis) show for someone without a condition, or if the condition person
loses the flare ring, or if a pounds user sees kg on Home.

## Still needs a real phone
- Real Apple Health and a real Fitbit band: permissions, what Fitbit actually writes, and Health waking Paya.
  The fake data runs the real night and day rules, but not HealthKit itself.
- Apple Watch: rep counting on the wrist, the Watch app, complications.
- Home Screen and Lock Screen widgets, Live Activities, notifications arriving at their time.
- Camera, photo picker uploads, Gemini and ChatGPT in the browser, Sign in with Apple, purchases.
- Feel: haptics, speed on an older phone, how it looks in the hand.

## Running it in Xcode Cloud (needs Emin's go, it uses build hours)
1. App Store Connect > Xcode Cloud > Manage Workflows > new workflow "Paya UI Tests".
2. Start condition: manual only (no branch trigger). Action: Test, scheme Paya, destination one iPhone simulator
   (latest iOS). No archive, no TestFlight.
3. Optional, so Claude can read the pictures: Environment > add `PAYA_SHOTS_TOKEN` as a secret. It is a GitHub
   fine-grained token for eminhuseyn313/Paya only, permission Contents: read and write. Emin makes and pastes it
   himself; Claude never sees it. Then each run pushes its pictures to the branch `ui-test-shots`
   (newest 6 runs kept; that branch never starts a build).
4. Cost: run 1017 (Jan 2) took 16 min in all, build included, so about 0.27 compute hours a run.

## Reading the result
- `ui-test-shots/runs/<run>/index.md`: pass or fail per test with the failure text, then the picture list.
- `python3 tools/ui_shots/compare.py <older run> <newer run>`: snapshot comparison. It says how much of each
  screen changed and saves old | new | red-marked pictures for screens that moved more than 0.5%.

## Status
- Jan 2, run 1017 (manual, iPhone 17 Pro simulator, iOS 27.3): built with 0 errors; 8 of 9 tests passed, including
  the Fitbit sync update (7 h 11 to 7 h 55 with no tap) and the every-screen pass (5 min 33 s, no crash).
  test05 failed: the Home flame read "0 week streak" the moment it appeared. The test now waits up to 20 s for the
  loaded number and the seed has 5 gym days a week; a 0 that stays would be a real bug.
- Workflow "Paya UI Tests": manual start only, so pushes never trigger it. PAYA_SHOTS_TOKEN is set (secret).
- The TestFlight archive does not build the test target, so the tests cannot break a build.

## Jan 2 2027: crash checks (PayaCrashChecks, tests 15-20)
Emin: "I don't want this experience any crash in my app anymore." Each test fails when Paya stops running.
- 15 Library with Shoulders + Machine filters, scroll, open 4 exercises (Dec 31 crash, build 1001, no log).
- 16 Lock Screen "Log set" x2 while the app is in the background (PAYA_UITEST_LOCKTAPS), then Add set and effort (today's crash path).
- 17 Fast taps: log, Add set, Undo, Skip, fast tab switching during a workout.
- 18 Background/foreground 5 times during a workout and rest.
- 19 Rotate every tab.
- 20 No Health permission: every tab and a logged set.
Test switches: PAYA_UITEST_OPEN=library, PAYA_UITEST_LOCKTAPS=N, PAYA_UITEST_LOCKTAPS_AFTER=seconds.
- 21 Share "All cards": every preview must be drawn, not grey (expert review Jan 2). Expected to fail until the share screen draws all cards; the design waits on Emin's picks.

## Known share-number issues (preflight 2d warnings, from the Jan 2 expert review)
- Share numbers use .formatted() (phone region), not the app language, for thousands separators.
- Share duration comes from whole saved minutes unless a Watch workout matched (TrainingSession keeps minutes only).
- Lift comparisons under 10 show a decimal count ("2.3 tractors").
These stay as warnings until Emin picks the share design; then each becomes a failing check and gets fixed.
