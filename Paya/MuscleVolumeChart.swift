import SwiftUI
import Charts

struct MuscleVolumeChart: View {

    @Environment(AppState.self) private var appState
    var sessions: [TrainingSession]

    @State private var data: [MuscleVolume] = []

    private var useLbs: Bool { appState.profile.prefersLbs }

    var body: some View {
        Group {
            if !data.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .foregroundColor(Pulse.ai)
                        Text("Volume by Muscle (4 wk)")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                    }

                    Chart(data) { item in
                        BarMark(
                            x: .value("Volume", useLbs ? item.volumeKg * WeightUnit.lbPerKg : item.volumeKg),
                            y: .value("Muscle", item.muscle)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Pulse.ai, Pulse.hydration],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .cornerRadius(4)
                    }
                    .frame(height: CGFloat(data.count) * 28 + 10)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) {
                            AxisValueLabel()
                                .font(.pulse(.caption))
                        }
                    }
                    .chartYAxis {
                        AxisMarks {
                            AxisValueLabel()
                                .font(.pulse(.caption))
                        }
                    }

                    HStack(spacing: 12) {
                        let totalVol = data.reduce(0.0) { $0 + $1.volumeKg }
                        miniStat(label: Tr.t("Total"), value: VolumeText.text(kg: totalVol, useLbs: useLbs))
                        miniStat(label: "Top muscle", value: data.last?.muscle ?? "—")   // data is smallest → biggest (reversed for the chart)
                        miniStat(label: "Groups", value: "\(data.count)")
                    }
                }
                .payaCard(padding: 14)
            } else {
                // A 1 pt placeholder so the loading below runs: an empty Group never appears.
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .onAppear { compute() }
    }

    private func miniStat(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    private func compute() {
        let calendar = Calendar.current
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: Date())!
        let recent = sessions.filter { $0.isCompleted && $0.date >= fourWeeksAgo }

        var muscleVolume: [String: Double] = [:]
        for session in recent {
            for log in session.exercises {
                let group = log.muscleGroup
                guard !group.isEmpty else { continue }
                let vol = log.sets.filter(\.isCompleted)
                    .reduce(0.0) { $0 + $1.volumeKg }
                muscleVolume[group, default: 0] += vol
            }
        }

        data = muscleVolume
            .map { MuscleVolume(muscle: $0.key, volumeKg: $0.value) }
            .sorted { $0.volumeKg > $1.volumeKg }
            .prefix(10)
            .reversed()
            .map { $0 }
    }
}

private struct MuscleVolume: Identifiable {
    let muscle: String
    let volumeKg: Double
    var id: String { muscle }
}
