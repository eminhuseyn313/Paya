import SwiftUI

// Plain-language explanations for terms that confuse beginners.
// Wording is a first draft written for newcomers, not clinical definitions:
// the "what it means" lines describe how Paya uses each number.
struct GlossaryTerm: Identifiable {
    let id: String
    let term: String
    let plain: String
    let forYou: String

    static let all: [GlossaryTerm] = [
        .init(id: "readiness", term: "Recovery",
              plain: Tr.t("A 0–100 estimate of how rested your body looks today, from sleep, heart rate and recent training."),
              forYou: Tr.t("A low score means Paya suggests lighter weights today.")),
        .init(id: "hrv", term: "HRV",
              plain: Tr.t("The small variation in time between heartbeats. Higher than your own normal usually means you are well recovered."),
              forYou: Tr.t("Compare it to your own average, not to other people.")),
        .init(id: "rhr", term: "Resting heart rate",
              plain: Tr.t("Your pulse at rest. If it runs above your usual, you may be tired or run down."),
              forYou: Tr.t("A few beats higher than normal is a hint to go easier.")),
        .init(id: "trimp", term: "Effort score",
              plain: Tr.t("A score for how hard a workout was, based on how long and how intense your heart rate was."),
              forYou: Tr.t("A high score yesterday means your body may still be recovering.")),
        .init(id: "acwr", term: "Heavier than usual",
              plain: Tr.t("How this week's training compares to your recent average. Big jumps are linked to more injuries in studies of team sports."),
              forYou: Tr.t("If you jumped a lot, a lighter day helps you adapt.")),
        .init(id: "deload", term: "Deload",
              plain: Tr.t("A planned easier day or week so your body can catch up and get stronger."),
              forYou: Tr.t("Lighter weights on purpose are not a step back.")),
        .init(id: "rpe", term: "RPE",
              plain: Tr.t("How hard a set felt, from 1 to 10. A 10 means you could not do another rep."),
              forYou: Tr.t("Most working sets should feel like 7–9.")),
        .init(id: "primed", term: "Ready",
              plain: Tr.t("Your recovery looks great today."),
              forYou: Tr.t("Paya suggests a small increase in weight.")),
        .init(id: "flare", term: "Flare day",
              plain: Tr.t("A day your condition is acting up, so Paya lowers the suggested weights by 25%."),
              forYou: Tr.t("You can turn it off any time from the top of the Train tab."))
    ]
}

struct GlossarySheet: View {
    @Environment(\.dismiss) private var dismiss
    var highlight: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Jan 2 2027 (expert review): "Flare day" only for people with condition tracking on.
                    ForEach(GlossaryTerm.all.filter { $0.id != "flare" || ConditionGate.isOnNow }) { t in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Tr.t(t.term))
                                .font(.pulse(size: 15, weight: .bold))
                                .foregroundColor(Pulse.textPrimary)
                            Text(Tr.t(t.plain))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                            Text(Tr.t(t.forYou))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.aiText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
                        .overlay(
                            RoundedRectangle(cornerRadius: Pulse.Radius.md)
                                .stroke(Pulse.ai.opacity(t.id == highlight ? 0.6 : 0), lineWidth: 1)
                        )
                    }
                }
                .padding(16)
            }
            .background(Pulse.surfaceFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("What do these mean?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A term label with a small "?" that opens the glossary on that term.
struct GlossaryLabel: View {
    let text: String
    let termId: String
    var font: Font = .pulse(.caption)
    var color: Color = Pulse.textTertiary
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            HStack(spacing: 4) {
                Text(text).font(font)
                Image(systemName: "questionmark.circle").font(.pulse(.caption))
            }
            .foregroundColor(color)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Tr.t("What do these mean?"))
        .sheet(isPresented: $show) { GlossarySheet(highlight: termId) }
    }
}
