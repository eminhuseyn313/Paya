import SwiftUI
import SwiftData

@MainActor
@Observable
class TrainViewModel {

    // MARK: - Selected Day

    var selectedDay: DaySnapshot = .fallback
    var availableDays: [DaySnapshot] = []

    var selectedSessionType: SessionType {
        SessionType(rawValue: selectedDay.code) ?? .a
    }

    var selectedDayColor: Color {
        selectedDay.color
    }

    // MARK: - Session Live State

    var isSessionActive: Bool = false
    private var isFinishingSession = false
    var isSessionPaused: Bool = false
    var isSimpleMode: Bool = false
    var sessionStartTime: Date? = nil
    var pausedElapsed: TimeInterval = 0
    private var pauseStartTime: Date? = nil
    var exerciseStates: [String: ExerciseState] = [:]
    /// The exercise the user is actively interacting with — set by expanding
    /// a card, entering weight/reps, or completing a set. The Live Activity
    /// and watch snapshot show THIS exercise, not the first-incomplete-in-list.
    var focusedExerciseId: String? = nil
    /// True when the user (or watch) explicitly picked the focused exercise — superset alternation must not override that.
    @ObservationIgnored private var focusIsExplicit = false
    /// Used to measure rest between consecutive sets of one exercise (see toggleSet).
    @ObservationIgnored private var lastCompletedSet: (exerciseId: String, at: Date)? = nil
    var showCompletionSheet: Bool = false
    var completedSession: TrainingSession? = nil
    var isFlareDay: Bool
    var previousSessionData: [String: PreviousExerciseData] = [:]
    /// Secondary index: exercise name → previous data, used when exercise IDs
    /// don't match (e.g., after a program rebuild that changes ID format from
    /// "mon_a6_goblet_squat" to "ppl_hypertrophy_4x_A_5"). Without this,
    /// every rebuild loses all previous weight history and the user sees
    /// template start weights instead of their actual last-used weights.
    private var previousSessionDataByName: [String: PreviousExerciseData] = [:]
    /// Gym Guide 1A: how many different moves have history (a rough "how long you've trained").
    var knownExerciseCount: Int { previousSessionDataByName.count }
    /// For an exercise with NO history of its own: the closest exercise the person HAS done
    /// (same muscle, same equipment, similar move). Only a starting point, never "last time".
    struct SimilarHistory { var name: String; var kg: Double; var reps: Int; var startKg: Double }
    private(set) var similarHistory: [String: SimilarHistory] = [:]
    var previousSessionVolume: Double = 0
    var appStateRef: AppState?
    var recoveryContext: RecoveryContext = .empty
    var currentAdjustment: RecoveryAdjuster.Adjustment? = nil
    /// HRV auto-periodization result — shown as a zone badge and may modify
    /// session volume/movement selection (Plews et al. 2024).
    var hrvPeriodization: HRVAutoPeriodizerEngine.SessionModification? = nil

    /// Pre-workout glucose alert for diabetic users with a CGM.
    /// ADA Standards of Care (2024): avoid intense exercise if glucose
    /// >250 mg/dL with ketones or <100 mg/dL without a snack.
    var preWorkoutGlucoseAlert: PreWorkoutGlucoseAlert? = nil

    struct PreWorkoutGlucoseAlert {
        let glucose: Double      // mg/dL
        let level: Level
        let message: String

        enum Level { case low, high, optimal }
    }

    private(set) var effectiveExercises: [ExerciseDefinition] = []
    static let maxExercisesPerSession = 8
    private(set) var fullExerciseCountBeforeQuickMode: Int? = nil

    /// Maps exercise name (lowercased) → average position from recent
    /// sessions, used to dynamically reorder exercises to match how the
    /// user actually performs them (not the static program order).
    private var recentCompletionOrder: [String: Double] = [:]

    /// True when the exercise immediately after this one shares the same
    /// superset group — meaning the rest timer should NOT auto-start after
    /// completing a set, since the expectation is to move straight into the
    /// next exercise and only rest once the whole group's round is done.
    func skipsRestTimer(afterExerciseId exerciseId: String) -> Bool {
        // QA Dec 31: "next" = next in the order the screen shows (orderedExercises), not program order.
        let order = orderedExercises
        guard let index = order.firstIndex(where: { $0.id == exerciseId }),
              let group = order[index].supersetGroup,
              index + 1 < order.count else { return false }
        return order[index + 1].supersetGroup == group
    }

    // MARK: - Data Types

    struct ExerciseState: Identifiable {
        let id: String
        let definition: ExerciseDefinition
        var sets: [SetState]
        var isExpanded: Bool = false
        var note: String = ""
        var cableAttachment: CableAttachment? = nil
        var cablePosition: CablePosition? = nil
        /// One-sided exercises: which side is worked first in every set (left unless the user changed it).
        var firstSide: BodySide = .left

        /// Timestamp of the first completed set — used to order exercises
        /// by actual completion time (how the user really does them) rather
        /// than static program order, so the next session reflects their
        /// natural exercise sequence.
        var firstCompletedAt: Date? = nil

        /// One-line "why this weight" from the suggestion engine (empty when
        /// the state was created outside `buildExerciseStates`).
        var suggestionReason: String = ""
        /// Last session's weight for this exercise when today's suggestion
        /// differs from it (drives the "Use last weight" button).
        var suggestionLastWeight: Double? = nil

        var completedSetsCount: Int {
            sets.filter { $0.isCompleted }.count
        }

        var allSetsCompleted: Bool {
            !sets.isEmpty && sets.allSatisfy { $0.isCompleted }
        }
    }

    enum SetType: String {
        case working
        case warmup
        case dropSet
        case amrap
    }

    struct SetState: Identifiable {
        let id = UUID()
        var setNumber: Int
        var weightKg: Double
        var reps: Int
        var isCompleted: Bool = false
        var isWarmup: Bool = false
        var setType: SetType = .working
        var rpe: Int = 0
        var peakHR: Int? = nil
        var avgHR: Int? = nil
        var endHR: Int? = nil
        var restBeforeSeconds: Int? = nil
        var completedAt: Date? = nil
        /// One-sided exercises: `reps` is the LEFT side, `repsRight` the right side.
        var repsRight: Int = 0
        /// One-sided exercises: how many sides are logged in this set (0, 1 or 2).
        /// The set only counts as done after BOTH sides (2). 0 for two-sided exercises.
        var sidesDone: Int = 0
    }

    struct PreviousExerciseData {
        var weightKg: Double
        var rawWeightKg: Double
        var reps: Int
        /// One-sided exercises: right-side reps of the top set (`reps` is the left side). 0 otherwise.
        var repsRight: Int = 0
        var volume: Double
        var allSetsHitTarget: Bool
        var incrementKg: Double = 0
        var sessionDate: Date = .now
        var note: String = ""
        var cableAttachment: CableAttachment? = nil
        var cablePosition: CablePosition? = nil
        /// Last session's completed sets in order (coaching comments compare set-by-set).
        var sets: [CoachFeedbackEngine.SetPoint] = []
        /// Last session's working sets (sorted, leading warm-up removed) —
        /// the per-set basis for today's suggestion (pyramids keep their shape).
        var workingSets: [CoachFeedbackEngine.SetPoint] = []
        /// Whole days since that session.
        var daysSince: Int = 0
        /// True when any working set was logged with an RPE of 1–7 ("easy").
        var easyFlag: Bool = false
    }

    struct ExerciseSuggestion {
        var weight: Double
        var reps: Int
        var reason: String
        var lastWeight: Double?
    }

    // MARK: - Computed

    var totalCompletedSets: Int {
        exerciseStates.values.reduce(0) { $0 + $1.completedSetsCount }
    }

    /// Body weight used for pull-ups, dips and assisted moves (0 = unknown).
    var currentBodyKg: Double { appStateRef?.profile.currentWeightKg ?? 0 }

    /// Tonnage of ONE live set, same rules as saved sets (SetLog.volumeKg):
    /// two dumbbells x2, both sides of a one-sided set, assisted = body - help,
    /// cable pulley, warm-ups = 0.
    func setVolume(_ set: SetState, definition d: ExerciseDefinition) -> Double {
        guard set.isCompleted, !set.isWarmup else { return 0 }
        return LoadMath.volumeKg(
            entered: set.weightKg, reps: set.reps,
            repsRight: d.isUnilateral ? set.repsRight : 0, isWarmUp: false,
            profile: d.loadProfile, bodyKg: currentBodyKg,
            cableFactor: ExerciseSetupStore.pulley(for: d.name).factor)
    }

    var totalSessionVolume: Double {
        exerciseStates.values.reduce(0.0) { total, state in
            total + state.sets.reduce(0.0) { $0 + setVolume($1, definition: state.definition) }
        }
    }

    var orderedExercises: [ExerciseDefinition] {
        guard !recentCompletionOrder.isEmpty else { return effectiveExercises }
        // Program order is the base. Only exercises done last time are
        // re-ordered, and only among the slots they already occupy. An
        // exercise with no history (new or swapped in) keeps its program
        // slot, so it never jumps next to unrelated muscles.
        var result = effectiveExercises
        let knownSlots = result.indices.filter { recentCompletionOrder[result[$0].name.lowercased()] != nil }
        let sortedKnown = knownSlots
            .map { result[$0] }
            .sorted { (recentCompletionOrder[$0.name.lowercased()] ?? 0) < (recentCompletionOrder[$1.name.lowercased()] ?? 0) }
        for (slot, ex) in zip(knownSlots, sortedKnown) { result[slot] = ex }
        return result
    }

    var activeElapsed: TimeInterval {
        guard let start = sessionStartTime else { return 0 }
        let raw = Date().timeIntervalSince(start)
        let currentPause = pauseStartTime.map { Date().timeIntervalSince($0) } ?? 0
        return max(0, raw - pausedElapsed - currentPause)
    }

    var sessionDurationMinutes: Int {
        Int(activeElapsed / 60)
    }

    var estimatedTimeRemaining: String? {
        let completed = totalCompletedSets
        guard completed >= 2, activeElapsed > 30 else { return nil }
        let totalSets = effectiveExercises.reduce(0) { $0 + $1.sets }
        let remaining = totalSets - completed
        guard remaining > 0 else { return nil }
        let avgPerSet = activeElapsed / Double(completed)
        let secondsLeft = Int(avgPerSet * Double(remaining))
        let m = secondsLeft / 60
        if m < 1 { return Tr.t("<1 min left") }
        return Tr.f("%lld min left", m)
    }

    var sessionDurationFormatted: String {
        let total = Int(activeElapsed)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    // MARK: - Init

    init(appState: AppState) {
        self.isFlareDay = appState.isFlareDay
        // Keep watch + Live Activity on the exact same rest deadline: re-push on
        // every timer change (coalesced so start+stop pairs send once).
        restObserver = NotificationCenter.default.addObserver(
            forName: RestTimerManager.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.restPushTask?.cancel()
                self.restPushTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled, let self, self.isSessionActive else { return }
                    self.pushWatchSnapshot()
                }
            }
        }
    }

    @ObservationIgnored private var restObserver: Any?
    @ObservationIgnored private var restPushTask: Task<Void, Never>?

    /// Throwaway copies (the watch-plan refresh builds one) must not leave their observer behind.
    deinit {
        if let o = restObserver { NotificationCenter.default.removeObserver(o) }
        restPushTask?.cancel()
    }

    // MARK: - Configure

    func configure(context: ModelContext) {
        TrainingDayStore.seedIfNeeded(context: context)
        _ = SessionDaysRepair.repairLocal(context: context)
        DayNaming.applyFriendlyNames(context: context)
        availableDays = TrainingDayStore.allSnapshots(context: context)
        if let today = TrainingDayStore.today(context: context) {
            selectedDay = today
        } else if let first = availableDays.first {
            selectedDay = first
        }
        buildExerciseStates(context: context)
        loadPreviousSession(context: context)
    }

    func reloadDays(context: ModelContext) {
        availableDays = TrainingDayStore.allSnapshots(context: context)
        if !availableDays.contains(where: { $0.code == selectedDay.code }) {
            selectedDay = availableDays.first ?? .fallback
        } else if let refreshed = availableDays.first(where: { $0.code == selectedDay.code }) {
            selectedDay = refreshed
        }
        buildExerciseStates(context: context)
        loadPreviousSession(context: context)
    }

    // MARK: - Build Exercise States

    func buildExerciseStates(context: ModelContext? = nil) {
        // Never rebuild from scratch while a session is in progress. This
        // used to fire from `reloadDays`/`loadRecoveryContext`/
        // `loadPreviousSession` any time `appState.dataRefreshTrigger`
        // changed — which happens on EVERY tab switch — silently wiping
        // every logged set back to a fresh, uncompleted state and resetting
        // weights to the suggested default. From the user's side that
        // looked exactly like "I switched tabs and my whole session
        // disappeared." The fix belongs here, not at each call site: this
        // is the one place that actually does the destructive rebuild, so
        // guarding it protects every current and future caller.
        guard !isSessionActive else { return }
        if let ctx = context {
            effectiveExercises = CustomSessionStore.effectiveExercises(
                forCode: selectedDay.code,
                context: ctx
            )
            let removedToday = removedTodayIds
            if !removedToday.isEmpty { effectiveExercises.removeAll { removedToday.contains($0.id) } }
            // A session never holds repeated exercises, and never more than 8 (a 24-exercise,
            // 76-set "day" came from merged days and duplicates).
            var seenNames = Set<String>()
            effectiveExercises = effectiveExercises.filter { seenNames.insert($0.name.lowercased()).inserted }
            // Beginners get a smaller session (5); everyone else up to 8.
            let cap = AdaptiveStore.current()?.level == .beginner ? 5 : Self.maxExercisesPerSession
            if effectiveExercises.count > cap {
                effectiveExercises = Array(effectiveExercises.prefix(cap))
            }
            applySupersetPreferences()
            fullExerciseCountBeforeQuickMode = nil
            timeBudgetMinutes = nil
        }

        exerciseStates = [:]
        watchSetSignals = [:]
        coachReset()
        for exercise in effectiveExercises {
            // Per-set suggestions (last session's per-set weights/reps,
            // progression, readiness) — set i gets suggestion i so ascending
            // pyramids stay ascending instead of every set using the top weight.
            let suggestionList = suggestions(for: exercise)
            // Beginners do 2 working sets per exercise.
            let setCount = AdaptiveStore.current()?.level == .beginner ? min(exercise.sets, 2) : exercise.sets
            let sets = (1...max(1, setCount)).map { (i: Int) -> SetState in
                let s = suggestionList[min(i - 1, suggestionList.count - 1)]
                var st = SetState(
                    setNumber: i,
                    weightKg: s.weight,
                    reps: s.reps
                )
                // One-sided: both sides start on the same target (the weaker side from last time).
                if exercise.isUnilateral { st.repsRight = s.reps }
                return st
            }
            var newState = ExerciseState(
                id: exercise.id,
                definition: exercise,
                sets: sets,
                cableAttachment: CableAttachment.infer(from: exercise.name),
                cablePosition: CablePosition.infer(from: exercise.name)
            )
            newState.firstSide = ExerciseSetupStore.firstSide(for: exercise.name)
            newState.suggestionReason = suggestionList[0].reason
            newState.suggestionLastWeight = suggestionList[0].lastWeight
            exerciseStates[exercise.id] = newState
        }
        applyTravelMode()
    }

    // MARK: - Quick Session (protect consistency on a bad day)
    //
    // Offered when RecoveryAdjuster flags the day as caution/deload — i.e.
    // low readiness or a hard day yesterday — the same signal that already
    // trims load elsewhere. Rather than the binary "full session or skip
    // entirely" choice, this trims to just the day's compound lifts at
    // fewer sets: even a brief, reduced session maintains strength far
    // better than a missed one (Iversen VM et al. on minimum-dose
    // resistance training; a hard-zero day loses the frequency/consistency
    // benefit the rest of the app already prioritizes over volume for
    // exactly this reason). Consistency over completeness, for one day.

    func applyQuickSessionMode() {
        guard !isSessionActive else { return }
        let compounds = effectiveExercises.filter { $0.type == .compound }
        let kept = compounds.isEmpty ? Array(effectiveExercises.prefix(2)) : Array(compounds.prefix(2))
        guard !kept.isEmpty else { return }

        fullExerciseCountBeforeQuickMode = effectiveExercises.count
        effectiveExercises = kept
        exerciseStates = exerciseStates.filter { id, _ in kept.contains { $0.id == id } }
        for exercise in kept {
            guard var state = exerciseStates[exercise.id] else { continue }
            state.sets = Array(state.sets.prefix(2))
            exerciseStates[exercise.id] = state
        }
        Haptics.medium()
    }

    // MARK: - Travel mode (backlog W5 A, Emin 24 Dec)

    /// Exercises swapped for travel today (new name → planned name), for the "Səfər" note on the card.
    private(set) var travelSwaps: [String: String] = [:]

    private func applyTravelMode() {
        travelSwaps = [:]
        guard TravelMode.isActive, !isSessionActive else { return }
        var taken = Set(effectiveExercises.map(\.name))
        for def in effectiveExercises {
            guard let alt = TravelMode.standIn(for: def, avoiding: taken) else { continue }
            swapExerciseForToday(exerciseId: def.id, to: alt)
            taken.insert(alt)
            travelSwaps[alt] = def.name
        }
    }

    func setTravelMode(days: Int?, context: ModelContext) {
        if let days { TravelMode.turnOn(days: days) } else { TravelMode.turnOff() }
        buildExerciseStates(context: context)
        Haptics.medium()
    }

    // MARK: - Time budget (backlog W1 A, Emin 24 Dec)
    //
    // "How many minutes do you have?" 20 / 30 / 45. Starts from today's full plan and keeps
    // exercises in order until the time is used, at 2.5 min a set (the header's own estimate).
    // An exercise that only partly fits keeps fewer sets (at least 2). Today only; the program is untouched.

    private(set) var timeBudgetMinutes: Int? = nil

    func applyTimeBudget(_ minutes: Int?, context: ModelContext) {
        guard !isSessionActive else { return }
        buildExerciseStates(context: context)
        guard let minutes else { return }
        let fullCount = effectiveExercises.count
        var used = 0.0
        var kept: [ExerciseDefinition] = []
        for exercise in effectiveExercises {
            guard let state = exerciseStates[exercise.id] else { continue }
            let left = Double(minutes) - used
            let fits = Int(left / 2.5)
            if fits >= state.sets.count {
                kept.append(exercise); used += Double(state.sets.count) * 2.5
            } else if fits >= 2 {
                var trimmed = state
                trimmed.sets = Array(state.sets.prefix(fits))
                exerciseStates[exercise.id] = trimmed
                kept.append(exercise); used += Double(fits) * 2.5
            }
            if Double(minutes) - used < 5 { break }
        }
        if kept.isEmpty, let first = effectiveExercises.first { kept = [first] }
        effectiveExercises = kept
        exerciseStates = exerciseStates.filter { id, _ in kept.contains { $0.id == id } }
        timeBudgetMinutes = minutes
        if kept.count < fullCount { fullExerciseCountBeforeQuickMode = nil }
        Haptics.medium()
    }

    // MARK: - Empty workout (Dec 30, tester: "Start empty workout tapa bilmədim")

    /// A workout with no plan: starts with one move, more are added with "Add exercise".
    /// Nothing is written into a day's program; it is saved in History as "Məşq".
    private(set) var isEmptyWorkout = false
    /// What the live screen, lock screen and Watch call this workout.
    var sessionTitle: String { isEmptyWorkout ? NCopy.t("Workout", "Məşq") : selectedDay.name }

    func startEmptyWorkout(first: Exercise, appState: AppState, context: ModelContext) {
        isEmptyWorkout = true
        effectiveExercises = []
        exerciseStates = [:]
        focusedExerciseId = nil
        _ = addExerciseForToday(first, context: context)
        startSession(appState: appState)
    }

    // MARK: - Add Exercise (today only)

    /// Appends a library exercise to the LIVE session only — the same
    /// "today, not the saved program" philosophy as swapExerciseForToday.
    /// Previously there was no way to add anything once a session started:
    /// the session composer (which edits the persisted program) is
    /// deliberately disabled while a session is active, and the exercise
    /// library is read-only, so "add one more exercise mid-workout" had no
    /// path at all.
    /// Returns the id of the exercise now in today's list (the new one, or the one that was already there).
    @discardableResult
    func addExerciseForToday(_ libraryExercise: Exercise, context: ModelContext? = nil) -> String? {
        // Dec 30: in an empty workout nothing is written into the day's program.
        let persistContext: ModelContext? = isEmptyWorkout ? nil : context
        // Never add the same movement twice: if it is already in today's
        // list, jump to it instead of appending a duplicate.
        let wanted = CustomSessionStore.canonicalExerciseKey(libraryExercise.name)
        if let existing = effectiveExercises.first(where: { CustomSessionStore.canonicalExerciseKey($0.name) == wanted }) {
            focusedExerciseId = existing.id
            focusIsExplicit = true
            exerciseStates[existing.id]?.isExpanded = true
            pushWatchSnapshot()
            return existing.id
        }
        let poolMatch = ExercisePool.all.first { $0.name == libraryExercise.name }
        // The library knows the equipment even when the name does not say it; remember it for the maths.
        ExerciseSetupStore.setLibraryEquipment(libraryExercise.equipment, for: libraryExercise.name)
        // First weight to try: a sensible number for THIS equipment (not 20 for everything).
        let startWeight = poolMatch?.startWeightKg
            ?? ExerciseSetupStore.profile(for: libraryExercise.name).defaultStartKg
        let measurement = ExerciseMeasurement.infer(name: libraryExercise.name, startWeightKg: startWeight)
        let resolvedStartWeight = measurement == .bodyweightReps ? 0 : startWeight
        let muscleGroup = poolMatch?.muscleGroup ?? (libraryExercise.primaryMuscles.first?.capitalized ?? "General")

        // Use a stable, name-derived ID so the exercise can be matched
        // across sessions by ID — not just by name. The "today_UUID" pattern
        // previously generated a different ID every time, making ID-based
        // lookup in loadPreviousSession always miss and falling through to
        // name matching (which can fail on abbreviation variants).
        let sanitized = libraryExercise.name.lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        let newId = "user_\(isEmptyWorkout ? "free" : selectedDay.code)_\(sanitized)"   // Dec 30: stable in an empty workout
        let definition = ExerciseDefinition(
            id: newId,
            name: libraryExercise.name,
            type: .isolation,
            sets: 3,
            repRange: .tenToTwelve,
            startWeightKg: resolvedStartWeight,
            progressionNote: Tr.t("Added for today"),
            isJointSensitive: poolMatch?.jointSensitive ?? false,
            specialProgressionRule: nil,
            alternativeExercise: nil,
            muscleGroup: muscleGroup,
            gifURL: nil,
            alternativeGifURL: nil
        )

        effectiveExercises.append(definition)
        let addedRepCount = suggestedReps(for: definition)
        let sets = (1...definition.sets).map { (i: Int) -> SetState in
            var st = SetState(setNumber: i, weightKg: resolvedStartWeight, reps: addedRepCount)
            if definition.isUnilateral { st.repsRight = addedRepCount }
            return st
        }
        exerciseStates[newId] = ExerciseState(
            id: newId,
            definition: definition,
            sets: sets,
            isExpanded: true,
            cableAttachment: CableAttachment.infer(from: definition.name),
            cablePosition: CablePosition.infer(from: definition.name)
        )

        // History for the new move (whole profile, by id or similar name), so it never says
        // "first time" for something done before.
        refreshHistory(for: newId, context: context)

        // Jump straight to the new exercise so its sets are ready to log.
        focusedExerciseId = newId
        focusIsExplicit = true

        // Persist to the day's program so the exercise survives across
        // sessions and app restarts — session restore rebuilds today's list from
        // the program, so a today-only exercise would be lost (with its logged
        // sets) if the app were killed mid-workout.
        if let context = persistContext {
            let code = selectedDay.code
            let custom = CustomSessionStore.fetch(code: code, context: context)
                ?? CustomSessionStore.createSeeded(code: code, context: context)
            let nextOrder = (custom.exercises.map(\.orderIndex).max() ?? -1) + 1
            guard !CustomSessionStore.containsExercise(named: libraryExercise.name, in: custom) else {
                Haptics.success(); persistSession(); pushWatchSnapshot(); return newId
            }
            let cse = CustomSessionExercise(
                exerciseId: newId,
                exerciseName: libraryExercise.name,
                orderIndex: nextOrder,
                sets: 3,
                repMin: definition.repRange.min,
                repMax: definition.repRange.max,
                startWeightKg: resolvedStartWeight,
                restSeconds: 90,
                isJointSensitive: poolMatch?.jointSensitive ?? false,
                notes: "",
                muscleGroup: muscleGroup,
                sourceRaw: CustomSessionExercise.Source.library.rawValue
            )
            context.insert(cse)
            cse.session = custom
            try? context.save()
        }

        Haptics.success()
        persistSession()
        pushWatchSnapshot()   // the watch must see the new exercise immediately
        return newId
    }

    // MARK: - Tidy: skipped-exercise suggestions & remove-from-today
    //
    // Live-screen API. `suggestedRemovals` is read-only; `removeFromToday` only removes an
    // exercise with NO logged sets from today's list (never touches logged SetLogs or the saved
    // program) and remembers it for the rest of today so a relaunch/restore doesn't bring it back.

    struct SuggestedRemoval: Identifiable {
        let exerciseId: String
        let name: String
        let skippedSessions: Int
        let ofSessions: Int
        let reason: String
        var id: String { exerciseId }
    }

    private static func removedTodayKey(_ code: String) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        return "removed_today_\(code)_\(f.string(from: Date()))"
    }
    private var removedTodayIds: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.removedTodayKey(selectedDay.code)) ?? [])
    }

    /// Pure: how many of the recent same-day sessions skipped the exercise.
    /// `performedSets` is one set of normalized exercise keys per session, newest first.
    nonisolated static func skipStreak(key: String, performedSets: [Set<String>], window: Int = 4) -> (skipped: Int, of: Int) {
        let recent = performedSets.prefix(window)
        return (recent.filter { !$0.contains(key) }.count, recent.count)
    }

    /// Exercises in today's list that have not been started and that the user skipped in at least
    /// 3 of the last 4 completed sessions of this day (needs 3+ past sessions). Suggestion only.
    func suggestedRemovals(context: ModelContext) -> [SuggestedRemoval] {
        let code = selectedDay.code
        let pid = ActiveProfile.id
        var d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true && $0.sessionType == code },
            sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 6
        let past = ((try? context.fetch(d)) ?? []).filter { $0.sourceRaw == "app" }
        let performed: [Set<String>] = past.map { s in
            Set(s.exercises.filter { $0.sets.contains { $0.isCompleted } }
                .map { CustomSessionStore.canonicalExerciseKey($0.exerciseName) })
        }
        guard performed.count >= 3 else { return [] }
        var out: [SuggestedRemoval] = []
        for ex in effectiveExercises {
            guard let st = exerciseStates[ex.id], st.completedSetsCount == 0 else { continue }
            let r = Self.skipStreak(key: CustomSessionStore.canonicalExerciseKey(ex.name), performedSets: performed)
            guard r.of >= 3, r.skipped >= 3 else { continue }
            out.append(SuggestedRemoval(
                exerciseId: ex.id, name: ex.name, skippedSessions: r.skipped, ofSessions: r.of,
                reason: Tr.f("You left this out in %lld of your last %lld sessions of this day.", r.skipped, r.of)))
        }
        return out
    }

    /// Removes a not-yet-started exercise from today's session only. Returns false if it has logged sets.
    @discardableResult
    func removeFromToday(exerciseId: String, context: ModelContext? = nil) -> Bool {
        guard let st = exerciseStates[exerciseId], st.completedSetsCount == 0 else { return false }
        effectiveExercises.removeAll { $0.id == exerciseId }
        exerciseStates[exerciseId] = nil
        if focusedExerciseId == exerciseId { focusedExerciseId = nil; focusIsExplicit = false }
        var ids = removedTodayIds
        ids.insert(exerciseId)
        UserDefaults.standard.set(Array(ids), forKey: Self.removedTodayKey(selectedDay.code))
        if isSessionActive {
            pushProgressToAppState()
            persistSession()
        }
        Haptics.light()
        return true
    }

    /// Removes a not-yet-started exercise from today's list AND from the day's saved program so a
    /// restart / session restore doesn't bring it back. Refuses (false) if any set is completed;
    /// logged ExerciseLog/SetLog history is never touched.
    @discardableResult
    func removeExerciseForToday(_ id: String, context: ModelContext?) -> Bool {
        guard removeFromToday(exerciseId: id, context: context) else { return false }
        if let context, let custom = CustomSessionStore.fetch(code: selectedDay.code, context: context) {
            for row in custom.exercises where row.exerciseId == id { context.delete(row) }
            for (i, r) in custom.sortedExercises.filter({ !$0.isDeleted }).enumerated() { r.orderIndex = i }
            custom.lastEditedAt = .now
            try? context.save()
        }
        if focusedExerciseId == nil || exerciseStates[focusedExerciseId ?? ""] == nil {
            focusedExerciseId = activeExerciseForDisplay()?.exerciseId
        }
        pushWatchSnapshot()
        return true
    }

    // MARK: - Swap Exercise (today only)

    /// Session-scoped substitution — equipment taken, a joint flaring up
    /// today, or just wanting variety. Deliberately doesn't touch the
    /// persisted CustomSessionExercise: the plan reverts to normal next
    /// time this day comes around, since a same-day swap is a today
    /// decision, not a program edit (if the user wants a permanent change
    /// they already have program editing for that). Uses the pool's own
    /// starting weight for the new exercise rather than carrying over the
    /// old exercise's suggested weight, which wouldn't be meaningful across
    /// a different lift.
    func swapExerciseForToday(exerciseId: String, to newName: String) {
        guard let idx = effectiveExercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        let old = effectiveExercises[idx]
        guard newName != old.name else { return }

        let poolMatch = ExercisePool.all.first { $0.name == newName }
        let newStartWeight = poolMatch?.startWeightKg ?? old.startWeightKg
        let newAlternatives = old.alternatives.filter { $0 != newName } + [old.name]

        let updated = ExerciseDefinition(
            id: old.id,
            name: newName,
            type: old.type,
            sets: old.sets,
            repRange: old.repRange,
            startWeightKg: newStartWeight,
            progressionNote: old.progressionNote,
            isJointSensitive: poolMatch?.jointSensitive ?? old.isJointSensitive,
            specialProgressionRule: Tr.f("Swapped in for today · %@ resumes next session", old.name),
            alternativeExercise: old.alternativeExercise,
            muscleGroup: poolMatch?.muscleGroup ?? old.muscleGroup,
            gifURL: nil,
            alternativeGifURL: nil,
            supersetGroup: old.supersetGroup,
            alternatives: newAlternatives
        )
        effectiveExercises[idx] = updated

        let swappedRepCount = suggestedReps(for: updated)
        let sets = (1...max(1, updated.sets)).map { (i: Int) -> SetState in   // QA Dec 31: 0 sets crashed the range
            var st = SetState(setNumber: i, weightKg: newStartWeight, reps: swappedRepCount)
            if updated.isUnilateral { st.repsRight = swappedRepCount }
            return st
        }
        exerciseStates[exerciseId] = ExerciseState(
            id: exerciseId,
            definition: updated,
            sets: sets,
            cableAttachment: CableAttachment.infer(from: updated.name),
            cablePosition: CablePosition.infer(from: updated.name)
        )
        previousSessionData[exerciseId] = nil
        coachHistoryCache[exerciseId] = nil
        refreshHistory(for: exerciseId, context: nil)
    }

    /// Looks up an exercise's history (whole profile, id or normalized name) and, if no set is
    /// done yet, refills the sets from it. Used when an exercise is ADDED or SWAPPED mid-session:
    /// the day's history lookup ran once at the start and never saw it.
    func refreshHistory(for exerciseId: String, context: ModelContext?) {
        guard let ctx = context ?? coachContext,
              let def = effectiveExercises.first(where: { $0.id == exerciseId }) else { return }
        coachHistoryCache[exerciseId] = nil
        fillFromRecentSessions(exerciseNames: [def.name], pid: ActiveProfile.id, context: ctx)
        guard var state = exerciseStates[exerciseId], !state.sets.contains(where: { $0.isCompleted }) else { return }
        let list = suggestions(for: def)
        guard !list.isEmpty else { return }
        for i in state.sets.indices {
            let s = list[min(i, list.count - 1)]
            state.sets[i].weightKg = s.weight
            state.sets[i].reps = s.reps
            if def.isUnilateral { state.sets[i].repsRight = s.reps }
        }
        state.suggestionReason = list[0].reason
        state.suggestionLastWeight = list[0].lastWeight
        exerciseStates[exerciseId] = state
    }

    // MARK: - Suggested Weight

    /// Single source of truth for "what did the user do last time for this
    /// exercise" — ID match first, then exact name, then normalized name.
    /// Every call site (suggested weight/reps, the PREVIOUS column shown
    /// while training, progressive-overload badges) MUST go through this —
    /// previously ExerciseCardView's display path only checked `previousSessionData[exercise.id]`
    /// directly and skipped the name-based fallbacks, so any exercise whose
    /// ID didn't exactly match last session's log (added via "Add exercise"
    /// mid-session, swapped for an alternative, or re-synced from a rebuilt
    /// program) silently showed no previous data at all — the user got new
    /// blank sets every time even though the ViewModel actually had the
    /// history, just under a different key.
    /// "Previous" for progressive overload = what you did on your top working
    /// weight, like Strong/Hevy show — NOT an average across every set. Warm-ups
    /// (persisted without a flag) and drop sets used to drag the average weight
    /// and reps down, so the suggestion started lower than last time.
    /// Assisted lifts: the "top" set is the one with the LEAST help (lowest number), not the highest.
    static func topWorkingSet(of sets: [SetLog], assisted: Bool = false) -> (weight: Double, reps: Int) {
        let top = (assisted ? sets.map(\.weightKg).min() : sets.map(\.weightKg).max()) ?? 0
        let atTop = sets.filter { abs($0.weightKg - top) <= 0.001 || (!assisted && $0.weightKg > top) }
        let reps = atTop.isEmpty ? 0 : Int((Double(atTop.map(\.reps).reduce(0, +)) / Double(atTop.count)).rounded())
        return (top, reps)   // one-sided sets: reps = LEFT side; the right side is read separately
    }

    /// Last session's working sets in set order. Drop sets are not persisted
    /// with a flag, so only the leading warm-up is removed: a first set under
    /// 60% of the heaviest set's weight, and only when there are >= 3 sets.
    static func workingSetLogs(from completedSets: [SetLog], assisted: Bool = false) -> [SetLog] {
        var ordered = completedSets.sorted { $0.setNumber < $1.setNumber }
        if assisted { return ordered }   // assisted: a bigger number is an easier set, not a heavier warm-up
        let heaviest = ordered.map(\.weightKg).max() ?? 0
        while ordered.count >= 3, let first = ordered.first, first.weightKg < heaviest * 0.6 {
            ordered.removeFirst()
        }
        return ordered
    }

    /// Single builder for PreviousExerciseData, shared by loadPreviousSession and
    /// fillFromRecentSessions (they used to duplicate this).
    static func makePreviousData(
        exerciseLog: ExerciseLog,
        completedSets allCompleted: [SetLog],
        sessionDate: Date,
        definition: ExerciseDefinition?,
        withProgression: Bool
    ) -> PreviousExerciseData {
        // Warm-ups never drive "last time", volume or progression.
        let flaggedWarmUps = allCompleted.contains { $0.isWarmUp }
        let completedSets = flaggedWarmUps ? allCompleted.filter { !$0.isWarmUp } : allCompleted
        let assistedLift = AssistedExerciseDetector.isAssisted(name: exerciseLog.exerciseName)
        let (topWeight, topReps) = Self.topWorkingSet(of: completedSets, assisted: assistedLift)
        // Right-side reps of the top set (one-sided exercises).
        let atTop = completedSets.filter { abs($0.weightKg - topWeight) <= 0.001 && $0.repsRight > 0 }
        let topRight = atTop.isEmpty ? 0
            : Int((Double(atTop.map(\.repsRight).reduce(0, +)) / Double(atTop.count)).rounded())
        // Same maths as every other screen: per-hand x2, both sides, bodyweight share, warm-ups out.
        let totalVolume = completedSets.reduce(0.0) { $0 + $1.volumeKg }
        // Progression follows the WEAKER side.
        let progressionPoints: [(Double, Int)] = completedSets.map {
            ($0.weightKg, UnilateralFlow.progressionReps(left: $0.reps, right: $0.repsRight))
        }
        var nextWeight = topWeight
        var allHit = false
        if withProgression, let def = definition {
            // Shared with the coaching "Next time" line (CoachFeedbackBridge.swift).
            // Uses the exercise's real jump (dumbbells 1 kg, lower body 5 kg ...), the same one
            // today's suggestion uses, so "Next time" and the next session can never disagree.
            let r = Self.nextTimeProgression(
                sets: progressionPoints, plannedSets: def.sets,
                repMax: def.repRange.max, increment: def.stepKg,
                isAssisted: assistedLift)
            nextWeight = r.nextWeight
            allHit = r.allHit
        }

        let workingLogs = Self.workingSetLogs(from: completedSets, assisted: assistedLift)
        let startOfSession = Calendar.current.startOfDay(for: sessionDate)
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let days = Calendar.current.dateComponents([.day], from: startOfSession, to: startOfToday).day ?? 0

        func weakerSideReps(_ s: SetLog) -> Int { UnilateralFlow.progressionReps(left: s.reps, right: s.repsRight) }
        var data = PreviousExerciseData(
            weightKg: nextWeight,
            rawWeightKg: topWeight,
            reps: topReps,
            repsRight: topRight,
            volume: totalVolume,
            allSetsHitTarget: allHit,
            incrementKg: allHit ? (nextWeight - topWeight) : 0,
            sessionDate: sessionDate,
            note: exerciseLog.note,
            cableAttachment: exerciseLog.cableAttachment.flatMap { CableAttachment(rawValue: $0) },
            cablePosition: exerciseLog.cablePosition.flatMap { CablePosition(rawValue: $0) },
            sets: completedSets.sorted { $0.setNumber < $1.setNumber }
                .map { .init(weightKg: $0.weightKg, reps: weakerSideReps($0)) }
        )
        data.workingSets = workingLogs.map { CoachFeedbackEngine.SetPoint(weightKg: $0.weightKg, reps: weakerSideReps($0)) }
        data.daysSince = max(0, days)
        data.easyFlag = workingLogs.contains { $0.rpe >= 1 && $0.rpe <= 7 }
        return data
    }

    func previousData(for exercise: ExerciseDefinition) -> PreviousExerciseData? {
        if let prev = previousSessionData[exercise.id] { return prev }
        if let prev = previousSessionDataByName[exercise.name.lowercased()] { return prev }
        if let prev = previousSessionDataByName[Self.normalizeExerciseName(exercise.name)] { return prev }
        return nil
    }

    /// First set's suggested weight (thin wrapper over `suggestions(for:)`).
    func suggestedWeight(for exercise: ExerciseDefinition) -> Double {
        suggestions(for: exercise).first?.weight ?? exercise.startWeightKg
    }

    // MARK: Per-set suggestion

    /// Formats a kg value in the user's unit for reason strings ("22.5 kg" / "50 lbs").
    private func suggestionWeightText(_ kg: Double) -> String {
        let useLbs = appStateRef?.profile.prefersLbs ?? false
        let v = useLbs ? kg * WeightUnit.lbPerKg : kg
        let number = abs(v - v.rounded()) < 0.05
            ? String(format: "%.0f", v)
            : num1(v)
        return "\(number) \(WeightUnit.label(useLbs))"
    }

    /// Readiness factor for today's weights. Flare / deload cuts are kept as
    /// RecoveryAdjuster computes them; ordinary readiness changes (low
    /// recovery, short sleep, cycle phase, ...) can only lower the weight, by
    /// at most 5%. The "primed" +2% nudge is intentionally dropped.
    private func readinessMultiplier() -> Double {
        let ctx = recoveryContext
        let raw = RecoveryAdjuster.compute(baseWeight: 100, context: ctx, isAssisted: false).multiplier
        var isFlareOrDeload = ctx.isFlareDay || ctx.isDeloadWeek
        // Dec 30: a predicted flare only allows the big cut when today's verdict calls it a flare
        // (a body signal, not weather or air alone), same rule as Hazırlıq.
        if let level = ctx.flareLevel, level == .high || level == .elevated, appStateRef?.todayState.flare ?? true {
            isFlareOrDeload = true
        }
        let lowered = min(raw, 1.0)
        return isFlareOrDeload ? lowered : max(0.95, lowered)
    }

    /// Applies the readiness factor (assisted exercises go the other way: more
    /// assistance) and snaps to the exercise's step. Never moves a weight in
    /// the "wrong" direction through rounding.
    private func applyReadiness(_ w: Double, multiplier m: Double, assisted: Bool, step: Double) -> Double {
        guard w > 0, m < 0.999 else { return w }
        if assisted {
            return max(w, (w * (2 - m)).rounded(toNearest: step))
        }
        // A low-readiness cut is never more than ONE plate step below the target: 9 kg must not
        // become 8 kg or 7 kg just because the maths rounded down.
        return min(w, max(w - step, (w * m).rounded(toNearest: step)))
    }

    /// One suggestion per planned set. Deterministic for a given history +
    /// recovery context (buildExerciseStates re-runs from loadRecoveryContext).
    func suggestions(for exercise: ExerciseDefinition) -> [ExerciseSuggestion] {
        let count = max(1, exercise.sets)
        let step = exercise.stepKg
        let repMin = exercise.repRange.min
        let repMax = exercise.repRange.max
        let isTimed = exercise.measurement == .timed
        let assisted = AssistedExerciseDetector.isAssisted(name: exercise.name)
        let readiness = readinessMultiplier()
        let prefersLbs = appStateRef?.profile.prefersLbs ?? false

        guard let prev = previousData(for: exercise) else {
            if let sim = similarHistory[exercise.id] {
                let w = applyReadiness(sim.startKg, multiplier: readiness, assisted: assisted, step: step)
                let reason = Tr.f("New move. Based on %@: %@. Start here, adjust after set 1.", sim.name, suggestionWeightText(sim.kg))
                let simFirst = ExerciseSuggestion(weight: w, reps: Self.defaultReps, reason: reason, lastWeight: nil)
                return Array(repeating: simFirst, count: count)
            }
            let w = applyReadiness(exercise.startWeightKg, multiplier: readiness, assisted: assisted, step: step)
            let reason = exercise.startWeightKg > 0
                ? Tr.t("First time: start light, then adjust after set 1")
                : ""
            let first = ExerciseSuggestion(weight: w, reps: Self.defaultReps, reason: reason, lastWeight: nil)
            return Array(repeating: first, count: count)
        }

        var points = prev.workingSets
        let usedFallbackPoint = points.isEmpty
        if usedFallbackPoint {
            let w = prev.rawWeightKg > 0 ? prev.rawWeightKg : prev.weightKg
            points = [CoachFeedbackEngine.SetPoint(weightKg: w, reps: prev.reps)]
        }

        var atTopOfRange = points.count >= exercise.sets && points.allSatisfy { $0.reps >= repMax }
        if usedFallbackPoint && prev.allSetsHitTarget { atTopOfRange = true }
        let allTop = atTopOfRange || prev.easyFlag

        var result: [ExerciseSuggestion] = []
        for i in 0..<count {
            let base = points[min(i, points.count - 1)]
            let hasLoad = base.weightKg > 0
            var weight = base.weightKg
            var reps = base.reps
            var reason: String

            let sameText = hasLoad
                ? suggestionWeightText(base.weightKg)
                : (isTimed ? "\(base.reps) s" : "\(base.reps) \(Tr.t("reps"))")

            if prev.daysSince > 21 {
                if hasLoad {
                    let factor = assisted ? 1.1 : 0.9
                    weight = (base.weightKg * factor).rounded(toNearest: step)
                    reason = Tr.f("%lld days off: about 10%% lighter", prev.daysSince)
                } else {
                    reason = Tr.f("Same as last session: %@", sameText)
                }
            } else if allTop {
                let useEasyReason = prev.easyFlag && !atTopOfRange
                if hasLoad {
                    weight = assisted ? max(0, base.weightKg - step) : base.weightKg + step
                    reps = repMin
                    let stepText = suggestionWeightText(step)
                    reason = useEasyReason
                        ? Tr.f("Marked easy last time: +%@", stepText)
                        : Tr.f("All sets hit the top of the range: +%@", stepText)
                } else {
                    reps = isTimed ? base.reps + 5 : base.reps + 1
                    let incText = isTimed ? "5 s" : "1"
                    reason = useEasyReason
                        ? Tr.f("Marked easy last time: +%@", incText)
                        : Tr.f("All sets hit the top of the range: +%@", incText)
                }
            } else {
                if isTimed {
                    reps = base.reps
                } else if base.reps <= 0 {
                    reps = repMin
                } else if base.reps < repMax {
                    reps = min(base.reps + 1, repMax)
                }
                reason = Tr.f("Same as last session: %@", sameText)
            }

            let beforeReadiness = weight
            weight = applyReadiness(weight, multiplier: readiness, assisted: assisted, step: step)
            if hasLoad, abs(weight - beforeReadiness) > 0.001 {
                reason += " · " + Tr.f("Readiness is low: %@", suggestionWeightText(weight - beforeReadiness))
            }
            // Target reps never start above the range's top (20 reps for a 10-12 target).
            if hasLoad, !isTimed { reps = min(reps, repMax) }
            // Pound users: a CHANGED weight lands on a real jump (5 lb; 2.5 lb for light dumbbells),
            // not on 2.5 kg = 5.5 lb. Unchanged weights stay exactly as last time.
            if prefersLbs, hasLoad, abs(weight - base.weightKg) > 0.001 {
                weight = WeightUnit.snappedKg(weight, useLbs: true, kgStep: step, lightDumbbell: exercise.isDualWeighted)
            }

            var lastWeight: Double? = nil
            if hasLoad && abs(weight - base.weightKg) > 0.001 {
                lastWeight = base.weightKg
            }
            result.append(ExerciseSuggestion(weight: weight, reps: reps, reason: reason, lastWeight: lastWeight))
        }
        return result
    }

    /// Previous session reps for this exercise — mirrors `suggestedWeight`
    /// lookup priority (ID → exact name → normalized name → template default).
    /// Without this, reps always reset to repRange.max and the user's actual
    /// rep count from last session is lost.
    /// Default reps when there's no previous-session data to carry forward
    /// at all — 12 across every exercise type, a fixed policy rather than
    /// each exercise's own repRange.max (which varied 10/12/15/20 and made
    /// "why does this one start at 10 and that one at 15" feel arbitrary).
    /// Previous-session data always wins over this when it exists — this
    /// is only the true first-time-ever floor.
    static let defaultReps = 12

    func suggestedReps(for exercise: ExerciseDefinition) -> Int {
        suggestions(for: exercise).first?.reps ?? Self.defaultReps
    }

    /// Whether to show the weight input for this exercise. Normally just
    /// `exercise.measurement.showsWeightField`, which infers off the
    /// exercise's static template `startWeightKg` (0 for anything
    /// pool-tagged as bodyweight, like most pull-up/dip variants) — but a
    /// user who adds real weight to a nominally-bodyweight movement
    /// (weighted pull-ups, a weighted vest) has real logged weight in
    /// their history that the static template default can't see. Reported
    /// symptom this fixes: "previous data exists but no offered kg" — the
    /// weight field was hidden by the template default even though real
    /// weighted history existed for that exact exercise. Only ever ADDS
    /// the field when real history says to; never hides one the static
    /// inference would otherwise show.
    func showsWeightField(for exercise: ExerciseDefinition) -> Bool {
        exercise.measurement.showsWeightField || (previousData(for: exercise)?.weightKg ?? 0) > 0
    }

    // MARK: - Recovery Context

    func loadRecoveryContext(context: ModelContext, appState: AppState) async {
            let manager = HealthKitManager.shared

            async let sleep = HealthMetricsProvider.shared.fetchSleepRobust()
            async let hr = manager.fetchRestingHR()
            async let hrv = manager.fetchHRV()

            let (sleepVal, hrVal, hrvVal) = await (sleep, hr, hrv)

            // 28-day session window — fetched early so it's available both
            // for the flare assessment's training-load signal below AND the
            // chronic-TRIMP calculation further down (previously fetched
            // only after the flare assessment ran, so that signal always
            // saw an empty session list).
            let calendarEarly = Calendar.current
            let pidEarly = ActiveProfile.id
            let chronicWindowStartEarly = calendarEarly.date(byAdding: .day, value: -28, to: Date()) ?? Date()
            let sessionDescriptorEarly = FetchDescriptor<TrainingSession>(
                predicate: #Predicate<TrainingSession> { $0.profileId == pidEarly && $0.date >= chronicWindowStartEarly },
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            let recentSessions = (try? context.fetch(sessionDescriptorEarly)) ?? []

            // Flare assessment only for profiles with an inflammatory condition
            var flareLevel: FlareRiskLevel? = nil
            var flareForecastWorsening = false
            let biometrics = BiometricStore.shared
            if appState.flareEngineEnabled {
                await biometrics.loadHistory(daysBack: 30)

                let flarePid = ActiveProfile.id
                // Four months of history is far more than the flare engine reads; the full table is not needed.
                let flareWindow = Calendar.current.date(byAdding: .day, value: -120, to: .now) ?? .distantPast
                let healthDescriptor = FetchDescriptor<HealthLog>(
                    predicate: #Predicate<HealthLog> { $0.profileId == flarePid && $0.date >= flareWindow },
                    sortBy: [SortDescriptor(\.date, order: .reverse)]
                )
                let healthLogs = (try? context.fetch(healthDescriptor)) ?? []
                let medications = (try? context.fetch(FetchDescriptor<Medication>(
                    predicate: #Predicate<Medication> { $0.profileId == flarePid }
                ))) ?? []
                let doseLogs = (try? context.fetch(FetchDescriptor<MedicationDoseLog>(
                    predicate: #Predicate<MedicationDoseLog> { $0.profileId == flarePid }
                ))) ?? []
                let assessment = FlareDetectionEngine.shared.assess(
                    biometrics: biometrics,
                    healthLogs: healthLogs,
                    recentSessions: recentSessions,
                    medications: medications,
                    medicationDoseLogs: doseLogs
                )
                flareLevel = assessment.level
                flareForecastWorsening = FlareForecastEngine.forecast(biometrics: biometrics, todayAssessment: assessment)?.trajectory == .worsening
            } else {
                await biometrics.loadHistory(daysBack: 30)
            }

            // HRV auto-periodization — 7-day trend analysis (Plews et al. 2024,
            // Kiviniemi 2025). Runs concurrently with the readiness computation.
            async let hrvPeriodization = HRVAutoPeriodizerEngine.compute()

            // Cycle-aware phase detection — only runs for female users,
            // returns .unknown (ignored by adjuster) otherwise.
            async let cycleOverview = CycleAwareEngine.compute(sexRaw: appState.profile.sexRaw)

            // Baseline-relative readiness where enough history exists (same
            // engine as the dashboard); falls back to the absolute-threshold
            // score so day-one users still get an adjustment signal.
            let recovery = ReadinessEngine.compute(store: biometrics, context: context)?.score
                ?? manager.computeRecoveryScore(sleepHours: sleepVal, hrvMs: hrvVal, restingHR: hrVal)

            let hrvMod = await hrvPeriodization
            let cycleResult = await cycleOverview
            let cyclePhase: CycleAwareEngine.CyclePhase? = cycleResult.isAvailable ? cycleResult.currentPhase : nil

            let calendar = Calendar.current
            let sessions = recentSessions
            let yesterdayTrimp = sessions.first {
                guard let yesterday = calendar.date(
                    byAdding: .day, value: -1, to: Date()
                ) else { return false }
                return calendar.isDate($0.date, inSameDayAs: yesterday)
            }?.sessionTrimpScore

            // Chronic daily-average TRIMP over a trailing 28 days — the
            // standard chronic window in the acute:chronic workload ratio
            // model (Gabbett et al.), used so "heavy session yesterday"
            // means heavy relative to THIS person's own recent training,
            // not an arbitrary fixed TRIMP number that means something
            // different for a beginner vs. an advanced lifter.
            // Needs ≥ 3 HR-measured sessions in the window — with fewer, the
            // "chronic average" is just yesterday's own TRIMP over 28, which
            // would flag ANY first sessions as a spike (ACWR > 2) and trim loads.
            let trimpSessions = sessions.filter { ($0.sessionTrimpScore ?? 0) > 0 }
            let chronicAvgTrimp: Double? = trimpSessions.count >= 3
                ? trimpSessions.reduce(0.0) { $0 + ($1.sessionTrimpScore ?? 0) } / 28.0
                : nil

        self.recoveryContext = RecoveryContext(
                    recoveryScore: recovery,
                    sleepHours: sleepVal,
                    flareLevel: flareLevel,
                    flareForecastWorsening: flareForecastWorsening,
                    isFlareDay: appState.flareEngineEnabled && appState.isFlareDay,
                    yesterdayTrimp: yesterdayTrimp,
                    chronicAvgDailyTrimp: chronicAvgTrimp,
                    restingHR: hrVal.map { Int($0) },
                    isDeloadWeek: DeloadEngine.isDeloadActive,
                    hrvPeriodization: hrvMod,
                    cyclePhase: cyclePhase
                )
            self.hrvPeriodization = hrvMod
            let sampleAdjustment = RecoveryAdjuster.compute(
                baseWeight: 20.0,
                context: recoveryContext
            )
            self.currentAdjustment = sampleAdjustment.isAdjusted ? sampleAdjustment : nil

            // Pre-workout glucose check for diabetic users with a CGM.
            // Reads the most recent glucose sample (last 30 min) and warns
            // if outside the safe exercise range.
            if let profile = ProfileStore.current(context: context) {
                let conditions = Set(profile.chronicConditionsRaw)
                if conditions.contains("diabetes_t1") || conditions.contains("diabetes_t2") {
                    let recentSamples = await GlucoseEngine.fetchGlucoseSamples(
                        from: Date().addingTimeInterval(-30 * 60)
                    )
                    if let latest = recentSamples.last {
                        if latest.value < 100 {
                            self.preWorkoutGlucoseAlert = PreWorkoutGlucoseAlert(
                                glucose: latest.value,
                                level: .low,
                                message: Tr.f("Glucose %lld mg/dL — have a snack before training (ADA: <100 mg/dL requires carbs before exercise)", Int(latest.value))
                            )
                        } else if latest.value > 250 {
                            self.preWorkoutGlucoseAlert = PreWorkoutGlucoseAlert(
                                glucose: latest.value,
                                level: .high,
                                message: Tr.f("Glucose %lld mg/dL — check for ketones before intense exercise (ADA: >250 mg/dL with ketones is a contraindication)", Int(latest.value))
                            )
                        } else {
                            self.preWorkoutGlucoseAlert = PreWorkoutGlucoseAlert(
                                glucose: latest.value,
                                level: .optimal,
                                message: Tr.f("Glucose %lld mg/dL — good to train", Int(latest.value))
                            )
                        }
                    }
                }
            }

            buildExerciseStates(context: context)
        }
    // MARK: - Previous Session

    func loadPreviousSession(context: ModelContext) {
        coachContext = context
        let code = selectedDay.code
        let pid = ActiveProfile.id

        // QA Dec 31: every data refresh (each tab switch) re-ran this whole history lookup on the main
        // thread. During a workout, skip it when nothing it reads has changed (same profile, day and
        // moves, same number of saved workouts).
        let loadKey = historyLoadKey(code: code, pid: pid, context: context)
        if isSessionActive, loadKey == lastHistoryLoadKey { return }
        lastHistoryLoadKey = loadKey

        var descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.sessionType == code && $0.isCompleted == true && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1   // QA Dec 31: only the newest one is used

        let sameDaySessions = (try? context.fetch(descriptor)) ?? []

        previousSessionData = [:]
        previousSessionDataByName = [:]
        previousSessionVolume = 0

        // No earlier session of this day type must NOT stop the lookup:
        // the all-history fallback below still finds each exercise's last weights.
        for exerciseLog in (sameDaySessions.first?.exercises ?? []) {
            guard let lastSession = sameDaySessions.first else { break }
            let completedSets = exerciseLog.sets.filter { $0.isCompleted }
            guard !completedSets.isEmpty else { continue }

            // Try matching by ID first, then by exact name, then by
            // normalized name — covers cases where the program was rebuilt
            // and IDs changed, or the exercise name has minor variations
            // (e.g. "Dumbbell Bench Press" vs "DB Bench Press", or
            // "Lat Pulldown (Wide)" vs "Lat Pulldown - Wide").
            let definition = effectiveExercises.first { $0.id == exerciseLog.exerciseId }
                ?? effectiveExercises.first { $0.name.lowercased() == exerciseLog.exerciseName.lowercased() }
                ?? effectiveExercises.first { Self.normalizeExerciseName($0.name) == Self.normalizeExerciseName(exerciseLog.exerciseName) }

            let data = Self.makePreviousData(
                exerciseLog: exerciseLog,
                completedSets: completedSets,
                sessionDate: lastSession.date,
                definition: definition,
                withProgression: true
            )
            previousSessionData[exerciseLog.exerciseId] = data
            // Also index by name (lowercased) for cross-ID-format lookups
            previousSessionDataByName[exerciseLog.exerciseName.lowercased()] = data
            previousSessionDataByName[Self.normalizeExerciseName(exerciseLog.exerciseName)] = data
            previousSessionVolume += data.volume
        }

        // For any current exercises that have no match by ID or name from the
        // same-day-type session, search across ALL recent completed sessions.
        // This catches exercises that moved between training days, or programs
        // that were rebuilt with different day codes.
        let unmatchedNames = effectiveExercises
            .filter {
                previousSessionData[$0.id] == nil
                && previousSessionDataByName[$0.name.lowercased()] == nil
                && previousSessionDataByName[Self.normalizeExerciseName($0.name)] == nil
            }
            .map { $0.name }
        // QA Dec 31: ONE capped fetch shared by the three fallbacks below (was three big fetches).
        let recent = effectiveExercises.isEmpty ? [] : recentCompletedSessions(pid: pid, context: context)
        if !unmatchedNames.isEmpty {
            fillFromRecentSessions(
                exerciseNames: unmatchedNames,
                pid: pid,
                context: context,
                sessions: recent
            )
        }

        reconcileWithRecentBest(pid: pid, context: context, sessions: recent)
        fillSimilarHistory(pid: pid, context: context, sessions: recent)
        buildExerciseStates()

        // Build dynamic exercise order from the user's actual completion
        // pattern across their last 5 sessions of this same day type.
        loadRecentCompletionOrder(code: code, pid: pid, context: context)
    }

    /// QA Dec 31: what loadPreviousSession depends on; equal key = same result, so it can be skipped.
    @ObservationIgnored private var lastHistoryLoadKey: String? = nil

    private func historyLoadKey(code: String, pid: UUID?, context: ModelContext) -> String {
        let moves = effectiveExercises.map { "\($0.id)=\($0.name)" }.joined(separator: ",")
        guard let pid else { return "none|\(code)|\(moves)" }
        let countDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.isCompleted == true && $0.profileId == pid }
        )
        let count = (try? context.fetchCount(countDescriptor)) ?? -1
        return "\(pid.uuidString)|\(code)|\(count)|\(moves)"
    }

    /// QA Dec 31: newest completed workouts of this profile (capped at 400, same as before).
    private func recentCompletedSessions(pid: UUID?, context: ModelContext) -> [TrainingSession] {
        guard let pid else { return [] }
        var descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.isCompleted == true && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 400
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Builds `recentCompletionOrder` from the last ≤5 completed sessions of
    /// the same day type. For each exercise, records its average position
    /// across those sessions. The user's habitual execution order naturally
    /// rises to the top — if they always do Bench Press first and Incline
    /// second, the app mirrors that.
    ///
    /// Research basis: Simão et al. (2012) showed that exercise order affects
    /// volume and RPE; athletes intuitively front-load movements they prioritize.
    /// Reflecting their actual pattern reduces friction and respects preference.
    private func loadRecentCompletionOrder(code: String, pid: UUID?, context: ModelContext) {
        guard let pid else { return }
        var descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.sessionType == code && $0.isCompleted == true && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1   // QA Dec 31: only the newest one is used (prefix(1) below)
        guard let sessions = try? context.fetch(descriptor) else { return }

        // Use ONLY the most recent session: averaging several sessions with different orders
        // produced a shuffled list that matched none of them. "Same order as last time" is
        // predictable and is what the user actually did.
        let recent = Array(sessions.prefix(1))
        guard !recent.isEmpty else { return }
        // "Tidy my days" re-ordered this day's program after the last session: honour that order
        // until the next completed session (which then mirrors it) takes over again.
        if let stamp = TidyDaysStore.appliedStamp(code: code), let last = recent.first?.date, stamp > last {
            recentCompletionOrder = [:]
            return
        }

        // Accumulate position data: name → [positions across sessions]
        var positionAccum: [String: [Double]] = [:]

        for session in recent {
            // Sort by orderIndex — which now reflects the actual completion
            // order (exercises are saved sorted by firstCompletedAt timestamp
            // in completeSession).
            let sorted = session.exercises.sorted { $0.orderIndex < $1.orderIndex }
            for (index, exerciseLog) in sorted.enumerated() {
                let key = exerciseLog.exerciseName.lowercased()
                positionAccum[key, default: []].append(Double(index))
            }
        }

        // Average the positions
        var order: [String: Double] = [:]
        for (name, positions) in positionAccum {
            order[name] = positions.reduce(0, +) / Double(positions.count)
        }
        recentCompletionOrder = order
    }

    /// Searches the last 30 days of completed sessions for exercises matching
    /// the given names, populating `previousSessionDataByName` for any found.
    /// Only called for exercises that had NO match from the primary same-day
    /// lookup — this is the "nuclear fallback" that ensures a user's actual
    /// last-used weight is NEVER lost, regardless of program rebuilds, day
    /// reshuffles, or ID format changes.
    private func fillFromRecentSessions(
        exerciseNames: [String],
        pid: UUID?,
        context: ModelContext,
        sessions given: [TrainingSession]? = nil
    ) {
        guard pid != nil else { return }
        // Whole history (newest first, capped), not just 60 days: a weight done
        // three months ago is still the best starting point.
        let sessions = given ?? recentCompletedSessions(pid: pid, context: context)   // QA Dec 31: shared fetch

        let needSetExact = Set(exerciseNames.map { $0.lowercased() })
        let needSetNormalized = Set(exerciseNames.map { Self.normalizeExerciseName($0) })
        let needIds = Set(effectiveExercises.filter { needSetExact.contains($0.name.lowercased()) }.map { $0.id })
        var found = Set<String>()
        var foundExercises = 0

        for session in sessions {
            for exerciseLog in session.exercises {
                let key = exerciseLog.exerciseName.lowercased()
                let normalized = Self.normalizeExerciseName(exerciseLog.exerciseName)
                // Match by exact name OR normalized name (handles DB/Dumbbell, parentheses, etc.)
                let matchedName = needSetExact.contains(key) ? key
                    : needSetNormalized.contains(normalized) ? normalized
                    : needIds.contains(exerciseLog.exerciseId) ? key
                    : nil
                guard matchedName != nil, !found.contains(key), !found.contains(normalized) else { continue }

                let completedSets = exerciseLog.sets.filter { $0.isCompleted }
                guard !completedSets.isEmpty else { continue }

                let matchedDef = effectiveExercises.first { $0.name.lowercased() == key }
                    ?? effectiveExercises.first { Self.normalizeExerciseName($0.name) == Self.normalizeExerciseName(exerciseLog.exerciseName) }

                // Don't try to compute progression here — just use the last-used weight.
                // Better to suggest 25kg (actual last weight) than 6.25kg (template fallback).
                let data = Self.makePreviousData(
                    exerciseLog: exerciseLog,
                    completedSets: completedSets,
                    sessionDate: session.date,
                    definition: matchedDef,
                    withProgression: false
                )
                previousSessionData[exerciseLog.exerciseId] = data
                previousSessionDataByName[key] = data
                // Also store under normalized key for cross-program matching
                previousSessionDataByName[normalized] = data
                found.insert(key)
                found.insert(normalized)
                foundExercises += 1
            }
            if foundExercises >= needSetExact.count { break } // all found
        }
    }

    // MARK: - Last-weight safety net

    /// "First time" / 20 kg must never show when 50-65 kg is in the history. The newest session of the
    /// same day can be a stray light log (or a name that did not match). Look at the last 5 real
    /// sessions of each exercise (any day, any name spelling) and, when the data we hold is less than
    /// half of the person's recent best working weight, use the session that holds that best.
    /// One freak set cannot win: the best must be within 1.6x of the second best.
    private func reconcileWithRecentBest(pid: UUID?, context: ModelContext, sessions given: [TrainingSession]? = nil) {
        guard pid != nil, !effectiveExercises.isEmpty else { return }
        let sessions = given ?? recentCompletedSessions(pid: pid, context: context)   // QA Dec 31: shared fetch

        for def in effectiveExercises {
            let norm = Self.normalizeExerciseName(def.name)
            var hits: [(log: ExerciseLog, date: Date, top: Double)] = []
            for session in sessions {
                for log in session.exercises
                where Self.normalizeExerciseName(log.exerciseName) == norm || log.exerciseName.lowercased() == def.name.lowercased() {
                    let work = log.sets.filter { $0.isCompleted && !$0.isWarmUp && $0.weightKg > 0 }
                    guard let top = work.map(\.weightKg).max() else { continue }
                    hits.append((log, session.date, top))
                }
                if hits.count >= 5 { break }
            }
            guard hits.count >= 1 else { continue }
            let sorted = hits.sorted { $0.top > $1.top }
            var best = sorted[0]
            if sorted.count >= 2, sorted[0].top > sorted[1].top * 1.6 { best = sorted[1] }   // lone outlier
            let current = previousData(for: def)
            if let c = current, max(c.weightKg, c.rawWeightKg) >= best.top * 0.5 { continue }

            let completed = best.log.sets.filter { $0.isCompleted }
            let data = Self.makePreviousData(exerciseLog: best.log, completedSets: completed,
                                             sessionDate: best.date, definition: def, withProgression: false)
            previousSessionData[def.id] = data
            previousSessionDataByName[def.name.lowercased()] = data
            previousSessionDataByName[norm] = data
        }
    }

    // MARK: - Similar-exercise fallback

    private static let moveWords = ["pushdown", "pressdown", "extension", "curl", "press", "row", "raise", "fly", "pulldown", "squat", "lunge", "deadlift", "crunch", "kickback", "shrug"]
    private static func moveWord(_ name: String) -> String? {
        let n = name.lowercased()
        return moveWords.first { n.contains($0) }
    }

    /// Exercises with no history of their own borrow the closest one the person has really done
    /// (same muscle group, same equipment). The suggestion says so plainly and starts lighter
    /// when the move is different (an overhead extension is lighter than a pushdown).
    private func fillSimilarHistory(pid: UUID?, context: ModelContext, sessions given: [TrainingSession]? = nil) {
        similarHistory = [:]
        guard pid != nil else { return }
        let missing = effectiveExercises.filter { previousData(for: $0) == nil && $0.startWeightKg > 0 }
        guard !missing.isEmpty else { return }
        let cutoff = Calendar.current.date(byAdding: .day, value: -180, to: .now) ?? .now
        // QA Dec 31: reuse the shared newest-400 list, last 180 days only (was its own fetch).
        let sessions = (given ?? recentCompletedSessions(pid: pid, context: context)).filter { $0.date >= cutoff }
        for def in missing {
            let tag = def.equipmentTag
            let word = Self.moveWord(def.name)
            var best: (log: ExerciseLog, score: Int)?
            outer: for session in sessions {
                for log in session.exercises where log.exerciseName.lowercased() != def.name.lowercased() {
                    guard !log.muscleGroup.isEmpty, log.muscleGroup == def.muscleGroup,
                          ExerciseEquipmentTag.classify(log.exerciseName) == tag,
                          log.sets.contains(where: { $0.isCompleted && !$0.isWarmUp && $0.weightKg > 0 }) else { continue }
                    let score = (word != nil && Self.moveWord(log.exerciseName) == word) ? 2 : 1
                    if best == nil || score > best!.score { best = (log, score) }
                    if score == 2 { break outer }
                }
            }
            guard let log = best?.log else { continue }
            let work = log.sets.filter { $0.isCompleted && !$0.isWarmUp && $0.weightKg > 0 }
            guard let top = work.max(by: { $0.weightKg < $1.weightKg }) else { continue }
            let factor = best!.score == 2 ? 1.0 : 0.7
            let step = max(def.stepKg, 0.5)
            let start = max(step, (top.weightKg * factor / step).rounded() * step)
            similarHistory[def.id] = SimilarHistory(name: log.exerciseName, kg: top.weightKg, reps: top.reps, startKg: start)
        }
    }

    // MARK: - Name Normalization

    /// Strips common abbreviation/format differences so "DB Bench Press",
    /// "Dumbbell Bench Press", "Lat Pulldown (Wide)", and "Lat Pulldown -
    /// Wide" all resolve to the same key. This catches the most frequent
    /// reasons progressive overload data goes "missing" after a program
    /// rebuild or exercise rename.
    nonisolated static func normalizeExerciseName(_ name: String) -> String {
        var n = name.lowercased()
        // Expand common abbreviations
        let abbreviations: [(String, String)] = [
            ("db ", "dumbbell "),
            ("bb ", "barbell "),
            ("ez ", "ez bar "),
            ("ohp", "overhead press"),
            ("rdl", "romanian deadlift"),
            (" w/ ", " with "),
        ]
        for (abbr, full) in abbreviations {
            n = n.replacingOccurrences(of: abbr, with: full)
        }
        // Canonical synonyms — users call the same exercise by different
        // names and progressive overload data must carry across all of them.
        let synonyms: [(String, String)] = [
            ("butterfly", "pec deck"),
            ("machine fly", "pec deck"),
            ("chest fly machine", "pec deck"),
            ("reverse fly", "reverse pec deck"),
            ("rear delt fly", "reverse pec deck"),
            ("skull crusher", "lying tricep extension"),
            ("skullcrusher", "lying tricep extension"),
        ]
        for (alias, canonical) in synonyms {
            if n.contains(alias) {
                n = n.replacingOccurrences(of: alias, with: canonical)
            }
        }
        // Remove parenthetical and dash-separated qualifiers for core match
        // "Lat Pulldown (Wide Grip)" → "lat pulldown wide grip"
        n = n.replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
            .replacingOccurrences(of: " - ", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        // Collapse whitespace
        n = n.split(separator: " ").joined(separator: " ")
        return n
    }

    // MARK: - Day Switching

    /// Dec 26: Home's "Train anyway" list writes the picked day here; the Train tab opens it once.
    nonisolated static let openDayKey = "paya_open_day_code"

    /// Opens the day Home asked for, if any (used once, then cleared). Not during a running workout.
    func openRequestedDay(context: ModelContext) {
        guard let code = UserDefaults.standard.string(forKey: Self.openDayKey) else { return }
        UserDefaults.standard.removeObject(forKey: Self.openDayKey)
        guard !isSessionActive, code != selectedDay.code,
              let day = availableDays.first(where: { $0.code == code }) else { return }
        switchDay(to: day, context: context)
    }

    func switchDay(to day: DaySnapshot, context: ModelContext) {
        selectedDay = day
        buildExerciseStates(context: context)
        loadPreviousSession(context: context)
    }

    // MARK: - Set Interactions

    /// Most recently logged set — drives the "Undo" bar for a few seconds.
    var undoTarget: (exerciseId: String, setIndex: Int, label: String)?

    /// A just-logged set whose weight looks impossible. The Train screen asks the user.
    struct OutlierPrompt: Identifiable {
        let id = UUID()
        let exerciseId: String
        let setIndex: Int
        let exerciseName: String
        let finding: SetOutlierGuard.Finding
    }
    var outlierPrompt: OutlierPrompt?

    /// Keep the typed weight (the user confirmed it is real).
    func keepOutlierWeight() { outlierPrompt = nil }

    /// Replace the typed weight with the suggested one (e.g. 353 -> 35.3).
    func applyOutlierFix() {
        guard let p = outlierPrompt, let fix = p.finding.suggestionKg,
              var st = exerciseStates[p.exerciseId], st.sets.indices.contains(p.setIndex) else {
            outlierPrompt = nil
            return
        }
        st.sets[p.setIndex].weightKg = fix
        exerciseStates[p.exerciseId] = st
        outlierPrompt = nil
        persistSession()
    }

    // MARK: Set Effort Check (watch-logged sets only; in-memory, suggestion-only)
    /// Wrist signals per logged set, keyed by SetState.id. Never written to the saved session.
    var watchSetSignals: [UUID: SetEffortCheck.Signals] = [:]

    /// Effort read for one completed set, or nil if the feature is off / the set had no watch data.
    func effortCheck(exerciseId: String, setIndex: Int) -> SetEffortCheck.Result? {
        guard SetEffortSettings.isEnabled,
              let state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex),
              case let set = state.sets[setIndex],
              set.isCompleted, let signals = watchSetSignals[set.id] else { return nil }
        return SetEffortCheck.evaluate(.init(
            signals: signals, loggedReps: set.reps, rpe: set.rpe,
            maxHR: LiveHRManager.shared.maxHR, isWarmup: set.isWarmup))
    }

    /// Saves this session's medium/high-confidence reads for the per-exercise trend (idempotent per set).
    func recordEffortHistory(sessionId: UUID? = nil) {
        guard SetEffortSettings.isEnabled else { return }
        var out: [SetEffortRecord] = []
        for (id, state) in exerciseStates {
            for index in state.sets.indices {
                let set = state.sets[index]
                guard let r = effortCheck(exerciseId: id, setIndex: index), r.confidence != .low else { continue }
                out.append(SetEffortRecord(
                    id: set.id.uuidString, date: set.completedAt ?? Date(), exercise: state.definition.name,
                    medianRepSeconds: r.medianRepSeconds, velocityLossPercent: r.velocityLossPercent,
                    kind: "\(r.kind)", confidence: r.confidenceScore,
                    sessionId: sessionId?.uuidString, setNumber: set.setNumber,
                    weightKg: set.weightKg > 0 ? set.weightKg : nil))
            }
        }
        SetEffortHistory.upsert(out)
    }

    /// Every set in this session that has an effort read (for the post-session line).
    func sessionEffortResults() -> [SetEffortCheck.Result] {
        guard SetEffortSettings.isEnabled else { return [] }
        var out: [SetEffortCheck.Result] = []
        for (id, state) in exerciseStates {
            for index in state.sets.indices {
                if let r = effortCheck(exerciseId: id, setIndex: index) { out.append(r) }
            }
        }
        return out
    }
    private var undoClearTask: Task<Void, Never>?

    // MARK: Coaching feedback state (logic in CoachFeedbackBridge.swift / CoachFeedbackEngine.swift)
    var coachBanner: CoachBanner?
    var coachSummaries: [String: CoachFeedbackEngine.Summary] = [:]
    var coachSummaryDismissed: Set<String> = []
    var coachLatestSummaryId: String?
    @ObservationIgnored var coachLog: [CoachLogEntry] = []
    @ObservationIgnored var coachHistoryCache: [String: CoachHistory] = [:]
    @ObservationIgnored var coachContext: ModelContext?
    @ObservationIgnored var coachBannerTask: Task<Void, Never>?

    /// Lock Screen / Dynamic Island "Log set" button: completes the next unfinished set of
    /// the focused exercise and starts the same rest timer a checkmark tap would.
    func logNextSetFromActivity(profile: UserProfile) {
        guard isSessionActive else { return }
        // Same resolver the lock screen / watch DISPLAY uses, so the button logs what it shows.
        guard let target = activeExerciseForDisplay(),
              let st = exerciseStates[target.exerciseId] else { return }
        let id = target.exerciseId
        let idx = target.setIndex
        // One-sided: the first tap logs the first side only (no rest yet).
        if logFirstSideIfNeeded(exerciseId: id, setIndex: idx) {
            Haptics.medium()
            pushWatchSnapshot()
            return
        }
        toggleSet(exerciseId: id, setIndex: idx)
        Haptics.success()
        if !skipsRestTimer(afterExerciseId: id) {
            RestTimerManager.shared.start(
                seconds: RestTimerManager.defaultRest(for: st.definition),
                exerciseName: st.definition.name,
                sessionColor: selectedDayColor,
                profile: profile,
                exerciseId: id,
                exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: st.definition)
            )
        }
        pushWatchSnapshot()
    }

    func undoLastLoggedSet() {
        guard let t = undoTarget else { return }
        undoTarget = nil
        undoClearTask?.cancel()
        guard let st = exerciseStates[t.exerciseId], t.setIndex < st.sets.count,
              st.sets[t.setIndex].isCompleted else { return }
        toggleSet(exerciseId: t.exerciseId, setIndex: t.setIndex)
        RestTimerManager.shared.stop()
        pushWatchSnapshot()
    }

    // MARK: Voice coach (backlog W3 B)

    /// "Bench press, 80 kq, 8 dəfə" for the set that is up next.
    func spokenNextSet() -> String? {
        guard let cur = activeExerciseForDisplay(), let st = exerciseStates[cur.exerciseId],
              st.sets.indices.contains(cur.setIndex) else { return nil }
        let set = st.sets[cur.setIndex]
        let w = set.weightKg > 0 ? NCopy.f("%@ kilos, ", "%@ kq, ", Self.spokenNumber(set.weightKg)) : ""
        return "\(st.definition.name), \(w)" + NCopy.f("%lld reps", "%lld dəfə", set.reps)
    }

    private static func spokenNumber(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }

    /// Called right after a set is ticked, with the exercise's updated (not yet stored) state.
    private func voiceCoachAfterSet(state: ExerciseState, setIndex: Int) {
        let coach = VoiceCoach.shared
        guard coach.anyOn else { return }
        coach.nextSetLine = { [weak self] in self?.spokenNextSet() }
        let set = state.sets[setIndex]
        if coach.isOn(.record), !set.isWarmup, set.weightKg > 0,
           isPersonalRecord(exerciseId: state.id, weightKg: set.weightKg, reps: set.reps, context: coachContext) {
            coach.record(NCopy.f("%@ kilos", "%@ kq", Self.spokenNumber(set.weightKg)))
        }
        if state.sets.allSatisfy(\.isCompleted),
           let next = effectiveExercises.first(where: { $0.id != state.id && !(exerciseStates[$0.id]?.allSetsCompleted ?? true) }),
           let nst = exerciseStates[next.id], let first = nst.sets.first(where: { !$0.isCompleted }) {
            let w = first.weightKg > 0 ? NCopy.f(", %@ kilos", ", %@ kq", Self.spokenNumber(first.weightKg)) : ""
            coach.nextExercise(next.name + w)
        }
        var done = 0, total = 0
        for (id, st) in exerciseStates {
            let sets = id == state.id ? state.sets : st.sets
            total += sets.count; done += sets.filter(\.isCompleted).count
        }
        coach.progress(done: done, total: total)
    }

    /// Backlog W4 B: the spoken answer after a set ("8" or "80, 8") replaces that set's reps (and weight).
    func applyVoiceAnswer(exerciseId: String, setIndex: Int, weight: Double?, reps: Int) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        state.sets[setIndex].reps = reps
        if state.definition.isUnilateral { state.sets[setIndex].repsRight = reps }
        if let weight { state.sets[setIndex].weightKg = weight }
        exerciseStates[exerciseId] = state
    }

    func toggleSet(exerciseId: String, setIndex: Int) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        let wasCompleted = state.sets[setIndex].isCompleted
        state.sets[setIndex].isCompleted.toggle()
        if state.definition.isUnilateral {
            // Done = both sides logged. Undo goes back to "second side still to do".
            state.sets[setIndex].sidesDone = wasCompleted ? 1 : 2
        }
        if !wasCompleted {
            // Rest actually taken before this set: time since the previous completed set of the
            // SAME exercise (10 s - 10 min; anything else is a break, not a rest interval).
            let now = Date()
            if lastCompletedSet?.exerciseId == exerciseId, let prev = lastCompletedSet?.at {
                let gap = Int(now.timeIntervalSince(prev))
                state.sets[setIndex].restBeforeSeconds = (10...600).contains(gap) ? gap : nil
            } else {
                state.sets[setIndex].restBeforeSeconds = nil
            }
            lastCompletedSet = (exerciseId, now)
            voiceCoachAfterSet(state: state, setIndex: setIndex)   // backlog W3 B
            // Backlog W4 B: earbuds ask "Neçə dəfə vurdun?" and correct this set from the answer.
            VoiceSetLogger.shared.ask { [weak self] weight, reps in
                self?.applyVoiceAnswer(exerciseId: exerciseId, setIndex: setIndex, weight: weight, reps: reps)
            }
            let name = state.definition.name
            undoTarget = (exerciseId, setIndex, "\(name) · set \(state.sets[setIndex].setNumber)")
            undoClearTask?.cancel()
            undoClearTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard !Task.isCancelled else { return }
                self?.undoTarget = nil
            }
        } else if undoTarget?.exerciseId == exerciseId && undoTarget?.setIndex == setIndex {
            undoTarget = nil
        }
        focusedExerciseId = exerciseId
        focusIsExplicit = false   // after logging, superset alternation may pick the partner

        if !wasCompleted && state.sets[setIndex].isCompleted {
            let hr = HRSampleBuffer.shared.snapshotAndReset()
            state.sets[setIndex].completedAt = Date()
            state.sets[setIndex].peakHR = hr.peak
            state.sets[setIndex].avgHR = hr.avg
            state.sets[setIndex].endHR = hr.current

            // Impossible weight? Ask before it reaches records and load.
            if !state.sets[setIndex].isWarmup,
               let f = SetOutlierGuard.check(weightKg: state.sets[setIndex].weightKg,
                                             exerciseName: state.definition.name,
                                             previousBestKg: previousData(for: state.definition)?.weightKg) {
                outlierPrompt = OutlierPrompt(exerciseId: exerciseId, setIndex: setIndex,
                                              exerciseName: state.definition.name, finding: f)
            }

            // Record when the user first completed a set for this exercise
            // — drives dynamic exercise ordering in future sessions
            if state.firstCompletedAt == nil {
                state.firstCompletedAt = Date()
            }
        }

        exerciseStates[exerciseId] = state

        // Auto-advance: when all sets complete, collapse this card and expand next
        if !wasCompleted && state.allSetsCompleted {
            autoAdvance(fromExerciseId: exerciseId)
        }

        pushProgressToAppState()
        persistSession()

        if let after = exerciseStates[exerciseId], after.sets.indices.contains(setIndex) {
            if !wasCompleted && after.sets[setIndex].isCompleted {
                coachSetLogged(exerciseId: exerciseId, setIndex: setIndex)
            } else if wasCompleted && !after.sets[setIndex].isCompleted {
                coachSetUndone(exerciseId: exerciseId, setIndex: setIndex)
            }
        }
    }

    var allExercisesComplete: Bool {
        effectiveExercises.allSatisfy { exerciseStates[$0.id]?.allSetsCompleted == true }
    }

    private func autoAdvance(fromExerciseId: String) {
        // Use the order the user SEES (orderedExercises) — the grid/strip is
        // sorted by their real completion habits, so advancing through the raw
        // program order jumped to an exercise that wasn't "next" on screen.
        let order = orderedExercises
        guard let currentIndex = order.firstIndex(where: { $0.id == fromExerciseId }) else { return }

        if var current = exerciseStates[fromExerciseId] {
            current.isExpanded = false
            exerciseStates[fromExerciseId] = current
        }

        if allExercisesComplete {
            Haptics.success()
            return
        }

        // Next unfinished exercise after this one; if everything after is done,
        // wrap around to the first unfinished one before it.
        let after = order[(currentIndex + 1)...]
        let before = order[..<currentIndex]
        for ex in Array(after) + Array(before) {
            if var nextState = exerciseStates[ex.id], !nextState.allSetsCompleted {
                nextState.isExpanded = true
                exerciseStates[ex.id] = nextState
                focusedExerciseId = ex.id
                break
            }
        }
    }

    func completeAllSets(exerciseId: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        let allDone = state.allSetsCompleted
        let oneSided = state.definition.isUnilateral
        // QA Dec 31: like toggleSet for each set: a finish time on every newly done set (exercise order +
        // forgotten-Finish check use it), first-done time, then save the crash copy and update the Watch.
        let now = Date()
        var newlyDone = false
        for i in state.sets.indices {
            if !allDone && !state.sets[i].isCompleted {
                state.sets[i].completedAt = now
                state.sets[i].restBeforeSeconds = nil
                newlyDone = true
            }
            state.sets[i].isCompleted = !allDone
            if oneSided { state.sets[i].sidesDone = allDone ? 0 : 2 }
        }
        if newlyDone {
            if state.firstCompletedAt == nil { state.firstCompletedAt = now }
            lastCompletedSet = (exerciseId, now)
        }
        exerciseStates[exerciseId] = state
        focusedExerciseId = exerciseId
        focusIsExplicit = false
        if newlyDone && state.allSetsCompleted { autoAdvance(fromExerciseId: exerciseId) }
        pushProgressToAppState()   // also pushes the Watch snapshot
        persistSession()
    }

    func toggleWarmup(exerciseId: String, setIndex: Int) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        state.sets[setIndex].isWarmup.toggle()
        exerciseStates[exerciseId] = state
    }

    func updateNote(exerciseId: String, note: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        state.note = note
        exerciseStates[exerciseId] = state
    }

    func updateCableAttachment(exerciseId: String, attachment: CableAttachment?) {
        guard var state = exerciseStates[exerciseId] else { return }
        state.cableAttachment = attachment
        exerciseStates[exerciseId] = state
    }

    func updateCablePosition(exerciseId: String, position: CablePosition?) {
        guard var state = exerciseStates[exerciseId] else { return }
        state.cablePosition = position
        exerciseStates[exerciseId] = state
    }

    func updateWeight(exerciseId: String, setIndex: Int, weight: Double) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        let old = state.sets[setIndex].weightKg
        state.sets[setIndex].weightKg = weight
        // Changing a set carries forward to later, not-yet-logged sets that
        // still hold the old value, so the user enters a new weight once.
        if setIndex + 1 < state.sets.count {
            for i in (setIndex + 1)..<state.sets.count
            where !state.sets[i].isCompleted
                && state.sets[i].setType == .working
                && abs(state.sets[i].weightKg - old) < 0.001 {
                state.sets[i].weightKg = weight
            }
        }
        exerciseStates[exerciseId] = state
        // The user is actively entering values for this exercise —
        // update Live Activity / watch so they see it on the lock screen.
        focusedExerciseId = exerciseId
        schedulePersist()
        debounceLiveActivityPush()
    }

    func updateReps(exerciseId: String, setIndex: Int, reps: Int) {
        guard var state = exerciseStates[exerciseId] else { return }
        state.sets[setIndex].reps = reps
        exerciseStates[exerciseId] = state
        focusedExerciseId = exerciseId
        schedulePersist()
        debounceLiveActivityPush()
    }

    /// One-sided exercises: right-side reps of one set (`updateReps` is the left side).
    func updateRepsRight(exerciseId: String, setIndex: Int, reps: Int) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        state.sets[setIndex].repsRight = max(0, reps)
        exerciseStates[exerciseId] = state
        focusedExerciseId = exerciseId
        schedulePersist()
        debounceLiveActivityPush()
    }

    // MARK: - One side at a time (left / right inside ONE set)
    //
    // Flow for a one-arm cable curl, 3 sets of 6 + 6:
    //   Log set 1 -> "Left done"  (no rest timer, just switch sides)
    //   Log set 1 -> "Right done" (set 1 is finished, the FULL rest starts)
    // The side order stays the same every set. Both sides then rest the same length:
    // each side gets (switch + other side's work + full rest) before its next turn.

    /// Which side the next "Log" belongs to (nil when every side of this set is done).
    func currentSide(exerciseId: String, setIndex: Int) -> BodySide? {
        guard let st = exerciseStates[exerciseId], st.sets.indices.contains(setIndex),
              st.definition.isUnilateral, !st.sets[setIndex].isCompleted else { return nil }
        return UnilateralFlow.current(first: st.firstSide, done: st.sets[setIndex].sidesDone)
    }

    /// Text for the next-up line: "Left" / "Right" (nil for two-sided work).
    func sideName(_ side: BodySide) -> String { side == .left ? Tr.t("Left side") : Tr.t("Right side") }

    /// Logs the FIRST side of a one-sided set. Returns true when it only logged a side
    /// (so the caller must not complete the set or start the rest timer).
    @discardableResult
    func logFirstSideIfNeeded(exerciseId: String, setIndex: Int) -> Bool {
        guard var st = exerciseStates[exerciseId], st.sets.indices.contains(setIndex),
              st.definition.isUnilateral, !st.sets[setIndex].isCompleted,
              st.sets[setIndex].sidesDone == 0 else { return false }
        st.sets[setIndex].sidesDone = 1
        exerciseStates[exerciseId] = st
        focusedExerciseId = exerciseId
        persistSession()
        debounceLiveActivityPush()
        return true
    }

    /// Takes the first side back (tapped by mistake).
    func undoFirstSide(exerciseId: String, setIndex: Int) {
        guard var st = exerciseStates[exerciseId], st.sets.indices.contains(setIndex),
              st.sets[setIndex].sidesDone == 1, !st.sets[setIndex].isCompleted else { return }
        st.sets[setIndex].sidesDone = 0
        exerciseStates[exerciseId] = st
        persistSession()
    }

    /// Which side goes first in every set (remembered for this exercise).
    func setFirstSide(exerciseId: String, side: BodySide) {
        guard var st = exerciseStates[exerciseId] else { return }
        st.firstSide = side
        exerciseStates[exerciseId] = st
        ExerciseSetupStore.setFirstSide(side, for: st.definition.name)
    }

    /// "One side at a time" switch in the exercise menu. Remembered per exercise.
    func setUnilateral(exerciseId: String, on: Bool) {
        guard var st = exerciseStates[exerciseId] else { return }
        ExerciseSetupStore.setUnilateral(on, for: st.definition.name)
        for i in st.sets.indices where !st.sets[i].isCompleted {
            st.sets[i].sidesDone = 0
            st.sets[i].repsRight = on ? st.sets[i].reps : 0
        }
        exerciseStates[exerciseId] = st
        persistSession()
        pushWatchSnapshot()
    }

    /// Cable pulley ratio (1:1 or 2:1). Remembered per exercise; only changes the volume maths.
    func setPulley(exerciseId: String, ratio: CablePulley) {
        guard let st = exerciseStates[exerciseId] else { return }
        ExerciseSetupStore.setPulley(ratio, for: st.definition.name)
        exerciseStates[exerciseId] = st   // redraw
    }

    /// "Add weight" on a bodyweight move (weighted pull-up, dip). Remembered per exercise.
    func setAddsWeight(exerciseId: String, on: Bool) {
        guard let st = exerciseStates[exerciseId] else { return }
        ExerciseSetupStore.setAddsWeight(on, for: st.definition.name)
        exerciseStates[exerciseId] = st   // redraw
    }

    func updateRPE(exerciseId: String, setIndex: Int, rpe: Int) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        state.sets[setIndex].rpe = rpe
        exerciseStates[exerciseId] = state
        schedulePersist()
        coachRefresh(exerciseId: exerciseId, setIndex: setIndex)
    }

    /// Debounced persist — waits 1s after the last edit to avoid writing
    /// on every keystroke. Set toggles bypass this and persist immediately.
    private var persistDebounceTask: Task<Void, Never>?

    private func schedulePersist() {
        persistDebounceTask?.cancel()
        persistDebounceTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            persistSession()
        }
    }

    func copyWeightToRemainingSets(from setIndex: Int, exerciseId: String) {
        guard var state = exerciseStates[exerciseId], state.sets.indices.contains(setIndex) else { return }
        let weight = state.sets[setIndex].weightKg
        for i in state.sets.indices where i > setIndex {
            state.sets[i].weightKg = weight
        }
        exerciseStates[exerciseId] = state
    }

    func applyWeightToAllSets(exerciseId: String, weight: Double) {
        guard var state = exerciseStates[exerciseId] else { return }
        for i in 0..<state.sets.count {
            state.sets[i].weightKg = weight
        }
        exerciseStates[exerciseId] = state
    }

    func updateFlareDay(_ value: Bool) {
        isFlareDay = value
        buildExerciseStates()
    }

    // MARK: - Add / Remove Sets

    func addSet(to exerciseId: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        let nextNumber = (state.sets.last?.setNumber ?? 0) + 1
        let lastSet = state.sets.last
        var added = SetState(
            setNumber: nextNumber,
            weightKg: lastSet?.weightKg ?? state.definition.startWeightKg,
            reps: lastSet?.reps ?? state.definition.repRange.min
        )
        added.repsRight = state.definition.isUnilateral ? (lastSet?.repsRight ?? added.reps) : 0
        state.sets.append(added)
        exerciseStates[exerciseId] = state
        syncAfterSetRemoval()   // QA Dec 31: an added set goes into the crash copy and to the Watch too
    }

    func removeSet(from exerciseId: String, setIndex: Int) {
        guard var state = exerciseStates[exerciseId] else { return }
        guard state.sets.count > 1, state.sets.indices.contains(setIndex) else { return }
        state.sets.remove(at: setIndex)
        for i in setIndex..<state.sets.count {
            state.sets[i].setNumber = i + 1
        }
        exerciseStates[exerciseId] = state
        syncAfterSetRemoval()
    }

    /// Drops the sets not done yet, so nobody has to log 0 × 0 to move on.
    /// An exercise with nothing logged is removed from today instead.
    func skipRemainingSets(exerciseId: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        guard state.completedSetsCount > 0 else {
            removeFromToday(exerciseId: exerciseId)
            pushWatchSnapshot()
            return
        }
        state.sets.removeAll { !$0.isCompleted }
        for i in state.sets.indices { state.sets[i].setNumber = i + 1 }
        exerciseStates[exerciseId] = state
        if focusedExerciseId == exerciseId { focusedExerciseId = nil; focusIsExplicit = false }
        syncAfterSetRemoval()
    }

    /// Saves the crash copy, updates progress and the Watch after the set list changed (removed OR added).
    private func syncAfterSetRemoval() {
        guard isSessionActive else { return }
        pushProgressToAppState()
        persistSession()
        pushWatchSnapshot()
    }

    func addDropSet(to exerciseId: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        let lastSet = state.sets.last
        // About 20% lighter, rounded to a real jump (47.3 kg is not a weight anyone can load).
        let prefersLbs = appStateRef?.profile.prefersLbs ?? false
        let dropWeight = WeightUnit.snappedKg((lastSet?.weightKg ?? 20) * 0.8, useLbs: prefersLbs,
                                              kgStep: state.definition.stepKg,
                                              lightDumbbell: state.definition.isDualWeighted)
        let nextNumber = (state.sets.last?.setNumber ?? 0) + 1
        var newSet = SetState(
            setNumber: nextNumber,
            weightKg: dropWeight,
            reps: lastSet?.reps ?? 10
        )
        newSet.repsRight = state.definition.isUnilateral ? (lastSet?.repsRight ?? newSet.reps) : 0
        newSet.setType = .dropSet
        state.sets.append(newSet)
        exerciseStates[exerciseId] = state
        syncAfterSetRemoval()   // QA Dec 31: saved + sent to the Watch like other set edits
    }

    func addAMRAPSet(to exerciseId: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        let lastSet = state.sets.last
        let nextNumber = (state.sets.last?.setNumber ?? 0) + 1
        var newSet = SetState(
            setNumber: nextNumber,
            weightKg: lastSet?.weightKg ?? 20,
            reps: 0
        )
        newSet.setType = .amrap
        state.sets.append(newSet)
        exerciseStates[exerciseId] = state
        syncAfterSetRemoval()   // QA Dec 31: saved + sent to the Watch like other set edits
    }

    // MARK: - Quick Repeat (one-tap complete with same weight/reps as previous set)

    /// Copies weight and reps from the set above (or previous session if set 0),
    /// marks the set complete, and auto-starts rest timer. This is the fastest
    /// possible logging path: one tap per set when doing straight sets.
    func repeatAndComplete(exerciseId: String, setIndex: Int, exercise: ExerciseDefinition, sessionColor: Color, profile: UserProfile) {
        guard var state = exerciseStates[exerciseId] else { return }
        guard state.sets.indices.contains(setIndex), !state.sets[setIndex].isCompleted else { return }

        // Copy from the nearest set above that is a real working set (a warm-up is not a model),
        // or from previous session data.
        let source = state.sets[..<setIndex].last(where: { !$0.isWarmup && $0.setType != .warmup })
        if let prevSet = source {
            state.sets[setIndex].weightKg = prevSet.weightKg
            state.sets[setIndex].reps = prevSet.reps
            state.sets[setIndex].repsRight = prevSet.repsRight
        } else if let prev = previousData(for: exercise) {
            state.sets[setIndex].weightKg = prev.weightKg
            state.sets[setIndex].reps = prev.reps
            state.sets[setIndex].repsRight = exercise.isUnilateral ? (prev.repsRight > 0 ? prev.repsRight : prev.reps) : 0
        }
        exerciseStates[exerciseId] = state

        // One logging path for everything else: rest-between-sets, heart rate, finish time, undo,
        // coach line and saving the live session all happen in toggleSet.
        toggleSet(exerciseId: exerciseId, setIndex: setIndex)

        // Start rest timer with smart duration
        if !skipsRestTimer(afterExerciseId: exerciseId),
           let done = exerciseStates[exerciseId], done.sets.indices.contains(setIndex) {
            let logged = done.sets[setIndex]
            let smartRest = RestTimerManager.smartRest(
                for: exercise,
                history: RestTimerManager.shared.restHistory[exercise.id],
                currentHR: LiveHRManager.shared.currentBPM,
                peakHR: RestTimerManager.shared.peakBPM,
                lastSetRPE: logged.rpe,
                lastSetWeightKg: logged.weightKg,
                personal: RestTimerManager.personalization(from: appStateRef?.profile)
            )
            RestTimerManager.shared.start(
                seconds: smartRest,
                exerciseName: exercise.name,
                sessionColor: sessionColor,
                profile: profile,
                exerciseId: exercise.id,
                exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: exercise),
                lastSetRPE: logged.rpe
            )
        }

        pushProgressToAppState()
    }

    /// Pre-fills ALL uncompleted sets for ALL exercises with previous session
    /// data. Called once at session start to eliminate the need to manually
    /// fill each set. Users still adjust individual sets as needed.
    func prefillAllFromPrevious() {
        for exercise in effectiveExercises {
            guard var state = exerciseStates[exercise.id],
                  let prev = previousData(for: exercise) else { continue }
            for i in state.sets.indices where !state.sets[i].isCompleted {
                state.sets[i].weightKg = prev.weightKg
                state.sets[i].reps = prev.reps
                if exercise.isUnilateral { state.sets[i].repsRight = prev.repsRight > 0 ? prev.repsRight : prev.reps }
            }
            exerciseStates[exercise.id] = state
        }
    }

    func cycleSetType(exerciseId: String, setIndex: Int) {
        guard var state = exerciseStates[exerciseId] else { return }
        let current = state.sets[setIndex].setType
        let next: SetType
        switch current {
        case .working: next = .warmup
        case .warmup: next = .dropSet
        case .dropSet: next = .amrap
        case .amrap: next = .working
        }
        state.sets[setIndex].setType = next
        state.sets[setIndex].isWarmup = (next == .warmup)
        exerciseStates[exerciseId] = state
    }

    // MARK: - Card Expansion

    func toggleExpanded(exerciseId: String) {
        guard var state = exerciseStates[exerciseId] else { return }
        let expanding = !state.isExpanded
        state.isExpanded = expanding
        exerciseStates[exerciseId] = state
        // Single-expand accordion: only one exercise's set-logging rows are
        // ever on screen at once. With a long-history session restored to
        // 7-8 exercises, letting several expand at the same time was the
        // real driver of "scroll up and down forever to find the
        // exercise" — every open card adds several set rows' worth of
        // height. Collapsing the rest when one opens keeps the list
        // scannable regardless of how many exercises the day has.
        if expanding {
            for otherId in exerciseStates.keys where otherId != exerciseId {
                exerciseStates[otherId]?.isExpanded = false
            }
            focusedExerciseId = exerciseId
            focusIsExplicit = true
            pushProgressToAppState()
        }
    }

    /// Jump directly to one exercise — collapses every other card and
    /// expands this one, for use with the quick-jump strip.
    func focusExercise(exerciseId: String) {
        guard exerciseStates[exerciseId] != nil else { return }
        for id in exerciseStates.keys {
            exerciseStates[id]?.isExpanded = (id == exerciseId)
        }
        focusedExerciseId = exerciseId
        focusIsExplicit = true
        pushProgressToAppState()
    }

    // MARK: - Reorder Exercises (live session)

    func moveExercise(from sourceIndex: Int, by offset: Int) {
        let destIndex = sourceIndex + offset
        guard effectiveExercises.indices.contains(sourceIndex),
              effectiveExercises.indices.contains(destIndex) else { return }
        effectiveExercises.swapAt(sourceIndex, destIndex)
        Haptics.light()
    }

    // MARK: - Session Start / End

    func startSession(appState: AppState) {
        VoiceCoach.shared.sessionStarted()   // backlog W3 B: halfway is said once per workout
        VoiceCoach.shared.nextSetLine = { [weak self] in self?.spokenNextSet() }
        // Defensive: RestTimerManager is a singleton, not scoped to a
        // session, so any prior session that ended without a clean stop —
        // completeSession() didn't call this at all until now — left its
        // countdown state sitting there. Without this, a brand-new session
        // with zero sets completed could open already showing "resting."
        RestTimerManager.shared.stop()
        BehaviourLog.record("workoutStart", "session")
        // Backlog T5 A: before-workout doses still open get a reminder now.
        DoseAnchors.workoutStarted(context: SharedModelContainer.shared.mainContext)
        // Backlog U6 A: learn where the gym is from where workouts start (only when turned on).
        GymArrival.shared.workoutStarted()
        // Backlog NC: no training reminder today, and what is due in the next 2 h waits until you finish.
        NotificationEvents.workoutStarted()

        isSessionActive = true
        isSessionPaused = false
        pausedElapsed = 0
        pauseStartTime = nil
        sessionStartTime = Date()
        appStateRef = appState
        appState.startSession()

        // Pre-fill all sets with previous session data so the user
        // only needs to tap checkmarks for straight sets — the single
        // biggest logging-speed improvement users ask for.
        prefillAllFromPrevious()

        pushProgressToAppState()          // first snapshot goes out immediately (queued if watch unreachable)
        WatchSessionManager.shared.launchWatchWorkout()   // open Paya on the watch + start its workout now
        BLEHeartRateManager.shared.attemptAutoReconnect()
        HRSampleBuffer.shared.startSampling()
        LiveHRManager.shared.startHealthKitFallback()
        PhoneWorkoutHR.shared.startIfNeeded()   // N20: AirPods pulse when no Watch
        FocusModeManager.shared.enableShieldForSession()

        if let firstId = effectiveExercises.first?.id {
            exerciseStates[firstId]?.isExpanded = true
        }

        persistSession()
    }

    func pauseSession() {
        guard isSessionActive, !isSessionPaused else { return }
        isSessionPaused = true
        pauseStartTime = Date()
        appStateRef?.isSessionPaused = true
        HRSampleBuffer.shared.stopSampling()
        Haptics.medium()
        persistSession()
    }

    func resumeSession() {
        // QA Dec 31: a pause restored after the app was killed had no start time, so Resume did nothing.
        // Without a start time we still resume (the unknown paused gap is simply not subtracted).
        guard isSessionActive, isSessionPaused else { return }
        let pauseStart = pauseStartTime ?? Date()
        pausedElapsed += max(0, Date().timeIntervalSince(pauseStart))
        pauseStartTime = nil
        isSessionPaused = false
        appStateRef?.isSessionPaused = false
        syncFloatingBarClock()   // QA Dec 31: the floating bar drops the paused time
        HRSampleBuffer.shared.startSampling(reset: false)
        Haptics.medium()
        persistSession()
    }

    func discardSession(appState: AppState) {
        isEmptyWorkout = false   // Dec 30: buildExerciseStates below brings the day's plan back
        ActiveSessionStore.clear()
        isSessionActive = false
        isSessionPaused = false
        isSimpleMode = false
        coachReset()
        sessionStartTime = nil
        pausedElapsed = 0
        pauseStartTime = nil
        appState.endSession()
        appStateRef = nil
        HRSampleBuffer.shared.stopSampling()
        HRSampleBuffer.shared.clearSessionSamples()
        LiveHRManager.shared.stopHealthKitFallback()
        PhoneWorkoutHR.shared.stop()   // N20
        resolvedHR = nil
        RestTimerManager.shared.stop()
        buildExerciseStates()
        WatchSessionManager.shared.nextEndIsDiscard = true   // QA Dec 31: the Watch must not save it to Health
        WatchSessionManager.shared.pushSessionSnapshot(nil)
        LiveActivityManager.shared.end()
        FocusModeManager.shared.disableShield()
    }

    /// QA Dec 31: the floating session bar counts from AppState.sessionStartTime and ignored pauses.
    /// Move that start forward by the paused time so the bar shows the same time as the workout clock.
    private func syncFloatingBarClock() {
        guard let appState = appStateRef, isSessionActive, sessionStartTime != nil else { return }
        // QA Dec 31: AppState also subtracts pauses itself, so hand it an already pause-free start and
        // reset its pause counters (a pause now running restarts from now), else pauses count twice.
        let now = Date()
        appState.sessionStartTime = now.addingTimeInterval(-activeElapsed)
        appState.sessionPausedElapsed = 0
        appState.sessionPauseStartedAt = isSessionPaused ? now : nil
    }

    private func pushProgressToAppState() {
        guard let appState = appStateRef else { return }
        syncFloatingBarClock()   // QA Dec 31
        let total = effectiveExercises.reduce(0) { $0 + $1.sets }
        appState.updateSessionProgress(
            label: sessionTitle,
            color: selectedDay.color,
            completed: totalCompletedSets,
            total: total
        )
        pushWatchSnapshot()
    }

    // MARK: - Watch session control

    /// Debounced Live Activity push timer — weight/rep edits fire rapidly
    /// (every keystroke). We batch them into a single push every 0.5s so
    /// ActivityKit doesn't throttle us (budget: ~10 updates/hour in background).
    private var liveActivityDebounceTask: Task<Void, Never>? = nil

    private func debounceLiveActivityPush() {
        liveActivityDebounceTask?.cancel()
        liveActivityDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            pushWatchSnapshot()
        }
    }

    /// First exercise (in order) with an incomplete set — used by the watch
    /// when logging a set (the watch doesn't know which card is expanded).
    private func currentIncompleteSet() -> (exerciseId: String, setIndex: Int)? {
        // Must match what the watch is SHOWING (the focused exercise), otherwise
        // a set logged on the watch lands on a different exercise than the one
        // the user picked on the phone (e.g. picks Fly, watch logs RDL).
        activeExerciseForDisplay()
    }

    /// Superset groups alternate A1, B1, A2, B2… instead of finishing every
    /// set of A first: pick the group member with the fewest completed sets
    /// (ties → program order) among those that still have sets left.
    private func supersetAlternate(from exerciseId: String) -> String {
        guard let ex = effectiveExercises.first(where: { $0.id == exerciseId }),
              let group = ex.supersetGroup else { return exerciseId }
        let members = orderedExercises.filter { $0.supersetGroup == group }   // QA Dec 31: ties go to the on-screen order
        let candidates = members.compactMap { m -> (String, Int)? in
            guard let st = exerciseStates[m.id], st.sets.contains(where: { !$0.isCompleted }) else { return nil }
            return (m.id, st.sets.filter(\.isCompleted).count)
        }
        return candidates.min(by: { $0.1 < $1.1 })?.0 ?? exerciseId
    }

    /// The exercise the user is **actively working on** — determined by:
    /// 1. The explicitly focused exercise (expanded card / last value edit)
    /// 2. Fallback: first exercise with an incomplete set (original behavior)
    ///
    /// Returns the exercise ID and the index of its first incomplete set.
    func activeExerciseForDisplay() -> (exerciseId: String, setIndex: Int)? {   // internal: also used by TrainViewModel+LockScreen.swift
        // Prefer the focused exercise if it still has incomplete sets
        if let focusedId = focusedExerciseId,
           let focused = exerciseStates[focusedId],
           focused.sets.contains(where: { !$0.isCompleted }) {
            let pickId = focusIsExplicit ? focusedId : supersetAlternate(from: focusedId)
            if let state = exerciseStates[pickId], let idx = state.sets.firstIndex(where: { !$0.isCompleted }) {
                return (pickId, idx)
            }
        }
        // Fallback: first exercise in the displayed order with an incomplete set
        for exercise in orderedExercises {
            guard let state = exerciseStates[exercise.id] else { continue }
            if let idx = state.sets.firstIndex(where: { !$0.isCompleted }) {
                return (exercise.id, idx)
            }
        }
        return nil
    }

    /// Internal, not private — ExerciseCardView calls this again right
    /// after starting/skipping the rest timer, since that happens a moment
    /// after toggleSet (and thus after the snapshot this triggers from
    /// pushProgressToAppState), so the first push can't see the rest state yet.
    func pushWatchSnapshot() {
        // One tap can ask for a push 3-4 times (toggle, rest start, progress). Merge them into ONE
        // push on the next main-loop turn; it reads the final state, so nothing is lost.
        if watchPushScheduled { return }
        watchPushScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.watchPushScheduled = false
            self.pushWatchSnapshotNow()
        }
    }

    @ObservationIgnored private var watchPushScheduled = false

    private func pushWatchSnapshotNow() {
        guard isSessionActive else {
            WatchSessionManager.shared.pushSessionSnapshot(nil)
            LiveActivityManager.shared.end()
            return
        }
        guard let current = activeExerciseForDisplay(),
              let exercise = effectiveExercises.first(where: { $0.id == current.exerciseId }),
              let state = exerciseStates[current.exerciseId] else {
            // QA Dec 31: ticking the last set used to send "no session", so the Watch ended (and saved
            // its Health workout) and the lock screen card closed before the user tapped Finish.
            // While the workout is still open, say "all sets done" instead; Finish / End sends "no session".
            pushAllSetsDoneSnapshot()
            return
        }
        let workingSets = exerciseStates.values.flatMap { $0.sets }.filter { $0.isCompleted && !$0.isWarmup }
        let adjustment = RecoveryAdjuster.compute(
            baseWeight: previousData(for: exercise)?.rawWeightKg ?? exercise.startWeightKg,
            context: recoveryContext,
            isAssisted: AssistedExerciseDetector.isAssisted(name: exercise.name)
        )
        let adjustPct = Int(((adjustment.multiplier - 1.0) * 100).rounded())
        guard state.sets.indices.contains(current.setIndex) else { return }
        let set = state.sets[current.setIndex]
        let prev = previousData(for: exercise)   // looked up once (was 3 dictionary passes)
        let completedExercises = effectiveExercises.filter { exerciseStates[$0.id]?.allSetsCompleted == true }.count
        let restTimer = RestTimerManager.shared
        let setLabel = Tr.f("Set %lld of %lld", current.setIndex + 1, state.sets.count)
        let exerciseProgress = Tr.f("%lld of %lld exercises", completedExercises, effectiveExercises.count)
        let restEndDate = restTimer.isActive ? restTimer.deadline : nil
        let restTotalSeconds = restTimer.isActive ? restTimer.totalSeconds : nil

        WatchSessionManager.shared.pushSessionSnapshot(WatchSessionSnapshot(
            exerciseName: exercise.name,
            setLabel: setLabel,
            suggestedWeightKg: set.weightKg,
            suggestedReps: exercise.isUnilateral
                ? (UnilateralFlow.current(first: state.firstSide, done: set.sidesDone) == .right ? set.repsRight : set.reps)
                : set.reps,
            sessionLabel: sessionTitle,
            colorHex: selectedDay.colorHex,
            measurementRaw: exercise.measurement.rawValue,
            exerciseProgress: exerciseProgress,
            restEndDate: restEndDate,
            restTotalSeconds: restTotalSeconds,
            previousWeightKg: prev?.rawWeightKg,
            previousReps: prev?.reps,
            setsCompleted: workingSets.count,
            volumeKg: totalSessionVolume,
            adjustPct: adjustPct,
            isFlareDay: isFlareDay,
            flareEnabled: appStateRef?.flareEngineEnabled ?? false,
            exerciseId: exercise.id,
            exerciseList: orderedExercises.map { ex in
                let st = exerciseStates[ex.id]
                return ["id": ex.id, "name": ex.name,
                        "done": st?.completedSetsCount ?? 0, "total": st?.sets.count ?? 0]
            },
            supersetNote: supersetNote(for: exercise),
            suggestionReason: exerciseStates[exercise.id]?.suggestionReason,
            sideNote: sideNote(for: exercise, setIndex: current.setIndex),
            loadHint: LoadHintText.short(for: exercise.loadProfile, cable: ExerciseSetupStore.pulley(for: exercise.name))
        ))

        var activityState = PayaSessionActivityAttributes.ContentState(
            exerciseName: exercise.name,
            setLabel: setLabel,
            exerciseProgress: exerciseProgress,
            restEndDate: restEndDate,
            restTotalSeconds: restTotalSeconds,
            weightKg: set.weightKg,
            reps: exercise.isUnilateral
                ? (UnilateralFlow.current(first: state.firstSide, done: set.sidesDone) == .right ? set.repsRight : set.reps)
                : set.reps,
            measurementRaw: exercise.measurement.rawValue,
            useLbs: appStateRef?.profile.prefersLbs ?? false,
            sideText: exercise.isUnilateral
                ? UnilateralFlow.current(first: state.firstSide, done: set.sidesDone).map { sideName($0) }
                : nil
        )
        if let e = lockScreenEffort() { activityState.effortRaw = e.raw; activityState.effortBPM = e.bpm }   // backlog wave 5 · 1B
        if LiveActivityManager.shared.isRunning {
            LiveActivityManager.shared.update(activityState)
        } else {
            LiveActivityManager.shared.start(sessionLabel: sessionTitle, colorHex: selectedDay.colorHex, initialState: activityState)
        }
    }

    /// QA Dec 31: every set is ticked but the workout is still open. Keeps the Watch workout and the
    /// lock screen card alive (rest countdown included) until Finish / End.
    private func pushAllSetsDoneSnapshot() {
        let restTimer = RestTimerManager.shared
        let restEndDate = restTimer.isActive ? restTimer.deadline : nil
        let restTotalSeconds = restTimer.isActive ? restTimer.totalSeconds : nil
        let workingSets = exerciseStates.values.flatMap { $0.sets }.filter { $0.isCompleted && !$0.isWarmup }
        let completedExercises = effectiveExercises.filter { exerciseStates[$0.id]?.allSetsCompleted == true }.count
        let totalSets = exerciseStates.values.reduce(0) { $0 + $1.sets.count }
        let doneText = Tr.t("All sets done")
        let setCountText = "\(totalCompletedSets)/\(totalSets)"   // numbers only; the lock screen shows it as "8/8"
        let exerciseProgress = Tr.f("%lld of %lld exercises", completedExercises, effectiveExercises.count)
        // The exercise of the newest logged set, so a record banner for that last set still shows on the Watch.
        let lastLoggedId = exerciseStates.values
            .compactMap { st -> (String, Date)? in st.sets.compactMap(\.completedAt).max().map { (st.id, $0) } }
            .max { $0.1 < $1.1 }?.0 ?? ""

        var snapshot = WatchSessionSnapshot(
            exerciseName: doneText,
            setLabel: setCountText,
            suggestedWeightKg: 0,
            suggestedReps: 0,
            sessionLabel: sessionTitle,
            colorHex: selectedDay.colorHex,
            measurementRaw: "timed",   // hides the weight / rep controls on the Watch
            exerciseProgress: exerciseProgress,
            restEndDate: restEndDate,
            restTotalSeconds: restTotalSeconds
        )
        snapshot.setsCompleted = workingSets.count
        snapshot.volumeKg = totalSessionVolume
        snapshot.isFlareDay = isFlareDay
        snapshot.flareEnabled = appStateRef?.flareEngineEnabled ?? false
        snapshot.exerciseId = lastLoggedId
        snapshot.exerciseList = orderedExercises.map { ex in
            let st = exerciseStates[ex.id]
            return ["id": ex.id, "name": ex.name,
                    "done": st?.completedSetsCount ?? 0, "total": st?.sets.count ?? 0]
        }
        snapshot.allSetsDone = true
        WatchSessionManager.shared.pushSessionSnapshot(snapshot)

        let activityState = PayaSessionActivityAttributes.ContentState(
            exerciseName: doneText,
            setLabel: setCountText,
            exerciseProgress: exerciseProgress,
            restEndDate: restEndDate,
            restTotalSeconds: restTotalSeconds,
            weightKg: nil,
            reps: nil,
            measurementRaw: "timed",
            useLbs: appStateRef?.profile.prefersLbs ?? false,
            sideText: nil
        )
        if LiveActivityManager.shared.isRunning {
            LiveActivityManager.shared.update(activityState)
        } else {
            LiveActivityManager.shared.start(sessionLabel: sessionTitle, colorHex: selectedDay.colorHex, initialState: activityState)
        }
    }

    /// One-sided exercises: "Left side first · then Right" / "Right side now" for the watch and lock screen.
    func sideNote(for exercise: ExerciseDefinition, setIndex: Int) -> String? {
        guard exercise.isUnilateral, let st = exerciseStates[exercise.id],
              st.sets.indices.contains(setIndex) else { return nil }
        let first = st.firstSide
        if let side = UnilateralFlow.current(first: first, done: st.sets[setIndex].sidesDone) {
            if st.sets[setIndex].sidesDone == 0 {
                return Tr.f("%@ side now, then %@", sideName(side), sideName(side.other))
            }
            return Tr.f("%@ side now", sideName(side))
        }
        return nil
    }

    /// "Superset · alternates with RDL" so a watch that jumps to the partner lift explains itself.
    private func supersetNote(for exercise: ExerciseDefinition) -> String? {
        guard let group = exercise.supersetGroup else { return nil }
        let partners = effectiveExercises.filter { $0.supersetGroup == group && $0.id != exercise.id }.map(\.name)
        guard !partners.isEmpty else { return nil }
        return Tr.f("Superset · alternates with %@", partners.joined(separator: ", "))
    }

    /// Logs a completed set from a message sent by the watch app, against
    /// whichever exercise/set is currently next up.
    func logSetFromWatch(weightKg: Double, reps: Int, context: ModelContext? = nil) {
        // Log to the exact exercise the watch was showing (it sends its id); fall back to the
        // phone's own pick only for older watch builds.
        let watchExerciseId = WatchSessionManager.shared.lastSetExerciseId
        WatchSessionManager.shared.lastSetExerciseId = nil
        let target: (exerciseId: String, setIndex: Int)? = {
            if let id = watchExerciseId, let st = exerciseStates[id],
               let idx = st.sets.firstIndex(where: { !$0.isCompleted }) { return (id, idx) }
            return currentIncompleteSet()
        }()
        guard isSessionActive,
              let current = target,
              let exercise = effectiveExercises.first(where: { $0.id == current.exerciseId }),
              let before = exerciseStates[current.exerciseId],
              before.sets.indices.contains(current.setIndex) else { return }

        // PR check must run BEFORE this set is written into the session state.
        let isWarmup = before.sets[current.setIndex].isWarmup

        // One-sided exercise: the wrist rep count belongs to ONE side. The first log only stores that side
        // (no rest); the second log stores the other side and finishes the set.
        if exercise.isUnilateral {
            updateWeight(exerciseId: current.exerciseId, setIndex: current.setIndex, weight: weightKg)
            let firstSide = before.firstSide
            let side = UnilateralFlow.current(first: firstSide, done: before.sets[current.setIndex].sidesDone) ?? firstSide
            if side == .left { updateReps(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps) }
            else { updateRepsRight(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps) }
            if logFirstSideIfNeeded(exerciseId: current.exerciseId, setIndex: current.setIndex) {
                // Keep the other side's target in step with what the wrist just counted.
                if side == .left, before.sets[current.setIndex].repsRight == before.sets[current.setIndex].reps {
                    updateRepsRight(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps)
                } else if side == .right, before.sets[current.setIndex].reps == before.sets[current.setIndex].repsRight {
                    updateReps(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps)
                }
                WatchTelemetryStore.append(WatchSetEvent(
                    date: .now, exerciseName: exercise.name, loggedReps: reps,
                    detectedReps: WatchSessionManager.shared.lastSetMeta.detected,
                    hrRecovery: WatchSessionManager.shared.lastSetMeta.recovery
                ))
                WatchSessionManager.shared.lastSetMeta = (nil, nil)
                WatchSessionManager.shared.lastSetSignals = nil
                pushWatchSnapshot()
                return
            }
        }

        let weakerSide: Int = {
            guard exercise.isUnilateral, let cur = exerciseStates[current.exerciseId],
                  cur.sets.indices.contains(current.setIndex) else { return reps }
            let s = cur.sets[current.setIndex]
            let left = firstSideIsLeft(cur) ? s.reps : reps
            let right = firstSideIsLeft(cur) ? reps : s.repsRight
            return UnilateralFlow.progressionReps(left: left, right: right)
        }()
        let isPR = !isWarmup && weightKg > 0 && isPersonalRecord(
            exerciseId: exercise.id, weightKg: weightKg, reps: weakerSide, context: context
        )

        updateWeight(exerciseId: current.exerciseId, setIndex: current.setIndex, weight: weightKg)
        if exercise.isUnilateral {
            // Second side: store it on the side that is still open, then finish the set below.
            if firstSideIsLeft(before) { updateRepsRight(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps) }
            else { updateReps(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps) }
        } else {
            updateReps(exerciseId: current.exerciseId, setIndex: current.setIndex, reps: reps)
        }
        toggleSet(exerciseId: current.exerciseId, setIndex: current.setIndex)

        let meta = WatchSessionManager.shared.lastSetMeta
        WatchSessionManager.shared.lastSetMeta = (nil, nil)
        if let signals = WatchSessionManager.shared.lastSetSignals,
           let loggedState = exerciseStates[current.exerciseId],
           loggedState.sets.indices.contains(current.setIndex) {
            watchSetSignals[loggedState.sets[current.setIndex].id] = signals
            coachRefresh(exerciseId: current.exerciseId, setIndex: current.setIndex)   // merge the wrist read into the one coach line
        }
        WatchSessionManager.shared.lastSetSignals = nil
        WatchTelemetryStore.append(WatchSetEvent(
            date: .now, exerciseName: exercise.name, loggedReps: reps,
            detectedReps: meta.detected, hrRecovery: meta.recovery
        ))

        // Sets logged on the wrist used to skip the rest timer entirely (only
        // the phone's own tap path started it), so the watch never showed REST.
        if !skipsRestTimer(afterExerciseId: exercise.id),
           let state = exerciseStates[current.exerciseId],
           state.sets.indices.contains(current.setIndex) {
            let logged = state.sets[current.setIndex]
            let smartRest = RestTimerManager.smartRest(
                for: exercise,
                history: RestTimerManager.shared.restHistory[exercise.id],
                currentHR: LiveHRManager.shared.currentBPM,
                peakHR: RestTimerManager.shared.peakBPM,
                lastSetRPE: logged.rpe,
                lastSetWeightKg: logged.weightKg,
                personal: RestTimerManager.personalization(from: appStateRef?.profile)
            )
            RestTimerManager.shared.start(
                seconds: smartRest,
                exerciseName: exercise.name,
                sessionColor: Color(hex: selectedDay.colorHex),
                profile: appStateRef?.profile,
                exerciseId: exercise.id,
                exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: exercise),
                lastSetRPE: logged.rpe
            )
        }

        if isPR {
            let useLbs = appStateRef?.profile.prefersLbs ?? false
            let w = WeightUnit.text(kg: weightKg, useLbs: useLbs)
            WatchSessionManager.shared.latestPR = (UUID().uuidString, "\(exercise.name): \(w) \(WeightUnit.label(useLbs)) × \(reps)", exercise.id, Date())
        }
        pushWatchSnapshot()
    }

    /// True when the first side of a one-sided exercise is the left one.
    private func firstSideIsLeft(_ st: ExerciseState) -> Bool { st.firstSide == .left }

    /// Estimated 1RM (Epley, reps capped at 12 — the formula drifts beyond
    /// that). A PR needs prior history for the lift; a first-ever log isn't one.
    /// Warm-ups never count. Assisted lifts and bodyweight lifts compare REAL load
    /// (body weight minus help), so less help is a record, not more.
    private func isPersonalRecord(exerciseId: String, weightKg: Double, reps: Int, context: ModelContext?) -> Bool {
        guard let context, reps > 0, reps <= 12 else { return false }
        let definition = effectiveExercises.first { $0.id == exerciseId }
        let profile = definition?.loadProfile ?? LoadProfile()
        let body = currentBodyKg
        func e1rm(_ w: Double, _ r: Int) -> Double {
            LoadMath.e1RMKg(entered: w, reps: r, repsRight: 0, isWarmUp: false, profile: profile, bodyKg: body)
        }
        let descriptor = FetchDescriptor<ExerciseLog>(predicate: #Predicate<ExerciseLog> { $0.exerciseId == exerciseId })
        let logs = (try? context.fetch(descriptor)) ?? []
        // QA Dec 31: only this person's own lifts count (records were compared across profiles).
        let pid = ActiveProfile.id
        var best = 0.0
        for log in logs where log.session?.profileId == pid {
            for s in log.sets where s.isCompleted && !s.isWarmUp && s.reps > 0 && s.reps <= 12 {
                best = max(best, s.e1RMKg)
            }
        }
        if let st = exerciseStates[exerciseId] {
            for s in st.sets where s.isCompleted && !s.isWarmup && s.reps > 0 && s.reps <= 12 {
                let r = definition?.isUnilateral == true
                    ? UnilateralFlow.progressionReps(left: s.reps, right: s.repsRight) : s.reps
                best = max(best, e1rm(s.weightKg, r))
            }
        }
        return best > 0 && e1rm(weightKg, reps) > best + 0.01
    }

    // MARK: Watch: warm-ups + notes

    /// Common ramp (≈50/70/85 % of the first working set for 5/3/2 reps) —
    /// a coaching convention, not a research-derived prescription. Only added
    /// to a weighted exercise that hasn't been started or warmed up yet.
    func addWarmupsFromWatch() {
        guard isSessionActive,
              let current = currentIncompleteSet(),
              var state = exerciseStates[current.exerciseId],
              state.definition.measurement == .weightedReps,
              !state.sets.contains(where: { $0.isCompleted || $0.isWarmup }),
              let working = state.sets.first?.weightKg, working >= 20 else { return }
        let prefersLbs = appStateRef?.profile.prefersLbs ?? false
        let profile = state.definition.loadProfile
        // A barbell warm-up cannot be lighter than the empty bar.
        let floorKg = profile.equipment == .barbell
            ? (prefersLbs ? WeightUnit.kg(fromLb: PlateMath.barLb) : 20.0) : 0.0
        func roundStep(_ v: Double) -> Double {
            max(floorKg, WeightUnit.snappedKg(v, useLbs: prefersLbs, kgStep: 2.5, lightDumbbell: profile.isPerHand))
        }
        let ramp: [(Double, Int)] = [(0.5, 5), (0.7, 3), (0.85, 2)]
        var warm: [SetState] = []
        for (pct, reps) in ramp {
            var s = SetState(setNumber: 0, weightKg: roundStep(working * pct), reps: reps)
            s.isWarmup = true
            s.setType = .warmup
            // Skip a step that lands on the same weight as the one before it (bar floor).
            if let last = warm.last, abs(last.weightKg - s.weightKg) < 0.001 { continue }
            warm.append(s)
        }
        state.sets = warm + state.sets
        for i in state.sets.indices { state.sets[i].setNumber = i + 1 }
        exerciseStates[current.exerciseId] = state
        pushWatchSnapshot()
    }

    /// QA Dec 31: the day code sent with the Watch plan (an empty workout is "free", like its saved session).
    var watchPlanDayCode: String { isEmptyWorkout ? "free" : selectedDay.code }

    /// Today's plan for the watch, so it can run the workout with no phone nearby.
    func watchPlanPayload() -> [[String: Any]] {
        effectiveExercises.map { ex in
            [
                "id": ex.id,
                "name": ex.name,
                "sets": exerciseStates[ex.id]?.sets.count ?? ex.sets,
                "weightKg": suggestedWeight(for: ex),
                "reps": suggestedReps(for: ex),
                "measurementRaw": ex.measurement.rawValue,
                "muscle": ex.muscleGroup,
            ]
        }
    }

    /// Imports a workout the watch ran fully offline. Idempotent by session id.
    static func importOfflineSession(_ p: [String: Any], context: ModelContext) {
        guard let sid = p["sessionId"] as? String,
              let rows = p["sets"] as? [[String: Any]], !rows.isEmpty else { return }
        let key = "paya_imported_offline_sessions"
        var seen = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !seen.contains(sid) else { return }
        seen.append(sid)
        UserDefaults.standard.set(Array(seen.suffix(50)), forKey: key)

        let start = p["start"] as? Date ?? .now
        // QA Dec 31: history is looked up by the day CODE, so a Watch-only workout saved under the
        // day's NAME was never found as "last time". Save it under the program day's code.
        let dayName = p["dayName"] as? String ?? "Workout"
        let session = TrainingSession(
            sessionType: offlineDayCode(payload: p, dayName: dayName, rows: rows, context: context),
            date: start,
            durationMinutes: Int((p["durationSec"] as? Double ?? 0) / 60),
            isCompleted: true,
            notes: Tr.t("Logged on Apple Watch without the phone."),
            sessionAvgHR: p["avgHR"] as? Int
        )
        session.profileId = ActiveProfile.id
        context.insert(session)

        var order: [String: ExerciseLog] = [:]
        var idx = 0
        for row in rows {
            let exId = row["exerciseId"] as? String ?? UUID().uuidString
            let log: ExerciseLog
            if let existing = order[exId] { log = existing } else {
                log = ExerciseLog(
                    exerciseId: exId,
                    exerciseName: row["name"] as? String ?? "Exercise",
                    orderIndex: idx,
                    muscleGroup: row["muscle"] as? String ?? ""
                )
                context.insert(log)
                log.session = session
                order[exId] = log
                idx += 1
            }
            let set = SetLog(
                setNumber: row["setNumber"] as? Int ?? (log.sets.count + 1),
                weightKg: row["weightKg"] as? Double ?? 0,
                reps: row["reps"] as? Int ?? 0,
                isCompleted: true,
                rpe: 0, peakHR: nil, avgHR: nil, endHR: nil
            )
            context.insert(set)
            set.exercise = log
        }
        try? context.save()
    }

    /// QA Dec 31: the day code for a Watch-only workout. 1) "dayCode" when the Watch sends it,
    /// 2) the day whose name matches (raw or as shown on the Watch), 3) the day holding most of the
    /// logged exercise ids, 4) an empty workout ("free"), 5) the old behaviour: the name.
    private static func offlineDayCode(payload p: [String: Any], dayName: String,
                                       rows: [[String: Any]], context: ModelContext) -> String {
        if let code = p["dayCode"] as? String, !code.isEmpty { return code }
        let days = TrainingDayStore.allSnapshots(context: context)
        if days.contains(where: { $0.code == dayName }) { return dayName }
        if let day = days.first(where: { $0.name == dayName || DayText.name($0.name) == dayName }) { return day.code }
        let ids = Set(rows.compactMap { $0["exerciseId"] as? String })
        if !ids.isEmpty {
            var best: (code: String, hits: Int)? = nil
            for day in days {
                let hits = CustomSessionStore.effectiveExercises(forCode: day.code, context: context)
                    .filter { ids.contains($0.id) }.count
                if hits > (best?.hits ?? 0) { best = (code: day.code, hits: hits) }
            }
            if let best { return best.code }
            if ids.allSatisfy({ $0.hasPrefix("user_free_") }) { return "free" }
        }
        return dayName
    }

    // MARK: Supersets (user-created, remembered per training day)

    private func supersetKey() -> String { "paya_superset_pairs_\(selectedDay.code)" }

    /// Re-applies the user's saved pairings for this day on top of the program.
    private func applySupersetPreferences() {
        guard let saved = UserDefaults.standard.dictionary(forKey: supersetKey()) as? [String: Int], !saved.isEmpty else { return }
        for i in effectiveExercises.indices {
            if let g = saved[effectiveExercises[i].id] { effectiveExercises[i].supersetGroup = g }
        }
    }

    func isSupersetWithNext(exerciseId: String) -> Bool {
        // QA Dec 31: the next card on screen (orderedExercises), not the next one in the program.
        let order = orderedExercises
        guard let i = order.firstIndex(where: { $0.id == exerciseId }),
              i + 1 < order.count,
              let g = order[i].supersetGroup else { return false }
        return order[i + 1].supersetGroup == g
    }

    /// Links this exercise with the next one (alternating sets, no rest between
    /// the pair) or unlinks them. Remembered for this training day.
    func toggleSupersetWithNext(exerciseId: String) {
        // QA Dec 31: pair with the next card the screen shows (orderedExercises); edit by index in the program list.
        let order = orderedExercises
        guard let oi = order.firstIndex(where: { $0.id == exerciseId }), oi + 1 < order.count,
              let i = effectiveExercises.firstIndex(where: { $0.id == exerciseId }),
              let n = effectiveExercises.firstIndex(where: { $0.id == order[oi + 1].id }) else { return }
        var saved = (UserDefaults.standard.dictionary(forKey: supersetKey()) as? [String: Int]) ?? [:]
        if isSupersetWithNext(exerciseId: exerciseId) {
            let g = effectiveExercises[i].supersetGroup
            effectiveExercises[i].supersetGroup = nil
            saved[effectiveExercises[i].id] = nil
            // Drop the partner too if it was only in this pair.
            if let g, effectiveExercises.filter({ $0.supersetGroup == g }).count == 1,
               let j = effectiveExercises.firstIndex(where: { $0.supersetGroup == g }) {
                effectiveExercises[j].supersetGroup = nil
                saved[effectiveExercises[j].id] = nil
            }
        } else {
            let g = effectiveExercises[i].supersetGroup
                ?? effectiveExercises[n].supersetGroup
                ?? ((effectiveExercises.compactMap(\.supersetGroup).max() ?? 0) + 1)
            effectiveExercises[i].supersetGroup = g
            effectiveExercises[n].supersetGroup = g
            saved[effectiveExercises[i].id] = g
            saved[effectiveExercises[n].id] = g
        }
        UserDefaults.standard.set(saved, forKey: supersetKey())
        Haptics.light()
        if isSessionActive { pushWatchSnapshot() }
    }

    func appendWatchNote(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSessionActive, !clean.isEmpty, let current = activeExerciseForDisplay(),
              let state = exerciseStates[current.exerciseId] else { return }
        updateNote(exerciseId: current.exerciseId, note: state.note.isEmpty ? clean : state.note + "\n" + clean)
    }

    // MARK: - Complete Session

    // MARK: - Heart-rate series (HealthKit-backed)

    /// Session HR rebuilt from HealthKit (watch records continuously) merged with the in-app
    /// buffer. Set by `refreshResolvedHR()`; nil until the first resolve finishes.
    var resolvedHR: HRSeriesBuilder.Series?

    /// The best series available right now: the HealthKit-backed one, else the in-app buffer only.
    var currentHRSeries: HRSeriesBuilder.Series {
        if let r = resolvedHR { return r }
        let start = sessionStartTime ?? Date()
        return HRSeriesBuilder.build(start: start, end: Date(),
                                     intervalSeconds: HRSampleBuffer.shared.sessionSamplingIntervalSeconds,
                                     healthKit: [], buffer: HRSampleBuffer.shared.timedSessionSamples)
    }

    /// (Re)builds `resolvedHR` for [sessionStart, now]. Safe to call repeatedly.
    func refreshResolvedHR() async {
        guard let start = sessionStartTime else { return }
        let end = Date()
        let series = await HRSeriesService.resolve(
            start: start, end: end,
            intervalSeconds: HRSampleBuffer.shared.sessionSamplingIntervalSeconds,
            buffer: HRSampleBuffer.shared.timedSessionSamples)
        resolvedHR = series
    }

    /// Returns true when a workout was saved (QA Dec 31: false when nothing was saved, so callers
    /// don't show the celebration).
    @discardableResult
    func completeSession(context: ModelContext) -> Bool {
        // Dec 30: after an empty workout, the day's own plan comes back.
        defer { if isEmptyWorkout { isEmptyWorkout = false; buildExerciseStates(context: context) } }
        BehaviourLog.record("workoutFinish", "session")
        // Re-entry guard: the finish button, the confirm sheet and the watch "end" signal all
        // call this. A second call used to insert a second copy of the same workout, which
        // doubled every count, total and calorie number downstream.
        guard isSessionActive, !isFinishingSession else { return false }
        isFinishingSession = true
        defer { isFinishingSession = false }
        // QA Dec 31: a workout with no completed set was saved and counted toward streak / week.
        // Finishing it now takes the same path as Discard: nothing is saved.
        guard exerciseStates.values.contains(where: { $0.completedSetsCount > 0 }) else {
            DebugLog.log("session", "Finish with 0 completed sets: discarded, nothing saved")
            completedSession = nil
            if let appState = appStateRef {
                discardSession(appState: appState)
            } else {
                // No AppState link (should not happen): close the session the same way Discard does.
                ActiveSessionStore.clear()
                isSessionActive = false
                isSessionPaused = false
                sessionStartTime = nil
                pausedElapsed = 0
                pauseStartTime = nil
                RestTimerManager.shared.stop()
                HRSampleBuffer.shared.stopSampling()
                HRSampleBuffer.shared.clearSessionSamples()
                LiveHRManager.shared.stopHealthKitFallback()
                PhoneWorkoutHR.shared.stop()
                WatchSessionManager.shared.pushSessionSnapshot(nil)
                LiveActivityManager.shared.end()
                FocusModeManager.shared.disableShield()
            }
            return false
        }
        // Was missing entirely — only discardSession() stopped the rest
        // timer, so finishing a session while a rest countdown was still
        // running (a very normal thing to do — the last set's rest doesn't
        // need to finish before you tap Finish) left it active for
        // whatever came next, including a brand-new session.
        RestTimerManager.shared.stop()

        // Prefer the HealthKit-backed series (the phone timer stops when locked); fall back
        // to the in-app buffer. A background refine below upgrades it if HealthKit lagged.
        let sessionStart = sessionStartTime
        let series = currentHRSeries
        let samples = series.samples
        let interval = series.intervalSeconds
        let restingForHR = recoveryContext.restingHR ?? 60
        let report = SessionStrainCalculator.computeStrain(
                    hrSamples: samples,
                    intervalSeconds: interval,
                    maxHR: LiveHRManager.shared.maxHR,
                    restingHR: recoveryContext.restingHR ?? 60
                )

        // QA Dec 31: forgot to tap Finish. More than 60 min after the last done set, the workout
        // ends 3 min after that set (not hours later), and the duration is counted up to there.
        var sessionEnd = Date()
        var savedMinutes = sessionDurationMinutes
        let lastSetAt = exerciseStates.values
            .flatMap { $0.sets }
            .filter { $0.isCompleted }
            .compactMap { $0.completedAt }
            .max()
        if let lastSetAt, sessionEnd.timeIntervalSince(lastSetAt) > 60 * 60 {
            sessionEnd = lastSetAt.addingTimeInterval(3 * 60)
            if let start = sessionStartTime {
                let active = max(60, sessionEnd.timeIntervalSince(start) - pausedElapsed)
                savedMinutes = min(savedMinutes, Int(active / 60))
            }
            DebugLog.log("session", "Finish long after the last set: ended at last set + 3 min")
        }

        let session = TrainingSession(
            sessionType: isEmptyWorkout ? "free" : selectedDay.code,   // Dec 30: empty workout
            date: sessionEnd,   // QA Dec 31: end time (HRSeries.refineSaved reads date as the end)
            durationMinutes: savedMinutes,
            isCompleted: true,
            notes: "",
            isFlareDay: isFlareDay,
            hrSamples: samples.isEmpty ? nil : samples,
            hrSampleIntervalSeconds: interval,
            sessionPeakHR: report.peakHR,
            sessionAvgHR: report.avgHR,
            sessionTrimpScore: report.trimpScore > 0 ? report.trimpScore : nil,
            hrRecovery60: SessionStrainCalculator.hrRecovery60(samples: samples, intervalSeconds: interval)
        )
        if session.profileId == nil { session.profileId = ActiveProfile.id }
        context.insert(session)
        recordEffortHistory(sessionId: session.id)   // so the saved session can show its Effort quality line later
        coachFinishSession(sessionId: session.id)    // top coach notes per exercise for the session summary

        // Sort exercises by actual completion time so the saved order
        // reflects HOW the user did the session, not the static program
        // order. This powers dynamic reordering in future sessions.
        let completedExercises: [(ExerciseDefinition, ExerciseState)] = effectiveExercises
            .compactMap { ex in
                guard let state = exerciseStates[ex.id],
                      state.sets.contains(where: { $0.isCompleted }) else { return nil }
                return (ex, state)
            }
            .sorted { a, b in
                let tA = a.1.firstCompletedAt ?? .distantFuture
                let tB = b.1.firstCompletedAt ?? .distantFuture
                return tA < tB
            }

        var orderIndex = 0
        for (exercise, state) in completedExercises {

            let exerciseLog = ExerciseLog(
                exerciseId: exercise.id,
                exerciseName: exercise.name,
                orderIndex: orderIndex,
                muscleGroup: exercise.muscleGroup
            )
            exerciseLog.note = state.note
            exerciseLog.cableAttachment = state.cableAttachment?.rawValue
            exerciseLog.cablePosition = state.cablePosition?.rawValue
            // How the weight was meant, saved with the log so it never has to be guessed again.
            let loadProfile = exercise.loadProfile
            exerciseLog.equipmentRaw = loadProfile.equipment.rawValue
            exerciseLog.loadEntryRaw = loadProfile.entry.rawValue
            exerciseLog.isUnilateral = loadProfile.isUnilateral
            exerciseLog.cableFactor = ExerciseSetupStore.pulley(for: exercise.name).factor
            context.insert(exerciseLog)
            exerciseLog.session = session
            let bodyAtLog = currentBodyKg

            for setState in state.sets {
                let setLog = SetLog(
                    setNumber: setState.setNumber,
                    weightKg: setState.weightKg,
                    reps: setState.reps,
                    isCompleted: setState.isCompleted,
                    rpe: setState.rpe,
                    peakHR: setState.peakHR,
                    avgHR: setState.avgHR,
                    endHR: setState.endHR
                )
                setLog.restBeforeSeconds = setState.restBeforeSeconds
                setLog.completedAt = setState.completedAt
                setLog.isWarmUp = setState.isWarmup || setState.setType == .warmup
                setLog.setTypeRaw = setState.setType == .working ? "" : setState.setType.rawValue
                setLog.repsRight = loadProfile.isUnilateral ? max(0, setState.repsRight) : 0
                setLog.bodyKg = bodyAtLog
                context.insert(setLog)
                setLog.exercise = exerciseLog
            }

            orderIndex += 1
        }

        // QA Dec 31: the crash-recovery copy was cleared even when the save failed, so a failed
        // save lost the whole workout. Now it is cleared only after the workout is really saved.
        do {
            try context.save()
            ActiveSessionStore.clear()
        } catch {
            DebugLog.log("session", "Workout save failed, recovery copy kept: \(error.localizedDescription)")
        }

        completedSession = session
        showCompletionSheet = true
        isSessionActive = false
        if let profile = appStateRef?.profile {
            NotificationManager.shared.schedulePostWorkoutNutritionReminder(context: context, profile: profile)
        }
        appStateRef?.endSession()
        appStateRef = nil
        let bufferTail = HRSampleBuffer.shared.timedSessionSamples
        HRSampleBuffer.shared.stopSampling()
        HRSampleBuffer.shared.clearSessionSamples()
        resolvedHR = nil
        LiveHRManager.shared.stopHealthKitFallback()
        PhoneWorkoutHR.shared.stop()   // N20
        WatchSessionManager.shared.pushSessionSnapshot(nil)
        LiveActivityManager.shared.end()
        FocusModeManager.shared.disableShield()
        // Backlog T5 A: after-workout supplements and medicines get a reminder 5 min from now.
        DoseAnchors.workoutFinished(context: context)
        // Backlog NC: 1 held notification now, supplements 30 min after (15 A), water if low (16 A).
        Task { await NotificationEvents.workoutEnded(context: SharedModelContainer.shared.mainContext) }

        // HealthKit can lag a few seconds behind the end of a watch workout: re-pull the
        // full window and upgrade the saved numbers if coverage improved.
        if let start = sessionStart {
            let saved = session
            let end = sessionEnd   // QA Dec 31: same end as the saved workout
            Task { @MainActor in
                let better = await HRSeriesService.resolve(
                    start: start, end: end, intervalSeconds: interval, buffer: bufferTail, retries: 3)
                if better.coveredBuckets > saved.hrSamples?.filter({ $0 > 0 }).count ?? 0 {
                    HRSeriesService.apply(better, to: saved,
                                          maxHR: LiveHRManager.shared.maxHR, restingHR: restingForHR)
                    try? context.save()
                }
            }
        }
        return true   // QA Dec 31
    }

    // MARK: - Session Persistence

    /// Creates a snapshot of the current session state for persistence.
    func createSessionSnapshot() -> ActiveSessionSnapshot? {
        guard isSessionActive, let start = sessionStartTime else { return nil }

        let exerciseSnapshots: [ActiveSessionSnapshot.ExerciseSnapshot] = effectiveExercises.compactMap { exercise in
            guard let state = exerciseStates[exercise.id] else { return nil }
            let setSnapshots = state.sets.map { s in
                ActiveSessionSnapshot.SetSnapshot(
                    setNumber: s.setNumber,
                    weightKg: s.weightKg,
                    reps: s.reps,
                    isCompleted: s.isCompleted,
                    isWarmup: s.isWarmup,
                    setTypeRaw: s.setType.rawValue,
                    rpe: s.rpe,
                    peakHR: s.peakHR,
                    avgHR: s.avgHR,
                    endHR: s.endHR,
                    repsRight: s.repsRight,
                    sidesDone: s.sidesDone,
                    restBeforeSeconds: s.restBeforeSeconds,
                    completedAt: s.completedAt
                )
            }
            return ActiveSessionSnapshot.ExerciseSnapshot(
                id: exercise.id,
                name: exercise.name,
                muscleGroup: exercise.muscleGroup,
                note: state.note,
                cableAttachment: state.cableAttachment?.rawValue,
                cablePosition: state.cablePosition?.rawValue,
                isExpanded: state.isExpanded,
                sets: setSnapshots,
                firstSideRaw: state.firstSide.rawValue
            )
        }

        return ActiveSessionSnapshot(
            sessionTypeCode: isEmptyWorkout ? "free" : selectedDay.code,   // Dec 30: empty workout
            sessionLabel: sessionTitle,
            startTime: start,
            pausedElapsed: pausedElapsed,
            isPaused: isSessionPaused,
            isSimpleMode: isSimpleMode,
            isFlareDay: isFlareDay,
            exercises: exerciseSnapshots,
            pauseStartedAt: isSessionPaused ? pauseStartTime : nil   // QA Dec 31: so Resume works after a restart
        )
    }

    /// Persists current session state to disk. Call on every meaningful
    /// change (set toggle, weight edit, rep edit, background).
    func persistSession() {
        guard let snapshot = createSessionSnapshot() else { return }
        ActiveSessionStore.save(snapshot)
    }

    /// Restores an active session from a persisted snapshot.
    /// Returns true if a session was restored.
    private func snapshotHasLoggedSets(_ id: String, _ snap: ActiveSessionSnapshot) -> Bool {
        snap.exercises.first { $0.id == id }?.sets.contains { $0.isCompleted } ?? false
    }

    @discardableResult
    func restoreSession(appState: AppState, context: ModelContext) -> Bool {
        guard let snapshot = ActiveSessionStore.load() else { return false }
        coachContext = context
        let dayBeforeRestore = selectedDay.code   // QA Dec 31: reload "last time" if the restore switches day

        // Verify the snapshot isn't stale (6 h empty, 24 h with logged sets: QA Dec 31)
        guard Date().timeIntervalSince(snapshot.startTime) < snapshot.restoreWindow else {
            ActiveSessionStore.clear()
            return false
        }

        if snapshot.sessionTypeCode == "free" {
            // Dec 30: an empty workout has no program to rebuild from, so its moves come back from the snapshot.
            isEmptyWorkout = true
            effectiveExercises = []
            exerciseStates = [:]
            let library = ExerciseDatabase.shared.exercises
            for saved in snapshot.exercises {
                if let lib = library.first(where: { $0.name == saved.name }) ?? ExerciseLibraryMatcher.match(name: saved.name) {
                    _ = addExerciseForToday(lib, context: nil)
                }
            }
        } else {
        // Select the matching day
        if let matchingDay = availableDays.first(where: { $0.code == snapshot.sessionTypeCode }) {
            selectedDay = matchingDay
        }

        // Rebuild exercise list for this day
        effectiveExercises = CustomSessionStore.effectiveExercises(
            forCode: snapshot.sessionTypeCode,
            context: context
        )
        let removedToday = removedTodayIds
        if !removedToday.isEmpty {
            effectiveExercises.removeAll { removedToday.contains($0.id) && !(snapshotHasLoggedSets($0.id, snapshot)) }
        }
        // QA Dec 31: only the moves that were in the saved workout come back. Moves cut by the time
        // budget or quick mode used to return with fresh sets after a relaunch.
        if !snapshot.exercises.isEmpty {
            let savedIds = Set(snapshot.exercises.map(\.id))
            effectiveExercises.removeAll { !savedIds.contains($0.id) }
        }
        }
        applySupersetPreferences()

        // Restore session state
        isSessionActive = true
        isSessionPaused = snapshot.isPaused
        isSimpleMode = snapshot.isSimpleMode
        sessionStartTime = snapshot.startTime
        pausedElapsed = snapshot.pausedElapsed
        // QA Dec 31: bring back when the pause began (older saves don't have it: count the pause from now).
        pauseStartTime = snapshot.isPaused ? (snapshot.pauseStartedAt ?? Date()) : nil
        isFlareDay = snapshot.isFlareDay
        appStateRef = appState

        // Rebuild exercise states from snapshot, matching by exercise ID
        exerciseStates = [:]
        let snapshotMap = Dictionary(snapshot.exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        for exercise in effectiveExercises {
            if let saved = snapshotMap[exercise.id] {
                // Restore user-entered data from snapshot
                let sets = saved.sets.map { s in
                    SetState(
                        setNumber: s.setNumber,
                        weightKg: s.weightKg,
                        reps: s.reps,
                        isCompleted: s.isCompleted,
                        isWarmup: s.isWarmup,
                        setType: SetType(rawValue: s.setTypeRaw) ?? .working,
                        rpe: s.rpe,
                        peakHR: s.peakHR,
                        avgHR: s.avgHR,
                        endHR: s.endHR,
                        restBeforeSeconds: s.restBeforeSeconds,
                        completedAt: s.completedAt,
                        repsRight: s.repsRight ?? 0,
                        sidesDone: s.sidesDone ?? 0
                    )
                }
                var restored = ExerciseState(
                    id: exercise.id,
                    definition: exercise,
                    sets: sets,
                    isExpanded: saved.isExpanded,
                    note: saved.note,
                    cableAttachment: saved.cableAttachment.flatMap { CableAttachment(rawValue: $0) },
                    cablePosition: saved.cablePosition.flatMap { CablePosition(rawValue: $0) }
                )
                restored.firstSide = saved.firstSideRaw.flatMap { BodySide(rawValue: $0) }
                    ?? ExerciseSetupStore.firstSide(for: exercise.name)
                restored.firstCompletedAt = saved.sets.compactMap(\.completedAt).min()
                exerciseStates[exercise.id] = restored
            } else {
                // Exercise wasn't in the snapshot (program changed?) — use fresh state
                let suggested = suggestedWeight(for: exercise)
                let suggestedRepCount = suggestedReps(for: exercise)
                let sets = (1...max(1, exercise.sets)).map { i in   // QA Dec 31: 0 sets crashed the range
                    SetState(setNumber: i, weightKg: suggested, reps: suggestedRepCount)
                }
                exerciseStates[exercise.id] = ExerciseState(
                    id: exercise.id,
                    definition: exercise,
                    sets: sets,
                    cableAttachment: CableAttachment.infer(from: exercise.name),
                    cablePosition: CablePosition.infer(from: exercise.name)
                )
            }
        }

        // Also restore exercises from snapshot that aren't in the program
        // (mid-session additions via addExerciseForToday)
        for saved in snapshot.exercises {
            guard !effectiveExercises.contains(where: { $0.id == saved.id }) else { continue }
            // Re-create the definition for mid-session additions
            let definition = ExerciseDefinition(
                id: saved.id,
                name: saved.name,
                type: .isolation,
                sets: saved.sets.count,
                repRange: .tenToTwelve,
                startWeightKg: saved.sets.first?.weightKg ?? 0,
                progressionNote: Tr.t("Restored from saved session"),
                isJointSensitive: false,
                specialProgressionRule: nil,
                alternativeExercise: nil,
                muscleGroup: saved.muscleGroup,
                gifURL: nil,
                alternativeGifURL: nil
            )
            effectiveExercises.append(definition)
            let sets = saved.sets.map { s in
                SetState(
                    setNumber: s.setNumber,
                    weightKg: s.weightKg,
                    reps: s.reps,
                    isCompleted: s.isCompleted,
                    isWarmup: s.isWarmup,
                    setType: SetType(rawValue: s.setTypeRaw) ?? .working,
                    rpe: s.rpe,
                    peakHR: s.peakHR,
                    avgHR: s.avgHR,
                    endHR: s.endHR,
                    restBeforeSeconds: s.restBeforeSeconds,
                    completedAt: s.completedAt,
                    repsRight: s.repsRight ?? 0,
                    sidesDone: s.sidesDone ?? 0
                )
            }
            exerciseStates[saved.id] = ExerciseState(
                id: saved.id,
                definition: definition,
                sets: sets,
                isExpanded: saved.isExpanded,
                note: saved.note,
                cableAttachment: saved.cableAttachment.flatMap { CableAttachment(rawValue: $0) },
                cablePosition: saved.cablePosition.flatMap { CablePosition(rawValue: $0) }
            )
        }

        // QA Dec 31: keep the saved workout's order (it includes moves added or moved mid-workout).
        let savedOrder = Dictionary(snapshot.exercises.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
        effectiveExercises = effectiveExercises.enumerated()
            .sorted { a, b in
                let ka = savedOrder[a.element.id] ?? Int.max
                let kb = savedOrder[b.element.id] ?? Int.max
                return ka != kb ? ka < kb : a.offset < b.offset
            }
            .map(\.element)

        // QA Dec 31: configure() loaded "last time" for TODAY's planned day. A restore that switched
        // day must load that day's history (buildExerciseStates inside it is a no-op while active).
        if !isEmptyWorkout, selectedDay.code != dayBeforeRestore {
            loadPreviousSession(context: context)
        }

        // Sync AppState
        appState.startSession()
        appState.sessionStartTime = snapshot.startTime
        appState.isSessionPaused = snapshot.isPaused
        pushProgressToAppState()   // QA Dec 31: also moves the floating bar clock past paused time

        // Reconnect peripherals
        BLEHeartRateManager.shared.attemptAutoReconnect()
        if !snapshot.isPaused {
            HRSampleBuffer.shared.startSampling()
        }
        LiveHRManager.shared.startHealthKitFallback()

        return true
    }
}
