# Live Watch Exercise Coach Implementation Plan

> **For agentic workers:** Native implementation in the current session. Steps use checkbox syntax for tracking.

**Goal:** Make the Apple Watch workout follow movement and plan progress live, with confidence-rated rep estimates and user-correctable exercise context.

**Architecture:** Extend the pure `RepDetector` with bounded rolling-window estimates, expose progress/confidence through `MotionSetDetector`, show live movement and plan context in the existing watch logging screen, and use existing HR state for context. Keep confirmed set logging and WatchConnectivity unchanged except where compact live state is needed.

**Tech Stack:** Swift, SwiftUI, CoreMotion, HealthKit, WatchConnectivity.

**Spec:** `docs/superpowers/specs/2026-11-22-live-watch-exercise-coach-design.md`

## Global Constraints

- Live sensor processing runs only during an active Paya Apple Watch workout and within the current plan context.
- Motion-based rep counts and exercise suggestions are approximate and confidence-rated.
- HR is supporting context, not proof of effort or technique.
- Do not log a set or change the selected exercise automatically; the user confirms or corrects it.
- Bound rolling buffers and update work to protect watch battery and responsiveness.
- Do not add dependencies or upload raw sensor streams.
- Do not add or run tests unless requested; use Xcode diagnostics and build verification.

## Review Focus

- Low-motion or wrist-still exercises must not be shown as confidently inactive or misidentified.
- Incidental periodic motion during walking/rest must not produce a confident rep count.
- Pause, rest and exercise changes must clear stale estimates.
- HR can be missing or stale and must not block movement tracking.
- A long or noisy set must keep processing bounded and leave manual set entry available.

---

### Task 1: Incremental motion progress model

**Files:**
- Modify: `PayaWatch Watch App/RepDetector.swift`

**Interfaces:**
- Add a progress result carrying approximate reps, cadence/period, and confidence.
- Preserve the existing end-of-set `Result` interface for the confirmed set flow.

- [x] Keep a bounded recent sample window for provisional analysis while a set is active.
- [x] Expose an approximate progress estimate from the same periodicity checks used for completed sets.
- [x] Show low/medium/high motion confidence from normalized signal periodicity; withhold rep estimates when the signal is weak.
- [x] Ensure reset clears both finalized and provisional state.

### Task 2: Watch live coach state

**Files:**
- Modify: `PayaWatch Watch App/MotionSetDetector.swift`

**Interfaces:**
- Expose `isInSet`, approximate live reps, cadence, and confidence as observable state.
- Continue publishing the existing final detected rep count when the set ends.

- [x] Publish progress at a throttled interval while a set is active.
- [x] Clear stale state on rest, exercise switch, disable, stop, or completed set.
- [x] Use haptics only for meaningful state changes, not every sample.

### Task 3: Live exercise/effort screen

**Files:**
- Modify: `PayaWatch Watch App/ContentView.swift`

**Interfaces:**
- Consume `MotionSetDetector` live state and current exercise/plan from `WatchConnectivityManager`.
- Reuse the existing exercise picker for corrections and existing HR state for context.

- [x] Show movement/set state and approximate rep count with confidence while the set is active.
- [x] Keep exercise name tied to the active plan selection and provide the existing exercise picker for correction.
- [x] Show current HR as context, explicitly noting that HR cannot check form.
- [x] Preserve manual rep edits and explicit `Log Set` confirmation.

### Task 4: Verification

**Files:**
- Verify changed Watch Swift sources and the full project build.

- [x] Refresh Xcode diagnostics for changed files.
- [x] Build the project and report live-device-only validation limits.

### Task 5: Confirmed-set target and HR context

**Files:**
- Modify: `PayaWatch Watch App/ContentView.swift`

**Interfaces:**
- Capture the planned reps/load, confirmed reps/load, and current set peak HR when the user taps `Log Set`.
- Pass a compact, local summary to `RestingView`; use its existing post-set recovery measurement.

- [x] Show confirmed reps versus planned reps and load without automatically grading effort.
- [x] Show set peak HR and recovery as supporting context, with explicit wording that HR is not an effort/form verdict.
- [x] Clear the summary when a new set starts or the exercise changes.
- [x] Refresh diagnostics for changed files and build the project.

### Task 6: Opt-in local movement examples

**Files:**
- Create: `PayaWatch Watch App/ConfirmedMotionSampleStore.swift`
- Modify: `PayaWatch Watch App/RepDetector.swift`
- Modify: `PayaWatch Watch App/MotionSetDetector.swift`
- Modify: `PayaWatch Watch App/ContentView.swift`

**Interfaces:**
- `RepDetector.Result` exposes compact normalized motion features for a completed set.
- `MotionSetDetector` retains those features until the user logs or discards the set.
- `ConfirmedMotionSampleStore.record(exerciseID:features:)` stores only after explicit set confirmation and only while opt-in is enabled.

- [x] Store no raw samples or heart-rate values; keep at most 20 feature records per exercise and 500 total in Watch-local defaults.
- [x] Default collection off; expose an opt-in toggle, sample count, and clear-all action on workout controls.
- [x] Record the currently selected exercise ID only when the user taps `Log Set`; clear pending features on exercise change/rest/stop.
- [x] Refresh diagnostics and build; document that classifier quality still needs real-user examples on physical Watches.
