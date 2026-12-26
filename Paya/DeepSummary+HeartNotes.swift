import Foundation
import SwiftData

// MARK: - Dərin baxış tiles · "Heart rate", "Apple Watch", "Session notes", "Calories and nutrients"
//
// One summary per older card. Each one repeats the card's own rule and filters, so the tile's
// number is the card's number. See DeepTiles.swift for DeepTileData and the tile itself.

@MainActor
extension DeepSummary {

    // MARK: Shared helpers

    /// Same profile AppState keeps (AppState writes it to UserDefaults on every change).
    private static func deepProfile() -> UserProfile {
        guard let data = UserDefaults.standard.data(forKey: "userProfile"),
              let p = try? JSONDecoder().decode(UserProfile.self, from: data) else { return UserProfile() }
        return p
    }

    private static func bpmUnit() -> String {
        DeepL10n.t("bpm", az: "döy/dəq", tr: "atım/dk", ru: "уд/мин")
    }

    private static func minUnit() -> String {
        DeepL10n.t("min", az: "dəq", tr: "dk", ru: "мин")
    }

    private static func loadUnit() -> String {
        DeepL10n.t("load", az: "yük", tr: "yük", ru: "нагрузка")
    }

    private static func ofTenUnit() -> String {
        DeepL10n.t("of 10", az: "10-dan", tr: "/ 10", ru: "из 10")
    }

    private static func zoneName(_ n: Int) -> String {
        DeepL10n.t("Zone \(n)", az: "Zona \(n)", tr: "Bölge \(n)", ru: "Зона \(n)")
    }

    // MARK: Heart rate · HRZoneDistributionCard

    /// Share of heart-rate samples in the busiest zone, last 10 workouts with heart rate.
    static func hrZoneDistribution(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let recent = sessions
            .filter { $0.isCompleted && $0.hrSamples != nil && !($0.hrSamples?.isEmpty ?? true) }
            .sorted { $0.date > $1.date }
            .prefix(10)
        guard !recent.isEmpty else { return nil }

        let allSamples = recent.flatMap { $0.hrSamples ?? [] }.filter { $0 > 0 }
        guard !allSamples.isEmpty else { return nil }

        let profileAge = deepProfile().age
        let age = profileAge > 0 ? profileAge : 28
        let maxHR = 220 - age
        let z1Max = Int(Double(maxHR) * 0.6)
        let z2Max = Int(Double(maxHR) * 0.7)
        let z3Max = Int(Double(maxHR) * 0.8)
        let z4Max = Int(Double(maxHR) * 0.9)

        var counts = [0, 0, 0, 0, 0]
        for hr in allSamples {
            if hr <= z1Max { counts[0] += 1 }
            else if hr <= z2Max { counts[1] += 1 }
            else if hr <= z3Max { counts[2] += 1 }
            else if hr <= z4Max { counts[3] += 1 }
            else { counts[4] += 1 }
        }
        let total = Double(allSamples.count)
        let percents = counts.map { Double($0) / total * 100 }

        var top = 0
        for i in 1..<percents.count where percents[i] > percents[top] { top = i }

        return DeepTileData(
            value: String(format: "%.0f%%", percents[top]),
            unit: zoneName(top + 1),
            spark: percents,
            kind: .bars,
            line: DeepL10n.t("Last 10 workouts", az: "Son 10 məşq", tr: "Son 10 antrenman", ru: "Последние 10 тренировок")
        )
    }

    // MARK: Heart rate · PersonalHRZoneCard

    /// Highest heart rate the zones are built on (observed peak or the age formula, whichever is higher).
    static func personalHRZones(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let apple = await HealthKitManager.shared.fetchRestingHR()

        let age = deepProfile().age
        guard age > 0 else { return nil }

        let pid = ActiveProfile.id
        let tanakaMax = Int(208 - 0.7 * Double(age))

        let sessionDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let all = (try? context.fetch(sessionDesc)) ?? []
        let observedMax = all.compactMap(\.sessionPeakHR).filter { $0 > 100 }.max() ?? 0
        let estimatedMaxHR = observedMax > tanakaMax ? observedMax : tanakaMax

        let restingHR: Int
        let assumed: Bool
        let hrSamples = all.flatMap { $0.hrSamples ?? [] }.filter { $0 > 40 && $0 < 100 }
        if let apple, apple > 0 {
            restingHR = apple
            assumed = false
        } else if !hrSamples.isEmpty {
            let sorted = hrSamples.sorted()
            restingHR = sorted[max(0, sorted.count * 5 / 100)]
            assumed = false
        } else {
            restingHR = 65
            assumed = true
        }
        guard estimatedMaxHR > restingHR else { return nil }

        let hrr = estimatedMaxHR - restingHR
        func karvonen(_ pct: Double) -> Int { restingHR + Int(Double(hrr) * pct) }
        // Top of each zone, Zone 1 → Zone 5, as the card draws them.
        let tops = [karvonen(0.6), karvonen(0.7), karvonen(0.8), karvonen(0.9), estimatedMaxHR].map { Double($0) }

        let line = assumed
            ? DeepL10n.t("Resting pulse not measured", az: "Sakit nəbz ölçülməyib", tr: "Dinlenme nabzı ölçülmedi", ru: "Пульс в покое не измерен")
            : DeepL10n.t("At rest: \(restingHR)", az: "Sakit halda: \(restingHR)", tr: "Dinlenirken: \(restingHR)", ru: "В покое: \(restingHR)")

        return DeepTileData(
            value: "\(estimatedMaxHR)",
            unit: bpmUnit(),
            spark: tops,
            kind: .bars,
            line: line
        )
    }

    // MARK: Heart rate · TrimpTimelineCard

    /// Load of the latest workout with heart rate in the last 30 days.
    static func trimpTimeline(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let points = SessionTrendsCalculator.trimpTimeline(sessions: sessions, daysBack: 30)
        guard let last = points.last else { return nil }
        let n = points.count
        return DeepTileData(
            value: "\(Int(last.trimp))",
            unit: loadUnit(),
            spark: points.suffix(10).map(\.trimp),
            kind: .bars,
            line: DeepL10n.t("\(n) workouts in 30 days", az: "30 gündə \(n) məşq", tr: "30 günde \(n) antrenman", ru: "\(n) трен. за 30 дней")
        )
    }

    // MARK: Heart rate · HRRecoveryCard

    /// Heart-rate drop one minute after the last effort, latest workout.
    static func hrRecovery(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let recent = sessions
            .compactMap { s in s.hrRecovery60.map { (date: s.date, hrr: $0) } }
            .sorted { $0.date < $1.date }
            .suffix(8)
        guard let latest = recent.last?.hrr else { return nil }

        let line: String
        switch latest {
        case 25...:
            line = DeepL10n.t("Well-trained", az: "Yaxşı hazırlıqlı", tr: "İyi antrenmanlı", ru: "Хорошая форма")
        case 13..<25:
            line = DeepL10n.t("Average", az: "Orta", tr: "Ortalama", ru: "Средне")
        default:
            line = DeepL10n.t("Slow, worth watching", az: "Yavaş, izləməyə dəyər", tr: "Yavaş, izlemeye değer", ru: "Медленно, стоит следить")
        }

        return DeepTileData(
            value: "\(latest)",
            unit: bpmUnit(),
            spark: recent.map { Double($0.hrr) },
            kind: .bars,
            line: line
        )
    }

    // MARK: Apple Watch · WatchReportCard

    /// Sets logged from the watch in the last 30 days.
    static func watchReport(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let events = WatchTelemetryStore.recent(days: 30)
        guard !events.isEmpty else { return nil }

        // Sets per 6-day stretch over the 30 days, oldest → newest.
        let now = Date()
        var buckets = [Double](repeating: 0, count: 5)
        for e in events {
            let daysAgo = Int(now.timeIntervalSince(e.date) / 86_400)
            let idx = 4 - min(4, max(0, daysAgo / 6))
            buckets[idx] += 1
        }

        let detected = events.filter { $0.detectedReps != nil }
        let recoveries = events.filter { ($0.hrRecovery ?? 0) > 0 }
        let line: String
        if !detected.isEmpty {
            let exact = detected.filter { $0.detectedReps == $0.loggedReps }.count
            let pct = Int((Double(exact) / Double(detected.count) * 100).rounded())
            line = DeepL10n.t("Reps counted right: \(pct)%", az: "Təkrar düz sayılıb: \(pct)%", tr: "Tekrar doğru sayıldı: %\(pct)", ru: "Повторы верно: \(pct)%")
        } else if !recoveries.isEmpty {
            let avg = Int((Double(recoveries.compactMap(\.hrRecovery).reduce(0, +)) / Double(recoveries.count)).rounded())
            line = DeepL10n.t("Pulse drops \(avg) in rest", az: "Fasilədə nəbz \(avg) düşür", tr: "Molada nabız \(avg) düşüyor", ru: "Пульс в отдыхе −\(avg)")
        } else {
            line = ""
        }

        return DeepTileData(
            value: "\(events.count)",
            unit: DeepL10n.t("sets", az: "set", tr: "set", ru: "подходов"),
            spark: buckets,
            kind: .bars,
            line: line
        )
    }

    // MARK: Session notes · RPETrendCard

    /// Average "how hard it felt" (1–10) over the last 20 rated workouts.
    static func rpeTrend(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let rated = sessions
            .filter { $0.isCompleted && $0.subjectiveRPE != nil }
            .sorted { $0.date < $1.date }
            .suffix(20)
        guard rated.count >= 3 else { return nil }

        let values = rated.map { Double($0.subjectiveRPE ?? 0) }
        let avg = values.reduce(0, +) / Double(values.count)

        var line = ""
        if values.count >= 4 {
            let firstHalf = Array(values.prefix(values.count / 2))
            let secondHalf = Array(values.suffix(values.count / 2))
            let t = secondHalf.reduce(0, +) / Double(secondHalf.count) - firstHalf.reduce(0, +) / Double(firstHalf.count)
            if t > 0.5 {
                line = DeepL10n.t("Workouts feel harder", az: "Məşqlər daha ağır gəlir", tr: "Antrenmanlar zorlaşıyor", ru: "Тренировки тяжелее")
            } else if t < -0.5 {
                line = DeepL10n.t("Workouts feel easier", az: "Məşqlər daha yüngül gəlir", tr: "Antrenmanlar kolaylaşıyor", ru: "Тренировки легче")
            } else {
                line = DeepL10n.t("Effort is steady", az: "Səy sabitdir", tr: "Zorluk sabit", ru: "Нагрузка ровная")
            }
        }

        return DeepTileData(
            value: String(format: "%.1f", avg),
            unit: ofTenUnit(),
            spark: Array(values.suffix(10)),
            kind: .bars,
            line: line
        )
    }

    // MARK: Session notes · MoodPerformanceCard

    /// Biggest difference in workout volume between moods (stress, motivation, soreness).
    static func moodPerformance(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let moods = MoodDataStore.loadAll()
        guard moods.count >= 5 else { return nil }

        let pid = ActiveProfile.id
        let calendar = Calendar.current
        let ninetyDaysAgo = calendar.date(byAdding: .day, value: -90, to: Date())!
        let sessionDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= ninetyDaysAgo
            }
        )
        let fetched = (try? context.fetch(sessionDesc)) ?? []

        var paired: [(mood: MoodDataStore.PreSessionMood, volume: Double)] = []
        for mood in moods {
            if let session = fetched.first(where: { calendar.isDate($0.date, inSameDayAs: mood.sessionDate) }) {
                let volume = session.exercises.reduce(0.0) { t, ex in
                    t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
                }
                if volume > 0 { paired.append((mood: mood, volume: volume)) }
            }
        }
        guard paired.count >= 5 else { return nil }

        func avg(_ xs: [(mood: MoodDataStore.PreSessionMood, volume: Double)]) -> Double {
            xs.map(\.volume).reduce(0, +) / Double(xs.count)
        }

        // 0 = stress, 1 = motivation, 2 = soreness; same splits and same % as the card.
        var results: [(dim: Int, diff: Double)] = []

        let lowStress = paired.filter { $0.mood.stress == 1 }
        let highStress = paired.filter { $0.mood.stress >= 2 }
        if !lowStress.isEmpty && !highStress.isEmpty {
            let lowAvg = avg(lowStress), highAvg = avg(highStress)
            results.append((dim: 0, diff: lowAvg > 0 ? ((lowAvg - highAvg) / highAvg) * 100 : 0))
        }

        let lowMotivation = paired.filter { $0.mood.motivation <= 1 }
        let highMotivation = paired.filter { $0.mood.motivation >= 3 }
        if !lowMotivation.isEmpty && !highMotivation.isEmpty {
            let lowAvg = avg(lowMotivation), highAvg = avg(highMotivation)
            results.append((dim: 1, diff: lowAvg > 0 ? ((highAvg - lowAvg) / lowAvg) * 100 : 0))
        }

        let noSoreness = paired.filter { $0.mood.soreness == 1 }
        let hasSoreness = paired.filter { $0.mood.soreness >= 2 }
        if !noSoreness.isEmpty && !hasSoreness.isEmpty {
            let freshAvg = avg(noSoreness), soreAvg = avg(hasSoreness)
            results.append((dim: 2, diff: soreAvg > 0 ? ((freshAvg - soreAvg) / soreAvg) * 100 : 0))
        }

        guard let biggest = results.max(by: { abs($0.diff) < abs($1.diff) }) else {
            // The card shows its header ("N sessions") but no rows yet.
            return DeepTileData(
                value: "\(moods.count)",
                unit: DeepL10n.t("workouts", az: "məşq", tr: "antrenman", ru: "тренировок"),
                line: DeepL10n.t("No clear pattern yet", az: "Hələ aydın fərq yoxdur", tr: "Henüz net fark yok", ru: "Явной разницы пока нет")
            )
        }

        let unit: String
        let line: String
        switch biggest.dim {
        case 0:
            unit = DeepL10n.t("stress", az: "stress", tr: "stres", ru: "стресс")
            line = DeepL10n.t("Stress matters most", az: "Ən çox stress təsir edir", tr: "En çok stres etkiliyor", ru: "Сильнее всего влияет стресс")
        case 1:
            unit = DeepL10n.t("motivation", az: "motivasiya", tr: "motivasyon", ru: "мотивация")
            line = DeepL10n.t("Motivation matters most", az: "Ən çox motivasiya təsir edir", tr: "En çok motivasyon etkiliyor", ru: "Сильнее всего влияет настрой")
        default:
            unit = DeepL10n.t("soreness", az: "ağrı", tr: "ağrı", ru: "боль")
            line = DeepL10n.t("Soreness matters most", az: "Ən çox ağrı təsir edir", tr: "En çok ağrı etkiliyor", ru: "Сильнее всего влияет боль")
        }
        let shownLine = abs(biggest.diff) > 5
            ? line
            : DeepL10n.t("No clear pattern yet", az: "Hələ aydın fərq yoxdur", tr: "Henüz net fark yok", ru: "Явной разницы пока нет")

        return DeepTileData(
            value: String(format: "%+.0f%%", biggest.diff),
            unit: unit,
            spark: results.map { abs($0.diff) },
            kind: .bars,
            line: shownLine
        )
    }

    // MARK: Session notes · SessionDurationTrendCard

    /// Average workout length over the last 20 workouts.
    static func sessionDurationTrend(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let completed = sessions
            .filter { $0.isCompleted && $0.durationMinutes > 0 }
            .sorted { $0.date < $1.date }
            .suffix(20)
        guard completed.count >= 3 else { return nil }

        let avg = completed.map(\.durationMinutes).reduce(0, +) / completed.count

        var line = ""
        if let first = completed.first, let last = completed.last, first.durationMinutes > 0 {
            let t = Double(last.durationMinutes - first.durationMinutes) / Double(first.durationMinutes) * 100
            if abs(t) < 15 {
                line = DeepL10n.t("About the same length", az: "Müddət təxminən eynidir", tr: "Süre hemen hemen aynı", ru: "Длительность та же")
            } else if t > 0 {
                line = DeepL10n.t("Longer than at the start", az: "Əvvəlkindən uzundur", tr: "Başlangıçtan daha uzun", ru: "Дольше, чем вначале")
            } else {
                line = DeepL10n.t("Shorter than at the start", az: "Əvvəlkindən qısadır", tr: "Başlangıçtan daha kısa", ru: "Короче, чем вначале")
            }
        }

        return DeepTileData(
            value: "\(avg)",
            unit: minUnit(),
            spark: completed.suffix(10).map { Double($0.durationMinutes) },
            kind: .line,
            line: line
        )
    }

    // MARK: Session notes · SessionBaselinesCard

    /// Load of the latest workout ("Last" on the card), compared with the usual for that day.
    static func sessionBaselines(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let baselines = SessionTrendsCalculator.baselines(sessions: sessions)
        guard baselines.contains(where: { $0.count > 0 }) else { return nil }

        let types = Set(baselines.map(\.sessionType))
        guard let latestType = sessions
            .filter({ $0.isCompleted && types.contains($0.sessionType) })
            .max(by: { $0.date < $1.date })?.sessionType,
              let b = baselines.first(where: { $0.sessionType == latestType }) else { return nil }

        if let last = b.lastTrimp, last > 0 {
            let delta = Int(last - b.avgTrimp)
            let line: String
            if abs(last - b.avgTrimp) >= 5 {
                line = delta > 0
                    ? DeepL10n.t("\(delta) above your usual", az: "Adi haldan \(delta) çox", tr: "Normalinden \(delta) fazla", ru: "На \(delta) выше обычного")
                    : DeepL10n.t("\(abs(delta)) below your usual", az: "Adi haldan \(abs(delta)) az", tr: "Normalinden \(abs(delta)) az", ru: "На \(abs(delta)) ниже обычного")
            } else {
                line = DeepL10n.t("Close to your usual", az: "Adi halına yaxın", tr: "Normaline yakın", ru: "Как обычно")
            }
            return DeepTileData(
                value: "\(Int(last))",
                unit: loadUnit(),
                spark: baselines.map(\.avgTrimp),
                kind: .bars,
                line: line
            )
        }

        // No heart-rate load on the latest one: show that day's usual length, which the card also lists.
        return DeepTileData(
            value: "\(Int(b.avgDurationMin))",
            unit: minUnit(),
            spark: baselines.map(\.avgDurationMin),
            kind: .bars,
            line: DeepL10n.t("Usual time, day \(latestType)", az: "Adi müddət, gün \(latestType)", tr: "Normal süre, gün \(latestType)", ru: "Обычно, день \(latestType)")
        )
    }

    // MARK: Session notes · FeltVsMeasuredCard

    /// Average "how hard it felt" (1–10) next to what heart rate measured.
    static func feltVsMeasured(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let report = SessionTrendsCalculator.feltVsMeasured(sessions: sessions)
        guard report.sessionCount > 0 else { return nil }

        guard let subj = report.avgSubjectiveRPE, report.avgObjectiveIntensity != nil else {
            return DeepTileData(
                value: "\(report.sessionCount)/3",
                line: DeepL10n.t("Rate a few more workouts", az: "Bir neçə məşqi də qiymətləndir", tr: "Birkaç antrenman daha puanla", ru: "Оцените ещё пару тренировок")
            )
        }

        let line: String
        switch report.calibrationHint {
        case .aligned:
            line = DeepL10n.t("Matches your heart rate", az: "Nəbzinə uyğundur", tr: "Nabzınla uyumlu", ru: "Совпадает с пульсом")
        case .overratingEffort:
            line = DeepL10n.t("Felt harder than measured", az: "Ölçüləndən ağır gəlib", tr: "Ölçülenden zor geldi", ru: "Тяжелее, чем по пульсу")
        case .underratingEffort:
            line = DeepL10n.t("Felt easier than measured", az: "Ölçüləndən yüngül gəlib", tr: "Ölçülenden kolay geldi", ru: "Легче, чем по пульсу")
        case .notEnoughData:
            line = ""
        }

        let perSession = SessionTrendsCalculator.perSessionFeltVsMeasured(sessions: sessions)
        return DeepTileData(
            value: String(format: "%.1f", subj),
            unit: ofTenUnit(),
            spark: perSession.reversed().map { Double($0.subjectiveRPE) },
            kind: .bars,
            line: line
        )
    }

    // MARK: Calories and nutrients · CalorieDeficitCard

    /// Calories left today (or over, or today's target before anything is logged).
    static func calorieDeficit(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let report = CalorieDeficitEngine.analyze(context: context, profile: deepProfile())
        let day = report.today
        let inVal = Int(day.caloriesIn)
        let targetVal = Int(day.targetKcal)
        let leftVal = Int(day.remainingKcal)
        guard targetVal > 0 || inVal > 0 else { return nil }

        let value: String
        let unit: String
        if inVal == 0 {
            value = FoodNum.int(targetVal)
            unit = DeepL10n.t("kcal target", az: "kkal hədəf", tr: "kkal hedef", ru: "ккал цель")
        } else if leftVal >= 0 {
            value = FoodNum.int(leftVal)
            unit = DeepL10n.t("kcal left", az: "kkal qalıb", tr: "kkal kaldı", ru: "ккал осталось")
        } else {
            value = FoodNum.int(abs(leftVal))
            unit = DeepL10n.t("kcal over", az: "kkal artıq", tr: "kkal fazla", ru: "ккал сверх")
        }

        let line: String
        if report.streakDays > 0 {
            let n = report.streakDays
            line = DeepL10n.t("\(n) days on target", az: "\(n) gün hədəfdə", tr: "\(n) gün hedefte", ru: "\(n) дн. в цели")
        } else if inVal > 0 {
            line = Tr.f("Eaten %lld · Target %lld", inVal, targetVal)
        } else {
            line = DeepL10n.t("No food logged yet", az: "Hələ yemək qeyd olunmayıb", tr: "Henüz yemek kaydı yok", ru: "Еда ещё не записана")
        }

        return DeepTileData(
            value: value,
            unit: unit,
            spark: report.last7Days.map(\.caloriesIn),
            kind: .bars,
            line: line
        )
    }

    /// Nutrient names in all four languages (Localizable has them in Azerbaijani only).
    private static func nutrientName(_ id: String, fallback: String) -> String {
        switch id {
        case "protein": return DeepL10n.t("Protein", az: "Zülal", tr: "Protein", ru: "Белок")
        case "fat": return DeepL10n.t("Fat", az: "Yağ", tr: "Yağ", ru: "Жиры")
        case "carbs": return DeepL10n.t("Carbs", az: "Karbohidrat", tr: "Karbonhidrat", ru: "Углеводы")
        case "fiber": return DeepL10n.t("Fiber", az: "Lif", tr: "Lif", ru: "Клетчатка")
        case "iron": return DeepL10n.t("Iron", az: "Dəmir", tr: "Demir", ru: "Железо")
        case "calcium": return DeepL10n.t("Calcium", az: "Kalsium", tr: "Kalsiyum", ru: "Кальций")
        case "magnesium": return DeepL10n.t("Magnesium", az: "Maqnezium", tr: "Magnezyum", ru: "Магний")
        case "zinc": return DeepL10n.t("Zinc", az: "Sink", tr: "Çinko", ru: "Цинк")
        case "vitaminD": return DeepL10n.t("Vitamin D", az: "D vitamini", tr: "D vitamini", ru: "Витамин D")
        case "potassium": return DeepL10n.t("Potassium", az: "Kalium", tr: "Potasyum", ru: "Калий")
        case "vitaminC": return DeepL10n.t("Vitamin C", az: "C vitamini", tr: "C vitamini", ru: "Витамин C")
        case "sodium": return DeepL10n.t("Sodium", az: "Natrium", tr: "Sodyum", ru: "Натрий")
        default: return Tr.t(fallback)
        }
    }

    // MARK: Calories and nutrients · NutrientDashboardCard

    /// How many nutrients are running low today (the card's headline count).
    static func nutrientDashboard(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let profile = deepProfile()
        let report = NutrientDeficitEngine.analyze(context: context, age: profile.age, sex: profile.sexRaw)
        let hasIntake = !report.todaysMeals.isEmpty
            || report.nutrients.contains { $0.todayIntake > 0 || $0.weekAvgIntake > 0 }
        guard hasIntake else { return nil }

        let low = report.deficits
        let line: String
        if low.isEmpty {
            line = DeepL10n.t("All on track", az: "Hamısı normadadır", tr: "Hepsi yolunda", ru: "Всё в норме")
        } else {
            line = low.prefix(2).map { nutrientName($0.target.id, fallback: $0.target.name) }.joined(separator: ", ")
        }

        return DeepTileData(
            value: "\(low.count)",
            unit: DeepL10n.t("low", az: "az", tr: "düşük", ru: "мало"),
            spark: low.prefix(8).map { min(100, max(0, $0.percentRDA)) },
            kind: .bars,
            line: line
        )
    }
}
