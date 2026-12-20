import Foundation
import SwiftData

/// Applies a roadmap priority to the user's own plan, with one-step undo.
/// Only priorities that carry a `target` (muscle group or exercise name) can be applied.
enum RoadmapApply {

    struct Change: Codable { var code: String; var exerciseId: String; var oldSets: Int; var oldRepMin: Int; var oldRepMax: Int }
    struct Result { var summary: String }

    private static let undoKey = "roadmap_apply_undo_v1"

    static func canApply(_ p: GymRoadmapPriority) -> Bool {
        guard p.target != nil else { return false }
        return ["add_set", "remove_set", "rep_range"].contains(p.kind)
    }

    static var hasUndo: Bool { UserDefaults.standard.data(forKey: undoKey) != nil }

    /// Makes the day a custom session first (copy of the built-in one), then edits sets or reps.
    @MainActor
    static func apply(_ p: GymRoadmapPriority, context: ModelContext) -> Result? {
        guard canApply(p), let target = p.target else { return nil }
        let codes = TrainingDayStore.allSnapshots(context: context).map(\.code)
        var changes: [Change] = []
        var touched: [String] = []

        func custom(_ code: String) -> CustomSession? {
            if let c = CustomSessionStore.fetch(code: code, context: context), !c.exercises.isEmpty { return c }
            return CustomSessionStore.createSeeded(code: code, context: context)
        }

        switch p.kind {
        case "add_set", "remove_set":
            let delta = p.kind == "add_set" ? 1 : -1
            var left = 2   // "2 sets" in total, spread over up to two exercises
            for code in codes where left > 0 {
                guard let session = custom(code) else { continue }
                for ex in session.sortedExercises where left > 0 && matches(ex.muscleGroup, target) {
                    let n = ex.sets + delta
                    guard n >= 2 && n <= 6 else { continue }
                    changes.append(Change(code: code, exerciseId: ex.exerciseId, oldSets: ex.sets, oldRepMin: ex.repMin, oldRepMax: ex.repMax))
                    ex.sets = n; left -= 1
                    touched.append(ex.exerciseName)
                }
            }
        case "rep_range":
            for code in codes {
                guard let session = custom(code) else { continue }
                for ex in session.sortedExercises where ex.exerciseName.lowercased() == target.lowercased() {
                    changes.append(Change(code: code, exerciseId: ex.exerciseId, oldSets: ex.sets, oldRepMin: ex.repMin, oldRepMax: ex.repMax))
                    ex.repMin = 6; ex.repMax = 8
                    touched.append(ex.exerciseName)
                }
            }
        default: return nil
        }
        guard !changes.isEmpty else { return nil }
        try? context.save()
        if let data = try? JSONEncoder().encode(changes) { UserDefaults.standard.set(data, forKey: undoKey) }
        return Result(summary: Array(Set(touched)).sorted().joined(separator: ", "))
    }

    @MainActor
    static func undo(context: ModelContext) {
        guard let data = UserDefaults.standard.data(forKey: undoKey),
              let changes = try? JSONDecoder().decode([Change].self, from: data) else { return }
        for c in changes {
            guard let session = CustomSessionStore.fetch(code: c.code, context: context) else { continue }
            for ex in session.exercises where ex.exerciseId == c.exerciseId {
                ex.sets = c.oldSets; ex.repMin = c.oldRepMin; ex.repMax = c.oldRepMax
            }
        }
        try? context.save()
        UserDefaults.standard.removeObject(forKey: undoKey)
    }

    private static func matches(_ group: String, _ target: String) -> Bool {
        let g = group.lowercased(), t = target.lowercased()
        if g == t { return true }
        if t == "shoulders" { return g.contains("delt") || g.contains("shoulder") }
        if t == "core" { return g.contains("ab") || g.contains("core") }
        return g.contains(t) || t.contains(g)
    }
}
