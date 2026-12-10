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

