import SwiftUI
import SwiftData

// MARK: - Train tab building blocks
// Benchmarks: Apple Fitness (week at a glance), Hevy / Strong (muscle map, previous performance).

/// Seven day circles for the current week: done, planned, today, selected.
/// Tap a planned day to switch the workout shown below (this is the only day picker).
struct TrainWeekStrip: View {
    let days: [DaySnapshot]
    let selected: DaySnapshot
    var onSelect: ((DaySnapshot) -> Void)? = nil
    @Environment(\.modelContext) private var modelContext
    @State private var trainedDays = Set<Int>()   // Calendar weekday numbers trained this week

    private var cal: Calendar { Calendar.current }
    private var weekStart: Date { GymWeek.start() }
    private var todayWeekday: Int { cal.component(.weekday, from: Date()) }

    private var plannedWeekdays: Set<Int> { Set(days.map { $0.weekday }.filter { $0 > 0 }) }

    /// The day to show when a weekday is tapped. If two days share a weekday, tapping cycles.
    private func dayFor(weekday wd: Int) -> DaySnapshot? {
        let matches = days.filter { $0.weekday == wd }
        guard !matches.isEmpty else { return nil }
        if matches.count > 1, let i = matches.firstIndex(where: { $0.code == selected.code }) {
            return matches[(i + 1) % matches.count]
        }
        return matches.first
    }

    private func dayColor(weekday wd: Int) -> Color {
        if selected.weekday == wd { return selected.color }
        return days.first(where: { $0.weekday == wd })?.color ?? selected.color
    }

    var body: some View {
        let doneCount = trainedDays.count
        let goal = max(days.count, 1)
        VStack(alignment: .leading, spacing: 10) {
            // Məşq C: "Bu həftə 0/3   21–27 dek"
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Tr.t("This week"))
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Text(verbatim: "\(min(doneCount, goal))/\(goal)")
                    .font(.pulse(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(doneCount >= goal ? Pulse.positive : Pulse.textSecondary)
                Text(verbatim: weekRangeText)
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textTertiary)
                Spacer()
            }
            HStack(spacing: 2) {
                ForEach(0..<7, id: \.self) { offset in
                    dayColumn(offset: offset)
                }
            }
        }
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
        .onAppear(perform: load)
    }

    /// "21–27 dek" (same month) or "29 dek – 4 yan".
    private var weekRangeText: String {
        let end = cal.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let d1 = cal.component(.day, from: weekStart), d2 = cal.component(.day, from: end)
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let loc = lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
        func mon(_ d: Date) -> String { d.formatted(Date.FormatStyle(locale: loc).month(.abbreviated)) }
        if cal.isDate(weekStart, equalTo: end, toGranularity: .month) { return "\(d1)–\(d2) \(mon(end))" }
        return "\(d1) \(mon(weekStart)) – \(d2) \(mon(end))"
    }

    /// Same short day names as Home (B.e, Ç.a, Ç, C.a, C, Ş, B), Monday first.
    private static var dayNames: [String] { Tr.t("M,T,W,T,F,S,S").components(separatedBy: ",") }

    private func dayColumn(offset: Int) -> some View {
        let date = cal.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
        let wd = cal.component(.weekday, from: date)
        let done = trainedDays.contains(wd)
        let planned = plannedWeekdays.contains(wd)
        let isToday = wd == todayWeekday
        let isSelected = planned && selected.weekday == wd
        let tint = dayColor(weekday: wd)
        return Button {
            if let day = dayFor(weekday: wd) { onSelect?(day) }
        } label: {
            VStack(spacing: 4) {
                Text(verbatim: offset < Self.dayNames.count ? Self.dayNames[offset] : String(date.formatted(.dateTime.weekday(.narrow))))
                    .font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(isToday ? Pulse.textPrimary : Pulse.textTertiary)
                ZStack {
                    Circle()
                        .fill(done ? Pulse.positive : (isSelected ? tint.opacity(0.9) : Color.clear))
                        .overlay(
                            Circle().stroke(
                                (done || isSelected) ? Color.clear : (planned ? tint.opacity(0.7) : Color.white.opacity(0.10)),
                                lineWidth: planned ? 2 : 1)
                        )
                    // Məşq C: the date inside each circle; today has an orange ring.
                    Text(verbatim: "\(cal.component(.day, from: date))")
                        .font(.pulse(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor(done || isSelected ? Pulse.onFill : Pulse.textPrimary)
                    if isToday {
                        Circle().stroke(Pulse.energy, lineWidth: 2.5)
                    }
                }
                .frame(width: 38, height: 38)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(.plain)
        .disabled(!planned)
        .accessibilityLabel(Text(verbatim: date.formatted(.dateTime.weekday(.wide).day())))
        .accessibilityValue(Text(verbatim: done ? Tr.t("Done") : (isSelected ? Tr.t("Selected") : "")))
    }

    private func load() {
        let start = weekStart
        let descriptor = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.date >= start })
        let sessions = (try? modelContext.fetch(descriptor)) ?? []
        // Same rule as Home and İrəliləyiş (GymWeek): completed gym sessions, Monday-start week.
        trainedDays = Set(GymWeek.trainedDays(sessions).map { cal.component(.weekday, from: $0) })
    }
}

/// Front + back body figures with today's muscles highlighted, plus the muscle names.
struct TodayMuscleMap: View {
    let exercises: [ExerciseDefinition]
    let color: Color

    private var regions: [BodyRegion: Color] {
        var map: [BodyRegion: Color] = [:]
        for ex in exercises {
            for r in MuscleActivationEngine.regions(for: ex.muscleGroup) { map[r] = color }
        }
        return map
    }

    private var muscleNames: [String] {
        var seen = Set<String>()
        return exercises.map { MuscleNames.display($0.muscleGroup) }.filter { seen.insert($0).inserted }
    }

    var body: some View {
        VStack(spacing: 8) {
            MuscleMapPro(intensity: proIntensity, mode: .today, sets: proCounts, figureHeight: 150)
            // Məşq C: chips come from THIS day's exercises (not a fixed list).
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(muscleNames, id: \.self) { n in
                        Text(verbatim: n)
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(color)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(color.opacity(0.14)))
                    }
                }
            }
        }
    }

    private var proCounts: [String: Int] {
        var out: [String: Int] = [:]
        for ex in exercises {
            for part in ex.muscleGroup.components(separatedBy: " · ") {
                let g = part.trimmingCharacters(in: .whitespaces)
                if !g.isEmpty { out[g, default: 0] += 1 }
            }
        }
        return out
    }

    private var proIntensity: [String: Double] {
        let counts = proCounts
        let top = Double(max(1, counts.values.max() ?? 1))
        return counts.mapValues { max(0.45, Double($0) / top) }
    }
}

/// Duration only ("About 1 h 10 min"), never a clock end time: a clock reads like a length ("0:13").
func finishEstimateText(minutes: Int) -> String {
    let m = max(5, Int((Double(minutes) / 5).rounded()) * 5)
    if m >= 60 { return Tr.f("About %lld h %lld min", m / 60, m % 60) }
    return Tr.f("About %lld min", m)
}
