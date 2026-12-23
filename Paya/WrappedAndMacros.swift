import SwiftUI
import SwiftData

// MARK: - Month Wrapped: workout frequency as a bubble calendar

struct MonthWrappedCard: View {
    let sessions: [TrainingSession]
    @Environment(\.modelContext) private var modelContext

    @State private var monthOffset = 0          // 0 = this month, -1 = last month ...
    @State private var filterCode: String? = nil
    @State private var days: [DaySnapshot] = []
    @State private var showStory = false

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

    /// Sessions that are not one of the user's program days: Apple Fitness imports, the watch,
    /// manual logs. They get one neutral colour and their own legend chip ("Other").
    static let otherCode = "__other__"
    private static let otherHex = "94A3B8"

    private func isProgramCode(_ code: String) -> Bool { days.contains { $0.code == code } }

    private func colorHex(_ code: String) -> String {
        days.first { $0.code == code }?.colorHex ?? Self.otherHex
    }

    private var hasOtherSessions: Bool {
        !days.isEmpty && thisMonth.contains { !isProgramCode($0.sessionType) }
    }

    private var monthTitle: String { monthStart.formatted(.dateTime.month(.wide).year()) }

    private var deltaText: String {
        let diff = thisMonth.count - lastMonth.count
        if diff > 0 { return Tr.f("%lld more than the month before", diff) }
        if diff == 0 { return Tr.t("Same as the month before") }
        return Tr.f("%lld sessions last month", lastMonth.count)   // never lead with a drop
    }

    private var activeDays: Int {
        Set(thisMonth.map { cal.startOfDay(for: $0.date) }).count
    }

    private var monthPRCount: Int {
        guard let end = cal.date(byAdding: .month, value: 1, to: monthStart) else { return 0 }
        // One record per lift per day (weight, 1RM and volume PRs of the same lift on the same
        // day used to count as three).
        let events = ProgressAnalytics.recentPRs(sessions: sessions, daysBack: 800)
            .filter { $0.date >= monthStart && $0.date < end }
        return Set(events.map { "\($0.exerciseName)|\(cal.startOfDay(for: $0.date).timeIntervalSince1970)" }).count
    }

    private var monthVolumeKg: Double {
        var total = 0.0
        for s in thisMonth {
            for ex in s.exercises {
                for st in ex.sets where st.isCompleted { total += st.volumeKg }
            }
        }
        return total
    }

    private var volumeText: String {
        let v = monthVolumeKg
        if v >= 1000 { return String(format: "%.1f t", v / 1000) }
        return String(format: "%.0f \(Tr.t("kg"))", v)
    }

    private var shareText: String {
        var parts: [String] = []
        parts.append(Tr.f("My %@ with Paya", monthTitle))
        parts.append(Tr.f("%lld workouts on %lld days", thisMonth.count, activeDays))
        if monthPRCount > 0 { parts.append(Tr.f("%lld new personal records", monthPRCount)) }
        if monthVolumeKg > 0 { parts.append(Tr.f("%@ lifted in total", volumeText)) }
        return parts.joined(separator: "\n")
    }

    private var storyHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verbatim: monthTitle)
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Button { showStory = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                        Text(Tr.t("Share"))
                    }
                    .font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(thisMonth.count)")
                    .font(.pulse(size: 56, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Text(Tr.t("workouts"))
                    .font(.pulse(size: 17, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
            }
            Text(deltaText)
                .font(.pulse(size: 14))
                .foregroundColor(Pulse.textSecondary)
            HStack(spacing: 8) {
                storyChip("\(activeDays)", Tr.t("active days"))
                storyChip("\(monthPRCount)", Tr.t("records"))
                if monthVolumeKg > 0 { storyChip(volumeText, Tr.t("lifted")) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(colors: [Pulse.energy.opacity(0.30), Pulse.positive.opacity(0.14)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func storyChip(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: label)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(Color.black.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(Tr.t("Your month"), systemImage: "calendar")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
                    .textCase(.uppercase)
                Spacer()
                Button { monthOffset -= 1; Haptics.select() } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                Button { monthOffset = min(0, monthOffset + 1); Haptics.select() } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .disabled(monthOffset >= 0)
            }
            .foregroundColor(Pulse.textSecondary)

            storyHeader
                .sheet(isPresented: $showStory) {
                    MonthStoryView(sessions: sessions, monthStart: monthStart, shareText: shareText)
                }

            bubbleGrid

            if days.count > 1 || hasOtherSessions {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if hasOtherSessions {
                            let on = filterCode == Self.otherCode
                            Button {
                                filterCode = on ? nil : Self.otherCode
                                Haptics.select()
                            } label: {
                                HStack(spacing: 6) {
                                    Circle().fill(Color(hex: Self.otherHex)).frame(width: 10, height: 10)
                                    Text(Tr.t("Other"))
                                        .font(.pulse(size: 13, weight: .semibold))
                                }
                                .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(on ? Color(hex: Self.otherHex).opacity(0.22) : Pulse.surfaceElevatedFallback)
                                .clipShape(Capsule())
                            }
                        }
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
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
        .onAppear { days = TrainingDayStore.allSnapshots(context: modelContext) }
    }

    private var bubbleGrid: some View {
        let first = monthStart
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        // Monday-first leading blanks
        let weekday = cal.component(.weekday, from: first)
        let lead = (weekday + 5) % 7
        let cells: [Int?] = Array(repeating: nil, count: lead) + (1...count).map { Optional($0) }
        let byDay = Dictionary(grouping: thisMonth) { cal.component(.day, from: $0.date) }
        let columns = Array(repeating: GridItem(.flexible(minimum: 30), spacing: 6), count: 7)

        // One flat 7-column grid: every cell has the same fixed size, so no row can collapse.
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(0..<cells.count, id: \.self) { idx in
                let day = cells[idx]
                bubble(day: day, sessions: day.flatMap { byDay[$0] } ?? [])
            }
        }
    }

    @ViewBuilder
    private func bubble(day: Int?, sessions: [TrainingSession]) -> some View {
        let filtered: [TrainingSession] = {
            guard let code = filterCode else { return sessions }
            if code == Self.otherCode { return sessions.filter { !isProgramCode($0.sessionType) } }
            return sessions.filter { $0.sessionType == code }
        }()
        ZStack {
            if let day {
                if let s = filtered.first {
                    Circle().fill(Color(hex: colorHex(s.sessionType)))
                        .shadow(color: Color(hex: colorHex(s.sessionType)).opacity(0.5), radius: 6)
                    VStack(spacing: 0) {
                        Text(verbatim: "\(day)")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if filtered.count > 1 {
                            Text(verbatim: "×\(filtered.count)")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                } else {
                    Text(verbatim: "\(day)")
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 38)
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
                Text(String(format: "%.1f \(Tr.t("g"))", fiber)).foregroundColor(Pulse.textPrimary).fontWeight(.semibold)
            }
            .font(.pulse(size: 14))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseCard(tint: Pulse.nutrition, radius: 24, padding: 16)
    }

    private func macroRow(_ name: String, grams: Double, share: Double, color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(verbatim: name).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 4)
            Text("\(Int(grams)) \(Tr.t("g"))")
                .font(.pulse(size: 14, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            Text("\(Int((share * 100).rounded()))%")
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
                .frame(width: 40, alignment: .trailing)
        }
    }
}
