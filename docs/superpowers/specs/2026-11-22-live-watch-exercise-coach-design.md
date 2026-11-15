# Live Watch Exercise Coach Design

## Intent

During a Paya workout, follow the user's current exercise in real time, use Apple Watch motion and heart-rate signals together with the planned session, estimate progress and effort, and let the user correct exercise suggestions. The aim is useful, timely coaching without claiming sensors prove form correctness.

## Existing system

- The watch can run an `HKWorkoutSession` and `HKLiveWorkoutBuilder`, keep collecting in the background, and publish current and average HR.
- The Paya watch workout receives the active exercise, plan, set target, weight and progress over WatchConnectivity. The user can switch the current exercise from the plan list.
- `MotionSetDetector` samples gravity-free wrist acceleration at 25 Hz. `RepDetector` recognizes periodic motion and currently publishes a rep estimate only after a 3.5 second quiet period at the end of a set.
- The watch already tracks HR peaks and rest recovery and can cue recovery. The phone already logs the selected exercise, weight, reps, detected reps and HR recovery.
- The recent external-workout review card is post-workout only. Keep it as a fallback for workouts recorded outside Paya; the live coach is the primary feature.

## Goals

1. Make rep/set progress visible while the user is exercising, with an explicit confidence indicator and an easy manual correction.
2. Suggest the current exercise from the active Paya plan, using movement evidence to distinguish active rhythmic sets from rest and incidental movement.
3. Correlate motion progress with current HR and the exercise's planned/logged targets to give cautious effort context and useful rest cues.
4. Keep inference and coaching on Apple Watch during a workout, with compact results synced through the existing WatchConnectivity path.
5. Allow low-confidence or out-of-plan cases to be corrected without silently changing workout logs.
6. Preserve a clear boundary: motion/HR can estimate movement, cadence and physiological response; neither proves full-body form correctness.

## Non-goals for this first live slice

- Always-on sensing before the user starts a Paya workout. Apple Watch needs an active Paya workout session for this dependable live sensor path.
- Generic recognition of every exercise in the world. Suggestions are limited to the active plan and the current exercise list; unknown/out-of-plan activity requires user selection.
- A correct/incorrect form verdict from a single wrist sensor.
- Direct live Fitbit integration. Fitbit history/import can remain a separate path; its Web API's fine-grained intraday heart-rate reads are queries over recorded data, not a documented live sensor stream.
- Medical, injury-risk, calorie-accuracy or safety claims.

## Approaches considered

1. **Apple Watch live coach within a Paya session (selected):** use the existing active workout session, HR stream, motion rep detector, plan context, and manual exercise picker. It can respond during the workout and builds on working code. It requires the user to start Paya first and has watch-only form limits.
2. **Passive workout detection across all watch vendors:** observe imported HealthKit/cloud workout summaries and prompt after sync. Broad vendor coverage, but it cannot provide the requested live follower.
3. **Camera-first form coach:** use iPhone pose estimation during sets. Better body visibility for selected movements but requires camera placement, permissions, extra battery, and exercise-specific validation. This can be an opt-in later phase.

The selected first implementation is watch-led, plan-aware live tracking. For a candidate exercise, confidence must reflect both plan context and sensor agreement; it must not be presented as a universal exercise classifier. The existing exercise picker remains the correction path.

## Live interaction

1. User starts a planned workout in Paya on the phone or watch. Paya starts the Watch workout session.
2. The watch knows the selected exercise and remaining planned exercises. Motion monitoring runs only on the active exercise page and stops/suspends during rest as it does today.
3. Motion analysis updates a provisional rep estimate/cadence during a set rather than waiting until the set ends. The display marks estimates as approximate and confidence-rated.
4. The screen names the plan-based exercise candidate and exposes the existing exercise switcher as correction. A low-confidence motion signal is shown as movement detected, without asserting an exercise label.
5. HR is shown alongside movement and used for recovery/response context. At set completion, Paya compares the confirmed reps and load to the target and displays HR change/recovery as supporting signals. The user remains in control of the logged set.
6. No raw motion or HR stream is uploaded. Only the existing confirmed session/set data and compact telemetry needed for on-device calibration may be retained locally.

## Effort and form language

- Prefer observable statements: detected movement, approximate reps, tempo consistency, target reps, HR response, and recovery trend.
- Describe effort as an estimate with uncertainty. HR alone cannot determine effort, and strength sets may not have a simple HR-to-effort mapping.
- Do not say an exercise is performed correctly or incorrectly based only on the watch. For form feedback, consider an opt-in phone-camera feature for a limited, validated exercise set.

## Fitbit boundary

- The Fitbit Web API was turned off on November 2, 2026. Do not build new integration code against its former OAuth or intraday endpoints.
- Google Health API is its successor, but data is available after the tracker syncs; Fitbit devices communicate and synchronize through Google Health, not directly with a third-party app. Google documents sync cycles of up to every 15 minutes when its mobile app is open, the tracker is nearby, and data connectivity is available. This is a history/near-current sync path, not a dependable live coaching stream.
- Google Health API exposes recorded health data, not a documented raw accelerometer/gyroscope stream needed for this motion classifier. A live Fitbit-side path would require a supported device-side SDK/app and a companion bridge for the exact model. No Fitbit target model has been selected, so this remains a separate feasibility project.
- Pixel Watch is a separate Wear OS route: a native watch app can use Health Services for workout HR and Android's sensor framework for motion. The standard Wearable Data Layer bridge only works between Wear OS watches and Android phones, not iPhones. Connecting such a watch app to this iOS product would need direct watch-to-cloud sync and a separate Android/Wear OS app module; that architecture and target model are not part of this Xcode project.
- Fitbit-synced workouts that reach Apple Health can continue through the post-workout review path when the user has configured that sync.

## Success criteria

- During an active Paya Apple Watch workout, the user can see an updating approximate rep estimate before set end.
- Movement state and confidence are exposed so weak or ambiguous signals do not become confident exercise claims.
- The candidate exercise comes from the active plan, and the user can correct it through the existing picker.
- Current HR and recovery are visible beside movement feedback; set logging still requires the user's existing confirmation.
- The watch remains responsive with bounded signal processing and no raw stream upload.
- The app builds for both phone and Watch targets.

## Later phases

1. **Collection implemented; classifier evaluation awaits physical Watch data:** an opt-in Watch-local collector stores compact motion features after the user logs a detected set, labeled with the currently selected plan exercise. Users can correct the exercise before logging. It does not save raw samples or heart rate and caps storage at 20 examples per exercise and 500 total. Enable exercise suggestions only after evaluating labeled samples across real Watch users and supported exercises.
2. Add opt-in camera-based form feedback for a small set of validated exercises if the user accepts camera use.
3. Google Health sync can provide post-sync summaries. For Pixel Watch live coaching, prototype a separate Wear OS app and direct cloud bridge; for a Fitbit tracker, first verify a device-side SDK for the specific model. Neither is a drop-in extension of this iOS WatchConnectivity app.

## Platform references

- [Apple: Running workout sessions](https://developer.apple.com/documentation/healthkit/running-workout-sessions)
- [Apple: HealthKit observer/background delivery](https://developer.apple.com/documentation/healthkit/executing-observer-queries)
- [Google Health API: About and Fitbit Web API shutdown](https://developers.google.com/health/about)
- [Google Health API: data availability and device synchronization](https://developers.google.com/health/data-types)
- [Android: Health Services on Wear OS](https://developer.android.com/health-and-fitness/health-services)
- [Android: motion sensors](https://developer.android.com/develop/sensors-and-location/sensors/sensors_motion)
- [Android: Wearable Data Layer availability](https://developer.android.com/training/wearables/data/overview)
