import SwiftUI
import SwiftData

// MARK: - Muscle Recovery Insight Card

struct MuscleRecoveryInsightCard: View {
    var sessions: [TrainingSession]

    @Environment(\.modelContext) private var modelContext
    @State private var expanded = false

    private var insight: MuscleRecoveryInsightEngine.Insight? {
        MuscleRecoveryInsightEngine.generate(sessions: sessions, context: modelContext)
    }

    var body: some View {
        if let insight {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "pills.circle.fill")
                        .foregroundColor(Pulse.ai)
                    Text(Tr.t("Recovery Focus"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    CardInfoButton(
                        title: "Recovery Focus",
                        explanation: "Cross-references this week's hardest-loaded muscle group (from Weekly Volume vs. Landmarks) against your actual active supplement stack — not a claim that any supplement targets a specific muscle, just a reminder of which general recovery levers (protein timing, magnesium, sleep) matter most given how much you loaded this week."
                    )
                    Spacer()
                }
                Text(insight.text)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(expanded ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    withAnimation(Pulse.Motion.standard) { expanded.toggle() }
                    Haptics.select()
                } label: {
                    Text(expanded ? Tr.t("Less") : Tr.t("More"))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.hydration)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
            .payaCard(padding: 14)
        }
    }
}
