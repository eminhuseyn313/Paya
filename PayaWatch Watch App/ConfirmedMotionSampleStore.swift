import Foundation

/// Compact, on-watch features for a completed rhythmic set.
/// Contains no raw sensor samples or heart-rate measurements.
struct MotionFeatureVector: Codable, Equatable {
    let cadenceSeconds: Double
    let periodicity: Double
    let axisEnergyShares: [Double]
    let movementAmplitude: Double
    let smoothness: Double

    var isValid: Bool {
        cadenceSeconds.isFinite
            && (0.1...20).contains(cadenceSeconds)
            && periodicity.isFinite
            && (0...1).contains(periodicity)
            && axisEnergyShares.count == 3
            && axisEnergyShares.allSatisfy { $0.isFinite && (0...1).contains($0) }
            && abs(axisEnergyShares.reduce(0, +) - 1) < 0.05
            && movementAmplitude.isFinite
            && (0...10).contains(movementAmplitude)
            && smoothness.isFinite
            && (0...1).contains(smoothness)
    }
}

@MainActor
@Observable
final class ConfirmedMotionSampleStore {

    static let shared = ConfirmedMotionSampleStore()

    private struct Example: Codable {
        let exerciseID: String
        let features: MotionFeatureVector
    }

    private(set) var isEnabled: Bool
    private var examples: [Example]

    private let defaults = UserDefaults.standard
    private let enabledKey = "paya_confirmed_motion_examples_enabled"
    private let examplesKey = "paya_confirmed_motion_examples_v1"
    private static let maximumExamplesPerExercise = 20
    private static let maximumTotalExamples = 500

    var sampleCount: Int { examples.count }

    private init() {
        isEnabled = UserDefaults.standard.bool(forKey: "paya_confirmed_motion_examples_enabled")
        if let data = UserDefaults.standard.data(forKey: "paya_confirmed_motion_examples_v1"),
           let decoded = try? JSONDecoder().decode([Example].self, from: data) {
            examples = Array(decoded.filter { !$0.exerciseID.isEmpty && $0.features.isValid }.suffix(Self.maximumTotalExamples))
        } else {
            examples = []
        }
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        defaults.set(enabled, forKey: enabledKey)
    }

    func record(exerciseID: String, features: MotionFeatureVector) {
        let normalizedID = exerciseID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isEnabled, !normalizedID.isEmpty, features.isValid else { return }

        examples.append(Example(exerciseID: normalizedID, features: features))
        let matchingIndices = examples.indices.filter { examples[$0].exerciseID == normalizedID }
        if matchingIndices.count > Self.maximumExamplesPerExercise {
            let excess = matchingIndices.count - Self.maximumExamplesPerExercise
            let indicesToRemove = Set(matchingIndices.prefix(excess))
            examples = examples.enumerated().compactMap { index, example in
                indicesToRemove.contains(index) ? nil : example
            }
        }
        if examples.count > Self.maximumTotalExamples {
            examples.removeFirst(examples.count - Self.maximumTotalExamples)
        }
        persist()
    }

    /// How far this set's motion is from the user's OWN confirmed examples of the same
    /// exercise: 0 = same pattern, 1 = completely different axis mix. nil until there are
    /// at least 5 confirmed examples. Wrist axes depend on grip and arm position, so this
    /// is a personal reference, never a universal "what a squat looks like" rule.
    func distanceFromUsual(exerciseID: String, features: MotionFeatureVector) -> Double? {
        let mine = examples.filter { $0.exerciseID == exerciseID }
        guard mine.count >= 5, features.isValid else { return nil }
        let reference = (0..<3).map { axis -> Double in
            let v = mine.map { $0.features.axisEnergyShares[axis] }.sorted()
            return v[v.count / 2]
        }
        return 0.5 * zip(reference, features.axisEnergyShares).reduce(0) { $0 + abs($1.0 - $1.1) }
    }

    func clearAll() {
        examples.removeAll()
        defaults.removeObject(forKey: examplesKey)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(examples) else { return }
        defaults.set(data, forKey: examplesKey)
    }
}
