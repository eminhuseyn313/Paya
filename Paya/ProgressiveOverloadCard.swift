import SwiftUI

struct ProgressiveOverloadCard: View {

    @Environment(AppState.self) private var appState
    var sessions: [TrainingSession]

    @State private var exercises: [OverloadItem] = []

    private var useLbs: Bool { appState.profile.prefersLbs }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !exercises.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "arrow.up.forward.circle.fill")
                            .foregroundColor(Pulse.positive)
                        Text("Progressive Overload")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                    }

                    Text("Exercises where you've increased weight or reps over the last 4 sessions.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)

                    ForEach(exercises) { item in
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(item.isProgressing ? Pulse.positive.opacity(0.12) : Pulse.nutrition.opacity(0.12))
                                    .frame(width: 28, height: 28)
                                Image(systemName: item.isProgressing ? "arrow.up" : "minus")
                                    .font(.pulse(.caption))
                                    .foregroundColor(item.isProgressing ? Pulse.positive : Pulse.nutrition)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.pulse(.caption))
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    let startW = useLbs ? item.startWeight * WeightUnit.lbPerKg : item.startWeight
                                    let endW = useLbs ? item.endWeight * WeightUnit.lbPerKg : item.endWeight
                                    Text(String(format: "%.0f→%.0f %@", startW, endW, WeightUnit.label(useLbs)))
                                        .font(.pulse(size: 13, design: .rounded))
                                        .foregroundColor(Pulse.textTertiary)
                                    if item.repsChange != 0 {
                                        Text(item.repsChange > 0 ? "+\(item.repsChange) reps" : "\(item.repsChange) reps")
                                            .font(.pulse(.caption))
                                            .foregroundColor(item.repsChange > 0 ? Pulse.positive : Pulse.textSecondary)
                                    }
                                }
                            }

                            Spacer()

                            if item.isProgressing {
                                Text(String(format: "+%.0f%%", item.changePercent))
                                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(Pulse.positive)
                            } else {
                                Text("Plateau")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.nutrition)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func compute() {
        var exerciseHistory: [String: [(weight: Double, reps: Int, date: Date)]] = [:]

        for session in sessions.filter(\.isCompleted).sorted(by: { $0.date < $1.date }) {
            for log in session.exercises {
                let completed = log.sets.filter(\.isCompleted)
                guard !completed.isEmpty else { continue }
                let maxWeight = completed.map(\.weightKg).max() ?? 0
                let avgReps = completed.map(\.reps).reduce(0, +) / max(1, completed.count)
                guard maxWeight > 0 else { continue }
                exerciseHistory[log.exerciseName, default: []].append((maxWeight, avgReps, session.date))
            }
        }

        exercises = exerciseHistory.compactMap { name, history in
            guard history.count >= 2 else { return nil }
            let recent = history.suffix(4)
            guard let first = recent.first, let last = recent.last else { return nil }

            let weightChange = last.weight - first.weight
            let repsChange = last.reps - first.reps
            let changePercent = first.weight > 0 ? (weightChange / first.weight) * 100 : 0
            let isProgressing = weightChange > 0 || (weightChange == 0 && repsChange > 0)

            return OverloadItem(
                name: name,
                startWeight: first.weight,
                endWeight: last.weight,
                repsChange: repsChange,
                changePercent: changePercent,
                isProgressing: isProgressing
            )
        }
        .sorted { $0.changePercent > $1.changePercent }
        .prefix(8)
        .map { $0 }
    }
}

private struct OverloadItem: Identifiable {
    let name: String
    let startWeight: Double
    let endWeight: Double
    let repsChange: Int
    let changePercent: Double
    let isProgressing: Bool
    var id: String { name }
}
