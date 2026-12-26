import Foundation
import SwiftUI

// MARK: - Exercise Image Sources
//
// Third-party photos / illustrations for exercises that free-exercise-db has
// no picture for. Every entry was verified per image against the source's own
// metadata (Wikimedia Commons `extmetadata`: LicenseShortName, Artist,
// AttributionRequired) and visually checked to show the same movement.
// Only CC0 / public domain / CC BY / CC BY-SA are admitted - never NC/ND.
// Images are hot-linked (https) and cached by ImageCache like every other
// exercise photo; required credit is shown in the exercise detail view and in
// Settings > About & Legal > Photo credits.
struct ExerciseImageSource: Identifiable, Hashable {
    /// Lowercased app exercise name this entry belongs to.
    let exerciseName: String
    let displayName: String
    let imageURLs: [URL]
    let sourceName: String
    let author: String
    let licenseName: String
    let licenseURL: URL
    let sourcePageURL: URL

    var id: String { exerciseName }

    /// One-line credit required by the licence (author, licence, source).
    var creditLine: String {
        "Photo: \(author) · \(licenseName) · \(sourceName)"
    }
}

enum ExerciseImageSources {

    private static func commons(_ thumbPath: String) -> URL {
        URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/\(thumbPath)")!
    }

    static let all: [ExerciseImageSource] = [
        ExerciseImageSource(
            exerciseName: "burpee",
            displayName: "Burpee",
            imageURLs: [
                commons("c/c5/Burpee_2_Squat.jpg/960px-Burpee_2_Squat.jpg"),
                commons("f/f5/Burpee_5_Thrust.jpg/960px-Burpee_5_Thrust.jpg")
            ],
            sourceName: "Wikimedia Commons",
            author: "Taco fleur",
            licenseName: "CC BY-SA 4.0",
            licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!,
            sourcePageURL: URL(string: "https://commons.wikimedia.org/wiki/File:Burpee_2_Squat.jpg")!
        ),
        ExerciseImageSource(
            exerciseName: "bird dog",
            displayName: "Bird Dog",
            imageURLs: [
                commons("8/82/Bird_dog_exercise.jpg/960px-Bird_dog_exercise.jpg")
            ],
            sourceName: "Wikimedia Commons",
            author: "PTPioneer",
            licenseName: "CC BY 2.0",
            licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.0/")!,
            sourcePageURL: URL(string: "https://commons.wikimedia.org/wiki/File:Bird_dog_exercise.jpg")!
        ),
        ExerciseImageSource(
            exerciseName: "straight leg raise",
            displayName: "Straight Leg Raise",
            imageURLs: [
                commons("f/f0/Exercise_Straight_Leg_Raises.png/960px-Exercise_Straight_Leg_Raises.png")
            ],
            sourceName: "Wikimedia Commons",
            author: "BruceBlaus",
            licenseName: "CC BY-SA 4.0",
            licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!,
            sourcePageURL: URL(string: "https://commons.wikimedia.org/wiki/File:Exercise_Straight_Leg_Raises.png")!
        )
    ]

    private static let byName: [String: ExerciseImageSource] =
        Dictionary(all.map { ($0.exerciseName, $0) }, uniquingKeysWith: { a, _ in a })

    static func source(for exerciseName: String) -> ExerciseImageSource? {
        byName[exerciseName.lowercased()]
    }
}

// MARK: - Photo credits screen (Settings > About & Legal)

struct PhotoCreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ExerciseImageSources.all) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.displayName)
                                .font(.pulse(size: 15, weight: .semibold))
                            Text("By \(item.author) via \(item.sourceName)")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                            HStack(spacing: 12) {
                                Link(item.licenseName, destination: item.licenseURL)
                                Link("Source", destination: item.sourcePageURL)
                            }
                            .font(.pulse(size: 13, weight: .semibold))
                        }
                        .padding(.vertical, 2)
                    }
                } footer: {
                    Text("Other exercise photos come from the free-exercise-db project (public domain). Images are unmodified apart from automatic resizing.")
                }
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "MoveKit").font(.pulse(size: 15, weight: .semibold))
                        Text(verbatim: MoveKit.credit).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        Link("CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                            .font(.pulse(size: 13, weight: .semibold))
                    }
                }
            }
            .navigationTitle("Photo credits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
    }
}
