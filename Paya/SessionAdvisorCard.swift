import SwiftUI

// Up to 3 plain suggestions: add / remove / replace / cardio.
// Rules only (see SessionAdvisor). Not medical advice.
struct SessionAdvisorCard: View {
    @Environment(AppState.self) private var appState
    let sessions: [TrainingSession]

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
                                .font(.pulse(size: 11))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .payaCard(padding: 14)
        }
    }
}
