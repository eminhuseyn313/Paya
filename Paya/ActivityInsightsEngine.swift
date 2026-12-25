import Foundation
import SwiftUI
import HealthKit

// MARK: - Per-activity summaries (on-device cache, no route points stored)
//
// Personal records and trends need numbers from many past activities, but
// the route itself must not be kept around. After an activity is analysed
// only these aggregates are stored (distance, times, best efforts...), in a
// local file that is wiped on sign-out. Nothing here is synced or uploaded.

struct ActivitySummary: Codable, Identifiable {
    let id: String
    let kindRaw: String
    let start: Date
    let elapsedSeconds: Double
    let movingSeconds: Double
    let distanceMeters: Double?
    let elevationGain: Double?
    let avgHR: Int?
    let trimp: Double?
    let activeKcal: Double?
    let bestEfforts: [String: Double]   // "1000" -> seconds

    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .other }

    init(_ d: ActivityDetail) {
        id = d.workoutId
        kindRaw = d.kind.rawValue
        start = d.start
        elapsedSeconds = d.elapsedSeconds
        movingSeconds = d.movingSeconds
        distanceMeters = d.distanceMeters
        elevationGain = d.elevationGain
        avgHR = d.avgHR
        trimp = d.trimp
        activeKcal = d.activeKcal
        bestEfforts = Dictionary(d.bestEfforts.map { (String(Int($0.key)), $0.value) }, uniquingKeysWith: { a, _ in a })
    }
}

enum ActivitySummaryStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("activity_summaries.json")
    }

    static func all() -> [ActivitySummary] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ActivitySummary].self, from: data)) ?? []
    }

    static func upsert(_ s: ActivitySummary) {
        var list = all().filter { $0.id != s.id }
        list.append(s)
        list.sort { $0.start > $1.start }
        if let data = try? JSONEncoder().encode(Array(list.prefix(400))) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: url)
        ActivityWeatherService.clearCache()
    }
}

enum ActivityBackfill {
    /// Analyse recent Apple Health walks/runs/rides that have no stored
    /// summary yet so personal bests and trends have history to compare to.
    /// Capped so opening Insights never turns into a long import.
    static func run(maxNew: Int = 20, female: Bool, maxHR: Double) async {
        let known = Set(ActivitySummaryStore.all().map(\.id))
        let workouts = await HealthKitManager.shared.fetchRecentExternalWorkouts(daysBack: 120)
        var done = 0
        for w in workouts {
            if done >= maxNew { break }
            let kind = ActivityKind(w.workoutActivityType)
            guard kind != .other, !known.contains(w.uuid.uuidString) else { continue }
            if let d = await ActivityLoader.load(workoutId: w.uuid.uuidString, female: female, maxHR: maxHR) {
                ActivitySummaryStore.upsert(ActivitySummary(d))
                done += 1
            }
        }
    }
}

// MARK: - Insight engine

struct ActivityRecommendation: Identifiable {
    let id = UUID()
    let icon: String
    let text: String
    var tone: Tone = .neutral
    enum Tone { case neutral, good, caution }
}

struct GoalInsight {
    let goal: TrainingGoal
    let headline: String
    let weekMinutes: Int?            // moderate-equivalent aerobic minutes, 7 days
    let weekTarget: Int?
    let recommendations: [ActivityRecommendation]
    let sources: String
}

enum ActivityInsightsEngine {

    private static let aerobicLabels: Set<String> = [
        "Run", "Walk", "Ride", "Swim", "Hike", "Elliptical", "Row", "Stairs", "Dance", "HIIT", "Boxing"
    ]
    private static let legGroups = ["quad", "hamstring", "glute", "calves", "calf"]

    // MARK: Effort vs your own history

    struct EffortComparison {
        let percentile: Int      // share of your recent same-type activities this one was harder than
        let sampleCount: Int
    }

    static func effortComparison(current: ActivityDetail, history: [ActivitySummary]) -> EffortComparison? {
        guard let t = current.trimp else { return nil }
        let past = history
            .filter { $0.kindRaw == current.kind.rawValue && $0.id != current.workoutId }
            .compactMap(\.trimp)
        guard past.count >= 4 else { return nil }
        let lower = past.filter { $0 < t }.count
        return EffortComparison(percentile: Int((Double(lower) / Double(past.count) * 100).rounded()), sampleCount: past.count)
    }

    // MARK: Weekly aerobic volume (WHO 2020 equivalence: 1 vigorous min = 2 moderate)

    /// Moderate-equivalent aerobic minutes and raw minutes in the 7 days up to `end`.
    static func weeklyAerobic(sessions: [TrainingSession], end: Date, maxHR: Double) -> (equivalent: Int, raw: Int) {
        let from = end.addingTimeInterval(-7 * 86400)
        var eq = 0.0, raw = 0
        for s in sessions where s.isCompleted && s.sourceRaw == "appleFitness"
            && aerobicLabels.contains(s.sessionType) && s.date > from && s.date <= end {
            raw += s.durationMinutes
            var factor = 1.0
            if let hr = s.sessionAvgHR {
                let i = ActivityAnalyzer.intensity(avgHR: Double(hr), maxHR: maxHR)
                if i == .vigorous || i == .maximal { factor = 2 }
                if i == .light { factor = 1 }   // light counts as 1; WHO has no "light" credit but walking is the baseline case
            }
            eq += Double(s.durationMinutes) * factor
        }
        return (Int(eq.rounded()), raw)
    }

    static func strengthDays(sessions: [TrainingSession], end: Date) -> Int {
        let from = end.addingTimeInterval(-7 * 86400)
        let days = Set(sessions.filter { $0.isCompleted && $0.sourceRaw != "appleFitness" && $0.date > from && $0.date <= end }
            .map { Calendar.current.startOfDay(for: $0.date) })
        return days.count
    }

    private static func legSessionNear(sessions: [TrainingSession], start: Date, end: Date) -> (session: TrainingSession, before: Bool)? {
        for s in sessions where s.isCompleted && s.sourceRaw != "appleFitness" {
            let hasLegs = s.exercises.contains { ex in
                let g = ex.muscleGroup.lowercased()
                return legGroups.contains { g.contains($0) }
            }
            guard hasLegs else { continue }
            let hoursBefore = start.timeIntervalSince(s.date) / 3600
            let hoursAfter = s.date.timeIntervalSince(end) / 3600
            if hoursBefore >= 0 && hoursBefore <= 36 { return (s, true) }
            if hoursAfter >= 0 && hoursAfter <= 24 { return (s, false) }
        }
        return nil
    }

    // MARK: Goal-linked insight

    static func goalInsight(goal: TrainingGoal, current: ActivityDetail, sessions: [TrainingSession],
                            maxHR: Double) -> GoalInsight {
        let week = weeklyAerobic(sessions: sessions, end: current.end, maxHR: maxHR)
        let strength = strengthDays(sessions: sessions, end: current.end)
        let minutes = Int((current.movingSeconds / 60).rounded())
        let kcal = current.activeKcal.map { Int($0.rounded()) }
        let intensity = current.avgHR.map { ActivityAnalyzer.intensity(avgHR: Double($0), maxHR: maxHR) }
        let zoneTotal = current.zoneSeconds.reduce(0, +)
        let zone2Share = zoneTotal > 120 ? Int((current.zoneSeconds[1] / zoneTotal * 100).rounded()) : nil
        let hard = intensity == .vigorous || intensity == .maximal
        let kindName = current.kind.title.lowercased()

        var recs: [ActivityRecommendation] = []
        var headline = ""
        var target: Int? = nil
        var sources = ""

        // Previous three weeks of aerobic minutes (for the 10% heuristic).
        func priorWeeksAverage() -> Double? {
            var vals: [Double] = []
            for w in 1...3 {
                let e = current.end.addingTimeInterval(-Double(w) * 7 * 86400)
                let v = weeklyAerobic(sessions: sessions, end: e, maxHR: maxHR).equivalent
                vals.append(Double(v))
            }
            let nonZero = vals.filter { $0 > 0 }
            return nonZero.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
        }

        switch goal {
        case .hypertrophy, .strength:
            target = 150
            sources = Tr.t("WHO 2020 physical activity guidelines; Wilson et al. 2012, J Strength Cond Res (concurrent training meta-analysis).")
            let near = legSessionNear(sessions: sessions, start: current.start, end: current.end)
            if hard, let near {
                headline = Tr.t("Hard cardio next to a leg day")
                let when = near.before ? Tr.t("You trained legs shortly before this") : Tr.t("You trained legs shortly after this")
                recs.append(.init(icon: "exclamationmark.triangle.fill",
                    text: Tr.f("%@, and this %@ was hard on your heart rate. Hard cardio close to leg training can blunt leg recovery. Next time, put hard cardio on a non-leg day or at least 6 hours apart from lifting (practical guidance). A 2012 meta-analysis found running interferes with strength and size gains more than cycling does.", when, kindName),
                    tone: .caution))
            } else if hard {
                headline = Tr.t("A hard session, fine for your goal")
                recs.append(.init(icon: "bolt.heart.fill",
                    text: Tr.t("This was hard cardio. Two or three of these a week is compatible with building muscle; keep them away from your heaviest leg days and eat enough to cover them."),
                    tone: .neutral))
            } else {
                headline = Tr.t("Easy movement that helps recovery")
                recs.append(.init(icon: "leaf.fill",
                    text: Tr.f("An easy %@ like this adds daily movement without costing recovery. It is a good pattern on rest days.", kindName),
                    tone: .good))
            }
            if let kcal, kcal > 0 {
                recs.append(.init(icon: "fork.knife",
                    text: Tr.f("It used about %ld kcal. If you are eating in a surplus to grow, add that back on active days so the surplus holds.", kcal)))
            }
            if week.raw < 90 {
                recs.append(.init(icon: "figure.walk",
                    text: Tr.f("You have %ld min of cardio in the last 7 days. Adding two easy 30-minute walks a week moves you toward the 150-minute health baseline without touching your lifting recovery.", week.raw)))
            } else if week.equivalent >= 300 {
                recs.append(.init(icon: "exclamationmark.circle",
                    text: Tr.t("Your cardio is above 300 minutes this week. That is fine for health, but it competes with recovery and a calorie surplus. If your lifts stall, trim cardio first."),
                    tone: .caution))
            }

        case .fatLoss:
            target = 150
            sources = Tr.t("WHO 2020 physical activity guidelines (150-300 min/week); Donnelly et al. 2009, ACSM position stand on weight loss.")
            let remaining = 150 - week.equivalent
            if remaining > 0 {
                headline = Tr.f("%ld min to your weekly baseline", remaining)
                recs.append(.init(icon: "target",
                    text: Tr.f("You have %ld of the 150 moderate-equivalent minutes WHO recommends. Add about %ld more minutes this week; brisk walking counts.", week.equivalent, remaining)))
            } else if week.equivalent < 300 {
                headline = Tr.t("Baseline reached this week")
                recs.append(.init(icon: "checkmark.seal.fill",
                    text: Tr.f("You are at %ld minutes, inside WHO's 150-300 range. Studies in the ACSM position stand link more than about 250 minutes a week with clinically meaningful weight loss, so extra minutes still help.", week.equivalent),
                    tone: .good))
            } else {
                headline = Tr.t("Above the weekly range")
                recs.append(.init(icon: "checkmark.seal.fill",
                    text: Tr.f("You are at %ld minutes, above WHO's 150-300 range. Keep at least one full rest day and watch for fatigue.", week.equivalent),
                    tone: .good))
            }
            if let zone2Share {
                recs.append(.init(icon: "heart.fill",
                    text: Tr.f("%ld%% of this %@ was in Zone 2 (60-70%% of max heart rate). Easy zones are easier to repeat, and total weekly minutes matter more for fat loss than chasing a 'fat-burning zone'.", zone2Share, kindName)))
            }
            if let kcal, kcal > 0 {
                let pct = Int((Double(kcal) / 500 * 100).rounded())
                recs.append(.init(icon: "flame.fill",
                    text: Tr.f("About %ld kcal burned, roughly %ld%% of a 500 kcal daily deficit (a common rule of thumb). Most of the deficit still comes from food.", kcal, pct)))
            }
            if strength < 2 {
                recs.append(.init(icon: "dumbbell.fill",
                    text: Tr.f("You lifted on %ld day(s) in the last 7. WHO also recommends muscle-strengthening on 2 or more days a week, which helps keep muscle while you lose fat.", strength)))
            }

        case .stayFit:
            target = 150
            sources = Tr.t("WHO 2020 physical activity guidelines; the 10% weekly increase is a rule of thumb, not a research-established limit.")
            if let prior = priorWeeksAverage(), prior > 0 {
                let next = Int((Double(max(week.equivalent, Int(prior))) * 1.1).rounded())
                headline = Tr.t("Steady progression")
                recs.append(.init(icon: "chart.line.uptrend.xyaxis",
                    text: Tr.f("Your last 7 days: %ld min. Your previous 3 weeks averaged %ld min. A gentle target for next week is up to about %ld min (a +10%% increase; heuristic, so go lower if you feel tired).", week.equivalent, Int(prior.rounded()), next)))
            } else {
                headline = Tr.t("Build your base")
                recs.append(.init(icon: "figure.walk",
                    text: Tr.f("You have %ld min in the last 7 days. WHO's baseline is 150 minutes of moderate activity a week; adding about 10%% per week (heuristic) gets you there gradually.", week.equivalent)))
            }
            if strength < 2 {
                recs.append(.init(icon: "dumbbell.fill",
                    text: Tr.t("Add a second strength session this week. WHO recommends muscle-strengthening on at least 2 days a week.")))
            }
            if hard {
                recs.append(.init(icon: "moon.zzz.fill",
                    text: Tr.t("This was a hard one. Make tomorrow easy or a rest day.")))
            }

        case .endurance:
            target = 150
            sources = Tr.t("Seiler 2010, Int J Sports Physiol Perform (training intensity distribution); the 10% weekly increase is a rule of thumb.")
            // Share of aerobic sessions in the last 14 days that were light/moderate.
            let from = current.end.addingTimeInterval(-14 * 86400)
            let recent = sessions.filter { $0.sourceRaw == "appleFitness" && aerobicLabels.contains($0.sessionType)
                && $0.date > from && $0.date <= current.end && $0.sessionAvgHR != nil }
            let easy = recent.filter {
                let i = ActivityAnalyzer.intensity(avgHR: Double($0.sessionAvgHR ?? 0), maxHR: maxHR)
                return i == .light || i == .moderate
            }.count
            if recent.count >= 4 {
                let share = Int((Double(easy) / Double(recent.count) * 100).rounded())
                if share < 70 {
                    headline = Tr.t("Too many hard days")
                    recs.append(.init(icon: "gauge.with.dots.needle.67percent",
                        text: Tr.f("Only %ld%% of your last %ld sessions were easy or moderate. Studies of endurance athletes (Seiler 2010) found about 80%% of sessions are easy, with a few hard ones. Slow your next two sessions down.", share, recent.count),
                        tone: .caution))
                } else {
                    headline = Tr.t("Good intensity balance")
                    recs.append(.init(icon: "checkmark.seal.fill",
                        text: Tr.f("%ld%% of your last %ld sessions were easy or moderate, close to the roughly 80/20 split seen in endurance athletes.", share, recent.count),
                        tone: .good))
                }
            } else {
                headline = Tr.t("Build your aerobic base")
                recs.append(.init(icon: "figure.run",
                    text: Tr.t("Log a few more sessions with heart rate and Paya can check your easy-to-hard balance. Most endurance training is done at an easy pace.")))
            }
            if let prior = priorWeeksAverage(), prior > 0 {
                recs.append(.init(icon: "chart.line.uptrend.xyaxis",
                    text: Tr.f("This week: %ld min vs a %ld min average over the previous 3 weeks. Keep weekly increases to about 10%% or less (heuristic).", week.equivalent, Int(prior.rounded()))))
            }
            if hard {
                recs.append(.init(icon: "moon.zzz.fill",
                    text: Tr.t("Hard session logged. Keep the next day easy so you absorb it.")))
            }
        }

        if minutes < 5 { recs = Array(recs.prefix(1)) }
        return GoalInsight(goal: goal, headline: headline, weekMinutes: week.equivalent, weekTarget: target,
                           recommendations: Array(recs.prefix(4)), sources: sources)
    }

    // MARK: Trends and records

    struct WeekBar: Identifiable {
        var id: Date { weekStart }
        let weekStart: Date
        let distanceMeters: Double
        let count: Int
    }

    static func weeklyDistance(kind: ActivityKind, summaries: [ActivitySummary], weeks: Int = 8) -> [WeekBar] {
        var cal = Calendar.current
        cal.firstWeekday = 2
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return (0..<weeks).reversed().map { back in
            let start = cal.date(byAdding: .weekOfYear, value: -back, to: thisWeek) ?? thisWeek
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = summaries.filter { $0.kindRaw == kind.rawValue && $0.start >= start && $0.start < end }
            return WeekBar(weekStart: start, distanceMeters: inWeek.compactMap(\.distanceMeters).reduce(0, +), count: inWeek.count)
        }
    }

    struct Record: Identifiable {
        let id: String
        let label: String
        let value: String
        let isCurrent: Bool
    }

    static func records(kind: ActivityKind, current: ActivityDetail, summaries: [ActivitySummary]) -> [Record] {
        let same = summaries.filter { $0.kindRaw == kind.rawValue }
        var out: [Record] = []
        if let longest = same.max(by: { ($0.distanceMeters ?? 0) < ($1.distanceMeters ?? 0) }), let d = longest.distanceMeters, d > 0 {
            out.append(Record(id: "longest", label: Tr.t("Longest"),
                              value: "\(ActivityUnits.distance(d)) \(ActivityUnits.distanceUnit)",
                              isCurrent: longest.id == current.workoutId))
        }
        let targets: [(Double, String)] = kind == .ride
            ? [(5000, "5 km"), (10000, "10 km"), (20000, "20 km")]
            : [(1000, "1 km"), (1609.344, "1 mile"), (5000, "5 km"), (10000, "10 km")]
        for (m, label) in targets {
            let key = String(Int(m))
            let candidates = same.compactMap { s -> (ActivitySummary, Double)? in
                guard let t = s.bestEfforts[key] else { return nil }
                return (s, t)
            }
            guard let best = candidates.min(by: { $0.1 < $1.1 }) else { continue }
            let value: String = kind == .ride
                ? "\(ActivityUnits.speed(metersPerSecond: m / best.1)) \(ActivityUnits.speedUnit)"
                : ActivityUnits.clock(best.1)
            out.append(Record(id: key, label: Tr.f("Fastest %@", label), value: value, isCurrent: best.0.id == current.workoutId))
        }
        return out
    }

    /// Consecutive days (ending today or yesterday) with at least one aerobic activity.
    static func activeDayStreak(sessions: [TrainingSession]) -> Int {
        let cal = Calendar.current
        let days = Set(sessions.filter { $0.isCompleted && ($0.sourceRaw == "appleFitness" ? aerobicLabels.contains($0.sessionType) : true) }
            .map { cal.startOfDay(for: $0.date) })
        var cursor = cal.startOfDay(for: .now)
        if !days.contains(cursor) { cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor }
        var n = 0
        while days.contains(cursor) {
            n += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return n
    }
}
