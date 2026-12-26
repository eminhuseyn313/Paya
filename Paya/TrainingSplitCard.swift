import SwiftUI

struct TrainingSplitCard: View {

    var sessions: [TrainingSession]

    @State private var splitDays: [SplitDay] = []
    @State private var detectedSplit: String = ""
    @State private var avgRestDays: Double = 0

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if splitDays.count >= 3 {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "calendar.badge.clock")
                            .foregroundColor(Pulse.ai)
                        Text("Training Split")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(Tr.t(detectedSplit))
                            .font(.pulse(.micro))
                            .foregroundColor(Pulse.onFill)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Pulse.ai)
                            .clipShape(Capsule())
                    }

                    HStack(spacing: 4) {
                        ForEach(splitDays) { day in
                            VStack(spacing: 4) {
                                Text(day.dayLabel)
                                    .font(.pulse(.micro))
                                    .foregroundColor(Pulse.textTertiary)

                                RoundedRectangle(cornerRadius: 4)
                                    .fill(day.color.opacity(0.2))
                                    .frame(height: 32)
                                    .overlay(
                                        Text(day.muscleLabel)
                                            .font(.pulse(.micro))
                                            .foregroundColor(day.color)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.center)
                                            .padding(2)
                                    )
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    HStack(spacing: 16) {
                        splitStat(label: "Avg rest between", value: Tr.f("%.1f days", avgRestDays))
                        splitStat(label: "Sessions/week", value: String(format: "%.1f", Double(splitDays.filter { !$0.isRest }.count) / max(1, Double(splitDays.count) / 7)))
                        splitStat(label: "Pattern", value: detectedSplit)
                    }

                    Text("Based on your last 4 weeks of training. The split is detected from the primary muscle groups trained each session day.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func splitStat(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.pulse(.caption))
            Text(Tr.t(label))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    private func compute() {
        let calendar = Calendar.current
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: Date())!
        let recent = sessions
            .filter { $0.isCompleted && $0.date >= fourWeeksAgo }
            .sorted { $0.date < $1.date }

        guard recent.count >= 3 else { return }

        var dayMuscles: [Int: [String: Int]] = [:]

        for session in recent {
            let weekday = calendar.component(.weekday, from: session.date)
            for log in session.exercises {
                let mg = log.muscleGroup.isEmpty ? "Other" : log.muscleGroup
                dayMuscles[weekday, default: [:]][mg, default: 0] += log.sets.filter(\.isCompleted).count
            }
        }

        let dayNames = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        var days: [SplitDay] = []

        for wd in 1...7 {
            if let muscles = dayMuscles[wd] {
                let top = muscles.sorted { $0.value > $1.value }.prefix(2)
                let label = top.map(\.key).joined(separator: "\n")
                let primary = top.first?.key ?? ""
                days.append(SplitDay(
                    dayLabel: dayNames[wd],
                    muscleLabel: label,
                    isRest: false,
                    color: colorForMuscle(primary)
                ))
            } else {
                days.append(SplitDay(
                    dayLabel: dayNames[wd],
                    muscleLabel: "Rest",
                    isRest: true,
                    color: .secondary
                ))
            }
        }

        splitDays = days

        let trainingDayCount = days.filter { !$0.isRest }.count
        let restDayCount = days.filter(\.isRest).count
        avgRestDays = trainingDayCount > 1 ? Double(restDayCount) / Double(trainingDayCount) : 0

        let uniqueMuscles = Set(dayMuscles.values.flatMap { $0.keys })
        if trainingDayCount >= 5 {
            detectedSplit = uniqueMuscles.count > 4 ? "Bro Split" : "PPL"
        } else if trainingDayCount >= 3 {
            let hasUpperLower = uniqueMuscles.contains(where: { $0.lowercased().contains("chest") || $0.lowercased().contains("back") })
                && uniqueMuscles.contains(where: { $0.lowercased().contains("quad") || $0.lowercased().contains("glute") })
            detectedSplit = hasUpperLower ? "Upper/Lower" : "Full Body"
        } else {
            detectedSplit = "Full Body"
        }
    }

    private func colorForMuscle(_ muscle: String) -> Color {
        let m = muscle.lowercased()
        if m.contains("chest") || m.contains("tricep") { return Pulse.vitals }
        if m.contains("back") || m.contains("bicep") { return Pulse.hydration }
        if m.contains("shoulder") || m.contains("delt") { return Pulse.nutrition }
        if m.contains("quad") || m.contains("glute") || m.contains("leg") { return Pulse.positive }
        if m.contains("ham") || m.contains("calv") { return Pulse.recovery }
        if m.contains("core") || m.contains("ab") { return Pulse.ai }
        return Pulse.warning
    }
}

private struct SplitDay: Identifiable {
    let dayLabel: String
    let muscleLabel: String
    let isRest: Bool
    let color: Color
    var id: String { dayLabel }
}
