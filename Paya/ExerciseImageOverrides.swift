import Foundation

// MARK: - Exercise Image Overrides
//
// Program/pool exercises that exist in SupplementalExercises (no photo) but
// have an identical or synonymous movement in free-exercise-db
// (https://github.com/yuhonas/free-exercise-db, Unlicense / public domain,
// the same dataset the rest of the app already loads photos from). Each
// target id was confirmed to have both images served (HTTP 200) from
// `Exercise.imageBaseURL`. Only true equivalents are mapped; anything
// without a legitimate match keeps the existing graceful placeholder.
enum ExerciseImageOverrides {

    /// Lowercased app exercise name -> free-exercise-db exercise id.
    static let libraryIDByName: [String: String] = [
        "chest-supported t-bar row": "Lying_T-Bar_Row",
        "curtsy lunge": "Crossover_Reverse_Lunge",
        "v-up": "Jackknife_Sit-Up",
        "kroc row": "One-Arm_Dumbbell_Row",
        "leaning cable lateral raise": "Standing_Low-Pulley_Deltoid_Raise",
        "pec deck": "Butterfly",
        "reverse-grip ez bar curl": "Reverse_Barbell_Curl",
        "one-arm rope triceps pushdown": "Cable_One_Arm_Tricep_Extension",
    ]

    @MainActor
    static func exercise(for name: String) -> Exercise? {
        guard let id = libraryIDByName[name.lowercased()] else { return nil }
        return ExerciseDatabase.shared.exercise(id: id)
    }
}
