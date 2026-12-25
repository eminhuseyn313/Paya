import Foundation

// MARK: - Session Advisor
//
// Rule-based "add / remove / replace / cardio" suggestions from the user's
// goal and recent training. Pure logic, no UI, no network.
//
// The same input can be reduced to a small aggregate summary (`aiSummary`)
// for an AI coach. Only aggregates leave the device, never raw logs.
//
// Numbers are directional heuristics: weekly set landmarks come from
// VolumeLandmarkEngine (RP public framework); the 150 min/week cardio floor is
// the WHO adult physical-activity guideline. "Stalled" is this app's own rule.
enum SessionAdvisor {

    enum Kind: String { case add, remove, replace, cardio }

    struct Suggestion: Identifiable, Equatable {
        let id = UUID()
        let kind: Kind
        let title: String
        let reason: String
        let muscle: String?
        static func == (a: Suggestion, b: Suggestion) -> Bool { a.id == b.id }
    }

    struct ExerciseTrend {
        let name: String
        let muscle: String
        /// Best completed weight per session, oldest first.
        let topWeights: [Double]
    }

    struct Input {
        var goal: TrainingGoal
        /// Weighted hard sets per muscle in the last 7 days (canonical names).
        var weeklySets: [String: Int]
        var trends: [ExerciseTrend]
        /// nil = unknown, cardio rules are skipped.
        var weeklyCardioMinutes: Int?
    }

    static let stalledSessions = 4
    static let cardioFloorMinutes = 150

    static func suggestions(for input: Input) -> [Suggestion] {
        var out: [Suggestion] = []
        let lm = VolumeLandmarkEngine.landmarks

        // Remove: far past recoverable volume.
        for (muscle, sets) in input.weeklySets.sorted(by: { $0.key < $1.key }) {
            guard let l = lm[muscle], sets > l.mrv else { continue }
            out.append(Suggestion(kind: .remove,
                title: Tr.f("Cut one %@ exercise", DeepL10n.muscle(muscle)),
                reason: Tr.f("%lld sets this week, above the ~%lld most people recover from.", sets, l.mrv),
                muscle: muscle))
        }

        // Add: below the minimum that drives growth (not for pure endurance goals).
        if input.goal != .endurance {
            for (muscle, l) in lm.sorted(by: { $0.key < $1.key }) where l.mev > 0 && muscle != "Side Delts" {
                let sets = input.weeklySets[muscle, default: 0]
                if sets < l.mev {
                    out.append(Suggestion(kind: .add,
                        title: Tr.f("Add a %@ exercise", DeepL10n.muscle(muscle)),
                        reason: Tr.f("%lld sets this week. About %lld is the minimum that builds muscle.", sets, l.mev),
                        muscle: muscle))
                }
            }
        }

        // Replace: same lift, no weight increase across the last N sessions.
        for t in input.trends where t.topWeights.count >= stalledSessions {
            let recent = Array(t.topWeights.suffix(stalledSessions))
            if let first = recent.first, let best = recent.max(), best <= first {
                out.append(Suggestion(kind: .replace,
                    title: Tr.f("Swap %@", t.name),
                    reason: Tr.f("No weight increase in %lld sessions. A similar movement may restart progress.", stalledSessions),
                    muscle: t.muscle))
            }
        }

        // Cardio.
        if let cardio = input.weeklyCardioMinutes { switch input.goal {
        case .fatLoss, .endurance, .stayFit:
            if cardio < cardioFloorMinutes {
                out.append(Suggestion(kind: .cardio,
                    title: Tr.t("Add a cardio day"),
                    reason: Tr.f("%lld of %lld weekly cardio minutes.", cardio, cardioFloorMinutes),
                    muscle: nil))
            }
        case .hypertrophy, .strength:
            if cardio == 0 {
                out.append(Suggestion(kind: .cardio,
                    title: Tr.t("Add 2 short walks or cardio sessions"),
                    reason: Tr.t("No cardio this week. It helps recovery and heart health."),
                    muscle: nil))
            }
        } }
        return Array(out.prefix(5))   // never overwhelm: five at most
    }

    /// Small aggregate payload for an AI coach. No raw logs, names or dates.
    static func aiSummary(for input: Input) -> [String: Any] {
        var out: [String: Any] = [
            "goal": input.goal.rawValue,
            "weeklySetsByMuscle": input.weeklySets,
            "stalledLifts": input.trends
                .filter { $0.topWeights.count >= stalledSessions && ($0.topWeights.suffix(stalledSessions).max() ?? 0) <= ($0.topWeights.suffix(stalledSessions).first ?? 0) }
                .map { $0.name },
            "ruleSuggestions": suggestions(for: input).map { "\($0.kind.rawValue): \($0.muscle ?? "general")" }
        ]
        if let cardio = input.weeklyCardioMinutes { out["weeklyCardioMinutes"] = cardio }
        return out
    }

    // MARK: Input builder

    static func buildInput(sessions: [TrainingSession], goal: TrainingGoal,
                           weeklyCardioMinutes: Int?, now: Date = .now) -> Input {
        let completed = sessions.filter { $0.isCompleted }.sorted { $0.date < $1.date }
        let weekly = Dictionary(
            VolumeLandmarkEngine.weeklyVolume(sessions: completed, now: now).map { ($0.muscleGroup, $0.sets) },
            uniquingKeysWith: { a, b in a + b })

        var byName: [String: (muscle: String, weights: [Double])] = [:]
        for s in completed {
            for ex in s.exercises {
                let best = ex.sets.filter { $0.isCompleted }.map(\.weightKg).max() ?? 0
                guard best > 0 else { continue }
                let key = ex.exerciseName.lowercased()
                var e = byName[key] ?? (VolumeLandmarkEngine.canonicalMuscleGroup(ex.muscleGroup), [])
                e.weights.append(best)
                byName[key] = e
            }
        }
        let trends = byName.map { ExerciseTrend(name: $0.key.capitalized, muscle: $0.value.muscle, topWeights: $0.value.weights) }
        return Input(goal: goal, weeklySets: weekly, trends: trends, weeklyCardioMinutes: weeklyCardioMinutes)
    }
}
