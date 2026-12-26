import Foundation

// MARK: - Plate Calculator
//
// "What plates do I put on each side for this weight?" Works in kilograms OR pounds.
// The maths itself lives in PlateMath (ExerciseLoadLogic.swift, tested on its own).

enum PlateCalculator {

    /// Standard metric plate set found in most commercial gyms.
    static let standardPlatesKg: [Double] = PlateMath.standardPlatesKg
    /// Standard pound plate set (45 / 35 / 25 / 10 / 5 / 2.5).
    static let standardPlatesLb: [Double] = PlateMath.standardPlatesLb

    enum BarWeight: Double, CaseIterable, Identifiable {
        case olympic = 20
        case womens = 15
        case training = 10
        /// No bar: plate-loaded machines and sleds ("plates only").
        case none = 0

        var id: Double { rawValue }

        var label: String {
            switch self {
            case .olympic: return Tr.t("Olympic (20kg)")
            case .womens: return Tr.t("Women's (15kg)")
            case .training: return Tr.t("Training bar (10kg)")
            case .none: return Tr.t("No bar")
            }
        }

        func label(useLbs: Bool) -> String {
            guard useLbs else { return label }
            switch self {
            case .olympic: return "Olympic (45 lb)"
            case .womens: return "Women's (35 lb)"
            case .training: return "Training bar (25 lb)"
            case .none: return "No bar"
            }
        }

        /// Bar weight in the user's unit. A pound gym's Olympic bar is 45 lb (not 44.1 lb).
        func weight(useLbs: Bool) -> Double {
            guard useLbs else { return rawValue }
            switch self {
            case .olympic: return 45
            case .womens: return 35
            case .training: return 25
            case .none: return 0
            }
        }
    }

    /// Greedy largest-plate-first breakdown for ONE side of the bar (kilograms).
    /// Kept for older callers; new code uses `breakdown`.
    static func platesPerSide(
        targetWeightKg: Double,
        barWeightKg: Double,
        availablePlates: [Double] = standardPlatesKg
    ) -> [Double]? {
        PlateMath.breakdown(total: targetWeightKg, bar: barWeightKg, plates: availablePlates).perSide
    }

    /// Plates for ONE side in the user's own unit (everything in kg or everything in lb).
    static func breakdown(totalKg: Double, bar: BarWeight, useLbs: Bool) -> PlateMath.Breakdown {
        let total = WeightUnit.display(totalKg, useLbs: useLbs)
        return PlateMath.breakdown(total: total, bar: bar.weight(useLbs: useLbs),
                                   plates: useLbs ? standardPlatesLb : standardPlatesKg)
    }

    static func achievedWeight(plates: [Double], barWeightKg: Double) -> Double {
        barWeightKg + plates.reduce(0, +) * 2
    }
}
