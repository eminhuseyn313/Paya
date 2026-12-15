import Foundation
#if canImport(SwiftData) && canImport(SwiftUI)
import SwiftData
import SwiftUI
#endif

// MARK: - Daily coach: the private summary
//
// What leaves the phone for the Daily health consultant. Only ROUNDED numbers:
// yesterday, the last 7 days, and the 7 days before that. No name, no dates, no raw
// logs, no food or exercise names, no condition name. Booleans and fixed words only.
//
// Part 1 (pure Foundation, tested on Linux): `DailyCoachRaw` -> `DailyCoachSummary`.
// Part 2 (SwiftData): `DailyCoachGather` reads the phone and fills `DailyCoachRaw`.
//
// Rounding rules (one place, so the sheet "What Paya shares" and the server agree):
//   sleep hours -> nearest 0.5     steps -> nearest 500      water -> nearest 100 ml
//   protein g   -> nearest 5       calories -> nearest 50    training minutes -> nearest 5
//   energy / soreness / heart-rate recovery -> 1 decimal / whole bpm
//   weight: never the weight itself, only the change (last 7 vs prior 7), 0.1 kg
//   An average needs at least 2 logged days, otherwise it is left out.

// MARK: Raw input (one value per day, nil = not logged)

struct DailyCoachDay {
    var sleepHours: Double? = nil
    var steps: Int? = nil
    var waterMl: Int? = nil
    var proteinG: Double? = nil
    var calories: Double? = nil
    var trainingMinutes: Int = 0
    var sessions: Int = 0
    var energy: Double? = nil          // 1...3
    var soreness: Double? = nil        // 1...5
    var heartRateRecovery: Double? = nil
    var weightKg: Double? = nil
    var foodLogged: Bool = false
    var flare: Bool = false
}

struct DailyCoachRaw {
    var language: String = "en"
    var goal: String = "stayFit"
    var yesterday = DailyCoachDay()
    var last7: [DailyCoachDay] = []
    var prior7: [DailyCoachDay] = []
    var proteinTargetG: Double? = nil
    var calorieTarget: Double? = nil
    var waterTargetMl: Double? = nil
    var sleepTargetHours: Double? = nil
    /// "high" / "moderate" / "low" (from the recovery band). nil = unknown.
    var recoveryBand: String? = nil
    var deloadActive = false
    var stress1to5: Int? = nil
    /// The person allowed sharing that they live with a long-term condition (no name, ever).
    var shareCondition = false
    var hasCondition = false
    var flareDay = false
    var injuryFlagCount = 0
    var supplementCount = 0
    /// Only filled when the person turned cycle sharing on.
    var cyclePhase: String? = nil
}

// MARK: Rounding

enum DailyCoachRound {
    static func nearest(_ v: Double, _ step: Double) -> Double { (v / step).rounded() * step }
    static func tenth(_ v: Double) -> Double { (v * 10).rounded() / 10 }
    static func mean(_ xs: [Double]) -> Double? { xs.count >= 2 ? xs.reduce(0, +) / Double(xs.count) : nil }
}

// MARK: Summary

struct DailyCoachSummary: Equatable {
    var language = "en"
    var goal = "stayFit"
    var yesterday: [String: Double] = [:]
    var last7: [String: Double] = [:]
    var prior7: [String: Double] = [:]
    var targets: [String: Double] = [:]
    var recoveryBand: String? = nil
    var deloadActive = false
    var stress: Int? = nil
    var longTermCondition = false
    var flareDay = false
    var injuryFlagCount = 0
    var supplementCount = 0
    var cyclePhase: String? = nil

    /// True when there is nothing worth talking about yet (the card then asks for a first log).
    var isEmpty: Bool { yesterday.isEmpty && last7.isEmpty }

    // MARK: Build

    static func build(from raw: DailyCoachRaw) -> DailyCoachSummary {
        var s = DailyCoachSummary()
        s.language = ["en", "az", "tr"].contains(raw.language) ? raw.language : "en"
        s.goal = raw.goal
        s.yesterday = dayBlock(raw.yesterday)
        s.last7 = weekBlock(raw.last7)
        s.prior7 = weekBlock(raw.prior7)

        // Weight: the change only, never the weight itself.
        let w1 = raw.last7.compactMap { $0.weightKg }
        let w0 = raw.prior7.compactMap { $0.weightKg }
        if !w1.isEmpty, !w0.isEmpty {
            let d = w1.reduce(0, +) / Double(w1.count) - w0.reduce(0, +) / Double(w0.count)
            s.last7["weightChangeKg"] = DailyCoachRound.tenth(d)
        }

        if let v = raw.proteinTargetG, v > 0 { s.targets["proteinTargetG"] = DailyCoachRound.nearest(v, 5) }
        if let v = raw.calorieTarget, v > 0 { s.targets["calorieTarget"] = DailyCoachRound.nearest(v, 50) }
        if let v = raw.waterTargetMl, v > 0 { s.targets["waterTargetMl"] = DailyCoachRound.nearest(v, 100) }
        if let v = raw.sleepTargetHours, v > 0 { s.targets["sleepTargetHours"] = DailyCoachRound.nearest(v, 0.5) }

        s.recoveryBand = ["high", "moderate", "low"].contains(raw.recoveryBand ?? "") ? raw.recoveryBand : nil
        s.deloadActive = raw.deloadActive
        s.stress = raw.stress1to5.map { min(5, max(1, $0)) }
        // The condition flag leaves the phone only if the person said yes.
        s.longTermCondition = raw.shareCondition && raw.hasCondition
        s.flareDay = s.longTermCondition && raw.flareDay
        s.injuryFlagCount = min(10, max(0, raw.injuryFlagCount))
        s.supplementCount = min(30, max(0, raw.supplementCount))
        s.cyclePhase = ["menstrual", "follicular", "ovulatory", "luteal"].contains(raw.cyclePhase ?? "") ? raw.cyclePhase : nil
        return s
    }

    private static func dayBlock(_ d: DailyCoachDay) -> [String: Double] {
        var o: [String: Double] = [:]
        if let v = d.sleepHours, v > 0 { o["sleepHours"] = DailyCoachRound.nearest(v, 0.5) }
        if let v = d.steps, v > 0 { o["steps"] = DailyCoachRound.nearest(Double(v), 500) }
        if let v = d.waterMl, v > 0 { o["waterMl"] = DailyCoachRound.nearest(Double(v), 100) }
        if d.foodLogged {
            if let v = d.proteinG, v > 0 { o["proteinG"] = DailyCoachRound.nearest(v, 5) }
            if let v = d.calories, v > 0 { o["calories"] = DailyCoachRound.nearest(v, 50) }
        }
        if d.trainingMinutes > 0 { o["trainingMinutes"] = DailyCoachRound.nearest(Double(d.trainingMinutes), 5) }
        if d.sessions > 0 { o["sessions"] = Double(d.sessions) }
        if let v = d.energy { o["energy1to3"] = DailyCoachRound.tenth(v) }
        if let v = d.soreness { o["soreness1to5"] = DailyCoachRound.tenth(v) }
        return o
    }

    private static func weekBlock(_ days: [DailyCoachDay]) -> [String: Double] {
        var o: [String: Double] = [:]
        // A week with nothing logged stays empty (no zeros that would read as "did nothing").
        let hasData = days.contains { $0.sleepHours != nil || $0.steps != nil || $0.waterMl != nil || $0.foodLogged
            || $0.sessions > 0 || $0.trainingMinutes > 0 || $0.energy != nil || $0.soreness != nil }
        if !hasData { return [:] }
        if let v = DailyCoachRound.mean(days.compactMap { $0.sleepHours }.filter { $0 > 0 }) { o["sleepHours"] = DailyCoachRound.nearest(v, 0.5) }
        if let v = DailyCoachRound.mean(days.compactMap { $0.steps }.filter { $0 > 0 }.map(Double.init)) { o["steps"] = DailyCoachRound.nearest(v, 500) }
        if let v = DailyCoachRound.mean(days.compactMap { $0.waterMl }.filter { $0 > 0 }.map(Double.init)) { o["waterMl"] = DailyCoachRound.nearest(v, 100) }
        let fed = days.filter { $0.foodLogged }
        if let v = DailyCoachRound.mean(fed.compactMap { $0.proteinG }.filter { $0 > 0 }) { o["proteinG"] = DailyCoachRound.nearest(v, 5) }
        if let v = DailyCoachRound.mean(fed.compactMap { $0.calories }.filter { $0 > 0 }) { o["calories"] = DailyCoachRound.nearest(v, 50) }
        o["foodLoggedDays"] = Double(fed.count)
        let minutes = days.reduce(0) { $0 + $1.trainingMinutes }
        if minutes > 0 { o["trainingMinutes"] = DailyCoachRound.nearest(Double(minutes), 5) }
        o["gymDays"] = Double(days.filter { $0.sessions > 0 }.count)
        if let v = DailyCoachRound.mean(days.compactMap { $0.energy }) { o["energy1to3"] = DailyCoachRound.tenth(v) }
        if let v = DailyCoachRound.mean(days.compactMap { $0.soreness }) { o["soreness1to5"] = DailyCoachRound.tenth(v) }
        if let v = DailyCoachRound.mean(days.compactMap { $0.heartRateRecovery }) { o["avgHeartRateRecovery1minBpm"] = v.rounded() }
        return o
    }

    // MARK: To the server / to the preview sheet

    /// The exact object that is sent. Task is "daily", "weekly" or "followup".
    func payload(task: String = "daily", question: String? = nil) -> [String: Any] {
        var o: [String: Any] = ["task": task, "language": language, "goal": goal]
        o["yesterday"] = yesterday
        o["last7"] = last7
        o["prior7"] = prior7
        o["targets"] = targets
        var f: [String: Any] = ["deloadActive": deloadActive]
        if let b = recoveryBand { f["recoveryBand"] = b }
        if let s = stress { f["stress1to5"] = s }
        if longTermCondition { f["longTermCondition"] = true; f["flareDay"] = flareDay }
        if injuryFlagCount > 0 { f["injuryFlagCount"] = injuryFlagCount }
        if supplementCount > 0 { f["supplementCount"] = supplementCount }
        if let c = cyclePhase { f["cyclePhase"] = c }
        o["flags"] = f
        if let q = question { o["question"] = q }
        return o
    }

    /// Pretty text for the "What Paya shares" sheet: exactly what `payload` holds.
    func previewText(task: String = "daily") -> String {
        let obj = payload(task: task)
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }
}

// MARK: - Part 2: read the phone (SwiftData)

#if canImport(SwiftData) && canImport(SwiftUI)
enum DailyCoachGather {

    /// Builds the raw per-day numbers for yesterday, the last 7 days and the 7 before.
    /// `recoveryScore` is the same score Home shows (nil when there is none).
    @MainActor
    static func raw(context: ModelContext,
                    profile: PersonProfile?,
                    goal: TrainingGoal,
                    recoveryScore: Int?,
                    flareToday: Bool,
                    shareCondition: Bool,
                    cyclePhase: String?) -> DailyCoachRaw {

        let cal = Calendar.current
        let pid = ActiveProfile.id
        let today = cal.startOfDay(for: Date())
        func day(_ back: Int) -> Date { cal.date(byAdding: .day, value: -back, to: today) ?? today }
        let from = day(14)

        var raw = DailyCoachRaw()
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        raw.language = ["en", "az", "tr"].contains(lang) ? lang : (Locale.current.language.languageCode?.identifier ?? "en")
        if !["en", "az", "tr"].contains(raw.language) { raw.language = "en" }
        raw.goal = goal.rawValue

        let sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true && $0.date >= from }))) ?? []
        let health = (try? context.fetch(FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.date >= from }))) ?? []
        let checks = (try? context.fetch(FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate<DailyCheckIn> { $0.profileId == pid && $0.date >= from }))) ?? []
        let food = (try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= from }))) ?? []
        let weights = (try? context.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid && $0.date >= from }))) ?? []
        let water = (try? context.fetch(FetchDescriptor<WaterEventLog>(
            predicate: #Predicate<WaterEventLog> { $0.profileId == pid && $0.date >= from }))) ?? []
        let bio = BiometricStore.shared.history

        func build(_ back: Int) -> DailyCoachDay {
            let start = day(back)
            let end = cal.date(byAdding: .day, value: 1, to: start) ?? start
            func inDay(_ d: Date) -> Bool { d >= start && d < end }
            var d = DailyCoachDay()
            let ss = sessions.filter { inDay($0.date) && GymWeek.isGym($0) }
            d.sessions = ss.count
            d.trainingMinutes = sessions.filter { inDay($0.date) }.reduce(0) { $0 + $1.durationMinutes }
            d.heartRateRecovery = ss.compactMap { $0.hrRecovery60 }.map(Double.init).first
            let h = health.filter { inDay($0.date) }
            let b = bio.first { inDay($0.date) }
            let manualSleep = h.map(\.sleepHours).filter { $0 > 0 }.max()
            d.sleepHours = b?.sleepHours ?? manualSleep
            d.steps = b?.steps
            let ml = water.filter { inDay($0.date) }.reduce(0) { $0 + $1.ml }
            let logMl = h.map(\.waterMl).max() ?? 0
            d.waterMl = max(ml, logMl)
            d.flare = h.contains { $0.isFlareDay }
            let c = checks.filter { inDay($0.date) }
            if !c.isEmpty {
                d.energy = Double(c.map(\.energy).reduce(0, +)) / Double(c.count)
                d.soreness = Double(c.map(\.soreness).reduce(0, +)) / Double(c.count)
            }
            if let f = food.first(where: { inDay($0.date) }), f.totalCalories > 0 || f.totalProtein > 0 {
                d.foodLogged = true
                d.proteinG = f.totalProtein
                d.calories = f.totalCalories
            }
            d.weightKg = weights.filter { inDay($0.date) }.last?.weightKg ?? b?.weight
            return d
        }

        raw.yesterday = build(1)
        raw.last7 = (1...7).map(build)
        raw.prior7 = (8...14).map(build)

        let today1 = food.first { $0.date >= today }
        raw.proteinTargetG = today1?.proteinTarget ?? profile?.proteinTargetG
        raw.calorieTarget = today1?.calorieTarget
        raw.waterTargetMl = 2000
        raw.sleepTargetHours = profile?.sleepTargetHours

        if let s = recoveryScore {
            raw.recoveryBand = s >= 80 ? "high" : (s >= 60 ? "moderate" : "low")   // same cut-offs as ReadinessEngine bands
        }
        raw.deloadActive = DeloadEngine.isDeloadActive
        raw.stress1to5 = profile?.stressLevel
        raw.shareCondition = shareCondition
        raw.hasCondition = profile?.hasInflammatoryCondition ?? false
        raw.flareDay = flareToday || raw.yesterday.flare
        raw.injuryFlagCount = profile?.injuryFlagsRaw.count ?? 0
        raw.supplementCount = profile?.currentSupplementsRaw.count ?? 0
        raw.cyclePhase = cyclePhase
        return raw
    }
}
#endif
