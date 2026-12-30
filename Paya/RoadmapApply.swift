import Foundation
import SwiftData

/// Applies a roadmap priority to the user's own plan, with one-step undo.
/// Only priorities that carry a `target` (muscle group or exercise name) can be applied.
enum RoadmapApply {

    struct Change: Codable { var code: String; var exerciseId: String; var oldSets: Int; var oldRepMin: Int; var oldRepMax: Int }
    struct Result { var summary: String }

    private static let undoKey = "roadmap_apply_undo_v1"        // before Dec 30: one undo for everything
    // Dec 30 (Emin: "Tətbiq et" on a second suggestion turned the first one back): each suggestion keeps its
    // own applied state and its own undo, saved by kind + target, so several can be applied at once.
    private static let undoMapKey = "roadmap_apply_undo_v2"

    static func key(_ p: GymRoadmapPriority) -> String { "\(p.kind)|\((p.target ?? "").lowercased())" }

    private static func loadMap() -> [String: [Change]] {
        var map: [String: [Change]] = [:]
        if let data = UserDefaults.standard.data(forKey: undoMapKey),
           let m = try? JSONDecoder().decode([String: [Change]].self, from: data) { map = m }
        if let old = UserDefaults.standard.data(forKey: undoKey),
           let changes = try? JSONDecoder().decode([Change].self, from: old) { map["legacy|"] = changes }
        return map
    }
    private static func saveMap(_ map: [String: [Change]]) {
        UserDefaults.standard.removeObject(forKey: undoKey)
        if map.isEmpty { UserDefaults.standard.removeObject(forKey: undoMapKey); return }
        if let data = try? JSONEncoder().encode(map) { UserDefaults.standard.set(data, forKey: undoMapKey) }
    }

    static func canApply(_ p: GymRoadmapPriority) -> Bool {
        guard p.target != nil else { return false }
        return ["add_set", "remove_set", "rep_range"].contains(p.kind)
    }

    /// Any suggestion applied and not undone.
    static var hasUndo: Bool { !loadMap().isEmpty }
    /// This suggestion is applied and can be undone.
    static func isApplied(_ p: GymRoadmapPriority) -> Bool { loadMap()[key(p)] != nil }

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
        var map = loadMap()
        map[key(p)] = changes
        saveMap(map)
        return Result(summary: Array(Set(touched)).sorted().joined(separator: ", "))
    }

    /// Undo one suggestion. Only what that suggestion changed goes back (sets for a set change, reps for a
    /// rep change), so undoing one never wipes another that touched the same exercise.
    @MainActor
    static func undo(_ p: GymRoadmapPriority, context: ModelContext) {
        var map = loadMap()
        guard let changes = map[key(p)] else { return }
        restore(changes, sets: p.kind != "rep_range", reps: p.kind == "rep_range", context: context)
        map[key(p)] = nil
        saveMap(map)
    }

    /// Undo everything still applied (used where one Undo button covers all).
    @MainActor
    static func undo(context: ModelContext) {
        let map = loadMap()
        for (k, changes) in map {
            let isReps = k.hasPrefix("rep_range|")
            let legacy = k == "legacy|"
            restore(changes, sets: legacy || !isReps, reps: legacy || isReps, context: context)
        }
        saveMap([:])
    }

    @MainActor
    private static func restore(_ changes: [Change], sets: Bool, reps: Bool, context: ModelContext) {
        for c in changes {
            guard let session = CustomSessionStore.fetch(code: c.code, context: context) else { continue }
            for ex in session.exercises where ex.exerciseId == c.exerciseId {
                if sets { ex.sets = c.oldSets }
                if reps { ex.repMin = c.oldRepMin; ex.repMax = c.oldRepMax }
            }
        }
        try? context.save()
    }

    private static func matches(_ group: String, _ target: String) -> Bool {
        let g = group.lowercased(), t = target.lowercased()
        if g == t { return true }
        if t == "shoulders" { return g.contains("delt") || g.contains("shoulder") }
        if t == "core" { return g.contains("ab") || g.contains("core") }
        return g.contains(t) || t.contains(g)
    }
}
