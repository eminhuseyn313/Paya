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
                // Dec 27 (Emin #5 "Qidalanma seriyası screen is chaotic", his pick A): two numbers in words,
                // two labelled rows of the last 7 days with clear day names, one short line. No P/C letters,
                // no unlabelled dot rows, no long sentence. The 14-day protein rate stays as that one line.
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "flame.circle.fill").foregroundColor(Pulse.positive)
                        Text("Nutrition Streaks").font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                    }
                    HStack(spacing: 12) {
                        streakNumber(proteinStreak, NCopy.t("days of protein", "gün zülal"))
                        streakNumber(calorieStreak, NCopy.t("days of calories", "gün kalori"))
                    }
                    let week = Array(dayDots.suffix(7))
                    Grid(horizontalSpacing: 6, verticalSpacing: 8) {
                        GridRow {
                            Color.clear.frame(width: 1, height: 1).gridCellUnsizedAxes([.horizontal, .vertical])
                            ForEach(week) { d in
                                Text(verbatim: Self.dayName(d.date)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                        GridRow {
                            Text(Tr.t("Protein")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                                .gridColumnAlignment(.leading)
                            ForEach(week) { d in dot(d.proteinHit) }
                        }
                        GridRow {
                            Text(Tr.t("Calories")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                            ForEach(week) { d in dot(d.calorieHit) }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(week.map(\.accessibilitySummary).joined(separator: ". "))
                    Text(verbatim: NCopy.f("Protein target met on %lld%% of logged days (14 days)",
                                           "14 gündə zülal hədəfi: %lld%% gün", proteinHitRate))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    private func streakNumber(_ n: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: "\(n)").font(.pulse(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
            Text(verbatim: label).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Green = hit, grey = logged but not hit, light = nothing logged.
    private func dot(_ hit: Bool?) -> some View {
        Circle()
            .fill(hit == true ? Pulse.positive : hit == false ? Pulse.textDisabled : Pulse.surfaceElevatedFallback)
            .frame(width: 18, height: 18)
            .frame(maxWidth: .infinity)
    }

    /// B.e, Ç.a, Ç, C.a, C, Ş, B in Azerbaijani (the one-letter forms repeated); short names in English.
    static func dayName(_ d: Date) -> String {
        let wd = Calendar.current.component(.weekday, from: d)   // 1 = Sunday
        if NCopy.isAzerbaijani {
            return ["B", "B.e", "Ç.a", "Ç", "C.a", "C", "Ş"][max(0, min(6, wd - 1))]
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE"
        return f.string(from: d)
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

        // Dec 27: the streak used to be counted from 14 days ago forward, so a green run at the end showed 0.
        // Now: from today backward; today still in progress doesn't break it.
        func runBack(_ hit: (DayDot) -> Bool?) -> Int {
            var n = 0
            for (i, d) in dots.reversed().enumerated() {
                if hit(d) == true { n += 1 } else if i == 0 { continue } else { break }
            }
            return n
        }
        _ = (pStreak, cStreak)
        dayDots = dots
        loggedDays = logged
        proteinStreak = runBack { $0.proteinHit }
        calorieStreak = runBack { $0.calorieHit }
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
