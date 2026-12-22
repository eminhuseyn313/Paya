import Foundation

/// MoveKit (exercise videos) is a paid pack and the owner has not decided yet.
/// This stub keeps the door open: the exercise page asks `MoveKit.videoURL(for:)` and shows nothing while it is nil.
enum MoveKit {
    static let isEnabled = false
    static func videoURL(for exerciseName: String) -> URL? { nil }
}
