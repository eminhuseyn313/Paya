import SwiftUI
import SwiftData

// MARK: - Sənin ayın (İrəliləyiş C3 row 12)
//
// Mock: "Sənin ayın · dekabr", big workout count with the change vs last month, Paylaş,
// three numbers (aktiv gün · rekord · qaldırılıb) and a Monday-first calendar with trained
// days filled. Kept from the old card: month arrows, the program-day filter chips (now the
// same filter as "Necə məşq edirsən"), "×2" on days with two workouts, Ayın hekayəsi.

struct MonthWrappedCard: View {
    let sessions: [TrainingSession]
    /// Shared workout-type filter (nil = all). Same state as the "Necə məşq edirsən" sheet.
    @Binding var filterCode: String?
    @Environment(\.modelContext) private var modelContext

    @State private var monthOffset = 0          // 0 = this month, -1 = last month ...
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
    private static let onTop = Color(hex: "FF9A5A")
    private static let onBottom = Color(hex: "FF6A3D")

    private func isProgramCode(_ code: String) -> Bool { days.contains { $0.code == code } }

    private func colorHex(_ code: String) -> String {
        days.first { $0.code == code }?.colorHex ?? Self.otherHex
    }

    private var hasOtherSessions: Bool {
        !days.isEmpty && thisMonth.contains { !isProgramCode($0.sessionType) }
    }

    private var monthTitle: String { monthStart.formatted(.dateTime.month(.wide).year()) }

    /// Change vs the month before. Never leads with a drop.
    private var deltaShort: String {
        let diff = thisMonth.count - lastMonth.count
        if diff > 0 { return "+\(diff)" }
        if diff == 0 { return ProgressC3L10n.t("same as last month") }
        return ProgressC3L10n.f("last month %lld", lastMonth.count)
    }

    /// Full sentence for VoiceOver (the old card's wording).
    private var deltaText: String {
        let diff = thisMonth.count - lastMonth.count
        if diff > 0 { return Tr.f("%lld more than the month before", diff) }
        if diff == 0 { return Tr.t("Same as the month before") }
        return Tr.f("%lld sessions last month", lastMonth.count)
    }

    private var activeDays: Int {
        Set(thisMonth.map { cal.startOfDay(for: $0.date) }).count
    }

    /// One record per lift per day (weight, 1RM and volume PRs of the same lift on the same
    /// day used to count as three). Shared with "Davamlılıq və kuboklar".
    static func prCount(sessions: [TrainingSession], monthStart: Date) -> Int {
        let cal = Calendar.current
        guard let end = cal.date(byAdding: .month, value: 1, to: monthStart) else { return 0 }
        let events = ProgressAnalytics.recentPRs(sessions: sessions, daysBack: 800)
            .filter { $0.date >= monthStart && $0.date < end }
        return Set(events.map { "\($0.exerciseName)|\(cal.startOfDay(for: $0.date).timeIntervalSince1970)" }).count
    }

    private var monthPRCount: Int { Self.prCount(sessions: sessions, monthStart: monthStart) }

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
        if v >= 1000 { return ProgressC3L10n.decimal(String(format: "%.1f t", v / 1000)) }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            HStack(spacing: 10) {
                stat("\(activeDays)", ProgressC3L10n.t("active days"))
                stat("\(monthPRCount)", ProgressC3L10n.t("records"))
                stat(monthVolumeKg > 0 ? volumeText : "—", ProgressC3L10n.t("lifted"))
            }
            calendarGrid
            if days.count > 1 || hasOtherSessions {
                filterChips
                Text(verbatim: ProgressC3L10n.t("Tap a workout type to filter"))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Pulse.surfaceFallback))
        .sheet(isPresented: $showStory) {
            MonthStoryView(sessions: sessions, monthStart: monthStart, shareText: shareText)
        }
        .onAppear { days = TrainingDayStore.allSnapshots(context: modelContext) }
    }

    // "SƏNİN AYIN · DEKABR" / "21 məşq · +9" · arrows · Paylaş
    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: ProgressC3L10n.f("Your month · %@", ProgressC3L10n.monthName(monthStart)))
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(thisMonth.count)")
                        .font(.pulse(size: 26, weight: .heavy, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .monospacedDigit()
                        // Backlog S1: the month count says what it counts.
                        .numberSource(title: NCopy.t("Workouts this month", "Bu ayın məşqləri"),
                                      source: NCopy.t("Every workout saved in Paya this month: your program days plus Apple Fitness, Watch and manual ones (grey). A day with two workouts counts twice.",
                                                      "Bu ay Paya-da saxlanan bütün məşqlər: proqram günlərin, Apple Fitness, Watch və əl ilə yazılanlar (boz). İki məşqli gün iki dəfə sayılır."),
                                      meaning: NCopy.t("The same count the month story uses.", "Ayın hekayəsi də bu sayı göstərir."))
                    Text(verbatim: "\(ProgressC3L10n.t("workouts")) · \(deltaShort)")
                        .font(.pulse(size: 14))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(thisMonth.count) \(ProgressC3L10n.t("workouts")). \(deltaText)"))
            }
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                Button { monthOffset -= 1; Haptics.select() } label: {
                    Image(systemName: "chevron.left").frame(width: 36, height: 44)
                }
                .accessibilityLabel(Text(verbatim: ProgressC3L10n.t("Previous month")))
                Button { monthOffset = min(0, monthOffset + 1); Haptics.select() } label: {
                    Image(systemName: "chevron.right").frame(width: 36, height: 44)
                }
                .disabled(monthOffset >= 0)
                .opacity(monthOffset >= 0 ? 0.35 : 1)
                .accessibilityLabel(Text(verbatim: ProgressC3L10n.t("Next month")))
            }
            .font(.pulse(size: 14, weight: .bold))
            .foregroundColor(Pulse.textSecondary)
            Button { Haptics.select(); showStory = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up").font(.pulse(size: 13, weight: .semibold))
                    Text(verbatim: ProgressC3L10n.t("Share")).font(.pulse(size: 13, weight: .semibold))
                }
                .foregroundColor(Pulse.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Capsule().fill(Pulse.surfaceElevatedFallback).frame(height: 30))
                .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: value)
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // Monday-first calendar: weekday row, rounded day squares, trained days filled, today outlined.
    private var calendarGrid: some View {
        let first = monthStart
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let weekday = cal.component(.weekday, from: first)
        let lead = (weekday + 5) % 7
        let cells: [Int?] = Array(repeating: nil, count: lead) + (1...count).map { Optional($0) }
        let byDay = Dictionary(grouping: thisMonth) { cal.component(.day, from: $0.date) }
        let todayDay: Int? = monthOffset == 0 ? cal.component(.day, from: Date()) : nil
        let columns = Array(repeating: GridItem(.flexible(minimum: 30), spacing: 5), count: 7)
        let labels = ProgressC3L10n.weekdayShort

        return LazyVGrid(columns: columns, spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                Text(verbatim: labels[i])
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            }
            ForEach(0..<cells.count, id: \.self) { idx in
                let day = cells[idx]
                dayCell(day: day, sessions: day.flatMap { byDay[$0] } ?? [], isToday: day != nil && day == todayDay)
            }
        }
    }

    @ViewBuilder
    private func dayCell(day: Int?, sessions: [TrainingSession], isToday: Bool) -> some View {
        let filtered: [TrainingSession] = {
            guard let code = filterCode else { return sessions }
            if code == Self.otherCode { return sessions.filter { !isProgramCode($0.sessionType) } }
            return sessions.filter { $0.sessionType == code }
        }()
        if let day {
            let on = !filtered.isEmpty
            // No filter: the mock's orange. With a filter: that workout type's colour.
            let fill: LinearGradient = {
                if let code = filterCode {
                    let c = Color(hex: code == Self.otherCode ? Self.otherHex : colorHex(code))
                    return LinearGradient(colors: [c, c.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                return LinearGradient(colors: [Self.onTop, Self.onBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            }()
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(on ? AnyShapeStyle(fill) : AnyShapeStyle(Pulse.track))
                if isToday {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Pulse.textPrimary, lineWidth: 2)
                }
                VStack(spacing: 0) {
                    Text(verbatim: "\(day)")
                        .font(.pulse(size: 13, weight: on || isToday ? .bold : .regular, design: .rounded))
                        .foregroundColor(on ? Color(hex: "1A0E08") : (isToday ? Pulse.textPrimary : Pulse.textTertiary))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if filtered.count > 1 {
                        Text(verbatim: "×\(filtered.count)")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Color(hex: "1A0E08").opacity(0.8))
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
        } else {
            Color.clear.aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
        }
    }

    // Program-day chips (+ "Digər"): same filter as "Necə məşq edirsən".
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(days, id: \.code) { d in
                    chip(code: d.code, name: DayText.name(d.name), color: d.color)
                }
                if hasOtherSessions {
                    chip(code: Self.otherCode, name: ProgressC3L10n.t("Other"), color: Color(hex: Self.otherHex))
                }
            }
        }
    }

    private func chip(code: String, name: String, color: Color) -> some View {
        let on = filterCode == code
        return Button {
            filterCode = on ? nil : code
            Haptics.select()
        } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(verbatim: name).font(.pulse(size: 13, weight: .semibold))
            }
            .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(on ? color.opacity(0.22) : Pulse.surfaceElevatedFallback).frame(height: 32))
            .contentShape(Capsule())
        }
        .buttonStyle(PulsePress())
        .accessibilityAddTraits(on ? .isSelected : [])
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
            Divider().overlay(Pulse.ink.opacity(0.06))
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
