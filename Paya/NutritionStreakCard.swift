import SwiftUI
import SwiftData

// MARK: - Nutrition Streak Card
// Gamified protein/calorie adherence tracking with streaks and hit rates.
// Shows last 14 days as a dot grid — green for hit, red for miss, gray
// for unlogged. Whoop has recovery streaks; this is nutrition streaks.

struct NutritionStreakCard: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var proteinStreak: Int = 0
    @State private var calorieStreak: Int = 0
    @State private var dayDots: [DayDot] = []
    @State private var proteinHitRate: Int = 0
    @State private var calorieHitRate: Int = 0
    @State private var loggedDays: Int = 0

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !dayDots.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "flame.circle.fill")
                            .foregroundColor(Pulse.positive)
                        Text("Nutrition Streaks")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                    }

                    HStack(spacing: 12) {
                        streakStat(
                            value: "\(proteinStreak)",
                            label: Tr.t("Protein streak"),
                            sublabel: Tr.t("days"),
                            color: Pulse.hydration,
                            icon: "p.circle.fill"
                        )
                        streakStat(
                            value: "\(calorieStreak)",
                            label: Tr.t("Calorie streak"),
                            sublabel: Tr.t("days"),
                            color: Pulse.nutrition,
                            icon: "c.circle.fill"
                        )
                        streakStat(
                            value: "\(proteinHitRate)%",
                            label: Tr.t("Protein hit"),
                            sublabel: Tr.t("14d rate"),
                            color: Pulse.positive,
                            icon: "target"
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last 14 days")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.textTertiary)

                        HStack(spacing: 3) {
                            ForEach(dayDots) { dot in
                                VStack(spacing: 2) {
                                    // Protein dot
                                    Circle()
                                        .fill(dot.proteinColor)
                                        .frame(width: 14, height: 14)
                                    // Calorie dot
                                    Circle()
                                        .fill(dot.calorieColor)
                                        .frame(width: 14, height: 14)
                                    Text(dot.dayLabel)
                                        .font(.pulse(size: 13))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(dot.accessibilitySummary)
                            }
                        }

                        HStack(spacing: 12) {
                            HStack(spacing: 3) {
                                Circle().fill(Pulse.hydration).frame(width: 5, height: 5)
                                Text("Protein").font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                            }
                            HStack(spacing: 3) {
                                Circle().fill(Pulse.nutrition).frame(width: 5, height: 5)
                                Text("Calories").font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                            }
                            HStack(spacing: 3) {
                                Circle().fill(Pulse.positive).frame(width: 5, height: 5)
                                Text("Hit").font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                            }
                            HStack(spacing: 3) {
                                Circle().fill(Pulse.textDisabled).frame(width: 5, height: 5)
                                Text("Not hit").font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                            }
                        }
                    }

                    if loggedDays < 7 {
                        Text("Early estimate · \(loggedDays) day\(loggedDays == 1 ? "" : "s") logged — rates firm up after a week")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }

                    Text("Green = within 90% of target. Keep the streak alive — consistency matters more than perfection.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func streakStat(value: String, label: String, sublabel: String, color: Color, icon: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(color)
            Text(value)
                .font(.pulse(size: 18, weight: .bold, design: .rounded))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            Text(sublabel)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private func compute() {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let fourteenDaysAgo = calendar.date(byAdding: .day, value: -14, to: Date())!

        let descriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= fourteenDaysAgo }
        )
        // A NutritionLog row is auto-created whenever the tab is opened, so an
        // empty row is "nothing logged", not a missed day — only days with
        // actual food count toward streaks and hit rates.
        let logs = ((try? modelContext.fetch(descriptor)) ?? [])
            .filter { $0.totalCalories > 0 || !$0.meals.isEmpty }
        guard !logs.isEmpty else { return }

        let logsByDay: [Date: NutritionLog] = Dictionary(
            logs.map { (calendar.startOfDay(for: $0.date), $0) },
            uniquingKeysWith: { a, _ in a }
        )

        var dots: [DayDot] = []
        var pStreak = 0
        var cStreak = 0
        var pStreakCounting = true
        var cStreakCounting = true
        var pHits = 0
        var cHits = 0
        var logged = 0

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "E"

        for dayOffset in (0..<14).reversed() {
            let day = calendar.date(byAdding: .day, value: -dayOffset, to: calendar.startOfDay(for: Date()))!
            let label = String(dayFormatter.string(from: day).prefix(1))

            if let log = logsByDay[day] {
                logged += 1
                let proteinHit = log.totalProtein >= log.proteinTarget * 0.9
                let calorieHit = log.totalCalories >= log.calorieTarget * 0.9 && log.totalCalories <= log.calorieTarget * 1.1

                if proteinHit { pHits += 1 }
                if calorieHit { cHits += 1 }

                dots.append(DayDot(
                    date: day,
                    dayLabel: label,
                    isLogged: true,
                    proteinHit: proteinHit,
                    calorieHit: calorieHit,
                    proteinColor: proteinHit ? Pulse.positive : Pulse.textDisabled,
                    calorieColor: calorieHit ? Pulse.positive : Pulse.textDisabled
                ))

                // Streak counting (from most recent day backward)
                if dayOffset == 0 || pStreakCounting {
                    if proteinHit { pStreak += 1 } else { pStreakCounting = false }
                }
                if dayOffset == 0 || cStreakCounting {
                    if calorieHit { cStreak += 1 } else { cStreakCounting = false }
                }
            } else {
                dots.append(DayDot(
                    date: day,
                    dayLabel: label,
                    isLogged: false,
                    proteinHit: nil,
                    calorieHit: nil,
                    proteinColor: Pulse.surfaceElevatedFallback,
                    calorieColor: Pulse.surfaceElevatedFallback
                ))
                pStreakCounting = false
                cStreakCounting = false
            }
        }

        dayDots = dots
        loggedDays = logged
        proteinStreak = pStreak
        calorieStreak = cStreak
        proteinHitRate = logged > 0 ? Int(Double(pHits) / Double(logged) * 100) : 0
        calorieHitRate = logged > 0 ? Int(Double(cHits) / Double(logged) * 100) : 0
    }
}

private struct DayDot: Identifiable {
    let id = UUID()
    let date: Date
    let dayLabel: String
    let isLogged: Bool
    let proteinHit: Bool?
    let calorieHit: Bool?
    let proteinColor: Color
    let calorieColor: Color

    var accessibilitySummary: String {
        let dateLabel = date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        guard isLogged else { return Tr.f("%@: no nutrition logged", dateLabel) }

        let proteinStatus = proteinHit == true ? Tr.t("protein target met") : Tr.t("protein target not met")
        let calorieStatus = calorieHit == true ? Tr.t("calorie target met") : Tr.t("calorie target not met")
        return "\(dateLabel): \(proteinStatus), \(calorieStatus)"
    }
}
