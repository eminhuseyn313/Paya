import Foundation

// MARK: - Monthly Muscle Progress
//
// Estimated strength change per muscle over the last 28 days.
//
// Method: for each exercise done in BOTH halves (days 28-15 vs 14-0), take the
// best set's estimated 1RM (Epley: weight x (1 + reps/30)), compare the halves,
// then average the % change of the exercises that train that muscle.
//
// HONEST LIMITS: this measures strength on the lifts, a proxy for growth.
// It is NOT a measurement of muscle size. Epley is least reliable above ~10 reps.
// Needs at least 2 sessions with the lift in each half; otherwise no result.
enum MonthlyMuscleProgress {

    struct Result: Identifiable {
        var id: String { muscle }
        let muscle: String
        let changePercent: Double
        let liftsCompared: Int
    }

    static func epley(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        return weight * (1 + Double(min(reps, 12)) / 30)
    }

    static func results(sessions: [TrainingSession], now: Date = .now) -> [Result] {
        let cal = Calendar.current
        guard let start = cal.date(byAdding: .day, value: -28, to: now),
              let mid = cal.date(byAdding: .day, value: -14, to: now) else { return [] }
        let recent = sessions.filter { $0.isCompleted && $0.date >= start && $0.date <= now }

        // lift -> (muscle, first-half e1RMs, second-half e1RMs)
        var lifts: [String: (muscle: String, a: [Double], b: [Double])] = [:]
        for s in recent {
            for ex in s.exercises {
                let best = ex.sets.filter { $0.isCompleted }.map { epley(weight: $0.weightKg, reps: $0.reps) }.max() ?? 0
                guard best > 0 else { continue }
                let key = ex.exerciseName.lowercased()
                var e = lifts[key] ?? (VolumeLandmarkEngine.canonicalMuscleGroup(ex.muscleGroup), [], [])
                if s.date < mid { e.a.append(best) } else { e.b.append(best) }
                lifts[key] = e
            }
        }

        var byMuscle: [String: [Double]] = [:]
        for (_, l) in lifts where l.a.count >= 2 && l.b.count >= 2 {
            let before = l.a.max() ?? 0, after = l.b.max() ?? 0
            guard before > 0 else { continue }
            byMuscle[l.muscle, default: []].append((after - before) / before * 100)
        }
        return byMuscle.map { m, changes in
            Result(muscle: m, changePercent: changes.reduce(0, +) / Double(changes.count), liftsCompared: changes.count)
        }
        .sorted { $0.changePercent > $1.changePercent }
    }
}
