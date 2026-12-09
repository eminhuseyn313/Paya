import SwiftUI
import SwiftData

// MARK: - Train tab building blocks
// Benchmarks: Apple Fitness (week at a glance), Hevy / Strong (muscle map, previous performance).

/// Seven day dots for the current week: done, planned, today. Informational (no taps).
struct TrainWeekStrip: View {
    let days: [DaySnapshot]
    let selected: DaySnapshot
    @Environment(\.modelContext) private var modelContext
    @State private var trainedDays = Set<Int>()   // Calendar weekday numbers trained this week

    private var cal: Calendar { Calendar.current }
    private var weekStart: Date { cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date() }
    private var todayWeekday: Int { cal.component(.weekday, from: Date()) }

    private var plannedWeekdays: Set<Int> { Set(days.map { $0.weekday }.filter { $0 > 0 }) }

    var body: some View {
        let doneCount = trainedDays.count
        let goal = max(days.count, 1)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Tr.t("This week"))
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(Tr.f("%lld of %lld done", min(doneCount, goal), goal))
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(doneCount >= goal ? Pulse.positive : Pulse.textSecondary)
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { offset in
                    let date = cal.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                    let wd = cal.component(.weekday, from: date)
                    let done = trainedDays.contains(wd)
                    let planned = plannedWeekdays.contains(wd)
                    let isToday = wd == todayWeekday
                    VStack(spacing: 5) {
                        Text(verbatim: String(date.formatted(.dateTime.weekday(.narrow))))
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(isToday ? Pulse.textPrimary : Pulse.textTertiary)
                        ZStack {
                            Circle()
                                .fill(done ? Pulse.positive : Color.clear)
                                .overlay(
                                    Circle().stroke(
                                        done ? Color.clear : (planned ? selected.color.opacity(0.7) : Color.white.opacity(0.10)),
                                        lineWidth: planned ? 2 : 1)
                                )
                            if done {
                                Image(systemName: "checkmark")
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                            } else {
                                Text("\(cal.component(.day, from: date))")
                                    .font(.pulse(size: 13, weight: isToday ? .bold : .medium))
                                    .foregroundColor(isToday ? Pulse.textPrimary : Pulse.textSecondary)
                            }
                        }
                        .frame(width: 36, height: 36)
                        .overlay(
                            Circle().stroke(isToday ? Pulse.textPrimary.opacity(0.5) : Color.clear, lineWidth: 1.5).padding(-3)
                        )
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .onAppear(perform: load)
    }

    private func load() {
        let start = weekStart
        let descriptor = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.date >= start })
        let sessions = (try? modelContext.fetch(descriptor)) ?? []
        trainedDays = Set(sessions.filter { $0.isCompleted }.map { cal.component(.weekday, from: $0.date) })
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
        HStack(alignment: .center, spacing: 14) {
            BodyFigureView(isFront: true, regionColors: regions, fillOpacity: 0.65, height: 150)
            BodyFigureView(isFront: false, regionColors: regions, fillOpacity: 0.65, height: 150)
            VStack(alignment: .leading, spacing: 6) {
                Text(Tr.t("Muscles today"))
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
                ForEach(Array(muscleNames.prefix(5)), id: \.self) { name in
                    HStack(spacing: 6) {
                        Circle().fill(color).frame(width: 8, height: 8)
                        Text(verbatim: name)
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .lineLimit(1)
                    }
                }
                if muscleNames.count > 5 {
                    Text("+\(muscleNames.count - 5)")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Done by about 19:40" from now + the estimate.
func finishEstimateText(minutes: Int) -> String {
    let end = Date().addingTimeInterval(Double(minutes) * 60)
    return Tr.f("Done by about %@", end.formatted(date: .omitted, time: .shortened))
}
