import SwiftUI
import SwiftData

// MARK: - Dərin baxış tiles · "Volume and variety" + "Tiredness and rest"
//
// One summary per older card in these two fold-out groups (PulseProgressView, load pane).
// Each one works out the SAME headline number its card shows, with the same rule, filters
// and time window: the card logic is private, so it is repeated here line for line.
// If a card's rule changes, change the matching function below too.

/// Reads only the unit choice from the saved profile (same JSON AppState writes),
/// so a tile shows kg or lb exactly like the card behind it.
nonisolated private struct DeepUnitPref: Decodable {
    var prefersLbs: Bool?
}

@MainActor
private enum DeepVR {
    static var useLbs: Bool {
        guard let data = UserDefaults.standard.data(forKey: "userProfile"),
              let p = try? JSONDecoder().decode(DeepUnitPref.self, from: data) else { return false }
        return p.prefersLbs ?? false
    }

    static func display(_ kg: Double, _ lbs: Bool) -> Double {
        lbs ? kg * WeightUnit.lbPerKg : kg
    }

    /// "22.8k" / "940": the same rounding WeeklyVolumeTrendCard uses for "This week".
    static func compact(_ v: Double) -> String {
        if v >= 1000 { return String(format: "%.1fk", v / 1000) }
        return String(format: "%.0f", v)
    }

    static func completedVolume(_ s: TrainingSession) -> Double {
        s.exercises.reduce(0.0) { total, ex in
            total + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
        }
    }
}

// MARK: - Volume and variety

@MainActor
extension DeepSummary {

    /// PeriodizationCard: the phase badge (last 2 weeks vs the 2 before), weekly volume bars.
    static func periodization(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let completed = sessions.filter(\.isCompleted)

        var vols: [Double] = []
        var ints: [Double] = []
        for weekOffset in (0..<4).reversed() {
            let weekStart = calendar.date(byAdding: .weekOfYear, value: -weekOffset, to: Date())!
            let weekStartNorm = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: weekStart))!
            let weekEndNorm = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStartNorm)!
            let weekSessions = completed.filter { $0.date >= weekStartNorm && $0.date < weekEndNorm }

            var totalVolume: Double = 0
            var totalWeight: Double = 0
            var setCount = 0
            for session in weekSessions {
                for log in session.exercises {
                    for set in log.sets where set.isCompleted {
                        totalVolume += set.volumeKg
                        totalWeight += set.weightKg
                        setCount += 1
                    }
                }
            }
            vols.append(totalVolume)
            ints.append(setCount > 0 ? totalWeight / Double(setCount) : 0)
        }

        guard vols.contains(where: { $0 > 0 }) else { return nil }

        let recentVol = (vols[2] + vols[3]) / 2
        let earlyVol = (vols[0] + vols[1]) / 2
        let recentInt = (ints[2] + ints[3]) / 2
        let earlyInt = (ints[0] + ints[1]) / 2
        let volChange = earlyVol > 0 ? (recentVol - earlyVol) / earlyVol : 0
        let intChange = earlyInt > 0 ? (recentInt - earlyInt) / earlyInt : 0

        let label: String
        let line: String
        if volChange < -0.3 && intChange < -0.1 {
            label = DeepL10n.t("Lighter week", az: "Yüngül həftə", tr: "Hafif hafta", ru: "Лёгкая неделя")
            line = DeepL10n.t("Lighter weeks: time to recover", az: "Yüngül həftələr: bərpa vaxtı", tr: "Hafif haftalar: toparlanma", ru: "Лёгкие недели: восстановление")
        } else if volChange < -0.15 && intChange > 0.05 {
            label = DeepL10n.t("Intensification", az: "İntensivləşmə", tr: "Yoğunlaşma", ru: "Интенсификация")
            line = DeepL10n.t("Fewer sets, heavier weights", az: "Az set, ağır çəkilər", tr: "Daha az set, daha ağır", ru: "Меньше подходов, больше вес")
        } else if volChange > 0.1 && intChange < 0.05 {
            label = DeepL10n.t("Accumulation", az: "Yığılma", tr: "Birikim", ru: "Накопление")
            line = DeepL10n.t("More work week by week", az: "Həftədən həftəyə daha çox iş", tr: "Haftadan haftaya daha çok iş", ru: "Работы больше с каждой неделей")
        } else if volChange < -0.2 && intChange > 0.1 {
            label = DeepL10n.t("Peaking", az: "Zirvə", tr: "Zirve", ru: "Пик формы")
            line = DeepL10n.t("Short, heavy workouts", az: "Qısa, ağır məşqlər", tr: "Kısa, ağır antrenmanlar", ru: "Короткие тяжёлые тренировки")
        } else {
            label = DeepL10n.t("General", az: "Ümumi", tr: "Genel", ru: "Общая")
            line = DeepL10n.t("Your load is steady", az: "Yükün sabitdir", tr: "Yükün dengeli", ru: "Нагрузка ровная")
        }

        let lbs = DeepVR.useLbs
        return DeepTileData(value: label, unit: "",
                            spark: vols.map { DeepVR.display($0, lbs) },
                            kind: .bars, line: line)
    }

    /// WeeklyVolumeTrendCard (Volume tab, the card's default): this week's volume, 8 weekly bars,
    /// and the card's own change badge (latest trained week vs the trained week before it).
    static func weeklyVolumeTrend(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let now = Date()
        let lbs = DeepVR.useLbs

        var values: [Double] = []
        for weeksAgo in (0..<8).reversed() {
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: now) else { continue }
            let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: weekStart))!
            guard let endOfWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: startOfWeek) else { continue }
            let weekSessions = sessions.filter { $0.date >= startOfWeek && $0.date < endOfWeek }
            var vol: Double = 0
            for s in weekSessions {
                for ex in s.exercises {
                    for set in ex.sets where set.isCompleted {
                        vol += set.volumeKg
                    }
                }
            }
            values.append(DeepVR.display(vol, lbs))
        }

        guard values.contains(where: { $0 > 0 }) else { return nil }

        var line = ""
        let trained = values.filter { $0 > 0 }
        if (values.last ?? 0) <= 0 {
            // The big number is this week (0 so far); the card's badge compares older weeks, so don't put it next to 0.
            line = DeepL10n.t("No workouts this week yet", az: "Bu həftə hələ məşq yoxdur", tr: "Bu hafta henüz antrenman yok", ru: "На этой неделе тренировок ещё нет")
        } else if trained.count >= 2, let previous = trained.dropLast().last, let current = trained.last, previous > 0 {
            let trend = ((current - previous) / previous) * 100
            let pct = String(format: "%+.0f%%", trend)
            line = String(format: DeepL10n.t("%@ vs the week before", az: "Əvvəlki həftəyə görə %@", tr: "Önceki haftaya göre %@", ru: "%@ к прошлой неделе"), pct)
        }

        return DeepTileData(value: DeepVR.compact(values.last ?? 0),
                            unit: WeightUnit.label(lbs),
                            spark: values, kind: .bars, line: line)
    }

    /// RepRangeAnalysisCard: the biggest rep zone of the last 28 days (needs 10+ sets, like the card).
    static func repRangeAnalysis(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: Date())!
        let recent = sessions.filter { $0.isCompleted && $0.date >= fourWeeksAgo }

        var strength = 0, power = 0, hypertrophy = 0, endurance = 0
        var total = 0
        for session in recent {
            for log in session.exercises {
                for set in log.sets where set.isCompleted && set.reps > 0 {
                    total += 1
                    switch set.reps {
                    case 1...3: power += 1
                    case 4...5: strength += 1
                    case 6...12: hypertrophy += 1
                    default: endurance += 1
                    }
                }
            }
        }

        guard total >= 10 else { return nil }

        let t = Double(total)
        // Same order as the card's zones, so max(by:) picks the same zone on a tie.
        let zones: [(range: String, percent: Double)] = [
            ("1–3", Double(power) / t * 100),
            ("4–5", Double(strength) / t * 100),
            ("6–12", Double(hypertrophy) / t * 100),
            ("13+", Double(endurance) / t * 100),
        ]
        guard let top = zones.max(by: { $0.percent < $1.percent }) else { return nil }

        let pct = String(format: "%.0f%%", top.percent)
        let line = String(format: DeepL10n.t("%@ of all sets", az: "Setlərin %@ hissəsi", tr: "Setlerin %@ kadarı", ru: "%@ всех подходов"), pct)
        return DeepTileData(value: top.range, unit: DeepL10n.reps,
                            spark: zones.map { $0.percent }.sorted(by: >),
                            kind: .split, line: line)
    }

    /// WorkoutDensityCard: "Current" = volume per minute of the latest of the last 15 timed sessions.
    static func workoutDensity(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let completed = sessions
            .filter { $0.isCompleted && $0.durationMinutes > 0 }
            .sorted { $0.date < $1.date }
            .suffix(15)

        guard completed.count >= 3 else { return nil }

        let densities: [Double] = completed.map { session in
            DeepVR.completedVolume(session) / Double(max(1, session.durationMinutes))
        }

        var line = ""
        if densities.count >= 4 {
            let firstHalf = Array(densities.prefix(densities.count / 2))
            let secondHalf = Array(densities.suffix(densities.count / 2))
            let avgFirst = firstHalf.reduce(0, +) / Double(firstHalf.count)
            let avgSecond = secondHalf.reduce(0, +) / Double(secondHalf.count)
            if avgFirst > 0 {
                let pct = String(format: "%+.0f%%", ((avgSecond - avgFirst) / avgFirst) * 100)
                line = String(format: DeepL10n.t("%@ vs earlier workouts", az: "Əvvəlki məşqlərə görə %@", tr: "Önceki antrenmanlara göre %@", ru: "%@ к прежним тренировкам"), pct)
            }
        }

        let lbs = DeepVR.useLbs
        let current = DeepVR.display(densities.last ?? 0, lbs)
        return DeepTileData(value: String(format: "%.0f", current),
                            unit: WeightUnit.label(lbs) + "/" + DeepL10n.minutes,
                            spark: densities.suffix(10).map { DeepVR.display($0, lbs) },
                            kind: .bars, line: line)
    }

    /// MuscleVolumeChart: "Total" = volume of the top 10 muscle groups over the last 28 days.
    static func muscleVolume(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: Date())!
        let recent = sessions.filter { $0.isCompleted && $0.date >= fourWeeksAgo }

        var muscleVolume: [String: Double] = [:]
        for session in recent {
            for log in session.exercises {
                let group = log.muscleGroup
                guard !group.isEmpty else { continue }
                let vol = log.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
                muscleVolume[group, default: 0] += vol
            }
        }

        let top = muscleVolume.values.sorted(by: >).prefix(10)
        guard !top.isEmpty else { return nil }

        let lbs = DeepVR.useLbs
        let total = DeepVR.display(top.reduce(0, +), lbs)
        // The card prints the whole number ("13 079 kq"); keep it whole while it fits.
        let value = total < 100_000 ? VolumeText.number(total) : String(format: "%.0fk", total / 1000)
        let line = String(format: DeepL10n.t("%lld muscle groups", az: "%lld əzələ qrupu", tr: "%lld kas grubu", ru: "Групп мышц: %lld"), top.count)
        return DeepTileData(value: value, unit: WeightUnit.label(lbs),
                            spark: Array(top.prefix(5)).map { DeepVR.display($0, lbs) },
                            kind: .split, line: line)
    }

    /// WeeklyLoadCard ("Weekly Rhythm"): this week's heart-rate load, 6 weekly bars, change vs last week.
    static func weeklyLoad(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let weeks = SessionTrendsCalculator.weeklyLoad(sessions: sessions, weeksBack: 6)
        guard !weeks.isEmpty, !weeks.allSatisfy({ $0.totalTrimp == 0 && $0.sessionCount == 0 }) else { return nil }

        if weeks.allSatisfy({ $0.totalTrimp == 0 }) {
            // Same case the card explains: workouts exist, but none carried heart rate.
            return DeepTileData(value: "—", unit: "", spark: [], kind: .none,
                                line: DeepL10n.t("Needs heart rate from a watch", az: "Saatdan nəbz lazımdır", tr: "Saatten nabız gerekli", ru: "Нужен пульс с часов"))
        }

        let current = weeks.last?.totalTrimp ?? 0
        let lastWeek = weeks.count >= 2 ? weeks[weeks.count - 2].totalTrimp : 0
        var line = ""
        if lastWeek > 0, current > 0 {
            let trend = Int(((current - lastWeek) / lastWeek) * 100)
            line = (trend >= 0 ? "↑ " : "↓ ") + String(format: DeepL10n.t("%lld%% vs last week", az: "Keçən həftəyə nisbətən %lld%%", tr: "Geçen haftaya göre %%%lld", ru: "%lld%% к прошлой неделе"), abs(trend))
        }
        return DeepTileData(value: "\(Int(current))",
                            unit: DeepL10n.t("load", az: "yük", tr: "yük", ru: "нагрузка"),
                            spark: weeks.map(\.totalTrimp), kind: .bars, line: line)
    }
}

// MARK: - Tiredness and rest

@MainActor
extension DeepSummary {

    /// WorkoutIntensityScoreCard: the latest gym workout's effort score out of 100 (last 10 bars).
    static func workoutIntensityScore(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let recent = sessions
            .filter { GymWeek.isGym($0) }
            .sorted { $0.date > $1.date }
            .prefix(10)
        guard !recent.isEmpty else { return nil }

        let scores: [Double] = recent.reversed().map { intensityScore($0) }
        let latest = scores.last ?? 0
        let label: String
        if latest >= 75 { label = Tr.t("Big effort") }
        else if latest >= 55 { label = DeepL10n.steady }
        else { label = Tr.t("Light") }

        return DeepTileData(value: String(format: "%.0f", latest), unit: "/100",
                            spark: scores, kind: .bars, line: label)
    }

    /// Copy of WorkoutIntensityScoreCard.computeScore.
    private static func intensityScore(_ session: TrainingSession) -> Double {
        var score: Double = 0
        let totalVolume = DeepVR.completedVolume(session)
        let totalSets = session.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count }

        score += min(40, totalVolume / 250)
        score += min(20, Double(session.durationMinutes) / 4.5)
        score += min(20, Double(totalSets) * 1.2)

        if let trimp = session.sessionTrimpScore, trimp > 0 {
            score += min(20, trimp / 10)
        } else {
            let exerciseCount = session.exercises.filter { $0.sets.contains(where: \.isCompleted) }.count
            score += min(20, Double(exerciseCount) * 3)
        }
        return min(100, score)
    }

    /// FatigueIndexCard: tiredness score out of 100 from the last 7 days of gym workouts.
    static func fatigueIndex(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date())!
        let fourteenDaysAgo = calendar.date(byAdding: .day, value: -14, to: Date())!

        let thisWeek = sessions.filter { GymWeek.isGym($0) && $0.date >= sevenDaysAgo }
        let lastWeek = sessions.filter { GymWeek.isGym($0) && $0.date >= fourteenDaysAgo && $0.date < sevenDaysAgo }
        guard !thisWeek.isEmpty else { return nil }

        var score: Double = 0
        score += min(30, Double(thisWeek.count) * 6)

        let totalVolume = thisWeek.reduce(0.0) { $0 + DeepVR.completedVolume($1) }
        score += min(30, totalVolume / 1000)

        let rpes = thisWeek.compactMap(\.subjectiveRPE)
        if !rpes.isEmpty {
            let avgRPE = Double(rpes.reduce(0, +)) / Double(rpes.count)
            score += max(0, (avgRPE - 6) * 10)
        }

        let consecutiveDays = fatigueStreak(thisWeek)
        if consecutiveDays >= 3 {
            score += Double(consecutiveDays) * 3
        }

        let fatigueScore = min(100, Int(score))
        guard fatigueScore > 0 else { return nil }

        let level: String
        if fatigueScore >= 70 { level = Tr.t("High") }
        else if fatigueScore >= 45 { level = DeepL10n.t("Moderate", az: "Orta", tr: "Orta", ru: "Средняя") }
        else { level = Tr.t("Low") }

        let trendWord: String
        if lastWeek.isEmpty {
            trendWord = DeepL10n.t("early estimate", az: "ilkin təxmin", tr: "ilk tahmin", ru: "первая оценка")
        } else {
            let lastVol = lastWeek.reduce(0.0) { $0 + DeepVR.completedVolume($1) }
            let lastWeekScore = min(100, Int(Double(lastWeek.count) * 6 + lastVol / 1000))
            if fatigueScore > lastWeekScore + 15 {
                trendWord = DeepL10n.t("rising", az: "artır", tr: "artıyor", ru: "растёт")
            } else if fatigueScore < lastWeekScore - 15 {
                trendWord = DeepL10n.t("easing", az: "azalır", tr: "azalıyor", ru: "снижается")
            } else {
                trendWord = DeepL10n.t("same as last week", az: "keçən həftə kimi", tr: "geçen haftayla aynı", ru: "как на прошлой неделе")
            }
        }

        return DeepTileData(value: "\(fatigueScore)", unit: "/100",
                            spark: [Double(fatigueScore)], kind: .ring,
                            line: level + " · " + trendWord)
    }

    /// Copy of FatigueIndexCard.countConsecutiveTrainingDays.
    private static func fatigueStreak(_ sessions: [TrainingSession]) -> Int {
        let calendar = Calendar.current
        let dates = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        var maxStreak = 0
        var current = 0
        for dayOffset in (0..<7).reversed() {
            let day = calendar.date(byAdding: .day, value: -dayOffset, to: calendar.startOfDay(for: Date()))!
            if dates.contains(day) {
                current += 1
                maxStreak = max(maxStreak, current)
            } else {
                current = 0
            }
        }
        return maxStreak
    }

    /// MuscleFreshnessMap: "fresh / 12 ready", one dot per muscle group (same 12 groups, same hours).
    static func muscleFreshness(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let now = Date()
        let completed = sessions.filter(\.isCompleted)

        let muscleGroups: [(name: String, recoveryHours: Double)] = [
            ("Chest", 72), ("Back", 72), ("Shoulders", 56), ("Biceps", 48), ("Triceps", 48), ("Core", 48),
            ("Quads", 72), ("Hamstrings", 72), ("Glutes", 72), ("Calves", 48), ("Forearms", 48), ("Traps", 56),
        ]

        // 0 = unknown, 1 = fresh, 2 = recovering, 3 = tired
        var statuses: [Int] = []
        for group in muscleGroups {
            var lastTrained: Date? = nil
            var totalSets = 0
            for session in completed {
                for log in session.exercises {
                    let mg = log.muscleGroup.lowercased()
                    let target = group.name.lowercased()
                    guard mg.contains(target) ||
                          (target == "chest" && mg.contains("pec")) ||
                          (target == "back" && (mg.contains("lat") || mg.contains("back"))) ||
                          (target == "shoulders" && (mg.contains("delt") || mg.contains("shoulder"))) ||
                          (target == "core" && (mg.contains("ab") || mg.contains("core"))) ||
                          (target == "quads" && (mg.contains("quad") || mg.contains("leg"))) ||
                          (target == "glutes" && mg.contains("glute"))
                    else { continue }

                    let completedSets = log.sets.filter(\.isCompleted).count
                    if completedSets > 0 {
                        if lastTrained == nil || session.date > lastTrained! {
                            lastTrained = session.date
                            totalSets = completedSets
                        }
                    }
                }
            }

            if let last = lastTrained {
                let adjustedRecovery = group.recoveryHours * (totalSets > 6 ? 1.2 : 1.0)
                let recoveryPercent = min(1, (now.timeIntervalSince(last) / 3600) / adjustedRecovery)
                if recoveryPercent >= 1 { statuses.append(1) }
                else if recoveryPercent >= 0.6 { statuses.append(2) }
                else { statuses.append(3) }
            } else {
                statuses.append(0)
            }
        }

        guard statuses.contains(where: { $0 != 0 }) else { return nil }

        let fresh = statuses.filter { $0 == 1 }.count
        let recovering = statuses.filter { $0 >= 2 }.count
        let unknown = statuses.filter { $0 == 0 }.count
        let line: String
        if recovering > 0 {
            line = String(format: DeepL10n.t("%lld still recovering", az: "%lld əzələ hələ bərpada", tr: "%lld kas hâlâ dinleniyor", ru: "Ещё восстанавливаются: %lld"), recovering)
        } else if unknown > 0 {
            line = String(format: DeepL10n.t("%lld not trained in this period", az: "%lld əzələ bu dövrdə işlənməyib", tr: "%lld kas bu dönemde çalışmadı", ru: "Не тренировались: %lld"), unknown)
        } else {
            line = DeepL10n.t("All rested", az: "Hamısı dincəlib", tr: "Hepsi dinlendi", ru: "Все отдохнули")
        }

        return DeepTileData(value: "\(fresh)/\(statuses.count)",
                            unit: DeepL10n.t("ready", az: "hazır", tr: "hazır", ru: "готовы"),
                            spark: statuses.map { $0 == 1 ? 1.0 : 0.0 }, kind: .dots, line: line)
    }

    /// MuscleBalanceCard: push vs pull sets over the last 28 days. Shows the pair behind the
    /// card's "Imbalance" badge when there is one, otherwise the upper-body pair.
    static func muscleBalance(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: Date())!
        let recent = sessions.filter { $0.isCompleted && $0.date >= fourWeeksAgo }

        let pushGroups = Set(["Chest", "Shoulders", "Triceps", "Side Delts", "Front Delts"])
        let pullGroups = Set(["Back", "Biceps", "Rear Delts", "Lats"])
        let legPush = Set(["Quads", "Glutes"])
        let legPull = Set(["Hamstrings", "Calves"])

        var pushSets: Double = 0
        var pullSets: Double = 0
        var legPushSets: Double = 0
        var legPullSets: Double = 0
        for session in recent {
            for log in session.exercises {
                let completed = Double(log.sets.filter(\.isCompleted).count)
                let group = log.muscleGroup
                if pushGroups.contains(group) { pushSets += completed }
                else if pullGroups.contains(group) { pullSets += completed }
                else if legPush.contains(group) { legPushSets += completed }
                else if legPull.contains(group) { legPullSets += completed }
            }
        }

        var pairs: [(push: Double, pull: Double, ratio: Double, upper: Bool)] = []
        if pushSets > 0 || pullSets > 0 {
            pairs.append((push: pushSets, pull: pullSets, ratio: pullSets > 0 ? pushSets / pullSets : 0, upper: true))
        }
        if legPushSets > 0 || legPullSets > 0 {
            pairs.append((push: legPushSets, pull: legPullSets, ratio: legPullSets > 0 ? legPushSets / legPullSets : 0, upper: false))
        }
        guard let first = pairs.first else { return nil }

        var pick = first
        if let worst = pairs.min(by: { $0.ratio < $1.ratio }), worst.ratio < 0.7 { pick = worst }

        let verdict: String
        if pick.ratio >= 0.8 && pick.ratio <= 1.2 { verdict = DeepL10n.t("Balanced", az: "Balanslı", tr: "Dengeli", ru: "Баланс") }
        else if pick.ratio < 0.8 { verdict = DeepL10n.t("Push heavy", az: "İtələmə üstündür", tr: "İtme ağır basıyor", ru: "Больше жима") }
        else { verdict = DeepL10n.t("Pull heavy", az: "Çəkmə üstündür", tr: "Çekme ağır basıyor", ru: "Больше тяги") }

        let prefix = pick.upper
            ? DeepL10n.t("Push vs pull", az: "İtələmə / çəkmə", tr: "İtme / çekme", ru: "Жим / тяга")
            : DeepL10n.t("Legs front vs back", az: "Ayaq ön / arxa", tr: "Bacak ön / arka", ru: "Ноги: перед / зад")

        return DeepTileData(value: String(format: "%.0f:%.0f", pick.push, pick.pull),
                            unit: DeepL10n.sets,
                            spark: [pick.push, pick.pull], kind: .split,
                            line: prefix + ": " + verdict)
    }

    /// RestTimeAnalyticsCard: "Avg Ns", the average of the per-exercise rest estimates
    /// over the last 10 sessions (exercises seen in 2+ sessions), shown as m:ss.
    static func restTimeAnalytics(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let recent = sessions
            .filter(\.isCompleted)
            .sorted { $0.date > $1.date }
            .prefix(10)

        var exerciseRestTimes: [String: [Int]] = [:]
        for session in recent {
            let duration = session.durationMinutes
            let exerciseCount = session.exercises.count
            guard duration > 0, exerciseCount > 0 else { continue }

            for log in session.exercises {
                let setCount = log.sets.filter(\.isCompleted).count
                guard setCount > 1 else { continue }
                let totalExerciseTime = (duration * 60) / max(1, exerciseCount)
                let setTime = 30
                let restPerSet = max(30, (totalExerciseTime - setCount * setTime) / max(1, setCount - 1))
                exerciseRestTimes[log.exerciseName, default: []].append(restPerSet)
            }
        }

        let averages: [Int] = exerciseRestTimes
            .filter { $0.value.count >= 2 }
            .map { $0.value.reduce(0, +) / $0.value.count }
            .sorted(by: >)
        guard !averages.isEmpty else { return nil }

        let overallAvg = averages.reduce(0, +) / averages.count
        let line = String(format: DeepL10n.t("Over %lld exercises", az: "%lld hərəkət üzrə", tr: "%lld hareket üzerinden", ru: "По %lld упражнениям"), averages.count)
        return DeepTileData(value: String(format: "%ld:%02ld", overallAvg / 60, overallAvg % 60),
                            unit: DeepL10n.minutes,
                            spark: averages.prefix(8).reversed().map { Double($0) },
                            kind: .bars, line: line)
    }
}
