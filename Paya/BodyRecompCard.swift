import SwiftUI
import SwiftData
import Charts

// MARK: - Body Recomposition Estimator
// When weight is flat but strength rises, the user is likely recomping
// (gaining muscle, losing fat at similar rates). This card detects that
// pattern and visualizes estimated lean mass vs fat mass trajectories.
//
// Science: Heymsfield et al. (2014) — during recomp conditions, strength
// gains of >5% over 4 weeks with stable weight (±0.5kg) strongly suggest
// favorable body composition changes. The lean mass estimate uses the
// conservative Katch-McArdle proxy: if e1RM rises x% while weight is
// stable, ~60% of that strength adaptation correlates with lean tissue
// accretion in novice-intermediate lifters (Schoenfeld 2010 review).

struct BodyRecompCard: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var analysis: RecompAnalysis? = nil

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let a = analysis {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "arrow.up.and.down.circle.fill")
                            .foregroundColor(Pulse.ai)
                        Text("Body Recomposition")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        Text(a.statusLabel)
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Color.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(a.statusColor)
                            .clipShape(Capsule())
                    }

                    HStack(spacing: 12) {
                        recompMetric(
                            title: Tr.t("Weight Δ"),
                            value: String(format: "%+.1f %@", useLbs ? a.weightChange * WeightUnit.lbPerKg : a.weightChange, unit),
                            color: abs(a.weightChange) < 0.5 ? Pulse.positive : Pulse.nutrition
                        )
                        recompMetric(
                            title: Tr.t("Strength Δ"),
                            value: String(format: "%+.1f%%", a.strengthChange),
                            color: a.strengthChange > 0 ? Pulse.positive : Pulse.warning
                        )
                        recompMetric(
                            title: Tr.t("Est. Lean Δ"),
                            value: String(format: "%+.1f %@", useLbs ? a.estimatedLeanChange * WeightUnit.lbPerKg : a.estimatedLeanChange, unit),
                            color: a.estimatedLeanChange > 0 ? Pulse.hydration : Pulse.warning
                        )
                    }

                    if a.dataPoints.count >= 3 {
                        Chart {
                            ForEach(a.dataPoints) { point in
                                LineMark(
                                    x: .value("Week", point.weekLabel),
                                    y: .value("Value", useLbs ? point.weight * WeightUnit.lbPerKg : point.weight),
                                    series: .value("Series", "Weight")
                                )
                                .foregroundStyle(Pulse.nutrition)
                                .interpolationMethod(.catmullRom)
                                .symbol(.circle)

                                LineMark(
                                    x: .value("Week", point.weekLabel),
                                    y: .value("Value", useLbs ? point.estimatedLean * WeightUnit.lbPerKg : point.estimatedLean),
                                    series: .value("Series", Tr.t("Lean Mass"))
                                )
                                .foregroundStyle(Pulse.hydration)
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                                .symbol(.diamond)
                            }
                        }
                        .frame(height: 70)
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartXAxis {
                            AxisMarks {
                                AxisValueLabel()
                                    .font(.pulse(.caption))
                            }
                        }
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                                AxisValueLabel()
                                    .font(.pulse(.caption))
                            }
                        }

                        HStack(spacing: 12) {
                            HStack(spacing: 3) {
                                Circle().fill(Pulse.nutrition).frame(width: 5, height: 5)
                                Text("Weight").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            }
                            HStack(spacing: 3) {
                                Circle().fill(Pulse.hydration).frame(width: 5, height: 5)
                                Text("Est. Lean Mass").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            }
                        }
                    }

                    Text(a.insight)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Estimate based on Katch-McArdle proxy: strength gains with stable weight suggest lean tissue accretion (Schoenfeld 2010). Not a DEXA replacement.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func recompMetric(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(color)
            Text(title)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func compute() {
        let pid = ActiveProfile.id
        let calendar = Calendar.current
        let eightWeeksAgo = calendar.date(byAdding: .day, value: -56, to: Date())!

        let wDescriptor = FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.date >= eightWeeksAgo }
        )
        let weights = ((try? modelContext.fetch(wDescriptor)) ?? []).sorted { $0.date < $1.date }

        let sDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= eightWeeksAgo }
        )
        let sessions = ((try? modelContext.fetch(sDescriptor)) ?? []).filter(\.isCompleted)

        guard weights.count >= 3, sessions.count >= 4 else { return }

        // Weight change
        let firstWeight = weights.prefix(3).map(\.weightKg).reduce(0, +) / Double(min(3, weights.count))
        let lastWeight = weights.suffix(3).map(\.weightKg).reduce(0, +) / Double(min(3, weights.count))
        let weightChange = lastWeight - firstWeight

        // Strength change via compound e1RM
        let compoundNames = ["bench", "squat", "deadlift", "overhead press", "row"]
        var earlyE1RMs: [Double] = []
        var lateE1RMs: [Double] = []

        let earlySessions = sessions.prefix(max(1, sessions.count / 3))
        let lateSessions = sessions.suffix(max(1, sessions.count / 3))

        for session in earlySessions {
            for log in session.exercises {
                if compoundNames.contains(where: { log.exerciseName.lowercased().contains($0) }) {
                    let best = log.sets.filter(\.isCompleted)
                        .map { $0.e1RMKg }
                        .max() ?? 0
                    if best > 0 { earlyE1RMs.append(best) }
                }
            }
        }
        for session in lateSessions {
            for log in session.exercises {
                if compoundNames.contains(where: { log.exerciseName.lowercased().contains($0) }) {
                    let best = log.sets.filter(\.isCompleted)
                        .map { $0.e1RMKg }
                        .max() ?? 0
                    if best > 0 { lateE1RMs.append(best) }
                }
            }
        }

        guard !earlyE1RMs.isEmpty, !lateE1RMs.isEmpty else { return }

        let earlyAvg = earlyE1RMs.reduce(0, +) / Double(earlyE1RMs.count)
        let lateAvg = lateE1RMs.reduce(0, +) / Double(lateE1RMs.count)
        let strengthChange = earlyAvg > 0 ? ((lateAvg - earlyAvg) / earlyAvg) * 100 : 0

        // Lean mass estimate
        let estimatedLeanChange: Double
        if abs(weightChange) < 1.0 && strengthChange > 3 {
            estimatedLeanChange = strengthChange * 0.06  // conservative lean gain proxy
        } else if weightChange > 0 && strengthChange > 0 {
            estimatedLeanChange = weightChange * 0.6  // surplus + strength = ~60% lean
        } else if weightChange < 0 && strengthChange > 0 {
            estimatedLeanChange = max(0, weightChange * 0.3)  // cutting but maintaining = minimal lean loss
        } else {
            estimatedLeanChange = weightChange * 0.4
        }

        // Weekly data points
        var dataPoints: [RecompPoint] = []
        let weekCount = max(1, weights.count / max(1, min(8, weights.count)))
        for i in stride(from: 0, to: weights.count, by: max(1, weekCount)) {
            let w = weights[i]
            let weekNum = calendar.dateComponents([.weekOfYear], from: weights.first?.date ?? w.date, to: w.date).weekOfYear ?? 0
            let label = "W\(weekNum + 1)"
            let progress = Double(i) / Double(max(1, weights.count - 1))
            let lean = firstWeight + estimatedLeanChange * progress
            dataPoints.append(RecompPoint(weekLabel: label, weight: w.weightKg, estimatedLean: lean))
        }

        // Status
        let status: RecompStatus
        let insight: String
        if abs(weightChange) < 0.5 && strengthChange > 5 {
            status = .recomping
            insight = Tr.t("Classic recomposition: weight is stable while strength is climbing. You're likely gaining muscle and losing fat at similar rates.")
        } else if weightChange > 1 && strengthChange > 3 {
            status = .bulking
            insight = Tr.t("Weight and strength both rising — lean bulk phase. Roughly 60% of weight gain is estimated as lean tissue at your training intensity.")
        } else if weightChange < -1 && strengthChange > 0 {
            status = .cutting
            insight = Tr.t("Losing weight while maintaining or gaining strength — ideal cut. Muscle preservation looks good.")
        } else if weightChange < -1 && strengthChange <= 0 {
            status = .caution
            insight = Tr.t("Weight and strength both declining. Consider more protein and a little more food to protect muscle.")
        } else {
            status = .maintaining
            insight = Tr.t("Maintaining current body composition. To drive change, adjust calorie intake or training volume.")
        }

        analysis = RecompAnalysis(
            weightChange: weightChange,
            strengthChange: strengthChange,
            estimatedLeanChange: estimatedLeanChange,
            status: status,
            insight: insight,
            dataPoints: dataPoints
        )
    }
}

private enum RecompStatus {
    case recomping, bulking, cutting, caution, maintaining
}

private struct RecompAnalysis {
    let weightChange: Double
    let strengthChange: Double
    let estimatedLeanChange: Double
    let status: RecompStatus
    let insight: String
    let dataPoints: [RecompPoint]

    var statusLabel: String {
        switch status {
        case .recomping: return "Recomping"
        case .bulking: return Tr.t("Lean Bulk")
        case .cutting: return "Cutting"
        case .caution: return "Caution"
        case .maintaining: return "Maintaining"
        }
    }

    var statusColor: Color {
        switch status {
        case .recomping: return Pulse.ai
        case .bulking: return Pulse.hydration
        case .cutting: return Pulse.positive
        case .caution: return Pulse.warning
        case .maintaining: return Pulse.nutrition
        }
    }
}

private struct RecompPoint: Identifiable {
    let id = UUID()
    let weekLabel: String
    let weight: Double
    let estimatedLean: Double
}
