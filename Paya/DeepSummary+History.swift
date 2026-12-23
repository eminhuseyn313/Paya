import SwiftUI
import SwiftData

// MARK: - Dərin baxış · tile summaries for the History pane groups
//
// Groups "Milestones", "How you train" (PulseProgressView.historyPane) and
// "More discoveries" (Insights pane). Each summary repeats the rule of the card it
// opens, so the tile's number is the card's number. See DeepTiles.swift.

@MainActor
extension DeepSummary {

    // MARK: Shared helpers

    /// Completed sessions of the active profile, oldest first. Same fetch the cards
    /// with no parameters (and ProgressViewModel.allSessions) use.
    fileprivate static func fetchCompleted(_ context: ModelContext) -> [TrainingSession] {
        let pid = ActiveProfile.id
        let desc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)]
        )
        return (try? context.fetch(desc)) ?? []
    }

    /// The sessions handed in by the screen (viewModel.allSessions), or the same fetch when empty.
    fileprivate static func completed(_ sessions: [TrainingSession], _ context: ModelContext) -> [TrainingSession] {
        let given = sessions.filter(\.isCompleted)
        return given.isEmpty ? fetchCompleted(context) : given
    }

    fileprivate static func liftedKg(_ session: TrainingSession) -> Double {
        session.exercises.reduce(0.0) { t, ex in
            t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
        }
    }

    fileprivate static var prefersLbs: Bool {
        guard let data = UserDefaults.standard.data(forKey: "userProfile"),
              let p = try? JSONDecoder().decode(UserProfile.self, from: data) else { return false }
        return p.prefersLbs
    }

    fileprivate static func sessionsWord(_ n: Int) -> String {
        DeepL10n.t(n == 1 ? "session" : "sessions", az: "məşq", tr: "antrenman", ru: "трен.")
    }

    // MARK: Milestones · WorkoutMilestonesCard (title "Milestones")

    /// value: progress toward the next milestone, as the card's "current/target" label
    /// (or its % when that label is long). Ring = the card's progress bar.
    static func workoutMilestones(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        // Card: sessions.filter(\.isCompleted) from viewModel.allSessions (all completed, not gym-only).
        let done = completed(sessions, context)
        guard !done.isEmpty else { return nil }
        let count = done.count
        let totalVolume = done.reduce(0.0) { $0 + liftedKg($1) }

        let calendar = Calendar.current
        var weekStreak = 0
        var checkWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: Date()) ?? Date()
        for _ in 0..<520 {
            guard let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: checkWeek)),
                  let weekEnd = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart) else { break }
            if done.contains(where: { $0.date >= weekStart && $0.date < weekEnd }) {
                weekStreak += 1
                checkWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: checkWeek) ?? checkWeek
            } else {
                break
            }
        }

        // Same list and order as the card (0 = sessions, 1 = week streak, 2 = volume).
        let defs: [(target: Int, title: String, type: Int)] = [
            (10, "10 Sessions", 0), (25, "25 Sessions", 0), (50, "50 Sessions", 0),
            (100, "Century Club", 0), (250, "250 Sessions", 0),
            (4, "4-Week Streak", 1), (8, "8-Week Streak", 1), (12, "12-Week Streak", 1),
            (50000, "50t Volume Club", 2), (100000, "100t Volume Club", 2),
        ]
        var achieved = 0
        var next: (title: String, current: Double, target: Int)?
        for d in defs {
            let current: Double
            switch d.type {
            case 0: current = Double(count)
            case 1: current = Double(weekStreak)
            default: current = totalVolume
            }
            if current >= Double(d.target) {
                achieved += 1
            } else if next == nil {
                next = (title: d.title, current: current, target: d.target)
            }
        }

        guard let n = next else {
            return DeepTileData(value: "\(achieved)", unit: DeepL10n.t("reached", az: "çatıldı", tr: "ulaşıldı", ru: "есть"),
                                spark: [100], kind: .ring,
                                line: DeepL10n.t("Every milestone reached", az: "Bütün mərhələlər tamam", tr: "Tüm hedeflere ulaşıldı", ru: "Все цели достигнуты"))
        }
        let progress = min(1, n.current / Double(n.target))
        let label = "\(Int(n.current))/\(n.target)"
        let useLabel = label.count <= 7
        return DeepTileData(
            value: useLabel ? label : "\(Int(progress * 100))",
            unit: useLabel ? "" : "%",
            spark: [progress * 100],
            kind: .ring,
            line: DeepL10n.t("Next: ", az: "Növbəti: ", tr: "Sıradaki: ", ru: "Дальше: ") + milestoneName(n.title, target: n.target)
        )
    }

    /// The card's milestone titles (Localizable has them in Azerbaijani only).
    fileprivate static func milestoneName(_ title: String, target: Int) -> String {
        if title == "Century Club" {
            return DeepL10n.t("Century Club", az: "Yüzlər klubu", tr: "Yüzler kulübü", ru: "Клуб 100")
        }
        if title.hasSuffix("Week Streak") {
            return DeepL10n.t("\(target)-week streak", az: "\(target) həftəlik seriya", tr: "\(target) haftalık seri", ru: "Серия \(target) нед.")
        }
        if title.hasSuffix("Volume Club") {
            let amount = VolumeText.text(kg: Double(target), useLbs: prefersLbs)   // "50 000 kg", never "50t"
            return DeepL10n.t("\(amount) lifted", az: "Cəmi \(amount)", tr: "Toplam \(amount)", ru: "Всего \(amount)")
        }
        return DeepL10n.t("\(target) sessions", az: "\(target) məşq", tr: "\(target) antrenman", ru: "\(target) тренировок")
    }

    // MARK: Milestones · TrainingHeatmapCard (title "Training Activity")

    /// value: sessions inside the card's 13-week grid (the grid it draws, titled "Last 13 weeks").
    /// The card's own "Sessions" stat counts every session ever while its "Avg/week" divides by 13;
    /// the tile counts the 13 weeks for both, so its number matches the grid. Bars: sessions per
    /// week column, oldest first.
    static func trainingHeatmap(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let all = fetchCompleted(context)
        guard !all.isEmpty else { return nil }
        let calendar = Calendar.current
        let columns = 13
        let today = calendar.startOfDay(for: Date())
        let todayWeekday = (calendar.component(.weekday, from: today) + 5) % 7   // Mon = 0
        var weeks = Array(repeating: 0.0, count: columns)
        for s in all {
            let day = calendar.startOfDay(for: s.date)
            guard let diff = calendar.dateComponents([.day], from: day, to: today).day, diff >= 0 else { continue }
            // Column of `day` in the card's grid: last column holds this week (Mon…Sun).
            let back = diff - todayWeekday               // days before this week's Monday
            let col = back <= 0 ? columns - 1 : columns - 1 - Int((Double(back) / 7).rounded(.up))
            if col >= 0 && col < columns { weeks[col] += 1 }
        }
        let total = Int(weeks.reduce(0, +))
        guard total > 0 else { return nil }
        let avg = String(format: "%.1f", Double(total) / Double(columns))
        return DeepTileData(
            value: "\(total)",
            unit: sessionsWord(total),
            spark: weeks,
            kind: .bars,
            line: DeepL10n.t("\(avg) sessions a week", az: "Həftədə orta \(avg) məşq", tr: "Haftada ortalama \(avg) antrenman", ru: "В среднем \(avg) трен. в неделю")
        )
    }

    // MARK: Milestones · WeeklyVolumeChart (title "Weekly Training Volume")

    /// value: volume of the newest week that has sessions (the card's "… this week" line),
    /// in kg or lb like the card. Bars: the card's last 12 weekly volumes.
    static func weeklyVolume(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        // Same as ProgressViewModel.buildWeeklyVolumes over viewModel.allSessions.
        let done = completed(sessions, context)
        guard !done.isEmpty else { return nil }
        let calendar = Calendar.current
        var grouped: [Date: (vol: Double, n: Int)] = [:]
        for s in done {
            let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: s.date)) ?? s.date
            let cur: (vol: Double, n: Int) = grouped[weekStart] ?? (vol: 0, n: 0)
            grouped[weekStart] = (vol: cur.vol + liftedKg(s), n: cur.n + 1)
        }
        let weeks = grouped.sorted { $0.key < $1.key }.suffix(12)
        guard let latest = weeks.last else { return nil }
        let lbs = prefersLbs
        let factor = lbs ? WeightUnit.lbPerKg : 1
        let n = latest.value.n
        return DeepTileData(
            value: String(format: "%.0f", latest.value.vol * factor),
            unit: WeightUnit.label(lbs),
            spark: weeks.map { $0.value.vol * factor },
            kind: .bars,
            line: DeepL10n.t("\(n) \(n == 1 ? "session" : "sessions") that week", az: "O həftə \(n) məşq", tr: "O hafta \(n) antrenman", ru: "За неделю: \(n) трен.")
        )
    }

    // MARK: How you train · TrainingTimeAnalysisCard (title "Best training time") · Pro

    /// value: the card's BEST time slot (highest average volume per session).
    /// Bars: average volume per slot, in the card's order. The sheet keeps the Pro lock.
    static func trainingTimeAnalysis(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let all = fetchCompleted(context)
        guard all.count >= 5 else { return nil }
        let calendar = Calendar.current
        var vols: [[Double]] = [[], [], []]   // morning, afternoon, evening
        for s in all {
            let v = liftedKg(s)
            guard v > 0 else { continue }
            let hour = calendar.component(.hour, from: s.date)
            vols[hour < 12 ? 0 : (hour < 17 ? 1 : 2)].append(v)
        }
        let names = ["Morning", "Afternoon", "Evening"]
        var active: [(name: String, avg: Double)] = []
        for i in 0..<3 where !vols[i].isEmpty {
            active.append((name: names[i], avg: vols[i].reduce(0, +) / Double(vols[i].count)))
        }
        guard active.count >= 2, let best = active.max(by: { $0.avg < $1.avg }) else { return nil }
        let others = active.filter { $0.name != best.name }.map(\.avg)
        let otherAvg = others.reduce(0, +) / max(1, Double(active.count - 1))
        var line = DeepL10n.t("About the same at any time", az: "Hər vaxt təxminən eyni", tr: "Her saatte aşağı yukarı aynı", ru: "В любое время примерно одинаково")
        if otherAvg > 0 {
            let adv = (best.avg - otherAvg) / otherAvg * 100
            if adv > 3 {
                let p = String(format: "%.0f", adv)
                line = DeepL10n.t("\(p)% more weight lifted", az: "\(p)% çox ağırlıq qaldırırsan", tr: "\(p)% daha fazla ağırlık", ru: "На \(p)% больше веса")
            }
        }
        let bestName: String
        switch best.name {
        case "Morning": bestName = DeepL10n.t("Morning", az: "Səhər", tr: "Sabah", ru: "Утро")
        case "Afternoon": bestName = DeepL10n.t("Afternoon", az: "Günorta", tr: "Öğleden sonra", ru: "День")
        default: bestName = DeepL10n.t("Evening", az: "Axşam", tr: "Akşam", ru: "Вечер")
        }
        return DeepTileData(
            value: bestName,
            unit: "",
            spark: active.map(\.avg),
            kind: .bars,
            line: line
        )
    }

    // MARK: How you train · ExercisePreferenceCard (title "Your exercise preferences") · Pro

    /// value: the card's "Learned from N sessions" number (last 90 days, day codes with 3+ sessions).
    /// Split: how many exercises you always / usually / sometimes / rarely do.
    static func exercisePreference(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let pid = ActiveProfile.id
        let cutoff = Calendar.current.date(byAdding: .day, value: -90, to: Date()) ?? Date()
        let desc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted && $0.date >= cutoff },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let recent = (try? context.fetch(desc)) ?? []
        guard recent.count >= 5 else { return nil }

        var dayGroups: [String: [[ExerciseLog]]] = [:]
        for s in recent {
            let code = s.sessionType
            guard !code.isEmpty else { continue }
            dayGroups[code, default: []].append(s.exercises)
        }
        var learned = 0
        var always = 0, usually = 0, sometimes = 0, rarely = 0
        for (_, group) in dayGroups {
            let n = group.count
            guard n >= 3 else { continue }
            learned += n
            var counts: [String: Int] = [:]
            for exercises in group {
                let names = Set(exercises.filter { !$0.sets.filter(\.isCompleted).isEmpty }.map(\.exerciseName))
                for name in names { counts[name, default: 0] += 1 }
            }
            for c in counts.values {
                let f = Double(c) / Double(n)
                if f >= 1.0 { always += 1 } else if f >= 0.6 { usually += 1 } else if f >= 0.3 { sometimes += 1 } else { rarely += 1 }
            }
        }
        guard learned > 0 else { return nil }
        return DeepTileData(
            value: "\(learned)",
            unit: sessionsWord(learned),
            spark: [Double(always), Double(usually), Double(sometimes), Double(rarely)].filter { $0 > 0 }.sorted(by: >),
            kind: .split,
            line: DeepL10n.t("\(always) always, \(rarely) rarely", az: "\(always) həmişə, \(rarely) nadir", tr: "\(always) her zaman, \(rarely) nadiren", ru: "\(always) всегда, \(rarely) редко")
        )
    }

    // MARK: How you train · TrainingSplitCard (title "Training Split")

    /// value: the card's "Sessions/week" stat = weekdays trained in the last 4 weeks.
    /// Dots: Sun…Sat like the card (1 = trained). Line: the detected pattern.
    static func trainingSplit(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let calendar = Calendar.current
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: Date()) ?? Date()
        let recent = completed(sessions, context).filter { $0.date >= fourWeeksAgo }
        guard recent.count >= 3 else { return nil }

        var dayMuscles: [Int: [String: Int]] = [:]
        for s in recent {
            let wd = calendar.component(.weekday, from: s.date)
            for log in s.exercises {
                let mg = log.muscleGroup.isEmpty ? "Other" : log.muscleGroup
                dayMuscles[wd, default: [:]][mg, default: 0] += log.sets.filter(\.isCompleted).count
            }
        }
        let trainingDays = (1...7).filter { dayMuscles[$0] != nil }.count
        let uniqueMuscles = Set(dayMuscles.values.flatMap { $0.keys })
        let split: String
        if trainingDays >= 5 {
            split = uniqueMuscles.count > 4 ? "Bro Split" : "PPL"
        } else if trainingDays >= 3 {
            let upper = uniqueMuscles.contains { $0.lowercased().contains("chest") || $0.lowercased().contains("back") }
            let lower = uniqueMuscles.contains { $0.lowercased().contains("quad") || $0.lowercased().contains("glute") }
            split = (upper && lower) ? "Upper/Lower" : "Full Body"
        } else {
            split = "Full Body"
        }
        // Card: trainingDays / max(1, 7 / 7), shown with one decimal.
        let perWeek = Double(trainingDays) / max(1, Double(7) / 7)
        return DeepTileData(
            value: String(format: "%.1f", perWeek),
            unit: Tr.t("per week"),
            spark: (1...7).map { wd -> Double in dayMuscles[wd] != nil ? 1.0 : 0.0 },
            kind: .dots,
            line: splitName(split)
        )
    }

    /// The card's split names in plain words ("Bro Split" / "PPL" mean nothing to most people).
    fileprivate static func splitName(_ split: String) -> String {
        switch split {
        case "Bro Split": return DeepL10n.t("One muscle group a day", az: "Hər gün bir əzələ qrupu", tr: "Her gün bir kas grubu", ru: "Одна группа мышц в день")
        case "PPL": return DeepL10n.t("Push / pull / legs", az: "İtələmə / çəkmə / ayaq", tr: "İtme / çekme / bacak", ru: "Жим / тяга / ноги")
        case "Upper/Lower": return DeepL10n.t("Upper / lower body", az: "Üst / alt bədən", tr: "Üst / alt vücut", ru: "Верх / низ тела")
        default: return DeepL10n.t("Full body", az: "Bütün bədən", tr: "Tüm vücut", ru: "Всё тело")
        }
    }

    // MARK: How you train · TrainingFrequencyCard (title "When You Train")

    /// value: the card's favourite weekday. Bars: sessions per weekday, Mon…Sun.
    /// Line: the card's "Peak: <hours>".
    static func trainingFrequency(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let all = fetchCompleted(context)
        guard all.count >= 3 else { return nil }   // card shows "complete a few more" below 3
        let calendar = Calendar.current
        var dayCounts = Array(repeating: 0, count: 7)
        var hr = Array(repeating: 0, count: 24)
        for s in all {
            var dow = calendar.component(.weekday, from: s.date) - 2
            if dow < 0 { dow = 6 }
            dayCounts[dow] += 1
            hr[calendar.component(.hour, from: s.date)] += 1
        }
        let dayNames = [
            DeepL10n.t("Monday", az: "Bazar ertəsi", tr: "Pazartesi", ru: "Понедельник"),
            DeepL10n.t("Tuesday", az: "Çərşənbə axşamı", tr: "Salı", ru: "Вторник"),
            DeepL10n.t("Wednesday", az: "Çərşənbə", tr: "Çarşamba", ru: "Среда"),
            DeepL10n.t("Thursday", az: "Cümə axşamı", tr: "Perşembe", ru: "Четверг"),
            DeepL10n.t("Friday", az: "Cümə", tr: "Cuma", ru: "Пятница"),
            DeepL10n.t("Saturday", az: "Şənbə", tr: "Cumartesi", ru: "Суббота"),
            DeepL10n.t("Sunday", az: "Bazar", tr: "Pazar", ru: "Воскресенье"),
        ]
        let blocks: [(label: String, count: Int)] = [
            ("5-8", hr[5...7].reduce(0, +)), ("8-10", hr[8...9].reduce(0, +)),
            ("10-12", hr[10...11].reduce(0, +)), ("12-14", hr[12...13].reduce(0, +)),
            ("14-16", hr[14...15].reduce(0, +)), ("16-18", hr[16...17].reduce(0, +)),
            ("18-20", hr[18...19].reduce(0, +)), ("20-23", hr[20...22].reduce(0, +)),
        ]
        guard let maxIdx = dayCounts.enumerated().max(by: { $0.element < $1.element })?.offset else { return nil }
        let peak = blocks.max(by: { $0.count < $1.count })?.label ?? ""
        return DeepTileData(
            value: dayNames[maxIdx],
            unit: "",
            spark: dayCounts.map { Double($0) },
            kind: .bars,
            line: peak.isEmpty ? "" : DeepL10n.t("Busiest hours: ", az: "Ən çox saatlar: ", tr: "En yoğun saatler: ", ru: "Чаще всего: ") + peak
        )
    }

    // MARK: More discoveries · GymExtrasCard (title "Gym extras")

    /// value: confirmed findings (the card shows the top one); with none, "collecting/total"
    /// like the card's "X of Y insights are still collecting data". Dots: one per insight.
    static func gymExtras(_ sessions: [TrainingSession], _ context: ModelContext) async -> DeepTileData? {
        let store = GymExtrasStore.shared
        if store.snapshot == nil {
            var profile = UserProfile()
            if let data = UserDefaults.standard.data(forKey: "userProfile"),
               let p = try? JSONDecoder().decode(UserProfile.self, from: data) {
                profile = p
            }
            await store.refresh(context: context, profile: profile, force: false)   // 30-min cache, like the card's store
        }
        guard let snap = store.snapshot, !snap.insights.isEmpty else { return nil }
        let dots = snap.insights.map { $0.isFinding ? 1.0 : 0.0 }
        if let top = store.topFinding {
            let n = store.findingCount
            return DeepTileData(
                value: "\(n)",
                unit: DeepL10n.t(n == 1 ? "finding" : "findings", az: "tapıntı", tr: "bulgu", ru: n == 1 ? "находка" : "находки"),
                spark: dots,
                kind: .dots,
                line: top.kind.title
            )
        }
        return DeepTileData(
            value: "\(store.collectingCount)/\(snap.insights.count)",
            unit: "",
            spark: dots,
            kind: .dots,
            line: DeepL10n.t("Still collecting data", az: "Hələ data toplanır", tr: "Hâlâ veri toplanıyor", ru: "Ещё собираем данные")
        )
    }
}
