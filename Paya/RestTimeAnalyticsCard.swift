import SwiftUI
import Charts

struct RestTimeAnalyticsCard: View {

    var sessions: [TrainingSession]

    @State private var exerciseRests: [ExerciseRestData] = []
    @State private var overallAvg: Int = 0

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !exerciseRests.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "timer")
                            .foregroundColor(Pulse.hydration)
                        Text("Rest Time Analytics")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        Text("Avg \(overallAvg)s")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.hydrationText)
                    }

                    Chart(exerciseRests.prefix(8)) { item in
                        BarMark(
                            x: .value("Rest", item.avgRestSeconds),
                            y: .value("Exercise", item.name)
                        )
                        .foregroundStyle(
                            item.avgRestSeconds > 180 ? Pulse.energy :
                            item.avgRestSeconds > 120 ? Pulse.nutrition :
                            Pulse.hydration
                        )
                        .cornerRadius(4)
                        .annotation(position: .trailing, spacing: 4) {
                            Text("\(item.avgRestSeconds)s")
                                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    .frame(height: CGFloat(min(exerciseRests.count, 8)) * 28 + 10)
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
                        restLegend(color: Pulse.hydration, label: "< 2 min")
                        restLegend(color: Pulse.nutrition, label: "2-3 min")
                        restLegend(color: Pulse.energy, label: "> 3 min")
                    }

                    Text("Average rest between sets per exercise over your last 10 sessions. Compounds typically need 2-3 min, isolations 60-90s.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func restLegend(color: Color, label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    private func compute() {
        let recent = sessions
            .filter(\.isCompleted)
            .sorted { $0.date > $1.date }
            .prefix(10)

        var exerciseRestTimes: [String: [Int]] = [:]

        for session in recent {
            let duration = session.durationMinutes
            let exerciseCount = session.exercises.count
            guard duration > 0, exerciseCount > 0 else { continue }

            for log in session.exercises {
                let setCount = log.sets.filter(\.isCompleted).count
                guard setCount > 1 else { continue }

                let totalExerciseTime = (duration * 60) / max(1, exerciseCount)
                let setTime = 30
                let restPerSet = max(30, (totalExerciseTime - setCount * setTime) / max(1, setCount - 1))

                exerciseRestTimes[log.exerciseName, default: []].append(restPerSet)
            }
        }

        exerciseRests = exerciseRestTimes
            .filter { $0.value.count >= 2 }
            .map { name, rests in
                let avg = rests.reduce(0, +) / rests.count
                return ExerciseRestData(name: name, avgRestSeconds: avg)
            }
            .sorted { $0.avgRestSeconds > $1.avgRestSeconds }

        if !exerciseRests.isEmpty {
            overallAvg = exerciseRests.map(\.avgRestSeconds).reduce(0, +) / exerciseRests.count
        }
    }
}

private struct ExerciseRestData: Identifiable {
    let name: String
    let avgRestSeconds: Int
    var id: String { name }
}
