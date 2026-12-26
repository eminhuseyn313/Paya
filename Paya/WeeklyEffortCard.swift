import SwiftUI
import SwiftData
import HealthKit

struct WeeklyEffortCard: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var report: EffortEngine.WeeklyReport? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                Image(systemName: appState.profile.goal.icon)
                    .foregroundColor(appState.profile.goal.color)
                Text("Weekly Effort · \(appState.profile.goal.displayName)")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if let report = report, report.hasScore {
                    Text(report.grade.label)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Pulse.energy)
                        .clipShape(Capsule())
                }
            }

            if let report = report {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Pulse.energy.opacity(0.18), lineWidth: 9)
                            .frame(width: 76, height: 76)
                        Circle()
                            .trim(from: 0, to: Double(report.score) / 100.0)
                            .stroke(Pulse.energy,
                                    style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .frame(width: 76, height: 76)
                            .rotationEffect(.degrees(-90))
                            .animation(PayaAnimation.dataChange, value: report.score)
                        VStack(spacing: 0) {
                            HeroNumberText(value: report.hasScore ? "\(report.score)" : "—", size: 22, color: report.hasScore ? Pulse.textPrimary : Pulse.textSecondary)
                            if report.hasScore {
                                Text("/100")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Weekly effort score \(report.score) of 100, grade \(report.grade.label)")

                    Text(report.hasScore ? report.headline : "Needs a logged session, heart-rate data or nutrition logs to score your week.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()
                }

                Divider()

                VStack(spacing: 8) {
                    ForEach(report.components) { component in
                        HStack(spacing: 10) {
                            Image(systemName: component.icon)
                                .font(.pulse(.caption))
                                .foregroundColor(scoreColor(component.score))
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(component.name)
                                    .font(.pulse(.caption))
                                Text(component.detail)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Text(component.measured ? "\(component.score)" : "—")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(component.measured ? Pulse.energyText : Pulse.textSecondary)
                                .monospacedDigit()
                        }
                    }
                }
                Text(Tr.t("Paya's own estimate from sets and activity. Estimate, not medical."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Computing your week…")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 14)
        .onAppear { Task { await recompute() } }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in Task { await recompute() } }
    }

    private func recompute() async {
        let planned = TrainingDayStore.all(context: modelContext)
            .filter { $0.weekday != 0 }.count

        let externalWorkouts = await HealthKitManager.shared.fetchRecentExternalWorkouts(daysBack: 7)
        let externalMinutes = Int(externalWorkouts.reduce(0.0) { $0 + $1.duration } / 60)

        report = EffortEngine.weeklyReport(
            goal: appState.profile.goal,
            context: modelContext,
            plannedSessionsPerWeek: max(1, planned),
            externalActiveMinutes: externalMinutes
        )
    }

    /// Effort is never judged with colour: high is not bad, low is not good. Always energy orange.
    private func scoreColor(_ score: Int) -> Color { Pulse.energy }
}
