import SwiftUI

struct PostWorkoutNutritionCard: View {

    @Environment(AppState.self) private var appState
    var session: TrainingSession

    private var intensity: SessionIntensity {
        let vol = session.exercises.reduce(0.0) { t, ex in
            t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.weightKg * Double($1.reps) }
        }
        let duration = session.durationMinutes
        let trimp = session.sessionTrimpScore ?? 0

        if trimp > 150 || vol > 15000 || duration > 75 { return .high }
        if trimp > 80 || vol > 8000 || duration > 45 { return .moderate }
        return .light
    }

    private var bw: Double {
        appState.profile.currentWeightKg > 0 ? appState.profile.currentWeightKg : 75
    }

    private var proteinTarget: Int {
        switch intensity {
        case .high: return Int(bw * 0.5)
        case .moderate: return Int(bw * 0.4)
        case .light: return Int(bw * 0.3)
        }
    }

    private var carbTarget: Int {
        switch intensity {
        case .high: return Int(bw * 0.8)
        case .moderate: return Int(bw * 0.5)
        case .light: return Int(bw * 0.3)
        }
    }

    private var windowMinutes: Int {
        switch intensity {
        case .high: return 30
        case .moderate: return 60
        case .light: return 90
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ZStack {
                    Circle()
                        .fill(Pulse.positive.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: "fork.knife")
                        .font(.pulse(size: 14))
                        .foregroundColor(Pulse.positive)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Post-Workout Nutrition")
                        .font(.pulse(size: 15, weight: .semibold))
                    Text(Tr.f("Eat within %lld min to help recovery", windowMinutes))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
                Text(intensity.label)
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(intensity.color)
                    .clipShape(Capsule())
            }

            HStack(spacing: 12) {
                macroBlock(value: "\(proteinTarget)g", label: "Protein", color: Pulse.hydration, icon: "p.circle.fill")
                macroBlock(value: "\(carbTarget)g", label: "Carbs", color: Pulse.nutrition, icon: "c.circle.fill")
                macroBlock(value: "Low", label: "Fat", color: Pulse.vitals, icon: "f.circle.fill")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Suggested meals")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)

                ForEach(mealSuggestions, id: \.self) { meal in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Pulse.positive)
                            .frame(width: 4, height: 4)
                        Text(meal)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                    }
                }
            }
            .padding(.top, 2)

            Text("Prioritize fast-digesting protein + carbs. Delay fat to avoid slowing absorption.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 14)
    }

    private func macroBlock(value: String, label: String, color: Color, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(size: 14))
                .foregroundColor(color)
            Text(value)
                .font(.pulse(size: 14, weight: .bold, design: .rounded))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var mealSuggestions: [String] {
        switch intensity {
        case .high:
            return [
                Tr.t("Whey shake + banana + honey"),
                Tr.t("Rice + chicken breast + fruit juice"),
                Tr.t("Greek yogurt + granola + berries")
            ]
        case .moderate:
            return [
                Tr.t("Protein shake + rice cake"),
                Tr.t("Eggs + toast + fruit"),
                Tr.t("Cottage cheese + crackers")
            ]
        case .light:
            return [
                Tr.t("Protein bar + apple"),
                Tr.t("Smoothie with protein powder"),
                Tr.t("Boiled eggs + fruit")
            ]
        }
    }
}

private enum SessionIntensity {
    case light, moderate, high

    var label: String {
        switch self {
        case .light: return "Light"
        case .moderate: return "Moderate"
        case .high: return "Intense"
        }
    }

    var color: Color {
        switch self {
        case .light: return Pulse.positive
        case .moderate: return Pulse.nutrition
        case .high: return Pulse.warning
        }
    }
}
