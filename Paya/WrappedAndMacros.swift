import SwiftUI
import SwiftData

// MARK: - Month Wrapped: workout frequency as a bubble calendar

struct MonthWrappedCard: View {
    let sessions: [TrainingSession]
    @Environment(\.modelContext) private var modelContext

    @State private var monthOffset = 0          // 0 = this month, -1 = last month ...
    @State private var filterCode: String? = nil
    @State private var days: [DaySnapshot] = []

    private var cal: Calendar { Calendar.current }

    private var monthStart: Date {
        let base = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        return cal.date(byAdding: .month, value: monthOffset, to: base) ?? base
    }

    private func inMonth(_ start: Date) -> [TrainingSession] {
        guard let end = cal.date(byAdding: .month, value: 1, to: start) else { return [] }
        return sessions.filter { $0.isCompleted && $0.date >= start && $0.date < end }
    }

    private var thisMonth: [TrainingSession] { inMonth(monthStart) }
    private var lastMonth: [TrainingSession] {
        inMonth(cal.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart)
    }

    private func colorHex(_ code: String) -> String {
        days.first { $0.code == code }?.colorHex ?? "4A9BFF"
    }

    private var monthTitle: String { monthStart.formatted(.dateTime.month(.wide).year()) }

    private var deltaText: String {
        let diff = thisMonth.count - lastMonth.count
        if diff > 0 { return Tr.f("%lld more than the month before", diff) }
        if diff == 0 { return Tr.t("Same as the month before") }
        return Tr.f("%lld sessions last month", lastMonth.count)   // never lead with a drop
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(Tr.t("Workout frequency"), systemImage: "calendar")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
                    .textCase(.uppercase)
                Spacer()
                Button { monthOffset -= 1; Haptics.select() } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                Text(verbatim: monthTitle)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Button { monthOffset = min(0, monthOffset + 1); Haptics.select() } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .disabled(monthOffset >= 0)
            }
            .foregroundColor(Pulse.textSecondary)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: thisMonth.count >= lastMonth.count ? "arrow.up" : "flame.fill")
                    .font(.pulse(size: 18, weight: .bold))
                    .foregroundColor(Pulse.positive)
                Text("\(thisMonth.count)")
                    .font(.pulse(size: 44, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Text(Tr.t("workouts"))
                    .font(.pulse(size: 17, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
            }
            Text(deltaText)
                .font(.pulse(size: 14))
                .foregroundColor(Pulse.textSecondary)

            bubbleGrid

            if days.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(days, id: \.code) { d in
                            let on = filterCode == d.code
                            Button {
                                filterCode = on ? nil : d.code
                                Haptics.select()
                            } label: {
                                HStack(spacing: 6) {
                                    Circle().fill(d.color).frame(width: 10, height: 10)
                                    Text(verbatim: DayText.name(d.name))
                                        .font(.pulse(size: 13, weight: .semibold))
                                }
                                .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(on ? d.color.opacity(0.22) : Pulse.surfaceElevatedFallback)
                                .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
            Text(Tr.t("Tap a workout type to filter"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { days = TrainingDayStore.allSnapshots(context: modelContext) }
    }

    private var bubbleGrid: some View {
        let first = monthStart
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        // Monday-first leading blanks
        let weekday = cal.component(.weekday, from: first)
        let lead = (weekday + 5) % 7
        let cells: [Int?] = Array(repeating: nil, count: lead) + (1...count).map { Optional($0) }
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let byDay = Dictionary(grouping: thisMonth) { cal.component(.day, from: $0.date) }

        return VStack(spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        let day = i < row.count ? row[i] : nil
                        bubble(day: day, sessions: day.flatMap { byDay[$0] } ?? [])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func bubble(day: Int?, sessions: [TrainingSession]) -> some View {
        let filtered = filterCode == nil ? sessions : sessions.filter { $0.sessionType == filterCode }
        ZStack {
            if let day {
                if let s = filtered.first {
                    Circle().fill(Color(hex: colorHex(s.sessionType)))
                        .shadow(color: Color(hex: colorHex(s.sessionType)).opacity(0.5), radius: 6)
                    VStack(spacing: 0) {
                        Text("\(day)")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        if filtered.count > 1 {
                            Text("×\(filtered.count)")
                                .font(.pulse(size: 10, weight: .bold))
                                .foregroundColor(.white.opacity(0.9))
                        }
                    }
                } else {
                    Text("\(day)")
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
    }
}

// MARK: - Macros: donut + fibre + water

struct MacroBalanceCard: View {
    let log: NutritionLog?

    private var protein: Double { log?.meals.reduce(0) { $0 + $1.protein } ?? 0 }
    private var carbs: Double { log?.meals.reduce(0) { $0 + $1.carbsG } ?? 0 }
    private var fat: Double { log?.meals.reduce(0) { $0 + $1.fatG } ?? 0 }
    private var fiber: Double { log?.meals.reduce(0) { $0 + $1.fiberG } ?? 0 }
    private var kcal: Double { log?.totalCalories ?? 0 }

    private var parts: [(String, Double, Color)] {
        let p = protein * 4, c = carbs * 4, f = fat * 9
        let total = max(p + c + f, 1)
        return [(Tr.t("Protein"), p / total, Pulse.hydration),
                (Tr.t("Carbs"), c / total, Pulse.positive),
                (Tr.t("Fat"), f / total, Pulse.nutrition)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(Tr.t("Energy balance"), systemImage: "fork.knife")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textSecondary)
                .textCase(.uppercase)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                let goal = log?.calorieTarget ?? 0
                let left = Int(goal - kcal)
                Text(goal > 0 ? "\(abs(left))" : "\(Int(kcal))")
                    .font(.pulse(size: 40, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Text(goal > 0 ? (left >= 0 ? Tr.t("kcal left today") : Tr.t("kcal over the goal")) : Tr.t("kcal eaten"))
                    .font(.pulse(size: 15))
                    .foregroundColor(Pulse.textSecondary)
            }
            Divider().overlay(Color.white.opacity(0.06))
            Label(Tr.t("Macronutrients"), systemImage: "chart.pie.fill")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textSecondary)
                .textCase(.uppercase)
            HStack(spacing: 18) {
                ZStack {
                    ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                        let start = parts.prefix(i).reduce(0) { $0 + $1.1 }
                        Circle()
                            .trim(from: start + 0.01, to: max(start + 0.01, start + part.1 - 0.01))
                            .stroke(part.2, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    VStack(spacing: 0) {
                        Text("\(Int(kcal))")
                            .font(.pulse(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Text("kcal")
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                .frame(width: 120, height: 120)

                VStack(alignment: .leading, spacing: 10) {
                    macroRow(Tr.t("Protein"), grams: protein, share: parts[0].1, color: Pulse.hydration)
                    macroRow(Tr.t("Carbs"), grams: carbs, share: parts[1].1, color: Pulse.positive)
                    macroRow(Tr.t("Fat"), grams: fat, share: parts[2].1, color: Pulse.nutrition)
                }
            }
            HStack {
                Text(Tr.t("Fiber")).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(String(format: "%.1f g", fiber)).foregroundColor(Pulse.textPrimary).fontWeight(.semibold)
            }
            .font(.pulse(size: 14))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func macroRow(_ name: String, grams: Double, share: Double, color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(verbatim: name).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 4)
            Text("\(Int(grams)) g")
                .font(.pulse(size: 14, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            Text("\(Int((share * 100).rounded()))%")
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
                .frame(width: 40, alignment: .trailing)
        }
    }
}
