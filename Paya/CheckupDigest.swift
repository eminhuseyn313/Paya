import SwiftUI
import SwiftData

#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Check-up digest (background, cached, never auto-opened)
//
// Owner, 23 Dec: the Check-up sheet opened by itself on every launch, showed
// "on track · 0 / 0 / 0" with 59 workouts and a spinner that never seemed to end.
// "We shouldn't push customers to click in ... offer a button to show the already
// generated one, in the right language, with a professional prompt for Apple's model."
//
// Now:
//  - `CheckupAnalysis` is the one place the Check-up numbers are computed (the sheet and
//    the background job read the same thing).
//  - `CheckupDigest` builds the coach text in the background (launch, return to the app,
//    after a workout is saved), at most once a day or when a new workout exists, and
//    caches it per profile with its date and language.
//  - `CheckupReadyPill` is a small, dismissible Home entry point, at most once a day and
//    only when the result is new. The sheet opens with the text already there.

// MARK: - Numbers

@MainActor
struct CheckupAnalysis {
    var recommendations: [SmartRecommendation] = []
    /// Every muscle below its growing range (the "Gaps" tile).
    var gaps: [ProgramGapEngine.Gap] = []
    var dayCounts: [String: Int] = [:]
    /// Completed sessions of this profile, all time (kept for the AI card's signature).
    var sessions: [TrainingSession] = []
    /// Last 28 days, only workouts with logged sets, newest first.
    var recent: [TrainingSession] = []
    var plannedDaysPerWeek = 0

    static let minimumWorkouts = 3

    var enoughData: Bool { recent.count >= Self.minimumWorkouts }
    var latestSessionDate: Date? { recent.first?.date }

    var readyRecs: [SmartRecommendation] { recommendations.filter { $0.type == .weightIncrease } }
    var plateauRecs: [SmartRecommendation] { recommendations.filter { $0.type == .exerciseSwap || $0.type == .repRangeShift } }

    /// Gaps that fit the time budget (day under the exercise ceiling), at most 2 at once.
    func addableGaps(excluding added: Set<String> = []) -> [ProgramGapEngine.Gap] {
        Array(gaps
            .filter { !added.contains($0.id + $0.targetDayCode) }
            .filter { (dayCounts[$0.targetDayCode] ?? 0) < ProgramAIReview.maxExercisesPerDay }
            .sorted { $0.currentSets < $1.currentSets }
            .prefix(2))
    }

    static func compute(context: ModelContext, appState: AppState) -> CheckupAnalysis {
        var a = CheckupAnalysis()
        let pid = ActiveProfile.id
        a.sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true }))) ?? []
        a.recent = recentLogged(context: context)
        a.recommendations = SmartProgramEngine.generateRecommendations(
            context: context,
            exercises: CustomSessionStore.allExercisesAcrossDays(context: context),
            appState: appState,
            limit: nil)
        if let profile = ProfileStore.current(context: context) {
            a.gaps = ProgramGapEngine.analyze(context: context, profile: profile, weeks: 4)
        }
        let days = TrainingDayStore.allSnapshots(context: context)
        a.plannedDaysPerWeek = days.count
        for day in days {
            a.dayCounts[day.code] = CustomSessionStore.fetch(code: day.code, context: context)?.exercises.count ?? 0
        }
        return a
    }

    // MARK: Trends for the Check-up charts (G2 A, 23 Dec)

    /// Rolling week (0 = oldest … 3 = last 7 days) a date falls in, or nil when older than 28 days.
    private static func weekSlot(_ date: Date, now: Date) -> Int? {
        let cal = Calendar.current
        let ago = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        let w = ago / 7
        guard ago >= 0, w < 4 else { return nil }
        return 3 - w
    }

    /// Training days in each of the last 4 rolling weeks, oldest first (last = the last 7 days).
    /// Same workouts as `recent` (logged sets), so it agrees with the "per week" number.
    func weeklyDays(now: Date = .now) -> [Int] {
        let cal = Calendar.current
        var days: [Set<Date>] = Array(repeating: [], count: 4)
        for s in recent {
            guard let w = Self.weekSlot(s.date, now: now) else { continue }
            days[w].insert(cal.startOfDay(for: s.date))
        }
        return days.map(\.count)
    }

    /// Top working weight (kg) of one lift in each of the last 4 rolling weeks, oldest first.
    /// nil = the lift was not done that week.
    func weeklyTopKg(_ exerciseName: String, now: Date = .now) -> [Double?] {
        let key = TrainViewModel.normalizeExerciseName(exerciseName)
        var out: [Double?] = Array(repeating: nil, count: 4)
        for s in recent {
            guard let w = Self.weekSlot(s.date, now: now) else { continue }
            for log in s.exercises where TrainViewModel.normalizeExerciseName(log.exerciseName) == key {
                let kg = log.sets.filter { $0.isCompleted && !$0.isWarmUp }.map(\.weightKg).max() ?? 0
                guard kg > 0 else { continue }
                out[w] = Swift.max(out[w] ?? 0, kg)
            }
        }
        return out
    }

    /// Last 28 days, completed, this profile, with at least one done set. Newest first.
    static func recentLogged(context: ModelContext, now: Date = .now) -> [TrainingSession] {
        let pid = ActiveProfile.id
        let cutoff = Calendar.current.date(byAdding: .day, value: -28, to: now) ?? now
        let d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true && $0.date >= cutoff },
            sortBy: [SortDescriptor(\.date, order: .reverse)])
        return ((try? context.fetch(d)) ?? []).filter { s in s.exercises.contains { log in log.sets.contains { $0.isCompleted } } }
    }
}

// MARK: - Facts given to the coach

struct CheckupFacts {
    struct Lift {
        var name: String
        var sessions: Int
        var bestWeightKg: Double
        var bestReps: Int
        var firstTopKg: Double
        var lastTopKg: Double
        var firstReps: Int
        var lastReps: Int
    }
    struct GapFact {
        var muscle: String
        var setsPerWeek: Int
        var target: Int
        var exercise: String
        var day: String
        var dayFull: Bool
    }

    var language = "en"
    var useLbs = false
    var goal = ""
    var workouts = 0
    var perWeek = 0.0
    var plannedPerWeek = 0
    var avgMinutes = 0
    var avgEffort = 0.0
    var lifts: [Lift] = []
    var ready: [(name: String, next: String)] = []
    var stuck: [(name: String, kg: Double)] = []
    var gaps: [GapFact] = []
    var enough = false

    func w(_ kg: Double) -> String {
        let v = useLbs ? kg * WeightUnit.lbPerKg : kg
        let s = v.rounded() == v ? String(format: "%.0f", v) : String(format: "%.1f", v)
        return "\(s) \(WeightUnit.label(useLbs))"
    }
    private func wEn(_ kg: Double) -> String {
        let v = useLbs ? kg * WeightUnit.lbPerKg : kg
        let s = v.rounded() == v ? String(format: "%.0f", v) : String(format: "%.1f", v)
        return "\(s) \(useLbs ? "lb" : "kg")"
    }
    private func signed(_ kg: Double) -> String { (kg >= 0 ? "+" : "−") + wEn(abs(kg)) }

    @MainActor
    static func build(_ a: CheckupAnalysis, appState: AppState, language: String) -> CheckupFacts {
        var f = CheckupFacts()
        f.language = language
        f.useLbs = appState.profile.prefersLbs
        f.goal = appState.profile.goal.rawValue
        f.enough = a.enoughData
        f.workouts = a.recent.count
        f.plannedPerWeek = a.plannedDaysPerWeek
        let cal = Calendar.current
        let days = Set(a.recent.map { cal.startOfDay(for: $0.date) }).count
        if let first = a.recent.last?.date {
            let span = max(1, cal.dateComponents([.day], from: first, to: .now).day ?? 1)
            let weeks = min(4.0, max(1.0, (Double(span) / 7).rounded(.up)))
            f.perWeek = (Double(days) / weeks * 10).rounded() / 10
        }
        let mins = a.recent.map(\.durationMinutes).filter { $0 > 0 }
        if !mins.isEmpty { f.avgMinutes = mins.reduce(0, +) / mins.count }

        var rpeSum = 0, rpeN = 0
        var byKey: [String: [ExerciseLog]] = [:]
        var order: [String] = []
        for s in a.recent.reversed() {                       // oldest first
            for log in s.exercises {
                let working = log.sets.filter { $0.isCompleted && !$0.isWarmUp }
                guard !working.isEmpty else { continue }
                for set in working where set.rpe > 0 { rpeSum += set.rpe; rpeN += 1 }
                let key = TrainViewModel.normalizeExerciseName(log.exerciseName)
                if byKey[key] == nil { order.append(key) }
                byKey[key, default: []].append(log)
            }
        }
        if rpeN > 0 { f.avgEffort = (Double(rpeSum) / Double(rpeN) * 10).rounded() / 10 }

        func top(_ log: ExerciseLog) -> (kg: Double, reps: Int) {
            let working = log.sets.filter { $0.isCompleted && !$0.isWarmUp }
            let kg = working.map(\.weightKg).max() ?? 0
            let reps = working.filter { $0.weightKg == kg }.map(\.reps).max() ?? 0
            return (kg, reps)
        }
        for key in order {
            guard let logs = byKey[key], let firstLog = logs.first, let lastLog = logs.last else { continue }
            let allSets = logs.flatMap { $0.sets.filter { $0.isCompleted && !$0.isWarmUp } }
            let best = allSets.max { ($0.e1RMKg, $0.weightKg, Double($0.reps)) < ($1.e1RMKg, $1.weightKg, Double($1.reps)) }
            let t0 = top(firstLog), t1 = top(lastLog)
            f.lifts.append(Lift(name: lastLog.exerciseName, sessions: logs.count,
                                bestWeightKg: best?.weightKg ?? 0, bestReps: best?.reps ?? 0,
                                firstTopKg: t0.kg, lastTopKg: t1.kg, firstReps: t0.reps, lastReps: t1.reps))
        }
        f.lifts.sort { $0.sessions > $1.sessions }

        f.ready = a.readyRecs.compactMap { r -> (name: String, next: String)? in
            guard let n = r.exerciseName else { return nil }
            return (name: n, next: r.newValueText ?? "")
        }
        f.stuck = a.plateauRecs.compactMap { r -> (name: String, kg: Double)? in
            guard let n = r.exerciseName else { return nil }
            let key = TrainViewModel.normalizeExerciseName(n)
            var kg = 0.0
            if let last = byKey[key]?.last { kg = top(last).kg }
            return (name: n, kg: kg)
        }
        f.gaps = a.gaps.sorted { $0.currentSets < $1.currentSets }.map {
            GapFact(muscle: $0.muscleGroup, setsPerWeek: $0.currentSets, target: $0.targetSets,
                    exercise: $0.recommendedExercise.name, day: $0.targetDayName,
                    dayFull: (a.dayCounts[$0.targetDayCode] ?? 0) >= ProgramAIReview.maxExercisesPerDay)
        }
        return f
    }

    /// Structured English facts for the model (English keeps the numbers unambiguous; the
    /// model is told which language to answer in).
    var promptText: String {
        var out: [String] = []
        out.append("Goal: \(goal)")
        out.append("Window: last 28 days")
        out.append("Workouts logged: \(workouts) (\(String(format: "%.1f", perWeek)) training days per week; planned \(plannedPerWeek) per week)")
        if avgMinutes > 0 { out.append("Average workout length: \(avgMinutes) min") }
        if avgEffort > 0 { out.append("Average effort of working sets: \(String(format: "%.1f", avgEffort)) out of 10") }
        out.append("Max exercises per workout day: \(ProgramAIReview.maxExercisesPerDay)")
        if !lifts.isEmpty {
            out.append("Exercises (sessions in 4 weeks | best set | top-weight change first→last | reps at top weight first→last):")
            for l in lifts.prefix(12) {
                out.append("- \(l.name) | \(l.sessions) | \(wEn(l.bestWeightKg)) × \(l.bestReps) | \(wEn(l.firstTopKg)) → \(wEn(l.lastTopKg)) (\(signed(l.lastTopKg - l.firstTopKg))) | \(l.firstReps) → \(l.lastReps)")
            }
        }
        out.append(ready.isEmpty ? "Ready for more weight: none"
                   : "Ready for more weight (hit top reps on every set): " + ready.map { "\($0.name) → \($0.next)" }.joined(separator: "; "))
        out.append(stuck.isEmpty ? "Stuck lifts: none"
                   : "Stuck lifts (same top weight 4 workouts in a row): " + stuck.map { "\($0.name) at \(wEn($0.kg))" }.joined(separator: "; "))
        if gaps.isEmpty {
            out.append("Muscles below their growing range: none")
        } else {
            out.append("Muscles below their growing range (sets per week now → target | suggested exercise | day):")
            for g in gaps.prefix(5) {
                out.append("- \(g.muscle): \(g.setsPerWeek) → \(g.target) | \(g.exercise) | \(g.day)\(g.dayFull ? " (day is full: swap, do not add)" : "")")
            }
        }
        return out.joined(separator: "\n")
    }

    // MARK: Rule-based text (used when Apple's model is off, not ready, or does not write
    // this language, e.g. Azerbaijani). Same facts, same rules: 3-5 actions with numbers.

    @MainActor
    var ruleText: String {
        guard enough else {
            return DeepL10n.t("Log at least 3 workouts with sets to get your 4-week notes.",
                              az: "4 həftəlik qeydlər üçün setləri olan ən azı 3 məşq yaz.",
                              tr: "4 haftalık notlar için setli en az 3 antrenman kaydet.",
                              ru: "Запиши хотя бы 3 тренировки с подходами, чтобы получить разбор за 4 недели.")
        }
        var actions: [String] = []
        for r in ready.prefix(2) {
            let next = r.next.isEmpty ? "" : " (\(r.next))"
            actions.append(DeepL10n.t("\(r.name): add weight next time\(next).",
                                      az: "\(r.name): növbəti dəfə çəkini artır\(next).",
                                      tr: "\(r.name): bir dahaki sefere ağırlığı artır\(next).",
                                      ru: "\(r.name): в следующий раз добавь вес\(next)."))
        }
        for s in stuck.prefix(2) {
            let kg = s.kg > 0 ? w(s.kg) : ""
            actions.append(DeepL10n.t("\(s.name): same weight \(kg) for 4 workouts. For 2 weeks do 3 sets of 6–8 reps.",
                                      az: "\(s.name): 4 məşqdir eyni çəki \(kg). 2 həftə 3 set × 6–8 təkrar et.",
                                      tr: "\(s.name): 4 antrenmandır aynı ağırlık \(kg). 2 hafta 3 set × 6–8 tekrar yap.",
                                      ru: "\(s.name): 4 тренировки один вес \(kg). 2 недели делай 3 подхода по 6–8 повторов."))
        }
        for g in gaps.prefix(2) {
            let m = DeepL10n.muscle(g.muscle)
            if g.dayFull {
                actions.append(DeepL10n.t("\(m): \(g.setsPerWeek) sets a week, aim \(g.target). \(g.day) is full: swap one exercise for \(g.exercise).",
                                          az: "\(m): həftədə \(g.setsPerWeek) set, hədəf \(g.target). \(g.day) doludur: bir hərəkəti \(g.exercise) ilə əvəz et.",
                                          tr: "\(m): haftada \(g.setsPerWeek) set, hedef \(g.target). \(g.day) dolu: bir hareketi \(g.exercise) ile değiştir.",
                                          ru: "\(m): \(g.setsPerWeek) подх. в неделю, цель \(g.target). \(g.day) заполнен: замени одно упражнение на \(g.exercise)."))
            } else {
                actions.append(DeepL10n.t("\(m): \(g.setsPerWeek) sets a week, aim \(g.target). Add \(g.exercise), 3 sets, on \(g.day).",
                                          az: "\(m): həftədə \(g.setsPerWeek) set, hədəf \(g.target). \(g.day) gününə \(g.exercise) əlavə et, 3 set.",
                                          tr: "\(m): haftada \(g.setsPerWeek) set, hedef \(g.target). \(g.day) gününe \(g.exercise) ekle, 3 set.",
                                          ru: "\(m): \(g.setsPerWeek) подх. в неделю, цель \(g.target). Добавь \(g.exercise), 3 подхода, в \(g.day)."))
            }
        }
        if avgEffort >= 8.5 {
            let e = String(format: "%.1f", avgEffort)
            actions.append(DeepL10n.t("Sets felt hard (\(e)/10). Next week do 1 set less per exercise.",
                                      az: "Setlər ağır gəldi (\(e)/10). Gələn həftə hər hərəkətdə 1 set az et.",
                                      tr: "Setler zor geldi (\(e)/10). Gelecek hafta her harekette 1 set az yap.",
                                      ru: "Подходы шли тяжело (\(e)/10). На следующей неделе делай на 1 подход меньше."))
        }
        let fw = String(format: "%.1f", perWeek)
        if plannedPerWeek > 0, perWeek < Double(plannedPerWeek) - 0.5 {
            actions.append(DeepL10n.t("You trained \(fw) days a week, the plan is \(plannedPerWeek). Aim for \(plannedPerWeek) next week.",
                                      az: "Həftədə \(fw) gün məşq etdin, plan \(plannedPerWeek) gündür. Gələn həftə \(plannedPerWeek) gün hədəflə.",
                                      tr: "Haftada \(fw) gün antrenman yaptın, plan \(plannedPerWeek) gün. Gelecek hafta \(plannedPerWeek) gün hedefle.",
                                      ru: "Тренировок в неделю: \(fw), по плану \(plannedPerWeek). На следующей неделе цель — \(plannedPerWeek)."))
        } else if actions.count < 5 {
            actions.append(DeepL10n.t("You trained \(fw) days a week. Keep this rhythm.",
                                      az: "Həftədə \(fw) gün məşq etdin. Bu ritmi saxla.",
                                      tr: "Haftada \(fw) gün antrenman yaptın. Bu ritmi koru.",
                                      ru: "Тренировок в неделю: \(fw). Держи этот ритм."))
        }
        if actions.count < 3, let best = lifts.filter({ $0.lastTopKg > $0.firstTopKg }).max(by: { ($0.lastTopKg - $0.firstTopKg) < ($1.lastTopKg - $1.firstTopKg) }) {
            let d = "+" + w(best.lastTopKg - best.firstTopKg)
            actions.append(DeepL10n.t("\(best.name): \(d) in 4 weeks. Keep this pace.",
                                      az: "\(best.name): 4 həftədə \(d). Bu tempi saxla.",
                                      tr: "\(best.name): 4 haftada \(d). Bu tempoyu koru.",
                                      ru: "\(best.name): \(d) за 4 недели. Держи этот темп."))
        }
        if actions.count < 3 {
            actions.append(DeepL10n.t("Add 1 rep per set before you add weight.",
                                      az: "Çəki artırmadan əvvəl hər setə 1 təkrar əlavə et.",
                                      tr: "Ağırlık artırmadan önce her sete 1 tekrar ekle.",
                                      ru: "Прежде чем добавлять вес, добавь 1 повтор в каждом подходе."))
        }
        let opening = DeepL10n.t("\(workouts) workouts in 4 weeks.",
                                 az: "4 həftədə \(workouts) məşq.",
                                 tr: "4 haftada \(workouts) antrenman.",
                                 ru: "Тренировок за 4 недели: \(workouts).")
        return ([opening] + actions.prefix(5).map { "• " + $0 }).joined(separator: "\n")
    }
}

// MARK: - Coach prompt (Apple's on-device model)

enum CheckupPrompt {
    static let languageName: [String: String] = ["en": "English", "az": "Azerbaijani", "tr": "Turkish", "ru": "Russian"]

    static func instructions(language: String) -> String {
        let lang = languageName[language] ?? "English"
        return """
        You are an experienced strength coach. You review one person's last 4 weeks of gym training \
        and tell them exactly what to do next.
        You get only the facts the app measured. Use ONLY these facts. Never invent exercises, weights, \
        reps, dates or numbers that are not in the facts. If a fact is missing, do not mention it.
        Rules for your answer:
        - Write in \(lang) only.
        - First line: one short sentence on how the 4 weeks went, using one real number.
        - Then 3 to 5 actions, each on its own line starting with "• ".
        - Every action names the exercise or muscle and has a number: kg, reps, sets or days.
        - Short, plain sentences, at most 15 words each. Friendly and direct.
        - No jargon: never write RPE, 1RM, e1RM, volume, hypertrophy, deload, MEV, MAV, periodization.
        - Never make workouts longer. When a day is full, suggest swapping, not adding.
        - Lifts that are ready: give the next weight. Stuck lifts: give a concrete change (reps, sets or a swap).
        - No medical advice, no injuries, no food. No headings, no markdown except the "• ".
        - At most 110 words in total.
        """
    }

    static func prompt(facts: String) -> String {
        "Facts from the app (last 4 weeks):\n\(facts)\n\nWrite the review now."
    }
}

// MARK: - Cache + background job

@MainActor @Observable
final class CheckupDigest {
    static let shared = CheckupDigest()

    struct Entry: Codable, Equatable {
        var profile: String
        var day: Double              // start of the day it was made (timeIntervalSince1970)
        var language: String
        var latestSession: Double    // newest logged workout in the window, 0 = none
        var workouts: Int
        var enough: Bool
        var ready: Int
        var stuck: Int
        var gaps: Int
        var text: String
        var fromModel: Bool
    }

    private(set) var entry: Entry?
    private(set) var generating = false
    private var pillTick = 0

    private init() {}

    /// The app language as used by DeepL10n (en / az / tr / ru).
    static var language: String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = String((set == "system" ? (Locale.preferredLanguages.first ?? "en") : set).prefix(2))
        return ["en", "az", "tr", "ru"].contains(code) ? code : "en"
    }

    private static var profileKey: String { ActiveProfile.id?.uuidString ?? "none" }
    private static func storeKey(_ p: String) -> String { "paya_checkup_digest_v1_\(p)" }
    private static func today() -> Double { Calendar.current.startOfDay(for: .now).timeIntervalSince1970 }

    private func load() -> Entry? {
        let p = Self.profileKey
        if let e = entry, e.profile == p { return e }
        guard let d = UserDefaults.standard.data(forKey: Self.storeKey(p)),
              let e = try? JSONDecoder().decode(Entry.self, from: d) else { return nil }
        entry = e
        return e
    }

    private func save(_ e: Entry) {
        entry = e
        if let d = try? JSONEncoder().encode(e) { UserDefaults.standard.set(d, forKey: Self.storeKey(e.profile)) }
    }

    /// The cached result if it still describes this profile, this language and the newest
    /// workout. The sheet shows it instantly, without a spinner.
    func current(context: ModelContext) -> Entry? {
        guard let e = load(), e.profile == Self.profileKey, e.language == Self.language else { return nil }
        let latest = CheckupAnalysis.recentLogged(context: context).first?.date.timeIntervalSince1970 ?? 0
        return e.latestSession == latest ? e : nil
    }

    /// Cheap when nothing changed. Makes a new result when there is none, the language or
    /// profile changed, a new workout was logged, or the last one is from an earlier day.
    func refreshIfNeeded(context: ModelContext, appState: AppState, force: Bool = false) async {
        guard !generating else { return }
        let p = Self.profileKey, lang = Self.language
        let latest = CheckupAnalysis.recentLogged(context: context).first?.date.timeIntervalSince1970 ?? 0
        if !force, let e = load(), e.profile == p, e.language == lang, e.latestSession == latest, e.day == Self.today() { return }

        generating = true
        defer { generating = false }
        let analysis = CheckupAnalysis.compute(context: context, appState: appState)
        let facts = CheckupFacts.build(analysis, appState: appState, language: lang)

        var text: String?
        if facts.enough, OnDeviceCoach.isAvailable, OnDeviceCoach.supports(language: lang) {
            let instructions = CheckupPrompt.instructions(language: lang)
            let prompt = CheckupPrompt.prompt(facts: facts.promptText)
            text = await Self.withTimeout(seconds: 45) { await Self.askModel(instructions: instructions, prompt: prompt) }
            if let t = text, !Self.looksRight(t, language: lang) { text = nil }
        }
        let fromModel = text != nil
        let final = text ?? facts.ruleText

        save(Entry(profile: p, day: Self.today(), language: lang, latestSession: latest,
                   workouts: analysis.recent.count, enough: analysis.enoughData,
                   ready: analysis.readyRecs.count, stuck: analysis.plateauRecs.count, gaps: analysis.gaps.count,
                   text: final, fromModel: fromModel))
    }

    // MARK: Home pill (at most once a day, only for a result the person has not seen)

    private static func pillDayKey(_ p: String) -> String { "paya_checkup_pill_day_\(p)" }
    private static func pillSeenKey(_ p: String) -> String { "paya_checkup_pill_latest_\(p)" }

    var pillVisible: Bool {
        _ = pillTick
        guard let e = entry, e.profile == Self.profileKey, e.language == Self.language, e.enough, e.latestSession > 0 else { return false }
        let d = UserDefaults.standard
        if d.double(forKey: Self.pillDayKey(e.profile)) >= Self.today() { return false }   // already offered today
        return e.latestSession > d.double(forKey: Self.pillSeenKey(e.profile))            // something new since last look
    }

    /// Tap, ✕ or opening the sheet any other way: not offered again today, nor for this result.
    func markPillSeen() {
        let p = Self.profileKey
        UserDefaults.standard.set(Self.today(), forKey: Self.pillDayKey(p))
        if let e = load(), e.profile == p { UserDefaults.standard.set(e.latestSession, forKey: Self.pillSeenKey(p)) }
        pillTick += 1
    }

    /// Loads the stored result so the pill can show right after launch.
    func warmUp() { _ = load(); pillTick += 1 }

    // MARK: Model call

    private static func looksRight(_ text: String, language: String) -> Bool {
        guard text.count >= 40 else { return false }
        switch language {
        case "ru": return text.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }
        default: return OnDeviceCoach.looksRight(text, language: language)
        }
    }

    private static func askModel(instructions: String, prompt: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), OnDeviceCoach.isAvailable {
            do {
                let session = LanguageModelSession(instructions: instructions)
                let r = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.3))
                let t = r.content.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : t
            } catch {
                AIService.shared.lastError = error.localizedDescription
                return nil
            }
        }
        #endif
        return nil
    }

    /// Returns nil after `seconds` even if the work never ends (does not wait for it to stop).
    private static func withTimeout(seconds: Double, _ work: @escaping () async -> String?) async -> String? {
        let gate = OnceGate()
        return await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            let worker = Task { @MainActor in
                let r = await work()
                if gate.claim() { cont.resume(returning: r) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                if gate.claim() { worker.cancel(); cont.resume(returning: nil) }
            }
        }
    }

    @MainActor private final class OnceGate {
        private var done = false
        func claim() -> Bool { if done { return false }; done = true; return true }
    }
}

// MARK: - Home entry point

/// "Yoxlama hazırdır" pill. Opens the ready result; ✕ hides it for today.
struct CheckupReadyPill: View {
    var onOpen: () -> Void
    @State private var digest = CheckupDigest.shared

    var body: some View {
        if digest.pillVisible {
            HStack(spacing: 4) {
                Button {
                    digest.markPillSeen()
                    onOpen()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles").font(.system(size: 15, weight: .semibold)).foregroundColor(Pulse.ai)
                        Text(verbatim: DeepL10n.t("Check-up ready", az: "Yoxlama hazırdır", tr: "Kontrol hazır", ru: "Разбор готов"))
                            .font(.system(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                    }
                    .padding(.leading, 14).padding(.trailing, 6)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                Button { withAnimation { digest.markPillSeen() } } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(DeepL10n.t("Hide for today", az: "Bu gün gizlət", tr: "Bugün gizle", ru: "Скрыть на сегодня"))
            }
            .background(Pulse.ai.opacity(0.14), in: Capsule())
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }
}
