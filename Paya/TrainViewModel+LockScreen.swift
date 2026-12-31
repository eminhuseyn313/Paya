import SwiftUI
import Combine

// MARK: - Lock Screen set controls: app side (backlog wave 1, item 2)
// Handles the −/+ weight, −/+ reps, +15 s and Skip buttons of the Live Activity.
// Uses the same "current set" resolver as the lock screen display and the existing
// updateWeight / updateReps / RestTimerManager paths, so nothing new decides values.
// During rest the resolver points at the NEXT set, so −/+ then changes the next set.

extension TrainViewModel {

    func adjustLoadFromActivity(steps: Int) {
        guard isSessionActive, steps != 0,
              let t = activeExerciseForDisplay(),
              let st = exerciseStates[t.exerciseId], st.sets.indices.contains(t.setIndex) else { return }
        let useLbs = appStateRef?.profile.prefersLbs ?? false
        let step = WeightUnit.stepKg(useLbs: useLbs, perHand: st.definition.isDualWeighted)
        var next = max(0, st.sets[t.setIndex].weightKg + Double(steps) * step)
        // Pound users: land on a real plate jump in pounds. Kilogram users keep odd loads (12.5 + 1 = 13.5).
        if useLbs { next = WeightUnit.snappedKg(next, useLbs: true, kgStep: step, lightDumbbell: st.definition.isDualWeighted) }
        updateWeight(exerciseId: t.exerciseId, setIndex: t.setIndex, weight: next)
        Haptics.light()
        pushWatchSnapshot()
    }

    func adjustRepsFromActivity(delta: Int) {
        guard isSessionActive, delta != 0,
              let t = activeExerciseForDisplay(),
              let st = exerciseStates[t.exerciseId], st.sets.indices.contains(t.setIndex) else { return }
        let set = st.sets[t.setIndex]
        if st.definition.isUnilateral,
           UnilateralFlow.current(first: st.firstSide, done: set.sidesDone) == .right {
            updateRepsRight(exerciseId: t.exerciseId, setIndex: t.setIndex, reps: max(1, set.repsRight + delta))
        } else {
            updateReps(exerciseId: t.exerciseId, setIndex: t.setIndex, reps: max(1, set.reps + delta))
        }
        Haptics.light()
        pushWatchSnapshot()
    }

    func addRestFromActivity(seconds: Int) {
        guard isSessionActive, RestTimerManager.shared.isActive else { return }
        RestTimerManager.shared.add(seconds)
        pushWatchSnapshot()
    }

    /// QA Dec 31: logs every waiting Lock Screen "Log set" tap (see PendingLockScreenSets).
    /// Taps from before this workout started are dropped; with no workout open they are all dropped.
    func applyPendingLockScreenSets(profile: UserProfile) {
        let taps = PendingLockScreenSets.takeAll()
        guard isSessionActive, let start = sessionStartTime else { return }
        for tap in taps where tap >= start {
            logNextSetFromActivity(profile: profile)
        }
    }

    func skipRestFromActivity() {
        guard isSessionActive, RestTimerManager.shared.isActive else { return }
        RestTimerManager.shared.skip()
        pushWatchSnapshot()
    }
}

// MARK: - Wiring (one line in PulseTrainView: `.lockScreenSetControls(vm)`)

private struct LockScreenSetControls: ViewModifier {
    let vm: TrainViewModel?

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .payaLockAdjustLoad)) { n in
                vm?.adjustLoadFromActivity(steps: n.userInfo?["steps"] as? Int ?? 0)
            }
            .onReceive(NotificationCenter.default.publisher(for: .payaLockAdjustReps)) { n in
                vm?.adjustRepsFromActivity(delta: n.userInfo?["delta"] as? Int ?? 0)
            }
            .onReceive(NotificationCenter.default.publisher(for: .payaLockAddRest)) { n in
                vm?.addRestFromActivity(seconds: n.userInfo?["seconds"] as? Int ?? 15)
            }
            .onReceive(NotificationCenter.default.publisher(for: .payaLockSkipRest)) { _ in
                vm?.skipRestFromActivity()
            }
            .autoEffortControls(vm)   // backlog wave 5 · 1B: "It was easy / hard" from the lock screen
            .onAppear { LockScreenLanguage.share() }
            // Language changed in Settings while a workout runs: the next lock screen update uses it.
            // UserDefaults posts this on whatever thread changed a setting (often a background
            // thread). Without receive(on:) SwiftUI logs "Publishing changes from background threads".
            .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
                .receive(on: DispatchQueue.main)) { _ in
                LockScreenLanguage.share()
            }
    }
}

extension View {
    func lockScreenSetControls(_ vm: TrainViewModel?) -> some View {
        modifier(LockScreenSetControls(vm: vm))
    }
}

/// The Live Activity runs outside the app, so it can't see the in-app language setting.
/// Copy it to the shared app group; PayaWidgets/LiveActivityText.swift reads it.
enum LockScreenLanguage {
    /// One app-group store for the whole run: opening a new one on every settings change
    /// printed the "CFPrefsPlistSource ... kCFPreferencesAnyUser" line each time.
    private static let groupDefaults = UserDefaults(suiteName: "group.Paya.Paya.shared")

    static func share() {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        guard let shared = groupDefaults,
              shared.string(forKey: "paya_language") != lang else { return }   // write only on change (no notification loop)
        shared.set(lang, forKey: "paya_language")
    }
}
