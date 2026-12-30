import SwiftUI
import SwiftData

// MARK: - Dərin baxış tiles · Strength details, Muscles, More record views
//
// One summary per older card. Each copies the card's own rule and filters so the tile's number
// is the number the card shows when it opens. Weights follow the card's kg / lb choice.

@MainActor
extension DeepSummary {

    // MARK: Shared helpers (prefixed, file-private, so other group files never clash)

    /// Count of dates per week, oldest → newest, for the last `weeks` weeks.
    private static func strWeekly(_ dates: [Date], weeks: Int = 8) -> [Double] {
        var out = Array(repeating: 0.0, count: weeks)
        let now = Date()
        for d in dates {
            let w = Int(now.timeIntervalSince(d) / 604_800)
            guard w >= 0, w < weeks else { continue }
            out[weeks - 1 - w] += 1
        }
        return out
    }

    private static func strDisplay(_ kg: Double, _ useLbs: Bool) -> Double {
        useLbs ? kg * WeightUnit.lbPerKg : kg
    }

    // MARK: - Strength details

    /// The radar's six pattern labels in plain words ("H. Push" → "Horizontal push").
    private static func strRadarLabel(_ label: String) -> String {
        switch label {
        case "H. Push": return DeepL10n.t("Horizontal push", az: "Üfüqi itələmə", tr: "Yatay itme", ru: "Горизонтальный жим")
        case "V. Push": return DeepL10n.t("Overhead push", az: "Şaquli itələmə", tr: "Dikey itme", ru: "Вертикальный жим")
        case "H. Pull": return DeepL10n.t("Horizontal pull", az: "Üfüqi çəkmə", tr: "Yatay çekme", ru: "Горизонтальная тяга")
        case "V. Pull": return DeepL10n.t("Vertical pull", az: "Şaquli çəkmə", tr: "Dikey çekme", ru: "Вертикальная тяга")
        case "Squat": return DeepL10n.t("Squat", az: "Squat", tr: "Squat", ru: "Присед")
        case "Hinge": return DeepL10n.t("Hip hinge", az: "Çanaqdan əyilmə", tr: "Kalça menteşe", ru: "Тяга бёдрами")
        default: return Tr.t(label)
        }
    }

    /// StrengthToWeightCard's level words.
    private static func strLevel(_ level: String) -> String {
        switch level {
        case "Elite": return DeepL10n.t("Elite", az: "Elit", tr: "Elit", ru: "Элита")
        case "Advanced": return DeepL10n.t("Advanced", az: "Təcrübəli", tr: "İleri", ru: "Продвинутый")
        case "Intermediate": return DeepL10n.t("Intermediate", az: "Orta", tr: "Orta", ru: "Средний")
        default: return DeepL10n.t("Beginner", az: "Yeni başlayan", tr: "Başlangıç", ru: "Начальный")
        }
    }

    /// Same six patterns and match words as StrengthRadarCard.
    private static let strRadarPatterns: [(key: String, label: String, matches: [String])] = [
        ("push_h", "H. Push", ["bench", "push-up", "chest press", "floor press"]),
        ("push_v", "V. Push", ["overhead press", "ohp", "military", "shoulder press", "arnold"]),
        ("pull_h", "H. Pull", ["row", "cable row", "seal row", "t-bar"]),
        ("pull_v", "V. Pull", ["pull-up", "pullup", "chin-up", "chinup", "pulldown", "lat pull"]),
        ("squat", "Squat", ["squat", "leg press", "lunge", "split squat", "hack"]),
        ("hinge", "Hinge", ["deadlift", "rdl", "romanian", "hip thrust", "good morning", "glute bridge"]),
    ]

    /// StrengthRadarCard: value = movement patterns with data (the card needs 3+), line = weakest.
    static func strengthRadar(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        var best: [String: Double] = [:]
        for session in sessions where session.isCompleted {
            for log in session.exercises {
                let name = log.exerciseName.lowercased()
                for pattern in strRadarPatterns where pattern.matches.contains(where: { name.contains($0) }) {
                    let b = log.sets.filter(\.isCompleted)
                        .map { set -> Double in set.reps > 0 ? set.e1RMKg : set.weightKg }
                        .max() ?? 0
                    if b > (best[pattern.key] ?? 0) { best[pattern.key] = b }
                }
            }
        }
        guard best.count >= 3, let top = best.values.max(), top > 0 else { return nil }
        let spark = strRadarPatterns.map { (best[$0.key] ?? 0) / top }
        var line = ""
        if let weakest = best.filter({ $0.value > 0 }).min(by: { $0.value < $1.value }),
           let label = strRadarPatterns.first(where: { $0.key == weakest.key })?.label {
            line = DeepL10n.t("Weakest: ", az: "Ən zəif: ", tr: "En zayıf: ", ru: "Слабее всего: ") + strRadarLabel(label)
        }
        return DeepTileData(
            value: "\(best.count)/6",
            unit: DeepL10n.t("moves", az: "hərəkət", tr: "hareket", ru: "движений"),
            spark: spark, kind: .bars, line: line)
    }

    private static let strKeyLifts: [(name: String, elite: Double, advanced: Double, intermediate: Double)] = [
        ("Bench Press", 1.5, 1.25, 1.0),
        ("Squat", 2.0, 1.75, 1.25),
        ("Deadlift", 2.5, 2.0, 1.5),
        ("Overhead Press", 1.0, 0.8, 0.6),
        ("Barbell Row", 1.25, 1.0, 0.75),
    ]

    /// StrengthToWeightCard: value = the best lift's ratio to body weight (card shows "%.2fx BW").
    static func strengthToWeight(_ sessions: [TrainingSession], _ context: ModelContext, _ appState: AppState) async -> DeepTileData? {
        let completed = sessions.filter(\.isCompleted)
        guard !completed.isEmpty else { return nil }
        let w = appState.profile.currentWeightKg
        let bw = w > 0 ? w : 75
        var found: [(name: String, ratio: Double, level: String)] = []
        for lift in strKeyLifts {
            let liftLower = lift.name.lowercased()
            var bestE1RM: Double = 0
            for session in completed {
                for log in session.exercises {
                    let name = log.exerciseName.lowercased()
                    guard name.contains(liftLower) ||
                          (liftLower == "barbell row" && name.contains("row") && name.contains("barbell")) ||
                          (liftLower == "overhead press" && (name.contains("ohp") || name.contains("military") || name.contains("shoulder press")))
                    else { continue }
                    let best = log.sets.filter(\.isCompleted).map { $0.e1RMKg }.max() ?? 0
                    bestE1RM = max(bestE1RM, best)
                }
            }
            guard bestE1RM > 0 else { continue }
            let ratio = bestE1RM / bw
            let level: String
            if ratio >= lift.elite { level = "Elite" }
            else if ratio >= lift.advanced { level = "Advanced" }
            else if ratio >= lift.intermediate { level = "Intermediate" }
            else { level = "Beginner" }
            found.append((lift.name, ratio, level))
        }
        guard let top = found.max(by: { $0.ratio < $1.ratio }) else { return nil }
        return DeepTileData(
            value: String(format: "%.2f×", top.ratio),
            unit: DeepL10n.t("body weight", az: "bədən çəkisi", tr: "vücut ağırlığı", ru: "веса тела"),
            spark: found.map { $0.ratio }, kind: .bars,
            line: "\(Tr.exercise(top.name)) · \(strLevel(top.level))")
    }

    /// EstimatedOneRMCard: value = the first chip's current max (the card sorts by current max, opens on the top one).
    static func estimatedOneRM(_ sessions: [TrainingSession], _ context: ModelContext, _ appState: AppState) async -> DeepTileData? {
        let useLbs = appState.profile.prefersLbs
        let completed = sessions.filter(\.isCompleted).sorted { $0.date < $1.date }
        var data: [String: [(date: Date, e1rm: Double)]] = [:]
        for session in completed {
            for log in session.exercises {
                let best = log.sets.filter(\.isCompleted)
                    .map { set -> Double in set.reps > 0 ? set.e1RMKg : set.weightKg }
                    .max() ?? 0
                guard best > 0 else { continue }
                data[log.exerciseName, default: []].append((session.date, best))
            }
        }
        var top: (name: String, points: [(date: Date, e1rm: Double)], current: Double)?
        for (name, points) in data where points.count >= 2 {
            let sorted = points.sorted { $0.date < $1.date }
            let current = sorted.last?.e1rm ?? 0
            if top == nil || current > (top?.current ?? 0) { top = (name, sorted, current) }
        }
        guard let ex = top else { return nil }
        let first = ex.points.first?.e1rm ?? 0
        var trend = ""
        if first > 0 {
            let change = ((ex.current - first) / first) * 100
            trend = Pulse.positiveDelta(change) ?? DeepL10n.steady
        }
        let spark = ex.points.suffix(20).suffix(10).map { strDisplay($0.e1rm, useLbs) }
        return DeepTileData(
            value: String(format: "%.0f", strDisplay(ex.current, useLbs)),
            unit: WeightUnit.label(useLbs),
            spark: Array(spark), kind: .line,
            line: trend.isEmpty ? Tr.exercise(ex.name) : "\(Tr.exercise(ex.name)) \(trend)")
    }

    /// ExerciseSparklineCard: value = how many lifts have a trend chip (3+ sessions each).
    static func exerciseSparkline(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        var data: [String: [(date: Date, weight: Double)]] = [:]
        for session in sessions.filter(\.isCompleted).sorted(by: { $0.date < $1.date }) {
            for log in session.exercises {
                let work = log.sets.filter(\.countsAsWork)
                guard !work.isEmpty else { continue }
                let weights: [Double] = work.map(\.weightKg)
                let w: Double = log.loadProfile.isAssisted
                    ? (weights.filter { $0 > 0 }.min() ?? 0)
                    : (weights.max() ?? 0)
                guard w > 0 else { continue }
                data[log.exerciseName, default: []].append((session.date, w))
            }
        }
        let lines = data.filter { $0.value.count >= 3 }
            .sorted { ($0.value.count, $0.key) > ($1.value.count, $1.key) }
        guard let top = lines.first else { return nil }
        var trend = ""
        if let f = top.value.first, let l = top.value.last, f.weight > 0 {
            let change = ((l.weight - f.weight) / f.weight) * 100
            trend = Pulse.positiveDelta(change) ?? DeepL10n.steady
        }
        return DeepTileData(
            value: "\(lines.count)",
            unit: DeepL10n.t("moves", az: "hərəkət", tr: "hareket", ru: "движений"),
            spark: top.value.suffix(10).map { $0.weight }, kind: .line,
            line: trend.isEmpty ? Tr.exercise(top.key) : "\(Tr.exercise(top.key)) \(trend)")
    }

    /// ProgressiveOverloadCard: value = rows going up / rows shown (the card shows at most 8).
    static func progressiveOverload(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        var history: [String: [(weight: Double, reps: Int)]] = [:]
        for session in sessions.filter(\.isCompleted).sorted(by: { $0.date < $1.date }) {
            for log in session.exercises {
                let done = log.sets.filter(\.isCompleted)
                guard !done.isEmpty else { continue }
                let maxWeight = done.map(\.weightKg).max() ?? 0
                let avgReps = done.map(\.reps).reduce(0, +) / max(1, done.count)
                guard maxWeight > 0 else { continue }
                history[log.exerciseName, default: []].append((maxWeight, avgReps))
            }
        }
        let items: [(change: Double, up: Bool)] = history.compactMap { _, h -> (change: Double, up: Bool)? in
            guard h.count >= 2 else { return nil }
            let recent = h.suffix(4)
            guard let first = recent.first, let last = recent.last else { return nil }
            let weightChange = last.weight - first.weight
            let repsChange = last.reps - first.reps
            let pct = first.weight > 0 ? (weightChange / first.weight) * 100 : 0
            return (pct, weightChange > 0 || (weightChange == 0 && repsChange > 0))
        }
        .sorted { $0.change > $1.change }
        .prefix(8)
        .map { $0 }
        guard !items.isEmpty else { return nil }
        let up = items.filter { $0.up }.count
        let flat = items.count - up
        let line = flat > 0
            ? DeepL10n.t("\(flat) not moving yet", az: "\(flat) hərəkət yerində sayır", tr: "\(flat) hareket yerinde", ru: "\(flat) пока без роста")
            : DeepL10n.t("All going up", az: "Hamısı artır", tr: "Hepsi artıyor", ru: "Все растут")
        return DeepTileData(
            value: "\(up)/\(items.count)",
            unit: DeepL10n.t("going up", az: "artır", tr: "artıyor", ru: "растут"),
            spark: items.map { $0.up ? 1.0 : 0.0 }, kind: .dots, line: line)
    }

    /// ExerciseAlternativesCard: value = suggestions count (card header "%lld suggestions").
    static func exerciseAlternatives(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        var history: [String: [(weight: Double, muscle: String)]] = [:]
        for session in sessions.filter(\.isCompleted).sorted(by: { $0.date < $1.date }) {
            for log in session.exercises {
                let maxWeight = log.sets.filter(\.isCompleted).map(\.weightKg).max() ?? 0
                guard maxWeight > 0 else { continue }
                history[log.exerciseName, default: []].append((maxWeight, log.muscleGroup))
            }
        }
        let count = history.reduce(0) { n, entry in
            let h = entry.value
            guard h.count >= 4 else { return n }
            let weights = h.suffix(4).map { $0.weight }
            let maxW = weights.max() ?? 0
            let minW = weights.min() ?? 0
            guard maxW > 0, ((maxW - minW) / maxW) < 0.03 else { return n }
            return strHasAlternative(exercise: entry.key, muscle: h.last?.muscle ?? "") ? n + 1 : n
        }
        guard count > 0 else { return nil }
        return DeepTileData(
            value: "\(count)",
            unit: DeepL10n.t("ideas", az: "təklif", tr: "öneri", ru: "идей"),
            spark: [], kind: .none,
            line: DeepL10n.t("Swap a lift that stopped", az: "Dayanan hərəkəti dəyiş", tr: "Duran hareketi değiştir", ru: "Замените застрявшее"))
    }

    /// True exactly when ExerciseAlternativesCard.alternativesFor(...) returns a non-empty list.
    private static func strHasAlternative(exercise: String, muscle: String) -> Bool {
        let name = exercise.lowercased()
        if name.contains("bench") { return true }
        if name.contains("squat") && !name.contains("bulgarian") { return true }
        if name.contains("deadlift") { return true }
        if name.contains("overhead press") || name.contains("ohp") || name.contains("military") { return true }
        if name.contains("row") { return true }
        if name.contains("lat pulldown") || name.contains("pull-down") { return true }
        if name.contains("pull-up") || name.contains("pullup") || name.contains("chin") { return true }
        if name.contains("curl") { return true }
        if name.contains("tricep") || name.contains("extension") || name.contains("pushdown") { return true }
        if name.contains("lateral raise") || name.contains("side raise") { return true }
        if name.contains("leg press") { return true }
        if name.contains("leg curl") || name.contains("hamstring") { return true }
        if name.contains("leg extension") { return true }
        if name.contains("hip thrust") { return true }
        if name.contains("calf") { return true }
        let m = muscle.lowercased()
        return ["chest", "back", "shoulder", "quad", "glute", "ham", "bicep", "tricep"].contains { m.contains($0) }
    }

    // MARK: - Muscles

    /// WeeklyBodyMapCard: value = muscles worked in the last 7 days (same VolumeLandmarkEngine list).
    static func weeklyBodyMap(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let volumes = VolumeLandmarkEngine.weeklyVolume(sessions: sessions)
        guard !volumes.isEmpty else { return nil }

        // Same warning rule as the card: tight shoulders/hips in a recent check-in, or pain 6+ today.
        var flagged = false
        if let mobility = MobilityStore.recent(daysBack: 3, context: context).last,
           mobility.shoulderScore == 1 || mobility.hipScore == 1 {
            flagged = true
        }
        if !flagged {
            let pid = ActiveProfile.id
            let startOfDay = Calendar.current.startOfDay(for: .now)
            let predicate = #Predicate<HealthLog> { $0.date >= startOfDay && $0.profileId == pid }
            let logs = (try? context.fetch(FetchDescriptor<HealthLog>(predicate: predicate))) ?? []
            if let pain = logs.first?.jointPainLevel, pain >= 6 { flagged = true }
        }

        let line: String
        if flagged {
            line = DeepL10n.t("Go easy on the marked area", az: "İşarəli nahiyəni yüngül işlət", tr: "İşaretli bölgeye hafif gün", ru: "Полегче с отмеченной зоной")
        } else {
            let low = volumes.filter { $0.zone == .under }.suffix(2).map { DeepL10n.muscle($0.muscleGroup) }
            line = low.isEmpty ? Tr.t("Last 7 days") : "\(Tr.t("Little")): \(low.joined(separator: ", "))"
        }
        return DeepTileData(
            value: "\(volumes.count)",
            unit: DeepL10n.t("muscles", az: "əzələ", tr: "kas", ru: "мышц"),
            spark: volumes.prefix(6).map { Double($0.sets) }, kind: .split, line: line)
    }

    /// MuscleRecoveryInsightCard: value = hard sets on the most-loaded muscle this week (the number in its text).
    static func muscleRecoveryInsight(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let volumes = VolumeLandmarkEngine.weeklyVolume(sessions: sessions)
        let top = volumes.filter { $0.sets > 0 }.sorted { $0.sets > $1.sets }.prefix(2)
        guard let leader = top.first else { return nil }
        let names = top.map { DeepL10n.muscle($0.muscleGroup) }.joined(separator: " " + DeepL10n.and + " ")
        let lead = DeepL10n.t("Most load: ", az: "Ən çox yük: ", tr: "En çok yük: ", ru: "Больше всего: ")
        return DeepTileData(
            value: "\(leader.sets)",
            unit: DeepL10n.sets,
            spark: volumes.filter { $0.sets > 0 }.prefix(8).reversed().map { Double($0.sets) },
            kind: .bars,
            line: lead + names)
    }

    /// PlateauCard: value = stalled lifts on the card (it lists at most 3).
    static func plateau(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let flags = Array(PlateauEngine.detect(sessions: sessions).prefix(3))
        guard let first = flags.first else { return nil }
        return DeepTileData(
            value: "\(flags.count)",
            unit: DeepL10n.t("stuck", az: "dayanıb", tr: "duruyor", ru: "в застое"),
            spark: flags.map { _ in 1.0 }, kind: .dots,
            line: Tr.exercise(first.exerciseName))
    }

    // MARK: - More record views

    /// PRTimelineCard: value = its "%lld PRs" count (best set per lift).
    static func prTimeline(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        var best: [String: (e1rm: Double, date: Date)] = [:]
        for session in sessions.filter(\.isCompleted).sorted(by: { $0.date < $1.date }) {
            for log in session.exercises {
                for set in log.sets where set.countsAsWork && set.weightKg > 0 && !log.loadProfile.isAssisted {
                    let e1rm = set.e1RMKg
                    if let existing = best[log.exerciseName] {
                        if e1rm > existing.e1rm { best[log.exerciseName] = (e1rm, session.date) }
                    } else {
                        best[log.exerciseName] = (e1rm, session.date)
                    }
                }
            }
        }
        guard !best.isEmpty else { return nil }
        let recent = best.values.filter { $0.date >= sevenDaysAgo }.count
        var line = ""
        if recent > 0 {
            line = DeepL10n.t("\(recent) new this week", az: "Bu həftə \(recent) yeni", tr: "Bu hafta \(recent) yeni", ru: "\(recent) новых за неделю")
        } else if let latest = best.max(by: { $0.value.date < $1.value.date }) {
            line = DeepL10n.t("Latest: ", az: "Sonuncu: ", tr: "Son: ", ru: "Последний: ") + Tr.exercise(latest.key)
        }
        return DeepTileData(
            value: "\(best.count)",
            unit: DeepL10n.records,
            spark: strWeekly(best.values.map { $0.date }), kind: .bars, line: line)
    }

    /// PersonalBestTimelineCard (no params): value = its "%lld records" count. Reads the store like the card.
    static func personalBestTimeline(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted },
            sortBy: [SortDescriptor(\.date, order: .forward)]
        )
        guard let stored = try? context.fetch(descriptor) else { return nil }
        var bestE1RM: [String: Double] = [:]
        var events: [(name: String, date: Date)] = []
        for session in stored {
            for log in session.exercises {
                for set in log.sets where set.isCompleted && set.weightKg > 0 && set.reps > 0 {
                    let e1rm = set.e1RMKg
                    let key = log.exerciseName
                    if let current = bestE1RM[key] {
                        if e1rm > current * 1.01 {
                            bestE1RM[key] = e1rm
                            events.append((key, session.date))
                        }
                    } else {
                        bestE1RM[key] = e1rm
                    }
                }
            }
        }
        // The card stays hidden below 3 records.
        guard events.count >= 3 else { return nil }
        let lifts = Set(events.map { $0.name }).count
        return DeepTileData(
            value: "\(events.count)",
            unit: DeepL10n.records,
            spark: strWeekly(events.map { $0.date }), kind: .bars,
            line: DeepL10n.t("Across \(lifts) lifts", az: "\(lifts) hərəkətdə", tr: "\(lifts) harekette", ru: "В \(lifts) упражнениях"))
    }

    /// VolumePRCard: value = the top row's best one-session volume (whole number, user's unit).
    static func volumePR(_ sessions: [TrainingSession], _ context: ModelContext, _ appState: AppState) async -> DeepTileData? {
        let useLbs = appState.profile.prefersLbs
        var best: [String: Double] = [:]
        for session in sessions where session.isCompleted {
            for log in session.exercises {
                let vol = log.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
                guard vol > 0 else { continue }
                if vol > (best[log.exerciseName] ?? 0) { best[log.exerciseName] = vol }
            }
        }
        let rows = best.sorted { $0.value > $1.value }.prefix(15)
        guard let top = rows.first else { return nil }
        // Same amount as the card, in plain customer words: "12 400 kg", never "12.4 t" / "klbs" (VolumeText rule).
        let vol = strDisplay(top.value, useLbs)
        return DeepTileData(
            value: VolumeText.number(vol), unit: WeightUnit.label(useLbs),
            spark: rows.prefix(8).reversed().map { strDisplay($0.value, useLbs) }, kind: .bars,
            line: Tr.exercise(top.key))
    }

    /// VolumeLandmarkCard ("Muscle work this week"): value = muscles marked Good / muscles listed.
    static func volumeLandmark(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let volumes = VolumeLandmarkEngine.weeklyVolume(sessions: sessions)
        guard !volumes.isEmpty else { return nil }
        let good = volumes.filter { $0.zone == .growing }.count
        let little = volumes.filter { $0.zone == .under }.count
        let lot = volumes.count - good - little
        let line: String
        if little > 0 {
            line = DeepL10n.t("\(little) got little work", az: "\(little) əzələyə az iş düşüb", tr: "\(little) kas az çalıştı", ru: "\(little) мало работали")
        } else if lot > 0 {
            line = DeepL10n.t("\(lot) got a lot", az: "\(lot) əzələyə çox iş düşüb", tr: "\(lot) kas çok çalıştı", ru: "\(lot) много работали")
        } else {
            line = DeepL10n.t("All in a good range", az: "Hamısı yaxşı aralıqda", tr: "Hepsi iyi aralıkta", ru: "Всё в хорошем диапазоне")
        }
        return DeepTileData(
            value: "\(good)/\(volumes.count)",
            unit: DeepL10n.t("good", az: "yaxşı", tr: "iyi", ru: "в норме"),
            spark: volumes.map { $0.zone == .growing ? 1.0 : 0.0 }, kind: .dots, line: line)
    }
}
