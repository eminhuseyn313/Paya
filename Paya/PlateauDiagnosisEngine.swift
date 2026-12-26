import Foundation
import SwiftData

// MARK: - Plateau "why" diagnosis
//
// PlateauEngine says WHICH lift stalled. This says what is MOST LIKELY behind it,
// using only data the app already has, and attaches one concrete fix to each
// candidate. It is rule-based triage, not a proven diagnosis: causes are ranked by
// how far the user's own numbers sit outside a published range, and the wording
// always says "most likely".
//
// Rules and their grounding:
//  1. Energy intake: avg logged intake over the last 14 days vs the calorie target
//     (which GoalEngine derives from TDEE). < 90% of target while the goal is not
//     fat loss is flagged. Energy deficit blunts strength/hypertrophy in trained
//     lifters (Helms et al. 2014 JISSN contest-prep review; Murphy & Koehler 2022
//     Sports Med deficit meta-analysis (unverified)). The 90% cut-off is a heuristic.
//     When the goal IS fat loss a stall is partly expected, so the cause is ranked
//     lower and the fix is "hold maintenance for a week or two".
//  2. Weekly hard sets for the lift's muscle (avg of the last 4 weeks) vs
//     Renaissance Periodization landmarks (Israetel; VolumeLandmarkEngine.landmarks):
//     below MEV -> add sets; above MRV -> cut sets. Schoenfeld 2017 dose-response
//     meta-analysis (J Sports Sci) supports a graded volume effect.
//  3. Recovery: avg sleep over 14 days < 6.5 h (Knowles 2018, J Sci Med Sport: sleep
//     restriction impairs resistance performance; 6.5 h is a heuristic cut-off) or
//     HRV over the last 7 days < 90% of the previous 28-day mean (personal-baseline
//     HRV approach, Plews 2013, citation unverified). Fix: deload / protect sleep.
//  4. RPE creep: mean RPE of the last 3 logged sessions of this lift is >= 1 point
//     above the 3 before while e1RM did not rise - the same load costs more effort,
//     a classic fatigue sign (Helms RPE-based autoregulation; Zourdos 2016).
//     Fix: deload (RP / Bell 2023 Delphi consensus on deloading, unverified detail).
//  5. Frequency: fewer than ~1 exposure per week to the lift over 4 weeks.
//     Schoenfeld 2016 Sports Med: higher frequency helps hypertrophy; for strength
//     with equated volume the effect is small (Grgic 2018), so the score is capped
//     modestly.

enum PlateauDiagnosisEngine {

    enum Kind: String { case calories, volumeLow, volumeHigh, recovery, rpeCreep, frequency }

    struct Cause: Identifiable {
        var id: String { kind.rawValue }
        let kind: Kind
        let likelihood: Double          // 0...1 relative ranking score, NOT a probability
        let title: String
        let evidence: String
        let fix: String
        let n: Int                      // observations behind the evidence
        let nUnit: String               // "days" or "sessions"
        let source: String
    }

    struct Diagnosis: Identifiable {
        var id: String { exerciseName }
        let exerciseName: String
        let causes: [Cause]             // ranked, most likely first
        let confidence: String
    }

    /// Everything the rules need, as plain numbers (testable without SwiftData).
    struct Inputs {
        var goal: TrainingGoal = .hypertrophy
        var avgIntakeKcal: Double?
        var avgTargetKcal: Double?
        var intakeDays = 0
        var muscle = ""
        var weeklySets: Double?
        var landmark: VolumeLandmarkEngine.Landmark?
        var volumeWeeksCovered = 0
        var sleepAvg14: Double?
        var sleepDays = 0
        var hrvRecentRatio: Double?
        var hrvDays = 0
        var rpeRecent: Double?
        var rpePrior: Double?
        var rpeSessions = 0
        var exposuresPerWeek: Double?
        var exposureSessions = 0
    }

    // MARK: Pure ranking

    static func rank(_ x: Inputs) -> [Cause] {
        var causes: [Cause] = []

        // 1. Calories
        if let intake = x.avgIntakeKcal, let target = x.avgTargetKcal, target > 0, x.intakeDays >= 7 {
            let r = intake / target
            let pct = Int((r * 100).rounded())
            if x.goal == .fatLoss {
                if r < 0.85 {
                    causes.append(Cause(
                        kind: .calories, likelihood: 0.45,
                        title: Tr.t("Calorie deficit"),
                        evidence: Tr.f("You are eating about %lld%% of your target on a fat-loss goal, so some stall is expected.", pct),
                        fix: Tr.t("Hold at maintenance calories for 1-2 weeks (a diet break), keep protein high, and treat holding your lifts as a win."),
                        n: x.intakeDays, nUnit: "days", source: "Helms 2014"))
                }
            } else if r < 0.90 {
                let score = min(0.95, 0.5 + (0.90 - r) * 3)
                causes.append(Cause(
                    kind: .calories, likelihood: score,
                    title: Tr.t("Not eating enough"),
                    evidence: Tr.f("You averaged about %lld%% of your calorie target over the last %lld logged days.", pct, x.intakeDays),
                    fix: Tr.t("Raise calories toward your target - about +150-250 kcal/day - for two weeks, then re-check this lift."),
                    n: x.intakeDays, nUnit: "days", source: "Helms 2014"))
            }
        }

        // 2. Volume vs MEV / MRV
        if let sets = x.weeklySets, let lm = x.landmark, x.volumeWeeksCovered >= 2 {
            let s = Int(sets.rounded())
            let lo = max(2, lm.mev - s)
            if sets < Double(lm.mev) {
                let gap = Double(lm.mev) - sets
                causes.append(Cause(
                    kind: .volumeLow, likelihood: min(0.9, 0.65 + gap / Double(max(lm.mev, 1)) * 0.3),
                    title: Tr.f("Low weekly volume for %@", x.muscle),
                    evidence: Tr.f("About %lld hard sets a week for %@ - below the ~%lld-set minimum that drives growth.", s, x.muscle, lm.mev),
                    fix: Tr.f("Add %lld-%lld sets a week for %@ (spread across at least two days).", lo, max(lo + 1, lm.mavLow - s), x.muscle),
                    n: x.volumeWeeksCovered, nUnit: "weeks", source: "Israetel/RP landmarks"))
            } else if sets > Double(lm.mrv) {
                let over = (sets - Double(lm.mrv)) / Double(max(lm.mrv, 1))
                causes.append(Cause(
                    kind: .volumeHigh, likelihood: min(0.9, 0.6 + over * 1.5),
                    title: Tr.f("Too much volume for %@", x.muscle),
                    evidence: Tr.f("About %lld hard sets a week for %@ - above the ~%lld-set recoverable ceiling.", s, x.muscle, lm.mrv),
                    fix: Tr.f("Cut %@ to about %lld sets a week for 2-3 weeks, or take a deload week.", x.muscle, lm.mavHigh),
                    n: x.volumeWeeksCovered, nUnit: "weeks", source: "Israetel/RP landmarks"))
            }
        }

        // 3. Recovery
        var recScore = 0.0
        var recEvidence: [String] = []
        if let sl = x.sleepAvg14, x.sleepDays >= 7, sl < 6.5 {
            recScore = max(recScore, 0.6 + (6.5 - sl) * 0.1)
            recEvidence.append(Tr.f("sleep averaged %.1f h over the last %lld nights", sl, x.sleepDays))
        }
        if let h = x.hrvRecentRatio, x.hrvDays >= 4, h < 0.90 {
            recScore = max(recScore, 0.55 + (0.90 - h) * 2)
            recEvidence.append(Tr.f("HRV is at %lld%% of your baseline", Int((h * 100).rounded())))
        }
        if recScore > 0 {
            causes.append(Cause(
                kind: .recovery, likelihood: min(0.9, recScore),
                title: Tr.t("Recovery is down"),
                evidence: recEvidence.joined(separator: "; ").capitalizedFirst + ".",
                fix: Tr.t("Protect 7.5+ h of sleep for a week and take a lighter deload week (about 10% less weight, half the sets) before pushing again."),
                n: max(x.sleepDays, x.hrvDays), nUnit: "days", source: "Knowles 2018"))
        }

        // 4. RPE creep
        if let a = x.rpeRecent, let b = x.rpePrior, x.rpeSessions >= 6, a - b >= 1.0 {
            causes.append(Cause(
                kind: .rpeCreep, likelihood: min(0.9, 0.6 + (a - b - 1) * 0.15),
                title: Tr.t("Effort is creeping up"),
                evidence: Tr.f("The same lift now feels about %.1f RPE harder than it did a few sessions ago (%.1f vs %.1f).", a - b, a, b),
                fix: Tr.t("Deload: keep the exercise but drop to ~85-90% of your usual weight for a week, then rebuild."),
                n: x.rpeSessions, nUnit: "sessions", source: "Helms/Zourdos RPE"))
        }

        // 5. Frequency
        if let f = x.exposuresPerWeek, x.exposureSessions >= 1, f < 1.0 {
            causes.append(Cause(
                kind: .frequency, likelihood: min(0.55, 0.40 + (1.0 - f) * 0.2),
                title: Tr.t("Trained less than once a week"),
                evidence: Tr.f("About %.1f sessions a week included this lift over the last 4 weeks.", f),
                fix: Tr.t("Add a second weekly exposure (even 2-3 lighter sets) and keep total weekly sets the same."),
                n: x.exposureSessions, nUnit: "sessions", source: "Schoenfeld 2016"))
        }

        return causes.sorted { $0.likelihood > $1.likelihood }
    }

    // MARK: Data gathering

    @MainActor
    static func diagnose(flags: [PlateauEngine.Flag], sessions: [TrainingSession],
                         profile: UserProfile, context: ModelContext) -> [Diagnosis] {
        guard !flags.isEmpty else { return [] }
        let cal = Calendar.current
        let now = Date()
        let completed = sessions.filter { $0.isCompleted }.sorted { $0.date < $1.date }

        // Nutrition: last 14 days with something logged.
        let since14 = cal.date(byAdding: .day, value: -14, to: now) ?? now
        let pid = ActiveProfile.id
        let nlogs = (try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.date >= since14 && $0.profileId == pid }))) ?? []
        let eaten = nlogs.filter { $0.totalCalories > 0 }
        let avgIntake = GymBrainMath.mean(eaten.map(\.totalCalories))
        let avgTarget = GymBrainMath.mean(eaten.map(\.calorieTarget))

        // Recovery from the biometric store (already loaded elsewhere in the app).
        let hist = BiometricStore.shared.history
        let sleepRecent = hist.filter { $0.date >= since14 }.compactMap(\.sleepHours).filter { $0 > 0 }
        let since7 = cal.date(byAdding: .day, value: -7, to: now) ?? now
        let since35 = cal.date(byAdding: .day, value: -35, to: now) ?? now
        let hrvRecent = hist.filter { $0.date >= since7 }.compactMap(\.hrv)
        let hrvBase = hist.filter { $0.date < since7 && $0.date >= since35 }.compactMap(\.hrv)
        var hrvRatio: Double?
        if hrvRecent.count >= 4, hrvBase.count >= 7, let r = GymBrainMath.mean(hrvRecent), let b = GymBrainMath.mean(hrvBase), b > 0 {
            hrvRatio = r / b
        }

        // Weekly sets by muscle, last 28 days / 4.
        let since28 = cal.date(byAdding: .day, value: -28, to: now) ?? now
        let recent28 = completed.filter { $0.date >= since28 }
        let weeksCovered: Int = {
            guard let first = completed.first?.date else { return 0 }
            return min(4, max(0, (cal.dateComponents([.day], from: first, to: now).day ?? 0) / 7))
        }()

        var out: [Diagnosis] = []
        for flag in flags {
            var x = Inputs()
            x.goal = profile.goal
            x.avgIntakeKcal = avgIntake; x.avgTargetKcal = avgTarget; x.intakeDays = eaten.count
            x.sleepAvg14 = GymBrainMath.mean(sleepRecent); x.sleepDays = sleepRecent.count
            x.hrvRecentRatio = hrvRatio; x.hrvDays = hrvRecent.count

            // The lift's muscle comes from its own logs.
            let logs = completed.flatMap { $0.exercises }.filter { $0.exerciseName == flag.exerciseName }
            let rawMuscle = logs.last(where: { !$0.muscleGroup.isEmpty })?.muscleGroup ?? ""
            let canon = VolumeLandmarkEngine.canonicalMuscleGroup(rawMuscle)
            let bucket = canon == "Side Delts" ? "Shoulders" : canon
            if let lm = VolumeLandmarkEngine.landmarks[bucket] {
                var sets = 0
                for s in recent28 {
                    for l in s.exercises where !l.muscleGroup.isEmpty {
                        let c = VolumeLandmarkEngine.canonicalMuscleGroup(l.muscleGroup)
                        if (c == "Side Delts" ? "Shoulders" : c) == bucket { sets += l.sets.filter { $0.isCompleted }.count }
                    }
                }
                x.muscle = bucket; x.landmark = lm
                x.weeklySets = Double(sets) / 4.0
                x.volumeWeeksCovered = weeksCovered
            }

            // RPE creep + frequency from this lift's sessions.
            let liftSessions = completed.filter { s in s.exercises.contains { $0.exerciseName == flag.exerciseName } }
            func meanRPE(_ s: TrainingSession) -> Double? {
                let r = s.exercises.filter { $0.exerciseName == flag.exerciseName }
                    .flatMap { $0.sets }.filter { $0.isCompleted && $0.rpe > 0 }.map { Double($0.rpe) }
                return GymBrainMath.mean(r)
            }
            let rpes = liftSessions.compactMap(meanRPE)
            if rpes.count >= 6 {
                x.rpeRecent = GymBrainMath.mean(Array(rpes.suffix(3)))
                x.rpePrior = GymBrainMath.mean(Array(rpes.dropLast(3).suffix(3)))
                x.rpeSessions = rpes.count
            }
            let inWindow = liftSessions.filter { $0.date >= since28 }
            x.exposureSessions = inWindow.count
            x.exposuresPerWeek = Double(inWindow.count) / 4.0

            let causes = rank(x)
            let n = causes.first?.n ?? liftSessions.count
            out.append(Diagnosis(exerciseName: flag.exerciseName, causes: Array(causes.prefix(3)),
                                 confidence: n >= 14 ? Tr.t("Moderate signal") : Tr.t("Early signal")))
        }
        return out
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
