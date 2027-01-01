import Foundation

// MARK: - Exercise Model

struct Exercise: Identifiable, Codable, Hashable {

    let id: String
    let name: String
    let force: String?
    let level: String
    let mechanic: String?
    let equipment: String?
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
    let instructions: [String]
    let category: String
    let images: [String]?

    // Computed post-load by ExerciseCurator, not part of the JSON schema
    var isRecommended: Bool = false

    // MARK: - Codable (exclude isRecommended from JSON encoding/decoding)

    enum CodingKeys: String, CodingKey {
        case id, name, force, level, mechanic, equipment
        case primaryMuscles, secondaryMuscles, instructions
        case category, images
    }

    // MARK: - Image URLs

    static let imageBaseURL = "https://raw.githubusercontent.com/yuhonas/free-exercise-db/a304abf2afcf2d2e89db658431f2a1ae52b5ebf1/exercises/"

    var imageURLs: [URL] {
        let own = (images ?? []).compactMap {
            URL(string: Exercise.imageBaseURL + $0)
        }
        if !own.isEmpty { return own }
        // Verified third-party photos (see ExerciseImageSources).
        if let urls = ExerciseImageSources.source(for: name)?.imageURLs { return urls }
        // Dec 25: same movement in free-exercise-db (ExerciseImageOverrides). Was only used by the
        // workout screen, so the library showed nothing for these. Skipped when Paya has its own drawing.
        if localIllustrationAssetName == nil, let id = ExerciseImageOverrides.libraryIDByName[name.lowercased()] {
            return ["0.jpg", "1.jpg"].compactMap { URL(string: Exercise.imageBaseURL + id + "/" + $0) }
        }
        return []
    }

    /// Credit info when this exercise's photo comes from a third-party source.
    var photoCredit: ExerciseImageSource? {
        (images ?? []).isEmpty ? ExerciseImageSources.source(for: name) : nil
    }

    var thumbnailURL: URL? {
        imageURLs.first
    }

    /// Original hand-drawn illustration bundled in Assets.xcassets, for the
    /// hand-authored SupplementalExercises entries the free-exercise-db
    /// dataset never had photos for. Named identically to the exercise's
    /// `id` (e.g. "Paya_Pec_Deck") so this needs no separate lookup table.
    var localIllustrationAssetName: String? {
        // Dec 25: only when the drawing really is in Assets (42 of 297). Before, every "Paya_" id
        // returned a name, the image view drew nothing and a grey box covered the muscle icon.
        guard id.hasPrefix("Paya_"), PayaIllustrationAssets.exists(id) else { return nil }
        return id
    }

    // MARK: - Display

    var equipmentLabel: String {
        LibraryText.value(equipment)
    }

    var levelLabel: String {
        LibraryText.value(level)
    }

    var primaryMusclesLabel: String {
        primaryMuscles.map { LibraryText.value($0) }.joined(separator: ", ")
    }
}
