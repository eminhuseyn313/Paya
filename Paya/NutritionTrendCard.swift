import SwiftUI
import SwiftData
import Charts

struct NutritionTrendCard: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var dataPoints: [DayPoint] = []

    struct DayPoint: Identifiable {
        let id = UUID()
        let date: Date
        let calories: Double
        let protein: Double
        let calorieTarget: Double
        let proteinTarget: Double
        let dayLabel: String
    }

    @State private var metric: Metric = .calories
    enum Metric: String, CaseIterable {
        case calories = "Calories"
        case protein = "Protein"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .foregroundColor(Pulse.hydration)
                Text(Tr.t("Nutrition Trend"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Picker(Tr.t("Metric"), selection: $metric) {
                    ForEach(Metric.allCases, id: \.self) { m in
                        Text(Tr.t(m.rawValue)).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 190)
            }

            if dataPoints.isEmpty {
                Text(Tr.t("Log meals to see your trend here."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.vertical, 8)
            } else {
                Chart {
                    ForEach(dataPoints) { point in
                        let value = metric == .calories ? point.calories : point.protein
                        let target = metric == .calories ? point.calorieTarget : point.proteinTarget

                        BarMark(
                            x: .value("Day", point.dayLabel),
                            y: .value(metric.rawValue, value)
                        )
                        .foregroundStyle(
                            value >= target * 0.9
                                ? Pulse.positive.gradient
                                : Pulse.nutrition.gradient
                        )
                        .cornerRadius(4)
                    }
                    // One neutral target line, only when it fits the data scale.
                    if let t = targetValue, t <= yUpper {
                        RuleMark(y: .value("Target", t))
                            .foregroundStyle(Pulse.textTertiary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .chartYScale(domain: 0...yUpper)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(metric == .calories ? "\(Int(v))" : "\(Int(v))g")
                                    .font(.pulse(.caption))
                            }
                        }
                        AxisGridLine()
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisValueLabel {
                            if let label = value.as(String.self) {
                                Text(label)
                                    .font(.pulse(.caption))
                            }
                        }
                    }
                }
                .frame(height: 140)

                HStack(spacing: 12) {
                    legendDot(color: Pulse.positive, label: Tr.t("On target"))
                    legendDot(color: Pulse.nutrition, label: Tr.t("Below target"))
                }
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)

                if let avg = averageValue {
                    Text(averageLine(avg))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .payaCard(padding: 14)
        .onAppear { loadData() }
    }

    /// Days that actually have intake — the average is over these, not a fixed 7.
    private var loggedDayCount: Int {
        dataPoints.filter { ($0.calories > 0 && metric == .calories) || ($0.protein > 0 && metric == .protein) }.count
    }

    private func averageLine(_ avg: Double) -> String {
        let core = metric == .calories
            ? Tr.f("%lld-day avg: %lld kcal", loggedDayCount, Int(avg))
            : Tr.f("%lld-day avg: %lld g protein", loggedDayCount, Int(avg))
        return loggedDayCount < 7 ? Tr.f("Early estimate · %@", core) : core
    }

    private var targetValue: Double? {
        guard let t = dataPoints.last else { return nil }
        let v = metric == .calories ? t.calorieTarget : t.proteinTarget
        return v > 0 ? v : nil
    }

    /// Y axis fits the data (with headroom), not a far-away target.
    private var yUpper: Double {
        let maxVal = dataPoints.map { metric == .calories ? $0.calories : $0.protein }.max() ?? 0
        let floorVal: Double = metric == .calories ? 500 : 50
        var upper = max(maxVal, floorVal) * 1.2
        if let t = targetValue, t <= max(maxVal, floorVal) * 2.2 { upper = max(upper, t * 1.1) }
        return upper
    }

    private var averageValue: Double? {
        guard !dataPoints.isEmpty else { return nil }
        let values = dataPoints.map { metric == .calories ? $0.calories : $0.protein }
        let nonZero = values.filter { $0 > 0 }
        guard !nonZero.isEmpty else { return nil }
        return nonZero.reduce(0, +) / Double(nonZero.count)
    }

    private func legendDot(color: Color, label: String, isDashed: Bool = false) -> some View {
        HStack(spacing: 3) {
            if isDashed {
                Rectangle()
                    .fill(color)
                    .frame(width: 12, height: 1.5)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }
            Text(label)
        }
    }

    private func loadData() {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let profile = appState.profile
        var points: [DayPoint] = []

        for dayOffset in (0..<7).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date()) else { continue }
            let start = calendar.startOfDay(for: date)
            guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }

            let desc = FetchDescriptor<NutritionLog>(
                predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= start && $0.date < end }
            )
            let log = try? modelContext.fetch(desc).first

            points.append(DayPoint(
                date: date,
                calories: log?.totalCalories ?? 0,
                protein: log?.totalProtein ?? 0,
                calorieTarget: log?.calorieTarget ?? profile.trainingDayCalories,
                proteinTarget: log?.proteinTarget ?? profile.proteinTargetG,
                dayLabel: payaWeekdayShort(date)
            ))
        }
        dataPoints = points
    }
}
