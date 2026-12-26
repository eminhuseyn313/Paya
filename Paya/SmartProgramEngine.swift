import SwiftUI
import SwiftData

// MARK: - Smart Program Engine
// On-device adaptive programming that generates next-week recommendations
// from actual training data. Ties together existing Paya systems:
// - Fatigue index → auto-deload when accumulated fatigue is high
// - Plateau detection → swap or intensify stalled exercises
// - Periodization phase → match volume/intensity to current phase
// - Rep range distribution → rebalance if skewed too far from goal
// - Progressive overload → suggest weight bumps when targets are hit
//
// Grounded in: Helms et al. (2015) "Recommendations for Natural Bodybuilding
// Contest Preparation: Resistance and Cardiovascular Training" — the
// standard evidence-based model for auto-regulated programming adjustments.
// Volume adjustments follow Schoenfeld & Grgic (2018) recommendations:
// 10-20 sets/muscle/week for hypertrophy, adjusted by training status.

// MARK: - Data Types

struct SmartRecommendation: Identifiable {
    let id = UUID()
    let type: RecommendationType
    let exerciseId: String?
    let exerciseName: String?
    let title: String
    let detail: String
    let icon: String
    let color: Color
    let priority: Int // 1 = highest
    var newValueText: String? = nil   // e.g. "77.5 kg" for weight changes, shown as a chip
}

enum RecommendationType {
    case volumeAdjust
    case weightIncrease
    case exerciseSwap
    case deloadSuggestion
    case repRangeShift
    case frequencyChange
    case newExercise
}

// MARK: - Engine

enum SmartProgramEngine {

    struct WeekSummary {
        var totalSets: Int = 0
        var totalVolume: Double = 0
        var sessionCount: Int = 0
        var muscleSetCounts: [String: Int] = [:]
        var exercisePerformance: [String: ExercisePerf] = [:]
        var avgRPE: Double = 0
        var fatigueScore: Double = 0
    }

    struct ExercisePerf {
        var name: String
        var bestE1RM: Double
        var lastWeight: Double
        var lastReps: Int
        var setCount: Int
        var allSetsHitTarget: Bool
        var sessionsAtSameWeight: Int
        var muscleGroup: String
    }

    static func generateRecommendations(
        context: ModelContext,
        exercises: [ExerciseDefinition],
        appState: AppState,
        limit: Int? = 6
    ) -> [SmartRecommendation] {
        let calendar = Calendar.current
        let now = Date()
        let pid = ActiveProfile.id

        // Fetch last 4 weeks of sessions
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: now)!
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= fourWeeksAgo
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        // Only workouts that hold logged sets. Apple Health imports (walks, runs, rides and
        // Apple Fitness strength sessions) have no exercise detail: they used to fill the
        // "last 2 sessions" slots below, so "ready for more weight" was almost always 0,
        // and they inflated the session count the weekly-set maths divides by.
        let fetched = (try? context.fetch(descriptor)) ?? []
        let sessions = fetched.filter { s in s.exercises.contains { log in log.sets.contains { $0.isCompleted } } }
        guard sessions.count >= 3 else {
            return [SmartRecommendation(
                type: .volumeAdjust,
                exerciseId: nil,
                exerciseName: nil,
                title: Tr.t("Keep training"),
                detail: Tr.t("Complete at least 3 sessions for smart recommendations to activate."),
                icon: "brain.head.profile",
                color: Pulse.ai,
                priority: 1
            )]
        }

        // Split into this week vs last week
        let oneWeekAgo = calendar.date(byAdding: .day, value: -7, to: now)!
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: now)!
        let thisWeek = sessions.filter { $0.date >= oneWeekAgo }
        let lastWeek = sessions.filter { $0.date >= twoWeeksAgo && $0.date < oneWeekAgo }

        let thisWeekSummary = summarize(sessions: thisWeek)
        let lastWeekSummary = summarize(sessions: lastWeek)
        let allSummary = summarize(sessions: sessions)

        var recommendations: [SmartRecommendation] = []

        // 1. Volume adjustment recommendations
        recommendations.append(contentsOf: volumeRecommendations(
            thisWeek: thisWeekSummary,
            lastWeek: lastWeekSummary,
            all: allSummary
        ))

        // 2. Exercise-specific recommendations (plateaus, weight increases)
        recommendations.append(contentsOf: exerciseRecommendations(
            sessions: sessions,
            exercises: exercises,
            all: allSummary,
            appState: appState
        ))

        // 3. Fatigue / deload recommendations
        recommendations.append(contentsOf: fatigueRecommendations(
            thisWeek: thisWeekSummary,
            all: allSummary,
            sessions: sessions
        ))

        // 4. Rep range balance
        recommendations.append(contentsOf: repRangeRecommendations(sessions: sessions))

        // 5. Frequency recommendations
        recommendations.append(contentsOf: frequencyRecommendations(
            thisWeek: thisWeekSummary,
            lastWeek: lastWeekSummary,
            all: allSummary
        ))

        // Sort by priority, take the top few (the Check-up passes nil: it counts every lift,
        // a top-6 cut silently dropped "ready" and "stuck" items behind volume notes).
        let sorted = recommendations.sorted { $0.priority < $1.priority }
        guard let limit else { return sorted }
        return Array(sorted.prefix(limit))
    }

    // MARK: - Summarize

    private static func summarize(sessions: [TrainingSession]) -> WeekSummary {
        var summary = WeekSummary()
        summary.sessionCount = sessions.count
        var rpeSum = 0.0
        var rpeCount = 0

        for session in sessions {
            for log in session.exercises {
                let completed = log.sets.filter(\.isCompleted)
                let setCount = completed.count
                summary.totalSets += setCount
                summary.muscleSetCounts[log.muscleGroup, default: 0] += setCount

                let volume = completed.reduce(0.0) { $0 + $1.volumeKg }
                summary.totalVolume += volume

                let bestSet = completed.max(by: {
                    ($0.e1RMKg) <
                    ($1.e1RMKg)
                })
                let lastSet = completed.last

                if let best = bestSet, let last = lastSet {
                    let e1rm = best.e1RMKg
                    let key = log.exerciseName
                    if summary.exercisePerformance[key] == nil ||
                       e1rm > (summary.exercisePerformance[key]?.bestE1RM ?? 0) {
                        summary.exercisePerformance[key] = ExercisePerf(
                            name: key,
                            bestE1RM: e1rm,
                            lastWeight: last.weightKg,
                            lastReps: last.reps,
                            setCount: setCount,
                            allSetsHitTarget: false,
                            sessionsAtSameWeight: 1,
                            muscleGroup: log.muscleGroup
                        )
                    }
                }

                for set in completed where set.rpe > 0 {
                    rpeSum += Double(set.rpe)
                    rpeCount += 1
                }
            }
        }

        summary.avgRPE = rpeCount > 0 ? rpeSum / Double(rpeCount) : 0
        return summary
    }

    // MARK: - Volume Recommendations

    private static func volumeRecommendations(
        thisWeek: WeekSummary,
        lastWeek: WeekSummary,
        all: WeekSummary
    ) -> [SmartRecommendation] {
        var recs: [SmartRecommendation] = []

        // Check for under-volumed muscle groups (< 10 sets/week)
        let weeklyAvgSets: [String: Double] = {
            var result: [String: Double] = [:]
            for (muscle, sets) in all.muscleSetCounts {
                let weeks = max(1, Double(all.sessionCount) / 3.5)
                result[muscle] = Double(sets) / weeks
            }
            return result
        }()

        for (muscle, avgSets) in weeklyAvgSets {
            if avgSets < 8 {
                recs.append(SmartRecommendation(
                    type: .volumeAdjust,
                    exerciseId: nil,
                    exerciseName: nil,
                    title: Tr.f("Add volume: %@", DeepL10n.muscle(muscle)),
                    detail: Tr.f("You average %@ sets a week. About 10 helps muscle grow. Consider adding 2-3 sets next week.", String(format: "%.0f", avgSets)),
                    icon: "chart.bar.fill",
                    color: Pulse.nutrition,
                    priority: 3
                ))
            } else if avgSets > 22 {
                recs.append(SmartRecommendation(
                    type: .volumeAdjust,
                    exerciseId: nil,
                    exerciseName: nil,
                    title: Tr.f("Reduce volume: %@", DeepL10n.muscle(muscle)),
                    detail: Tr.f("You average %@ sets a week. That is a lot. Consider 3-4 fewer sets to recover better.", String(format: "%.0f", avgSets)),
                    icon: "chart.bar.fill",
                    color: Pulse.warning,
                    priority: 2
                ))
            }
        }

        // Volume trend (this week vs last week)
        if lastWeek.totalVolume > 0 && thisWeek.totalVolume > 0 {
            let change = ((thisWeek.totalVolume - lastWeek.totalVolume) / lastWeek.totalVolume) * 100
            if change > 15 {
                recs.append(SmartRecommendation(
                    type: .volumeAdjust,
                    exerciseId: nil,
                    exerciseName: nil,
                    title: Tr.t("Big jump in volume"),
                    detail: Tr.f("%.0f%% more volume than last week. Consider keeping sets moderate this week.", change),
                    icon: "exclamationmark.triangle.fill",
                    color: Pulse.nutrition,
                    priority: 2
                ))
            }
        }

        return recs
    }

    // MARK: - Exercise Recommendations

    private static func exerciseRecommendations(
        sessions: [TrainingSession],
        exercises: [ExerciseDefinition],
        all: WeekSummary,
        appState: AppState
    ) -> [SmartRecommendation] {
        var recs: [SmartRecommendation] = []
        let useLbs = appState.profile.prefersLbs
        let convert: (Double) -> Double = { useLbs ? $0 * WeightUnit.lbPerKg : $0 }
        let unit = WeightUnit.label(useLbs)

        var readyNames = Set<String>()

        // Detect exercises ready for weight increase
        for exercise in exercises where exercise.measurement.showsWeightField {
            // The last time THIS exercise was done (sessions are newest first). Was
            // `sessions.prefix(2)`: only the two newest workouts of any kind, so on a
            // 3-day split most lifts were never even looked at.
            let key = TrainViewModel.normalizeExerciseName(exercise.name)
            var found: ExerciseLog?
            for s in sessions {
                if let log = s.exercises.first(where: { log in
                    TrainViewModel.normalizeExerciseName(log.exerciseName) == key
                        && log.sets.contains { $0.isCompleted && !$0.isWarmUp }
                }) { found = log; break }
            }
            guard let lastLog = found else { continue }
            // Warm-up sets never count (they have fewer reps on purpose).
            let completed = lastLog.sets.filter { $0.isCompleted && !$0.isWarmUp }
            guard completed.count >= exercise.sets else { continue }

            let allHitTop = completed.allSatisfy { $0.reps >= exercise.repRange.max }
            if allHitTop {
                readyNames.insert(key)
                // Was an average across sets — e.g. sets logged at 60/65/65kg
                // averaged to 63.33kg, a weight no plate combination can
                // actually produce, then got carried forward as the "next
                // weight" suggestion. Max working weight this session,
                // rounded to a real 2.5kg increment (same rounding
                // RecoveryAdjuster already applies elsewhere — 2.5kg and
                // 5kg are the jumps this gym's equipment actually offers,
                // not a finer 1.25kg plate not every gym stocks), gives an
                // actually loadable number.
                let currentWeight = completed.map(\.weightKg).max() ?? exercise.startWeightKg
                let increment = exercise.repRange.increment

                // Assisted exercises (assisted pull-up, assisted dip) log
                // the counterweight, not the load — LESS weight is harder.
                // Hitting the top of the rep range means "reduce
                // assistance," the opposite direction of every other
                // weighted exercise. This block used to always add the
                // increment, which told someone who'd mastered their
                // assisted pull-ups to add MORE assistance next time —
                // exactly backwards. Same fix TrainViewModel.swift already
                // applies to the same-shaped suggestion in `previousData`.
                let isAssisted = AssistedExerciseDetector.isAssisted(name: exercise.name)
                let newWeight = isAssisted
                    ? max(0, (currentWeight - increment).rounded(toNearest: 2.5))
                    : (currentWeight + increment).rounded(toNearest: 2.5)
                let delta = newWeight - currentWeight

                recs.append(SmartRecommendation(
                    type: .weightIncrease,
                    exerciseId: exercise.id,
                    exerciseName: exercise.name,
                    title: isAssisted ? Tr.f("Reduce assistance: %@", exercise.name) : Tr.f("Increase: %@", exercise.name),
                    detail: isAssisted
                        ? Tr.f("You hit the top of your rep range on every set. Try less assistance next time: %@ %@ (%@).", String(format: "%.1f", convert(newWeight)), Tr.t(unit), String(format: "%.1f", convert(delta)))
                        : Tr.f("You hit the top of your rep range on every set. Try %@ %@ (+%@) next time.", String(format: "%.1f", convert(newWeight)), Tr.t(unit), String(format: "%.1f", convert(delta))),
                    icon: isAssisted ? "arrow.down.circle.fill" : "arrow.up.circle.fill",
                    color: Pulse.positive,
                    priority: 2,
                    newValueText: "\(String(format: "%.1f", convert(newWeight))) \(Tr.t(unit))"
                ))
            }
        }


        // Detect plateaued exercises (same weight ± 3% across 4+ sessions)
        for exercise in exercises where exercise.measurement.showsWeightField {
            // A lift that is ready for more weight is not stuck.
            guard !readyNames.contains(TrainViewModel.normalizeExerciseName(exercise.name)) else { continue }
            let logs = sessions.flatMap { s in
                s.exercises.filter { TrainViewModel.normalizeExerciseName($0.exerciseName) == TrainViewModel.normalizeExerciseName(exercise.name) }
            }
            guard logs.count >= 4 else { continue }

            let weights = logs.compactMap { log -> Double? in
                let completed = log.sets.filter { $0.isCompleted && !$0.isWarmUp }
                guard !completed.isEmpty else { return nil }
                // Was an average across that session's sets — any variance
                // between sets (a drop set, a mid-exercise adjustment)
                // produced a fractional "working weight" no plate combo
                // could actually produce. Max working weight is the
                // meaningful number here, same convention ProgressiveOverloadCard uses.
                return completed.map(\.weightKg).max()
            }
            guard weights.count >= 4 else { continue }

            let recentFour = Array(weights.prefix(4))
            let avgWeight = recentFour.reduce(0, +) / Double(recentFour.count)
            guard avgWeight > 0 else { continue }
            let maxDev = recentFour.map { abs($0 - avgWeight) / avgWeight }.max() ?? 0

            if maxDev < 0.03 {
                // Check if there are alternatives available
                if !exercise.alternatives.isEmpty {
                    let suggestion = exercise.alternatives.first ?? Tr.t("a similar movement")
                    recs.append(SmartRecommendation(
                        type: .exerciseSwap,
                        exerciseId: exercise.id,
                        exerciseName: exercise.name,
                        title: Tr.f("Plateau: %@", exercise.name),
                        detail: Tr.f("Weight has stayed at %@ %@ for 4 sessions. Try %@ for 3-4 weeks, or slow your reps down.", String(format: "%.0f", convert(avgWeight)), Tr.t(unit), suggestion),
                        icon: "arrow.triangle.2.circlepath",
                        color: Pulse.warning,
                        priority: 1
                    ))
                } else {
                    recs.append(SmartRecommendation(
                        type: .repRangeShift,
                        exerciseId: exercise.id,
                        exerciseName: exercise.name,
                        title: Tr.f("Plateau: %@", exercise.name),
                        detail: Tr.f("Weight has stayed at %@ %@ for 4 sessions. Try a different rep range, like 4-6 for strength or 12-15 for a pump.", String(format: "%.0f", convert(avgWeight)), Tr.t(unit)),
                        icon: "arrow.triangle.2.circlepath",
                        color: Pulse.nutrition,
                        priority: 2
                    ))
                }
            }
        }

        return recs
    }

    // MARK: - Fatigue Recommendations

    private static func fatigueRecommendations(
        thisWeek: WeekSummary,
        all: WeekSummary,
        sessions: [TrainingSession]
    ) -> [SmartRecommendation] {
        var recs: [SmartRecommendation] = []

        // High RPE across the board
        if all.avgRPE >= 8.5 && all.avgRPE > 0 {
            recs.append(SmartRecommendation(
                type: .deloadSuggestion,
                exerciseId: nil,
                exerciseName: nil,
                title: Tr.t("Sets are feeling hard"),
                detail: Tr.f("Your sets have felt hard for 4 weeks (average %.1f out of 10). Consider an easier week with fewer sets, then build again.", all.avgRPE),
                icon: "battery.25percent",
                color: Pulse.warning,
                priority: 1
            ))
        }

        // Too many consecutive training days
        let calendar = Calendar.current
        let sortedDates = sessions.map { calendar.startOfDay(for: $0.date) }
            .sorted(by: >)
        var consecutiveDays = 1
        for i in 1..<min(sortedDates.count, 10) {
            let diff = calendar.dateComponents([.day], from: sortedDates[i], to: sortedDates[i-1]).day ?? 0
            if diff == 1 { consecutiveDays += 1 } else { break }
        }

        if consecutiveDays >= 5 {
            recs.append(SmartRecommendation(
                type: .deloadSuggestion,
                exerciseId: nil,
                exerciseName: nil,
                title: Tr.t("Consider a rest day"),
                detail: Tr.f("%lld training days in a row. Consider a rest day tomorrow.", consecutiveDays),
                icon: "bed.double.fill",
                color: Pulse.warning,
                priority: 1
            ))
        }

        return recs
    }

    // MARK: - Rep Range Recommendations

    private static func repRangeRecommendations(
        sessions: [TrainingSession]
    ) -> [SmartRecommendation] {
        var recs: [SmartRecommendation] = []
        var strength = 0, hypertrophy = 0, endurance = 0
        var total = 0

        for session in sessions {
            for log in session.exercises {
                for set in log.sets where set.isCompleted && set.reps > 0 {
                    total += 1
                    switch set.reps {
                    case 1...5: strength += 1
                    case 6...12: hypertrophy += 1
                    default: endurance += 1
                    }
                }
            }
        }

        guard total >= 30 else { return recs }
        let t = Double(total)
        let strPct = Double(strength) / t * 100
        let endPct = Double(endurance) / t * 100

        if strPct < 10 {
            recs.append(SmartRecommendation(
                type: .repRangeShift,
                exerciseId: nil,
                exerciseName: nil,
                title: Tr.t("Add heavy work"),
                detail: Tr.f("Only %.0f%% of your sets are heavy (1-5 reps). Consider adding 2-3 heavy sets to each session.", strPct),
                icon: "scalemass.fill",
                color: Pulse.hydration,
                priority: 4
            ))
        }

        if endPct > 40 {
            recs.append(SmartRecommendation(
                type: .repRangeShift,
                exerciseId: nil,
                exerciseName: nil,
                title: Tr.t("Shift to moderate reps"),
                detail: Tr.f("%.0f%% of your sets are 13+ reps. For muscle growth, 6-12 reps work well. Keep high reps for the end.", endPct),
                icon: "chart.pie.fill",
                color: Pulse.ai,
                priority: 4
            ))
        }

        return recs
    }

    // MARK: - Frequency Recommendations

    private static func frequencyRecommendations(
        thisWeek: WeekSummary,
        lastWeek: WeekSummary,
        all: WeekSummary
    ) -> [SmartRecommendation] {
        var recs: [SmartRecommendation] = []

        // Muscle groups trained only once per week when they could benefit from 2x
        let weeksOfData = max(1.0, Double(all.sessionCount) / 3.5)
        for (muscle, totalSets) in all.muscleSetCounts {
            let setsPerWeek = Double(totalSets) / weeksOfData
            // If they're doing 10+ sets in a single session but only once a week,
            // suggest splitting across two sessions
            if setsPerWeek >= 10 {
                // Check if it's crammed into few sessions
                let sessionsWithMuscle = all.exercisePerformance.values
                    .filter { $0.muscleGroup == muscle }
                    .count
                let freqPerWeek = Double(sessionsWithMuscle) / weeksOfData
                if freqPerWeek < 1.5 && setsPerWeek >= 12 {
                    recs.append(SmartRecommendation(
                        type: .frequencyChange,
                        exerciseId: nil,
                        exerciseName: nil,
                        title: Tr.f("Split %@ across 2 days", DeepL10n.muscle(muscle)),
                        detail: Tr.f("You do %@ sets a week in about 1 session. Consider splitting them over 2 sessions.", String(format: "%.0f", setsPerWeek)),
                        icon: "calendar.badge.plus",
                        color: Pulse.hydration,
                        priority: 5
                    ))
                }
            }
        }

        return recs
    }
}
