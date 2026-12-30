import SwiftUI
import Charts

struct WeeklyVolumeTrendCard: View {

    @Environment(AppState.self) private var appState
    let sessions: [TrainingSession]

    @State private var metric: VolumeMetric = .volume

    enum VolumeMetric: String, CaseIterable {
        case volume = "Volume"
        case sessions = "Sessions"
        case sets = "Sets"
    }

    private var weeklyData: [WeekPoint] {
        let calendar = Calendar.current
        let now = Date()

        return (0..<8).reversed().compactMap { weeksAgo -> WeekPoint? in
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: now) else { return nil }
            let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: weekStart))!
            guard let endOfWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: startOfWeek) else { return nil }

            let weekSessions = sessions.filter { $0.date >= startOfWeek && $0.date < endOfWeek }

            let value: Double
            switch metric {
            case .volume:
                var vol: Double = 0
                for s in weekSessions {
                    for ex in s.exercises {
                        for set in ex.sets where set.isCompleted {
                            vol += set.volumeKg
                        }
                    }
                }
                value = appState.profile.prefersLbs ? vol * WeightUnit.lbPerKg : vol
            case .sessions:
                value = Double(weekSessions.count)
            case .sets:
                value = Double(weekSessions.reduce(0) { total, s in
                    total + s.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count }
                })
            }

            // Week-start date ("14 dek"); only every 3rd bar is labelled so nothing overlaps at 390 pt.
            let f = DateFormatter()
            f.locale = Locale(identifier: UserDefaults.standard.string(forKey: "paya_language") ?? "en")
            f.dateFormat = "d MMM"
            let label = f.string(from: startOfWeek)
            return WeekPoint(label: label, value: value, weeksAgo: weeksAgo)
        }
    }

    /// Dec 30 (the badge said +198% next to "Bu həftə 28.6k · 8 həftəlik orta 21.7k"): the badge now compares
    /// this week with the same 8-week average the line below shows, so the two always agree (+32% there).
    private var trend: Double? {
        let data = weeklyData
        let active = data.filter { $0.value > 0 }
        guard active.count >= 2, let current = data.last, current.value > 0 else { return nil }
        let avg = data.map(\.value).reduce(0, +) / Double(active.count)
        guard avg > 0 else { return nil }
        return ((current.value - avg) / avg) * 100
    }

    private var shownLabels: Set<String> { Set(weeklyData.filter { $0.weeksAgo % 3 == 0 }.map(\.label)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "chart.bar.fill")
                    .foregroundColor(Pulse.hydration)
                Text("Weekly Trends")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if let trend {
                    HStack(spacing: 3) {
                        Image(systemName: trend >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.pulse(.caption))
                        Text(String(format: "%+.0f%%", trend))
                            .font(.pulse(.caption))
                    }
                    .foregroundColor(trend >= 0 ? Pulse.positive : Pulse.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((trend >= 0 ? Pulse.positive : Pulse.textSecondary).opacity(0.1))
                    .clipShape(Capsule())
                }
            }

            Picker("", selection: $metric) {
                ForEach(VolumeMetric.allCases, id: \.self) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)

            Chart(weeklyData) { point in
                BarMark(
                    x: .value("Week", point.label),
                    y: .value(metric.rawValue, point.value)
                )
                .foregroundStyle(
                    point.weeksAgo == 0
                        ? Pulse.hydration
                        : Pulse.hydration.opacity(0.35)
                )
                .cornerRadius(4)
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(formatAxisValue(v))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
            }
            // Dec 30 (Emin's screenshot: "7 dek14 dek" touching): Charts ignored the value list for text labels,
            // so each label is drawn only for every 3rd week, counted from this week (3 labels, never touching).
            .chartXAxis {
                AxisMarks { value in
                    if let s = value.as(String.self), shownLabels.contains(s) {
                        AxisValueLabel(centered: true, collisionResolution: .greedy)
                            .font(.pulse(.caption))
                    }
                }
            }
            .chartPlotStyle { $0.padding(.top, 6) }
            .frame(height: 150)

            if metric == .volume {
                HStack {
                    Text(verbatim: Tr.f("This week: %@", formatVolume(weeklyData.last?.value ?? 0)))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Spacer()
                    Text(verbatim: Tr.f("8-week avg: %@", formatVolume(weeklyData.map(\.value).reduce(0, +) / max(1, Double(weeklyData.filter { $0.value > 0 }.count)))))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .payaCard(padding: 14)
    }

    private func formatAxisValue(_ v: Double) -> String {
        if v >= 1000 { return String(format: "%.0fk", v / 1000) }
        return String(format: "%.0f", v)
    }

    private func formatVolume(_ v: Double) -> String {
        let unit = WeightUnit.label(appState.profile.prefersLbs)
        if v >= 1000 { return String(format: "%.1fk %@", v / 1000, unit) }
        return String(format: "%.0f %@", v, unit)
    }
}

private struct WeekPoint: Identifiable {
    let label: String
    let value: Double
    let weeksAgo: Int
    var id: String { label }
}
