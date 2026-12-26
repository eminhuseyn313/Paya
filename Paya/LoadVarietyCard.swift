import SwiftUI
import SwiftData

/// "Are your days too similar?" — shows only when 7 days have enough training.
/// Plain words, no red, one sentence (see docs/design/10_DECISIONS.md).
struct LoadVarietyCard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var result: LoadVarietyEngine.Result?

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let r = result {
                let (word, icon, tint, sentence) = style(r.band)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar.day.timeline.leading")
                            .foregroundColor(tint)
                        Text(Tr.t("Variety this week"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer(minLength: 0)
                        HStack(spacing: 4) {
                            Image(systemName: icon)
                            Text(word)
                        }
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(tint)
                        .clipShape(Capsule())
                    }
                    Text(sentence)
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(Tr.t("Estimate, not medical."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .pulseCard(tint: tint)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; load(); didAppearOnce = true }
    }

    private func style(_ b: LoadVarietyEngine.Band) -> (String, String, Color, String) {
        switch b {
        case .varied:
            return (Tr.t("Varied"), "checkmark.circle.fill", Pulse.positive,
                    Tr.t("Hard and easy days are mixed well. That helps you recover."))
        case .steady:
            return (Tr.t("Steady"), "circle.fill", Pulse.recovery,
                    Tr.t("Your days look quite alike. One easier day would help."))
        case .same:
            return (Tr.t("Very similar"), "minus.circle.fill", Pulse.warning,
                    Tr.t("Almost every day is the same effort. Make one day lighter or take a rest day."))
        }
    }

    private func load() {
        let cal = Calendar.current
        let pid = ActiveProfile.id
        let today = cal.startOfDay(for: Date())
        guard let start = cal.date(byAdding: .day, value: -6, to: today) else { return }
        let desc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= start
            }
        )
        guard let sessions = try? modelContext.fetch(desc) else { return }
        var loads = [Double](repeating: 0, count: 7)
        for s in sessions {
            let day = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: s.date)).day ?? -1
            guard (0..<7).contains(day) else { continue }
            loads[day] += s.exercises.reduce(0.0) { t, ex in
                t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
            }
        }
        result = LoadVarietyEngine.evaluate(dailyLoads: loads)
    }
}
