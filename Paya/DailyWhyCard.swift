import SwiftUI
import SwiftData

/// Home: one plain-language pattern from the user's own data, picked from the correlation
/// engine (strongest same-day or next-day link), with a one-line action and an evidence tap-through.
struct DailyWhyCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var gymNote: String?
    @State private var insights: [CorrelationEngine.Insight] = []
    @State private var lagged: [CorrelationEngine.LaggedInsight] = []
    @State private var days: [CorrelationEngine.DailyMetrics] = []
    @State private var showDetail = false
    @State private var started = false
    @State private var loaded = false

    private var top: CorrelationEngine.Insight? {
        insights.max { abs($0.r) < abs($1.r) }
    }

    /// Maps the effect side of a pattern onto the metrics experiments can track.
    private func experimentMetric(for insight: CorrelationEngine.Insight) -> ExperimentMetric {
        let id = insight.metricB.id.lowercased() + insight.metricA.id.lowercased()
        if id.contains("sleep") { return .sleepHours }
        if id.contains("flare") { return .flareFrequency }
        if id.contains("pain") || id.contains("soreness") { return .jointPain }
        return .energyLevel
    }

    var body: some View {
        Group {
            if let top {
                let advice = CorrelationAdvice.generate(for: top)
                Button { showDetail = true } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles").foregroundColor(Pulse.ai)
                            Text("Why today")
                                .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText)
                                .textCase(.uppercase)
                            Spacer()
                            Text(verbatim: "\(top.sampleSize) days")
                                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            Image(systemName: "chevron.right")
                                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                        }
                        Text(advice.headline)
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(advice.actionTip)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.positive)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if let gymNote {
                            // Gym brain: only shown when today's recovery matches a pattern
                            // confirmed in the user's own history (see RecoveryPerformanceEngine).
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "brain.head.profile")
                                    .font(.pulse(.caption)).foregroundColor(Pulse.ai)
                                Text(verbatim: gymNote)
                                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer().frame(height: 34)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .payaCard(padding: 14)
                }
                .buttonStyle(PulsePress())
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        guard !started else { return }
                        started = true
                        Haptics.success()
                        ExperimentStore.add(
                            title: advice.actionTip,
                            metric: experimentMetric(for: top),
                            startDate: .now,
                            notes: advice.headline,
                            context: modelContext
                        )
                    } label: {
                        Label(started ? "Experiment started" : "Try it for a week",
                              systemImage: started ? "checkmark.circle.fill" : "flask.fill")
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(started ? Pulse.positive : Pulse.ai)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                    }
                    .padding(.trailing, 6)
                }
                .padding(.bottom, 0)
                .sheet(isPresented: $showDetail) {
                    CorrelationDetailView(insights: insights, laggedInsights: lagged,
                                          days: days, sampleDays: days.count)
                }
            } else {
                // Keeps .task running while there is nothing to show yet (an empty Group never appears).
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .task {
            // Once per app run: this reads 60+ days of data, so it shouldn't redo it on every return to Home.
            guard !loaded else { return }
            loaded = true
            days = await CorrelationEngine.gatherDailyMetrics(context: modelContext)
            insights = CorrelationEngine.discoverInsights(from: days)
            lagged = CorrelationEngine.discoverLaggedInsights(from: days)
            await GymBrainStore.shared.refresh(context: modelContext, profile: appState.profile)
            gymNote = GymBrainStore.shared.todayNote
        }
    }
}
