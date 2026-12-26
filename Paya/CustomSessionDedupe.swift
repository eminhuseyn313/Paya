import Foundation
import SwiftData

// MARK: - Duplicate-exercise repair for saved day programs
//
// Root cause of "Butterfly twice / Wide-Grip Lat Pulldown twice": several writers append
// CustomSessionExercise rows without checking the name (SessionComposerView.add,
// ProgramGapEngine.addToProgram, ProgramTemplates re-attaching user-added exercises on top of
// a template that already contains the movement, LostExerciseRepair with name variants such as
// "Butterfly" vs "Butterfly Machine"). Writers now check `CustomSessionStore.containsExercise`
// and loading a day runs this idempotent merge.

extension CustomSessionStore {

    /// Canonical key: letters/digits only, with the pec-deck family collapsed
    /// (ExercisePool documents Butterfly Machine as "Same as Pec Deck").
    static func canonicalExerciseKey(_ name: String) -> String {
        let k = name.lowercased().filter { $0.isLetter || $0.isNumber }
        switch k {
        case "butterfly", "butterflymachine", "pecdeck", "pecdeckmachine", "pecdeckfly": return "pecdeck"
        default: return k
        }
    }

    static func containsExercise(named name: String, in custom: CustomSession) -> Bool {
        let key = canonicalExerciseKey(name)
        return custom.exercises.contains { canonicalExerciseKey($0.exerciseName) == key }
    }

    /// Pure: indices (into `items`) to keep, grouped duplicates -> keeper. `score` ranks which copy wins
    /// (higher = keep). Ties fall to more sets, then program-sourced, then lower orderIndex.
    struct DupItem { let key: String; let score: Int; let sets: Int; let isProgram: Bool; let order: Int }
    static func duplicateMerges(_ items: [DupItem]) -> [(keeper: Int, dropped: [Int])] {
        var groups: [String: [Int]] = [:]
        for (i, it) in items.enumerated() { groups[it.key, default: []].append(i) }
        var out: [(Int, [Int])] = []
        for (_, idxs) in groups where idxs.count > 1 {
            let sorted = idxs.sorted { a, b in
                let x = items[a], y = items[b]
                if x.score != y.score { return x.score > y.score }
                if x.sets != y.sets { return x.sets > y.sets }
                if x.isProgram != y.isProgram { return x.isProgram }
                return x.order < y.order
            }
            out.append((sorted[0], Array(sorted.dropFirst())))
        }
        return out
    }

    /// Merges duplicate rows of one day in place (never touches logged ExerciseLog/SetLog rows).
    /// Returns how many rows were removed.
    @discardableResult
    static func dedupe(_ custom: CustomSession, context: ModelContext) -> Int {
        let rows = custom.sortedExercises
        guard rows.count > 1 else { return 0 }
        var seen = Set<String>()
        var hasDup = false
        for r in rows where !seen.insert(canonicalExerciseKey(r.exerciseName)).inserted { hasDup = true; break }
        guard hasDup else { return 0 }

        func logCount(_ r: CustomSessionExercise) -> Int {
            let id = r.exerciseId
            let d = FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.exerciseId == id })
            let byId = (try? context.fetchCount(d)) ?? 0
            if byId > 0 { return byId }
            let name = r.exerciseName
            let d2 = FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.exerciseName == name })
            return (try? context.fetchCount(d2)) ?? 0
        }
        let items = rows.map {
            DupItem(key: canonicalExerciseKey($0.exerciseName), score: logCount($0), sets: $0.sets,
                    isProgram: $0.source == .program, order: $0.orderIndex)
        }
        var removed = 0
        for m in duplicateMerges(items) {
            let keeper = rows[m.keeper]
            for di in m.dropped {
                let d = rows[di]
                keeper.sets = max(keeper.sets, d.sets)
                if keeper.supersetGroup == nil { keeper.supersetGroup = d.supersetGroup }
                if keeper.notes.isEmpty { keeper.notes = d.notes }
                context.delete(d)
                removed += 1
            }
        }
        if removed > 0 {
            for (i, r) in custom.sortedExercises.filter({ !$0.isDeleted }).enumerated() { r.orderIndex = i }
            custom.lastEditedAt = .now
            try? context.save()
        }
        return removed
    }

    /// In-memory safety net for definitions (first occurrence of each canonical name wins).
    static func uniqueByName(_ defs: [ExerciseDefinition]) -> [ExerciseDefinition] {
        var seen = Set<String>()
        return defs.filter { seen.insert(canonicalExerciseKey($0.name)).inserted }
    }
}
