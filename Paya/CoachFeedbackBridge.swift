import SwiftUI
import SwiftData

// MARK: - Coaching feedback: glue between TrainViewModel and CoachFeedbackEngine
//
// Stored state lives on TrainViewModel (extensions cannot hold it); everything else is here.
// Hooks: toggleSet (log / undo), updateRPE, logSetFromWatch (watch effort merge),
// completeSession (coach notes), discardSession / buildExerciseStates (reset).

struct CoachBanner: Equatable {
    let id: UUID                 // SetState.id of the logged set
    let exerciseId: String
    let comment: CoachFeedbackEngine.Comment
}

struct CoachLogEntry {
    let setId: UUID
    let exerciseId: String
    let exerciseName: String
    let comment: CoachFeedbackEngine.Comment
}

struct CoachHistory {
    var bestE1RM = 0.0
    var bestReps = 0
    var hasHistory = false
}

extension TrainViewModel {

    // MARK: Shared progression rule (single source of truth for "next time")

    /// The app's double-progression rule: every planned set completed AND every set at the top
    /// weight reached the top of the rep range -> add the increment (assisted lifts reduce
    /// assistance instead). Used by `loadPreviousSession` (next session's suggested weight) and by
    /// the exercise summary's "Next time", so they can never disagree.
    static func nextTimeProgression(sets: [(weight: Double, reps: Int)], plannedSets: Int, repMax: Int,
                                    increment: Double, isAssisted: Bool) -> (nextWeight: Double, allHit: Bool) {
        // Assisted lifts: the working weight is the LEAST help used, and progress means LESS help.
        let top = (isAssisted ? sets.map(\.weight).min() : sets.map(\.weight).max()) ?? 0
        let allCompleted = sets.count >= plannedSets
        // EVERY working set must reach the top of the range. Checking only the heaviest sets said
        // "all sets hit the top, add weight" after a 10/6/5 session where only set 1 did.
        let allHitTop = !sets.isEmpty && sets.allSatisfy { $0.reps >= repMax }
        guard allCompleted && allHitTop else { return (top, false) }
        return (isAssisted ? max(0, top - increment) : top + increment, true)
    }

    // MARK: Inputs

    private var coachLevel: CoachLevel { isSimpleMode ? .beginner : CoachSettings.level }

    private func coachMeasure(_ ex: ExerciseDefinition) -> CoachFeedbackEngine.Measure {
        if ex.measurement == .timed { return .timed }
        return showsWeightField(for: ex) ? .weighted : .bodyweight
    }

    func coachHistory(for ex: ExerciseDefinition) -> CoachHistory {
        if let cached = coachHistoryCache[ex.id] { return cached }
        var h = CoachHistory()
        if let context = coachContext {
            let id = ex.id
            let wanted = TrainViewModel.normalizeExerciseName(ex.name)
            let pid = ActiveProfile.id
            // Profile-scoped sessions, matched by id OR similar name (Butterfly = Pec Deck).
            let sDescriptor = FetchDescriptor<TrainingSession>(
                predicate: #Predicate<TrainingSession> { $0.isCompleted && $0.profileId == pid })
            let logs = ((try? context.fetch(sDescriptor)) ?? []).flatMap { $0.exercises }
                .filter { $0.exerciseId == id || TrainViewModel.normalizeExerciseName($0.exerciseName) == wanted }
            for log in logs {
                for s in log.sets where s.isCompleted && !s.isWarmUp && s.reps > 0 {
                    h.hasHistory = true
                    let r = UnilateralFlow.progressionReps(left: s.reps, right: s.repsRight)
                    h.bestReps = max(h.bestReps, r)
                    if s.weightKg > 0, r <= 12 { h.bestE1RM = max(h.bestE1RM, CoachFeedbackEngine.epley(s.weightKg, r)) }
                }
            }
        }
        if previousData(for: ex) != nil || h.bestE1RM > 0 || h.bestReps > 0 { h.hasHistory = true }
        coachHistoryCache[ex.id] = h
        return h
    }

    /// Reps the coach reasons about: for one-sided sets the WEAKER side.
    private func coachReps(_ set: SetState, _ ex: ExerciseDefinition) -> Int {
        ex.isUnilateral ? UnilateralFlow.progressionReps(left: set.reps, right: set.repsRight) : set.reps
    }

    private func coachWorking(_ st: ExerciseState) -> [(index: Int, set: SetState)] {
        st.sets.enumerated().filter { !$0.element.isWarmup && $0.element.setType != .warmup }
            .map { (index: $0.offset, set: $0.element) }
    }

    private func coachInput(for st: ExerciseState, setIndex: Int) -> CoachFeedbackEngine.Input? {
        let ex = st.definition
        guard st.sets.indices.contains(setIndex) else { return nil }
        let set = st.sets[setIndex]
        guard !set.isWarmup, set.setType != .warmup, set.setType != .dropSet else { return nil }
        let working = coachWorking(st)
        guard let pos = working.firstIndex(where: { $0.index == setIndex }) else { return nil }
        let measure = coachMeasure(ex)
        let hist = coachHistory(for: ex)
        let prior = working[..<pos].filter { $0.set.isCompleted }
            .map { CoachFeedbackEngine.SetPoint(weightKg: $0.set.weightKg, reps: coachReps($0.set, ex)) }
        let nextW = working[(pos + 1)...].first { !$0.set.isCompleted }?.set.weightKg
        let note = st.note.lowercased()
        var input = CoachFeedbackEngine.Input(
            weightKg: set.weightKg, reps: coachReps(set, ex), rpe: set.rpe, isWarmup: false, measure: measure,
            repMin: ex.repRange.min, repMax: ex.repRange.max,
            setNumber: pos + 1, totalSets: working.count,
            priorSets: prior, previousSets: previousData(for: ex)?.sets ?? [],
            bestE1RM: hist.bestE1RM, bestReps: hist.bestReps, hasHistory: hist.hasHistory,
            nextSetWeightKg: nextW, incrementKg: ex.repRange.increment,
            isAssisted: AssistedExerciseDetector.isAssisted(name: ex.name),
            painFlag: ["pain", "hurt", "ağr", "ağrı", "боль"].contains { note.contains($0) },
            useLbs: appStateRef?.profile.prefersLbs ?? false, level: coachLevel)
        if let r = effortCheck(exerciseId: ex.id, setIndex: setIndex), r.confidence != .low {
            input.watchNote = r.chip
        }
        return input
    }

    // MARK: Hooks

    /// Called from toggleSet once a set has just become completed.
    func coachSetLogged(exerciseId: String, setIndex: Int) {
        guard CoachSettings.isEnabled, let st = exerciseStates[exerciseId],
              st.sets.indices.contains(setIndex) else { return }
        coachPublishComment(for: st, setIndex: setIndex)
        // Rebuild on every change once a summary exists, so an extra or edited set is never dropped.
        if st.allSetsCompleted || coachSummaries[exerciseId] != nil { coachBuildSummary(for: st) }
    }

    /// Called when the user un-logs a set (undo / toggle off).
    func coachSetUndone(exerciseId: String, setIndex: Int) {
        guard let st = exerciseStates[exerciseId], st.sets.indices.contains(setIndex) else { return }
        let id = st.sets[setIndex].id
        coachLog.removeAll { $0.setId == id }
        if coachBanner?.id == id { coachBanner = nil; WatchSessionManager.shared.coachLine = nil }
        if coachSummaries[exerciseId] != nil {
            coachSummaries[exerciseId] = nil
            if coachLatestSummaryId == exerciseId { coachLatestSummaryId = nil }
        }
    }

    /// RPE arrives after logging, and a watch effort read arrives after toggleSet on the watch path.
    func coachRefresh(exerciseId: String, setIndex: Int) {
        guard CoachSettings.isEnabled, let st = exerciseStates[exerciseId],
              st.sets.indices.contains(setIndex), st.sets[setIndex].isCompleted else { return }
        coachPublishComment(for: st, setIndex: setIndex)
        if st.allSetsCompleted || coachSummaries[exerciseId] != nil { coachBuildSummary(for: st) }
    }

    private func coachPublishComment(for st: ExerciseState, setIndex: Int) {
        guard st.sets.indices.contains(setIndex) else { return }   // Jan 2 crash sweep
        let set = st.sets[setIndex]
        guard let input = coachInput(for: st, setIndex: setIndex),
              let comment = CoachFeedbackEngine.comment(input) else {
            coachBanner = nil
            WatchSessionManager.shared.coachLine = nil
            return
        }
        coachLog.removeAll { $0.setId == set.id }
        coachLog.append(CoachLogEntry(setId: set.id, exerciseId: st.id, exerciseName: st.definition.name, comment: comment))
        let banner = CoachBanner(id: set.id, exerciseId: st.id, comment: comment)
        withAnimation(.easeOut(duration: 0.2)) { coachBanner = banner }
        WatchSessionManager.shared.coachLine = CoachFeedbackEngine.watchLine(comment.kind)
        coachBannerTask?.cancel()
        coachBannerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled, let self, self.coachBanner?.id == banner.id else { return }
            withAnimation(.easeOut(duration: 0.4)) { self.coachBanner = nil }
            WatchSessionManager.shared.coachLine = nil
            self.pushWatchSnapshot()
        }
    }

    private func coachBuildSummary(for st: ExerciseState) {
        let ex = st.definition
        let working = coachWorking(st).filter { $0.set.isCompleted }
        let points = working.map { CoachFeedbackEngine.SetPoint(weightKg: $0.set.weightKg, reps: coachReps($0.set, ex)) }
        let hist = coachHistory(for: ex)
        let assisted = AssistedExerciseDetector.isAssisted(name: ex.name)
        let progression = Self.nextTimeProgression(
            sets: points.map { ($0.weightKg, $0.reps) }, plannedSets: ex.sets, repMax: ex.repRange.max,
            increment: ex.stepKg, isAssisted: assisted)
        let input = CoachFeedbackEngine.SummaryInput(
            exerciseName: ex.name, sets: points, previousSets: previousData(for: ex)?.sets ?? [],
            bestE1RMBefore: hist.bestE1RM, bestRepsBefore: hist.bestReps,
            repMin: ex.repRange.min, repMax: ex.repRange.max, measure: coachMeasure(ex),
            isAssisted: assisted, volumeMultiplier: ex.volumeWeightMultiplier, incrementKg: ex.repRange.increment,
            nextWeightKg: progression.nextWeight, allHitTop: progression.allHit,
            useLbs: appStateRef?.profile.prefersLbs ?? false, level: coachLevel)
        guard var summary = CoachFeedbackEngine.summary(input) else { return }
        summary.exerciseId = ex.id
        coachSummaries[ex.id] = summary
        coachLatestSummaryId = ex.id
        coachSummaryDismissed.remove(ex.id)
    }

    /// The summary card to show above the live exercise (latest finished, not dismissed).
    var coachVisibleSummary: CoachFeedbackEngine.Summary? {
        guard CoachSettings.isEnabled, isSessionActive, let id = coachLatestSummaryId,
              !coachSummaryDismissed.contains(id) else { return nil }
        return coachSummaries[id]
    }

    func coachDismissSummary(_ exerciseId: String) {
        withAnimation(.easeInOut(duration: 0.2)) { _ = coachSummaryDismissed.insert(exerciseId) }
    }

    // MARK: Rest tip

    private static let compoundCues = [
        "Breathe out on the effort, in on the way back.",
        "Lower slowly, about 2 seconds, then drive up.",
    ]
    private static let isolationCues = [
        "Lower slowly, about 2 seconds, and pause at the squeeze.",
        "Breathe out as you lift, in as you lower.",
    ]
    private static let timedCues = ["Breathe steadily and don't hold your breath."]

    /// One short cue for the rest card, rotating per set. Generic breathing/tempo cues plus, when
    /// the app is in English, the first short sentence of the library's own instructions.
    func coachRestTip(for ex: ExerciseDefinition, afterSet setNumber: Int) -> String? {
        guard CoachSettings.isEnabled else { return nil }
        var tips: [String] = {
            switch ex.measurement {
            case .timed: return Self.timedCues.map { Tr.t($0) }
            default: return (ex.type == .compound ? Self.compoundCues : Self.isolationCues).map { Tr.t($0) }
            }
        }()
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let english = lang == "en" || (lang == "system" && (Locale.preferredLanguages.first ?? "en").hasPrefix("en"))
        if english, let lib = ExerciseLibraryMatcher.match(name: ex.name) {
            for step in lib.instructions {
                let first = step.components(separatedBy: ". ").first?.trimmingCharacters(in: .whitespaces) ?? ""
                if first.count >= 12, first.count <= 70 { tips.append(first.hasSuffix(".") ? first : first + ".") }
            }
        }
        guard !tips.isEmpty else { return nil }
        return tips[(max(1, setNumber) - 1) % tips.count]
    }

    // MARK: Session level

    /// Saves the session's top coach notes (3 per exercise) so the finished-session summary can show them.
    func coachFinishSession(sessionId: UUID) {
        coachBanner = nil
        WatchSessionManager.shared.coachLine = nil
        guard CoachSettings.isEnabled else { return }
        let notes = CoachNotesStore.build(
            comments: coachLog.map { ($0.exerciseName, $0.comment) },
            summaries: Array(coachSummaries.values))
        CoachNotesStore.save(sessionId: sessionId, notes: notes)
    }

    func coachReset() {
        coachBannerTask?.cancel()
        coachBanner = nil
        coachSummaries = [:]
        coachSummaryDismissed = []
        coachLatestSummaryId = nil
        coachLog = []
        coachHistoryCache = [:]
        WatchSessionManager.shared.coachLine = nil
    }
}
