import Foundation
import SwiftUI

@MainActor
@Observable
class ExerciseDatabase {

    static let shared = ExerciseDatabase()

    private(set) var exercises: [Exercise] = []
    private(set) var isLoaded: Bool = false
    private(set) var isLoading: Bool = false
    private(set) var loadError: String? = nil
    private(set) var rawCount: Int = 0
    /// Id of a hidden duplicate -> name of the copy that stays (ExerciseDuplicates).
    private var keeperNameByRemovedID: [String: String] = [:]

    var showOnlyRecommended: Bool = true

    private(set) var allMuscles: [String] = []
    private(set) var allEquipment: [String] = []
    private(set) var allLevels: [String] = []
    private(set) var allCategories: [String] = []
    private(set) var allForces: [String] = []

    var recommendedCount: Int {
        exercises.filter { $0.isRecommended }.count
    }

    var totalCuratedCount: Int {
        exercises.count
    }

    // MARK: - Load (GCD, guaranteed off main thread)

    func loadIfNeeded() {
        guard !isLoaded, !isLoading else { return }
        load()
    }

    func load() {
        isLoading = true
        loadError = nil

        DispatchQueue.global(qos: .userInitiated).async {

            // Read file
            guard let url = Bundle.main.url(
                forResource: "exercises",
                withExtension: "json"
            ) else {
                DispatchQueue.main.async {
                    self.loadError = "exercises.json not found in app bundle. Add it to the Paya target in Xcode."
                    self.isLoading = false
                }
                return
            }

            // Decode
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                DispatchQueue.main.async {
                    self.loadError = "Failed to read file: \(error.localizedDescription)"
                    self.isLoading = false
                }
                return
            }

            var raw: [Exercise]
            do {
                raw = try JSONDecoder().decode([Exercise].self, from: data)
            } catch {
                DispatchQueue.main.async {
                    self.loadError = "Failed to parse JSON: \(error.localizedDescription)"
                    self.isLoading = false
                }
                return
            }

            // Fill in exercises the bundled dataset predates but this app's
            // own generator already prescribes (see SupplementalExercises.swift).
            raw.append(contentsOf: SupplementalExercises.all)

            // Curate
            let all = ExerciseCurator.curate(raw)
            // Dec 30: hide the duplicate copies Emin picked (ExerciseDuplicates). Their ids still open the kept copy.
            var removedIDs: [String: String] = [:]
            for e in all where ExerciseDuplicates.isRemoved(e.name) {
                removedIDs[e.id] = ExerciseDuplicates.keeper(for: e.name)
            }
            let curated = all.filter { !ExerciseDuplicates.isRemoved($0.name) }

            // Precompute facets on background thread
            let muscles = Array(Set(curated.flatMap { $0.primaryMuscles })).sorted()
            let equipment = Array(Set(curated.compactMap { $0.equipment })).sorted()
            let levels = Array(Set(curated.map { $0.level })).sorted()
            let categories = Array(Set(curated.map { $0.category })).sorted()
            let forces = Array(Set(curated.compactMap { $0.force })).sorted()

            // Publish results back on main thread
            DispatchQueue.main.async {
                self.exercises = curated
                self.keeperNameByRemovedID = removedIDs
                self.rawCount = raw.count
                self.allMuscles = muscles
                self.allEquipment = equipment
                self.allLevels = levels
                self.allCategories = categories
                self.allForces = forces
                self.isLoaded = true
                self.isLoading = false
            }
        }
    }


    // MARK: - Search helpers

    private static func searchNormalize(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
    }

    /// Common gym names -> wording used by the bundled dataset.
    private static let searchSynonyms: [String: [String]] = [
        "pull up": ["pullup"], "push up": ["pushup"], "chin up": ["chin"],
        // Jan 2 2027 (Emin): "hyperextension" and "back extension" find all three back extension moves.
        "hyperextension": ["hyperextension", "back extension", "hip extension"],
        "back extension": ["back extension", "hyperextension", "hip extension"],
        "trx": ["suspended"], "suspension": ["suspended"],
        "hammer strength": ["leverage"], "plate loaded": ["leverage"],
        "pec deck": ["butterfly", "pec deck"], "chest fly machine": ["butterfly"],
        "hip abduction": ["thigh abductor"], "abductor machine": ["thigh abductor"],
        "hip adduction": ["thigh adductor"], "adductor machine": ["thigh adductor"],
        "neck curl": ["neck resistance"], "neck extension": ["neck resistance"],
        "neck flexion": ["neck resistance"], "bicycle crunch": ["air bike"],
        "woodchop": ["wood chop"], "prowler": ["sled push", "prowler"],
        "sled pull": ["sled drag"], "stationary bike": ["bicycling stationary"],
        "spin bike": ["bicycling stationary"], "rowing machine": ["rowing stationary"],
        "stair climber": ["stairmaster"], "treadmill": ["treadmill"],
        "waiter walk": ["overhead carry"], "farmers carry": ["farmers walk"],
        "skull crusher": ["skullcrusher"], "pendlay": ["pendlay"],
        "calf raise machine": ["calf press"], "t bar": ["t bar"],
        "dead hang": ["hang"], "tib raise": ["tibialis"],
        "single arm": ["one arm"], "one hand": ["one arm"],
        "push down": ["pushdown"],
        "glute abductor": ["hip abduction machine"], "hip abductor": ["hip abduction machine"],
        "abductor": ["hip abduction machine", "thigh abductor"], "outer thigh machine": ["hip abduction machine"],
        "adductor": ["hip adduction machine"], "inner thigh machine": ["hip adduction machine"],
        "glute kickback": ["cable glute kickback"], "kickback glute": ["cable glute kickback"],
        "pec fly": ["pec deck"], "rear delt machine": ["reverse machine flyes"], "rear delt fly": ["reverse machine flyes"],
        "reverse pec deck": ["reverse machine flyes"], "chest machine": ["chest press machine"],
        "shoulder machine": ["shoulder press machine"], "dip machine": ["triceps dip machine"],
        "pull through": ["cable pull-through"], "hip thrust smith": ["smith machine hip thrust"],
    ]

    // MARK: - Filter

    struct Filter: Equatable {
        var query: String = ""
        var muscle: String? = nil
        var equipment: String? = nil
        var level: String? = nil
        var category: String? = nil

        var isEmpty: Bool {
            query.isEmpty
                && muscle == nil
                && equipment == nil
                && level == nil
                && category == nil
        }

        var activeCount: Int {
            var count = 0
            if muscle != nil { count += 1 }
            if equipment != nil { count += 1 }
            if level != nil { count += 1 }
            if category != nil { count += 1 }
            return count
        }
    }

    /// How many exercises each muscle has, in one pass with no sorting (same rule as `filtered` with
    /// only a muscle chosen). Used by the picker chips instead of 17 full filter-and-sort runs.
    func muscleCounts() -> [String: Int] {
        var out: [String: Int] = [:]
        for ex in exercises where !showOnlyRecommended || ex.isRecommended {
            for m in Set(ex.primaryMuscles) { out[m, default: 0] += 1 }
        }
        return out
    }

    func filtered(_ filter: Filter) -> [Exercise] {
        var results = exercises

        // "Recommended only" is a browsing filter, not a search filter — it
        // exists to keep passive scrolling from being overwhelming, but it
        // has no business hiding an exercise the user is actively typing
        // the name of. Every "I searched for X and it's not there" report
        // so far has been this: the exercise was in the 873-entry database
        // the whole time, just not tagged recommended, so name search
        // silently filtered it out before the query even ran.
        let isActivelySearching = !filter.query.trimmingCharacters(in: .whitespaces).isEmpty
        if showOnlyRecommended && !isActivelySearching {
            results = results.filter { $0.isRecommended }
        }

        if let muscle = filter.muscle {
            results = results.filter { $0.primaryMuscles.contains(muscle) }
        }
        if let equipment = filter.equipment {
            results = results.filter { $0.equipment == equipment }
        }
        if let level = filter.level {
            results = results.filter { $0.level == level }
        }
        if let category = filter.category {
            results = results.filter { $0.category == category }
        }

        let q = filter.query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            // Hyphens/apostrophes are ignored so "pull up" finds "Pull-Up",
            // and every typed word must match (any order), so
            // "incline barbell bench" finds "Barbell Incline Bench Press".
            // Gym slang (TRX, Hammer Strength, pec deck...) is expanded to
            // the dataset's own wording via `searchSynonyms`.
            let qn = Self.searchNormalize(q)
            let tokens = qn.split(separator: " ").map(String.init)
            let extra = Self.searchSynonyms.merging(ExerciseAliases.extra) { mine, _ in mine }.filter { qn.contains($0.key) }.flatMap { $0.value }
            results = results.filter { ex in
                let hay = Self.searchNormalize(
                    ex.name + " " + ex.primaryMuscles.joined(separator: " ") + " " + (ex.equipment ?? "")
                )
                if tokens.allSatisfy({ hay.contains($0) }) { return true }
                let nameN = Self.searchNormalize(ex.name)
                return extra.contains { nameN.contains($0) }
            }
        }

        results.sort { a, b in
            if a.isRecommended != b.isRecommended {
                return a.isRecommended
            }
            return a.name < b.name
        }

        return results
    }

    func exercise(id: String) -> Exercise? {
        if let e = exercises.first(where: { $0.id == id }) { return e }
        if let keeper = keeperNameByRemovedID[id] { return named(keeper) }
        return nil
    }

    /// Library entry with this exact name (any case). A removed duplicate's name opens the kept copy.
    func named(_ name: String) -> Exercise? {
        let key = (ExerciseDuplicates.keeper(for: name) ?? name).lowercased()
        return exercises.first { $0.name.lowercased() == key }
    }
}
