import SwiftUI

struct StrengthStandardsCard: View {

    @Environment(AppState.self) private var appState
    let sessions: [TrainingSession]

    private var standards: [LiftStandard] {
        let bodyweight = appState.profile.currentWeightKg
        let sex = appState.profile.sexRaw
        guard bodyweight > 0 else { return [] }

        let lifts = keyLifts(from: sessions)
        guard !lifts.isEmpty else { return [] }

        return lifts.compactMap { name, bestE1RM in
            guard let thresholds = standardThresholds(for: name, bodyweight: bodyweight, sex: sex) else { return nil }
            let level = classifyLevel(e1rm: bestE1RM, thresholds: thresholds)
            let ratio = bestE1RM / bodyweight
            return LiftStandard(
                name: name,
                e1rm: bestE1RM,
                bwRatio: ratio,
                level: level,
                nextThreshold: nextTarget(e1rm: bestE1RM, thresholds: thresholds),
                currentFloor: currentFloor(level: level, thresholds: thresholds, bodyweight: bodyweight)
            )
        }
        .sorted { $0.level.order > $1.level.order }
    }

    private func keyLifts(from sessions: [TrainingSession]) -> [(String, Double)] {
        var best: [String: Double] = [:]
        let targetNames = Set([
            "Bench Press", "Flat Bench Press",
            "Squat", "Barbell Back Squat", "Back Squat",
            "Deadlift", "Conventional Deadlift", "Barbell Deadlift",
            "Overhead Press", "Barbell Overhead Press", "Standing Overhead Press",
            "Barbell Row", "Bent-Over Row", "Bent Over Barbell Row"
        ].map { $0.lowercased() })

        for session in sessions {
            for log in session.exercises {
                let normalized = log.exerciseName.lowercased()
                guard targetNames.contains(normalized) || isCompoundMatch(normalized) else { continue }
                for set in log.sets where set.isCompleted && set.weightKg > 0 {
                    let e1rm = set.weightKg * (1 + Double(set.reps) / 30.0)
                    let key = canonicalName(normalized)
                    if e1rm > (best[key] ?? 0) {
                        best[key] = e1rm
                    }
                }
            }
        }
        return best.map { ($0.key, $0.value) }
    }

    private func isCompoundMatch(_ name: String) -> Bool {
        name.contains("bench press") || name.contains("squat") ||
        name.contains("deadlift") || name.contains("overhead press") ||
        name.contains("barbell row")
    }

    private func canonicalName(_ name: String) -> String {
        if name.contains("bench") { return "Bench Press" }
        if name.contains("squat") { return "Squat" }
        if name.contains("deadlift") { return "Deadlift" }
        if name.contains("overhead") || name.contains("ohp") { return "OHP" }
        if name.contains("row") { return "Barbell Row" }
        return name.capitalized
    }

    private struct Thresholds {
        let beginner: Double
        let novice: Double
        let intermediate: Double
        let advanced: Double
        let elite: Double
    }

    private func standardThresholds(for lift: String, bodyweight: Double, sex: String) -> Thresholds? {
        let isMale = sex == "male"
        switch lift {
        case "Bench Press":
            return isMale
                ? Thresholds(beginner: 0.5, novice: 0.75, intermediate: 1.0, advanced: 1.5, elite: 2.0)
                : Thresholds(beginner: 0.25, novice: 0.5, intermediate: 0.75, advanced: 1.0, elite: 1.5)
        case "Squat":
            return isMale
                ? Thresholds(beginner: 0.75, novice: 1.0, intermediate: 1.5, advanced: 2.0, elite: 2.5)
                : Thresholds(beginner: 0.5, novice: 0.75, intermediate: 1.0, advanced: 1.5, elite: 2.0)
        case "Deadlift":
            return isMale
                ? Thresholds(beginner: 1.0, novice: 1.25, intermediate: 1.75, advanced: 2.5, elite: 3.0)
                : Thresholds(beginner: 0.5, novice: 1.0, intermediate: 1.25, advanced: 1.75, elite: 2.5)
        case "OHP":
            return isMale
                ? Thresholds(beginner: 0.35, novice: 0.55, intermediate: 0.75, advanced: 1.0, elite: 1.4)
                : Thresholds(beginner: 0.2, novice: 0.35, intermediate: 0.5, advanced: 0.75, elite: 1.0)
        case "Barbell Row":
            return isMale
                ? Thresholds(beginner: 0.5, novice: 0.75, intermediate: 1.0, advanced: 1.3, elite: 1.75)
                : Thresholds(beginner: 0.3, novice: 0.5, intermediate: 0.75, advanced: 1.0, elite: 1.3)
        default: return nil
        }
    }

    private func classifyLevel(e1rm: Double, thresholds: Thresholds) -> StrengthLevel {
        let bw = appState.profile.currentWeightKg
        let ratio = e1rm / bw
        if ratio >= thresholds.elite { return .elite }
        if ratio >= thresholds.advanced { return .advanced }
        if ratio >= thresholds.intermediate { return .intermediate }
        if ratio >= thresholds.novice { return .novice }
        return .beginner
    }

    private func currentFloor(level: StrengthLevel, thresholds: Thresholds, bodyweight: Double) -> Double {
        switch level {
        case .beginner: return 0
        case .novice: return thresholds.novice * bodyweight
        case .intermediate: return thresholds.intermediate * bodyweight
        case .advanced: return thresholds.advanced * bodyweight
        case .elite: return thresholds.elite * bodyweight
        }
    }

    private func nextTarget(e1rm: Double, thresholds: Thresholds) -> Double? {
        let bw = appState.profile.currentWeightKg
        let ratio = e1rm / bw
        let levels = [thresholds.beginner, thresholds.novice, thresholds.intermediate, thresholds.advanced, thresholds.elite]
        if let next = levels.first(where: { $0 > ratio }) {
            return next * bw
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "chart.bar.xaxis.ascending")
                    .foregroundColor(Pulse.hydration)
                Text(Tr.t("Strength Standards"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
            }

            if standards.isEmpty {
                Text(Tr.t("Log compound lifts (bench, squat, deadlift, OHP, rows) to see your strength level"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(standards) { standard in
                    StandardRow(standard: standard, useLbs: appState.profile.prefersLbs)
                }

                Text(Tr.t("Based on your best estimated 1-rep max vs bodyweight (popular strength-standards ratios)."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 14)
    }
}

private struct StandardRow: View {
    let standard: LiftStandard
    let useLbs: Bool

    private var unit: String { useLbs ? "lbs" : "kg" }
    private func disp(_ kg: Double) -> Double { useLbs ? kg * 2.20462 : kg }

    /// 0…1 progress toward the next level (1 when already Elite).
    private var progressToNext: Double {
        guard let next = standard.nextThreshold, standard.currentFloor < next else { return 1 }
        return min(1, max(0, (standard.e1rm - standard.currentFloor) / (next - standard.currentFloor)))
    }

    private var nextLevelName: String? {
        StrengthLevel.allCases.first { $0.order == standard.level.order + 1 }?.rawValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(standard.name)
                    .font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(String(format: "%.0f %@", disp(standard.e1rm), unit))
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                    .monospacedDigit()
            }

            // Five-step level meter: reached levels filled, current one fills toward the next.
            HStack(spacing: 4) {
                ForEach(StrengthLevel.allCases, id: \.self) { level in
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            if level.order < standard.level.order {
                                Capsule().fill(level.color)
                            } else if level.order == standard.level.order {
                                Capsule().fill(level.color)
                                    .frame(width: max(8, geo.size.width * progressToNext))
                            }
                        }
                    }
                    .frame(height: 8)
                }
            }

            HStack {
                Text(Tr.t(standard.level.rawValue))
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(standard.level.color)
                Text("· " + Tr.f("%.1f× bodyweight", standard.bwRatio))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
                Spacer()
                if let next = standard.nextThreshold, let name = nextLevelName {
                    Text(Tr.f("+%lld %@ to %@", Int((disp(next) - disp(standard.e1rm)).rounded()), Tr.t(unit), Tr.t(name)))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.nutrition)
                } else {
                    Text(Tr.t("Top level reached"))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.positive)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

private enum StrengthLevel: String, CaseIterable {
    case beginner = "Beginner"
    case novice = "Novice"
    case intermediate = "Intermediate"
    case advanced = "Advanced"
    case elite = "Elite"

    var color: Color {
        switch self {
        case .beginner: return Color(hex: "94A3B8")
        case .novice: return Pulse.positive
        case .intermediate: return Pulse.hydration
        case .advanced: return Pulse.ai
        case .elite: return Pulse.nutrition
        }
    }

    var short: String {
        switch self {
        case .beginner: return "B"
        case .novice: return "N"
        case .intermediate: return "I"
        case .advanced: return "A"
        case .elite: return "E"
        }
    }

    var order: Int {
        switch self {
        case .beginner: return 0
        case .novice: return 1
        case .intermediate: return 2
        case .advanced: return 3
        case .elite: return 4
        }
    }
}

private struct LiftStandard: Identifiable {
    let name: String
    let e1rm: Double
    let bwRatio: Double
    let level: StrengthLevel
    let nextThreshold: Double?
    /// e1RM (kg) where the current level starts — needed to draw progress to the next one.
    var currentFloor: Double = 0
    var id: String { name }
}
