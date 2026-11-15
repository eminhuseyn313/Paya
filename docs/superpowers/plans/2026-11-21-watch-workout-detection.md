# Watch Workout Detection Implementation Plan

> **For agentic workers:** Native implementation in the current session. Steps use checkbox syntax for tracking.

**Goal:** Let users review an imported external workout and optionally match it to the configured training day for that date.

**Architecture:** Reuse `ExternalWorkoutImporter` and `TrainingSession` records. Persist review decisions keyed by HealthKit workout UUID in `UserDefaults`, and render the newest pending review on `DashboardView` using configured `DaySnapshot` data.

**Tech Stack:** SwiftUI, SwiftData, HealthKit, UserDefaults.

**Spec:** `docs/superpowers/specs/2026-11-21-watch-workout-detection-design.md`

## Global Constraints

- Do not create a retroactive `HKWorkoutSession`.
- A user action confirms any match to a planned session.
- Heart rate and wrist motion are effort/activity signals, not form-correctness proof.
- Do not add dependencies or change the existing live Apple Watch session path.
- No tests will be added or run unless requested; use Xcode diagnostics/build for compile verification.

## Review Focus

- Re-imports must not show an already reviewed UUID again; use the HealthKit UUID as the review key.
- Workouts with no HR must still render; show the optional metric only when present.
- A workout on an unconfigured day must remain reviewable as a generic activity.
- Profile changes must not leak pending review decisions; include the profile UUID in the review key.
- Very old imported workouts must not crowd the prompt; only surface recent imports.

---

### Task 1: Persisted external-workout review state

**Files:**
- Modify: `Paya/ExternalWorkoutImporter.swift`

**Interfaces:**
- Keep HealthKit UUID deduplication unchanged.
- Expose a profile-scoped reviewed-ID key/helper for imported workouts.

- [x] Create helpers to build stable profile + workout UUID keys, read reviewed state, and mark a workout reviewed.
- [x] Ensure new imports continue to use existing data and no duplicate session records are created.

### Task 2: Dashboard review card

**Files:**
- Modify: `Paya/DashboardView.swift`
- Create: `Paya/ExternalWorkoutReviewCard.swift`

**Interfaces:**
- Card consumes an imported `TrainingSession`, optional matching `DaySnapshot`, and confirm/dismiss closures.
- Dashboard supplies the latest recent unreviewed HealthKit import and the configured day for the workout date.

- [x] Show date, workout kind, duration, and optional average HR.
- [x] On match confirmation, set the imported session type to the selected configured day and update the explanatory note.
- [x] On generic keep or dismiss, mark the UUID reviewed without changing the imported activity summary.
- [x] Ensure missing plan and missing HR paths remain usable.

### Task 3: Xcode verification

**Files:**
- Verify changed Swift files and project build.

- [x] Refresh Xcode diagnostics for changed files (zero diagnostics in all three changed Swift files).
- [x] Build the active project scheme and report the result (succeeded).
