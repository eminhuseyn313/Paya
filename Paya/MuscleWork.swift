import SwiftUI

// MARK: - Which muscles a session's sets worked
//
// A completed set counts 1 for the main muscles of the movement and 0.5 for
// helpers ("fractional sets", the convention that fit best in Pelland et al.'s
// dose-response meta-regression, Sports Medicine). Which muscle is main or
// helper per movement is this app's judgement from small EMG studies and
// anatomy — a guide, not a measurement. Heart rate is deliberately not used:
// it cannot tell which muscle worked.

enum MuscleWork {

    typealias Weights = [BodyRegion: Double]

    private static func w(_ main: [BodyRegion], _ helpers: [BodyRegion] = []) -> Weights {
        var out: Weights = [:]
        helpers.forEach { out[$0] = 0.5 }
        main.forEach { out[$0] = 1 }
        return out
    }

    /// First match wins, so the specific patterns sit above the general ones.
    private static let rules: [(keys: [String], weights: Weights)] = [
        (["leg curl", "hamstring curl", "nordic"], w([.hamstrings], [.calves])),
        (["wrist"], w([.forearms])),
        (["hammer curl"], w([.biceps], [.forearms])),
        (["curl"], w([.biceps], [.forearms])),
        (["pushdown", "push-down", "triceps extension", "tricep extension", "skull", "kickback tricep", "overhead extension"], w([.triceps])),
        (["pulldown", "pull-down", "pull-up", "pullup", "chin-up", "chin up", "chinup"], w([.back], [.biceps, .rearDelts, .forearms])),
        (["rear delt", "face pull", "reverse fly", "reverse flye", "reverse pec"], w([.rearDelts], [.back])),
        (["upright row"], w([.frontDelts], [.back, .biceps])),
        (["chest-supported row", "chest supported row"], w([.back], [.biceps, .rearDelts])),
        (["t-bar", "bent over", "bent-over", "barbell row", "pendlay"], w([.back], [.biceps, .rearDelts, .lowerBack])),
        (["leg raise", "knee raise", "crunch", "sit-up", "situp", "plank", "dead bug", "hollow", "curl-up", "ab wheel", "rollout"], w([.abs])),
        (["row"], w([.back], [.biceps, .rearDelts])),
        (["butterfly", "pec deck", "pec fly", "fly", "flye", "crossover"], w([.chest], [.frontDelts])),
        (["leg press", "hack squat", "squat"], w([.quads, .glutes], [.hamstrings])),
        (["lunge", "step-up", "step up", "split squat"], w([.quads, .glutes], [.hamstrings])),
        (["leg extension"], w([.quads])),
        (["back extension", "hyperextension", "good morning"], w([.lowerBack], [.glutes, .hamstrings])),
        (["deadlift"], w([.hamstrings, .glutes], [.lowerBack, .back, .forearms])),
        (["hip thrust", "glute bridge"], w([.glutes], [.hamstrings])),
        (["calf"], w([.calves])),
        (["shoulder press", "overhead press", "military", "arnold"], w([.frontDelts], [.triceps])),
        (["lateral raise", "front raise", "side raise"], w([.frontDelts])),
        (["incline"], w([.chest], [.frontDelts, .triceps])),
        (["bench press", "chest press", "push-up", "push up", "pushup", "dip", "floor press"], w([.chest], [.triceps, .frontDelts])),
        (["shrug"], w([.back], [.forearms])),
        (["farmer", "carry"], w([.forearms], [.back, .abs])),
    ]

    private static func regions(databaseMuscle m: String) -> [BodyRegion] {
        switch m.lowercased() {
        case "forearms": return [.forearms]
        case "lower back": return [.lowerBack]
        case "traps", "middle back", "lats": return [.back]
        case "abdominals": return [.abs]
        case "quadriceps": return [.quads]
        default: return MuscleActivationEngine.regions(for: m)
        }
    }

    static func weights(name: String, muscleGroup: String) -> Weights {
        let n = name.lowercased()
        if let rule = rules.first(where: { $0.keys.contains { n.contains($0) } }) { return rule.weights }
        if let ex = ExerciseDatabase.shared.named(n) {
            return w(ex.primaryMuscles.flatMap { regions(databaseMuscle: $0) },
                     ex.secondaryMuscles.flatMap { regions(databaseMuscle: $0) })
        }
        return w(MuscleActivationEngine.regions(for: muscleGroup))
    }

    /// Weighted completed sets per region.
    static func sets(for session: TrainingSession) -> Weights {
        var out: Weights = [:]
        // Sets ticked as done count. A finished session whose sets were never ticked (quick log,
        // imported, edited later) still counts its sets with reps, so the body map is not empty.
        let anyTicked = session.exercises.contains { $0.sets.contains(where: \.isCompleted) }
        for log in session.exercises {
            let work = log.sets.filter { !$0.isWarmUp }
            let ticked = work.filter(\.isCompleted).count
            let done = Double(ticked > 0 || anyTicked || !session.isCompleted ? ticked : work.filter { $0.reps > 0 }.count)
            guard done > 0 else { continue }
            for (region, weight) in weights(name: log.exerciseName, muscleGroup: log.muscleGroup) {
                out[region, default: 0] += done * weight
            }
        }
        return out
    }

    static let fewColor = Color(red: 0.98, green: 0.80, blue: 0.25)
    static let someColor = Color(red: 0.98, green: 0.55, blue: 0.20)
    static let mostColor = Color(red: 0.93, green: 0.23, blue: 0.23)

    /// Shaded relative to the hardest-worked muscle of the same session.
    static func colors(_ sets: Weights) -> [BodyRegion: Color] {
        let top = sets.values.max() ?? 0
        guard top > 0 else { return [:] }
        return sets.mapValues { v in
            v / top > 0.66 ? mostColor : (v / top > 0.33 ? someColor : fewColor)
        }
    }
}

// MARK: - The sets behind a muscle's number (Dec 30, Emin's pick C on the muscle sheet)

/// One exercise of one workout that counted toward a muscle.
struct MuscleSetItem: Identifiable {
    let id = UUID()
    let name: String
    /// "70×12", one per counted set ("12" without weight).
    let sets: [String]
    /// Sets counted, and what each is worth for this muscle (1 main, 0.5 helper).
    let count: Int
    let weight: Double
    var points: Double { Double(count) * weight }
}

/// One workout's sets for a muscle.
struct MuscleDay: Identifiable {
    let id = UUID()
    let date: Date
    let items: [MuscleSetItem]
}

extension MuscleWork {
    /// Same counting as `sets(for:)` and the Home week number, split by workout and exercise,
    /// so the list adds up to the number on the body. Newest workout first.
    static func breakdown(_ sessions: [TrainingSession], region: BodyRegion, from start: Date, useLbs: Bool) -> [MuscleDay] {
        var days: [MuscleDay] = []
        for s in sessions where s.date >= start && GymWeek.isGym(s) {
            let anyTicked = s.exercises.contains { $0.sets.contains(where: \.isCompleted) }
            var items: [MuscleSetItem] = []
            for log in s.exercises.sorted(by: { $0.orderIndex < $1.orderIndex }) {
                let wt = weights(name: log.exerciseName, muscleGroup: log.muscleGroup)[region] ?? 0
                guard wt > 0 else { continue }
                let work = log.sets.filter { !$0.isWarmUp }.sorted { $0.setNumber < $1.setNumber }
                let ticked = work.filter(\.isCompleted)
                let counted = (!ticked.isEmpty || anyTicked || !s.isCompleted) ? ticked : work.filter { $0.reps > 0 }
                guard !counted.isEmpty else { continue }
                let labels = counted.map { set -> String in
                    guard set.weightKg > 0 else { return "\(set.reps)" }
                    return weightText(set.weightKg, useLbs: useLbs) + "×\(set.reps)"
                }
                items.append(MuscleSetItem(name: log.exerciseName, sets: labels, count: counted.count, weight: wt))
            }
            if !items.isEmpty { days.append(MuscleDay(date: s.date, items: items)) }
        }
        return days.sorted { $0.date > $1.date }
    }

    /// "70", "22,5" (comma in az), in lb when the person uses pounds.
    static func weightText(_ kg: Double, useLbs: Bool) -> String {
        let v = useLbs ? kg * 2.20462 : kg
        let r = (v * 10).rounded() / 10
        let s = r == r.rounded() ? "\(Int(r))" : "\(r)"
        return ProgressC3L10n.decimal(s)
    }

    /// "+3", "+1,5".
    static func pointsText(_ p: Double) -> String {
        let r = (p * 2).rounded() / 2
        let s = r == r.rounded() ? "\(Int(r))" : "\(Int(r.rounded(.down))).5"
        return "+" + ProgressC3L10n.decimal(s)
    }
}
