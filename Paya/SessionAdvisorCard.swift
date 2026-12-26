import SwiftUI

// Up to 3 plain suggestions: add / remove / replace / cardio.
// Rules only (see SessionAdvisor). Not medical advice.
struct SessionAdvisorCard: View {
    @Environment(AppState.self) private var appState
    let sessions: [TrainingSession]
    @State private var confirming = false
    @State private var loading = false
    @State private var aiText: String?
    @State private var aiFailed = false

    private var suggestions: [SessionAdvisor.Suggestion] {
        let input = SessionAdvisor.buildInput(sessions: sessions, goal: appState.profile.goal, weeklyCardioMinutes: nil)
        return Array(SessionAdvisor.suggestions(for: input).prefix(3))
    }

    private func icon(_ k: SessionAdvisor.Kind) -> String {
        switch k {
        case .add: return "plus.circle.fill"
        case .remove: return "minus.circle.fill"
        case .replace: return "arrow.triangle.2.circlepath.circle.fill"
        case .cardio: return "figure.walk.circle.fill"
        }
    }

    var body: some View {
        let items = suggestions
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("For your goal")
                    .font(.subheadline.weight(.bold))
                ForEach(items) { s in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: icon(s.kind))
                            .font(.pulse(size: 20))
                            .foregroundColor(Pulse.ai)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: s.title).font(.pulse(size: 13, weight: .semibold))
                            Text(verbatim: s.reason)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                if let aiText, !aiText.isEmpty {
                    Text(verbatim: aiText)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if aiFailed {
                    Text("AI coach is not available right now.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Button { confirming = true } label: {
                    Label(Tr.t(loading ? "Thinking…" : "Ask AI coach"), systemImage: "sparkles")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.aiText)
                        .frame(minHeight: 44)
                }
                .disabled(loading)
            }
            .payaCard(padding: 14)
            .aiQuotaPaywall()
            .aiConsentDialog(
                isPresented: $confirming,
                sendTitle: Tr.t("Send a summary to the AI coach?"),
                sendLabel: Tr.t("Send summary"),
                detail: Tr.t("Only totals are sent: your goal, sets per muscle and stalled lifts. No names, dates or raw logs."),
                onDevice: true   // Dec 25 (QA): runs on Apple Intelligence on the phone; nothing is sent
            ) { Task { await askAI() } }
        }
    }

    private func askAI() async {
        loading = true; aiFailed = false
        defer { loading = false }
        let input = SessionAdvisor.buildInput(sessions: sessions, goal: appState.profile.goal, weeklyCardioMinutes: nil)
        do {
            aiText = try await AIQuota.shared.askCoach(summary: SessionAdvisor.aiSummary(for: input))
        } catch is AIQuota.QuotaError {
            aiText = AIQuota.shared.calmMessage
        } catch let e as OnDeviceCoach.Failure {
            aiText = e.errorDescription   // Dec 25 (QA): the real reason; the rule-based suggestions above stay
        } catch {
            aiFailed = true
        }
    }
}
