import SwiftUI
import Charts

struct EstimatedOneRMCard: View {

    @Environment(AppState.self) private var appState
    var sessions: [TrainingSession]

    @State private var exercises: [E1RMExercise] = []
    @State private var selectedIndex: Int = 0

    private var useLbs: Bool { appState.profile.prefersLbs }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !exercises.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "trophy.fill")
                            .foregroundColor(Pulse.nutrition)
                        Text("Estimated 1RM Tracker")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(exercises.indices, id: \.self) { i in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { selectedIndex = i }
                                } label: {
                                    Text(exercises[i].name)
                                        .font(.pulse(.caption))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .frame(minHeight: 44)
                                        .background(selectedIndex == i
                                            ? Pulse.nutrition.opacity(0.2)
                                            : Pulse.surfaceElevatedFallback)
                                        .foregroundColor(selectedIndex == i
                                            ? Pulse.nutrition
                                            : Pulse.textSecondary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(PulsePress())
                            }
                        }
                    }

                    if selectedIndex < exercises.count {
                        let ex = exercises[selectedIndex]

                        HStack(spacing: 16) {
                            VStack(spacing: 2) {
                                let current = useLbs ? ex.currentE1RM * WeightUnit.lbPerKg : ex.currentE1RM
                                Text(String(format: "%.0f", current))
                                    .font(.pulse(size: 22, weight: .bold, design: .rounded))
                                Text(WeightUnit.label(useLbs))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }

                            if let change = ex.changePercent {
                                VStack(spacing: 2) {
                                    HStack(spacing: 2) {
                                        if let up = Pulse.positiveDelta(change) {
                                            Image(systemName: "arrow.up.right")
                                                .font(.pulse(size: 13, weight: .bold))
                                            Text(up)
                                                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                                        } else {
                                            Image(systemName: "equal.circle")
                                                .font(.pulse(size: 13, weight: .bold))
                                            Text("Steady")
                                                .font(.pulse(size: 13, weight: .bold))
                                        }
                                    }
                                    .foregroundColor(change > 0 ? Pulse.positive : Pulse.textSecondary)
                                    Text("trend")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(ex.dataPoints.count) sessions")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                if let best = ex.allTimeBest {
                                    let bestDisplay = useLbs ? best * WeightUnit.lbPerKg : best
                                    Text(Tr.f("Best: %.0f %@", bestDisplay, WeightUnit.label(useLbs)))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                }
                            }
                        }

                        if ex.dataPoints.count >= 2 {
                            Chart(ex.dataPoints) { point in
                                LineMark(
                                    x: .value("Date", point.date),
                                    y: .value("e1RM", useLbs ? point.e1rm * WeightUnit.lbPerKg : point.e1rm)
                                )
                                .foregroundStyle(Pulse.nutrition)
                                .interpolationMethod(.catmullRom)

                                AreaMark(
                                    x: .value("Date", point.date),
                                    y: .value("e1RM", useLbs ? point.e1rm * WeightUnit.lbPerKg : point.e1rm)
                                )
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Pulse.nutrition.opacity(0.2), .clear],
                                        startPoint: .top, endPoint: .bottom
                                    )
                                )
                                .interpolationMethod(.catmullRom)

                                PointMark(
                                    x: .value("Date", point.date),
                                    y: .value("e1RM", useLbs ? point.e1rm * WeightUnit.lbPerKg : point.e1rm)
                                )
                                .foregroundStyle(Pulse.nutrition)
                                .symbolSize(16)
                            }
                            .frame(height: 80)
                            .chartYScale(domain: .automatic(includesZero: false))
                            .chartXAxis {
                                AxisMarks(values: .stride(by: .day, count: 14)) {
                                    AxisValueLabel(format: .dateTime.day().month())
                                        .font(.pulse(.caption))
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                                    AxisValueLabel()
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }

                    Text("Epley formula: weight × (1 + reps ÷ 30). Tracks your strength ceiling over time.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func compute() {
        let completed = sessions.filter(\.isCompleted).sorted { $0.date < $1.date }
        var exerciseData: [String: [(date: Date, e1rm: Double)]] = [:]

        for session in completed {
            for log in session.exercises {
                let best = log.sets.filter(\.isCompleted)
                    .map { set -> Double in
                        guard set.reps > 0 else { return set.weightKg }
                        return set.e1RMKg
                    }
                    .max() ?? 0
                guard best > 0 else { continue }
                exerciseData[log.exerciseName, default: []].append((session.date, best))
            }
        }

        exercises = exerciseData
            .filter { $0.value.count >= 2 }
            .map { name, points in
                let sorted = points.sorted { $0.date < $1.date }
                let current = sorted.last?.e1rm ?? 0
                let first = sorted.first?.e1rm ?? 0
                let change = first > 0 ? ((current - first) / first) * 100 : nil
                let best = sorted.map(\.e1rm).max()

                return E1RMExercise(
                    name: name,
                    currentE1RM: current,
                    changePercent: change,
                    allTimeBest: best,
                    dataPoints: sorted.suffix(20).map {
                        E1RMPoint(date: $0.date, e1rm: $0.e1rm)
                    }
                )
            }
            .sorted { $0.currentE1RM > $1.currentE1RM }
            .prefix(10)
            .map { $0 }

        selectedIndex = 0
    }
}

private struct E1RMExercise: Identifiable {
    let name: String
    let currentE1RM: Double
    let changePercent: Double?
    let allTimeBest: Double?
    let dataPoints: [E1RMPoint]
    var id: String { name }
}

private struct E1RMPoint: Identifiable {
    let id = UUID()
    let date: Date
    let e1rm: Double
}
