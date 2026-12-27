import Foundation

// MARK: - My journey: the maths (pure Foundation, tested on Linux)
//
// The Train tab "My journey" screen answers: "Am I growing?" for ANY user.
// This file turns plain numbers into words and milestones. The phone code (MyJourneyData.swift)
// reads SwiftData and fills `JourneyRaw`. Warm-ups are excluded there (SetLog.e1RMKg already
// returns 0 for warm-ups and uses the shared load logic for per-hand, assisted and bodyweight moves).
//
// Rules (see docs/design/22_morning_brief_spec.md section 7):
//   strength change = best estimated one-rep max of the last 4 weeks against the 4 weeks before
//   up >= +2 %, lower <= -2 %, anything between = holding steady
//   muscles = average weekly working sets over 4 weeks against the growth range
//   a week counts when at least one gym session happened
//   the run in weeks counts back from this week; if this week has no session yet, last week still counts
//   a missed week pauses the run. It never says "lost".
//   body weight = average of the last 7 days against the average 3 to 5 weeks ago

struct JourneyLiftRaw {
    var name: String
    /// Best e1RM (kg) per week, NEWEST week first, up to 8 weeks. 0 = no working set that week.
    var weeklyBest: [Double] = []
    var prs: Int = 0
}

struct JourneyMuscleRaw {
    var group: String
    var weeklySets: Double
    var low: Int
    var high: Int
}

struct JourneyRaw {
    var goal = "stayFit"
    /// Gym days per week, NEWEST week first (index 0 = this week), up to 12 weeks.
    var weeklyGymDays: [Int] = []
    var totalSessions = 0
    var lifts: [JourneyLiftRaw] = []
    var muscles: [JourneyMuscleRaw] = []
    /// Average body weight (kg) of the last 7 days and of days 21 to 35 ago. Nil when not logged.
    var weightRecent: Double? = nil
    var weightBefore: Double? = nil
    /// Weekly average weight, NEWEST first, for the small chart.
    var weightWeekly: [Double] = []
    var prCount = 0
    var prsLast30 = 0
    /// Heaviest working set ever entered, in kg (Dec 27). 0 when unknown.
    var heaviestKg = 0.0
}

// MARK: Output

enum JourneyTrend: String, Equatable { case up, steady, lower, new, idle }

struct JourneyLift: Equatable {
    var name: String
    var e1rmKg: Double
    var changePct: Int?
    var trend: JourneyTrend
    /// Oldest to newest, weeks without data are nil (the chart skips them).
    var points: [Double?]
    var weeksWithData: Int
    var prs: Int
}

enum JourneyZone: String, Equatable { case roomToAdd, building, inRange, aLot }

struct JourneyMuscle: Equatable {
    var group: String
    var sets: Int
    var low: Int
    var high: Int
    var zone: JourneyZone
}

enum JourneyRun: Equatable {
    /// Trained this week or last week: `weeks` in a row.
    case running(weeks: Int)
    /// This week has no session yet but last week had: the run is still alive.
    case open(weeks: Int)
    /// Trained this week after at least one empty week.
    case restart
    /// Nothing recent.
    case fresh
}

struct JourneyConsistency: Equatable {
    var weeksTrainedOf8: Int
    var run: JourneyRun
    /// Oldest to newest (up to 8), gym days per week.
    var weekBars: [Int]
}

enum JourneyWeightTrend: String, Equatable { case up, steady, down }

struct JourneyBodyWeight: Equatable {
    var trend: JourneyWeightTrend
    /// Absolute change in kg over about 4 weeks (never negative).
    var changeKg: Double
    /// True when the change goes the way the goal asks (down for fat loss, up for strength or muscle).
    var alignedWithGoal: Bool
    /// Oldest to newest weekly averages.
    var points: [Double]
}

enum JourneyMilestoneKind: String, Equatable { case sessions, weeks, records, heaviest }   // heaviest: Dec 27 "first time you lifted X kg"

struct JourneyMilestone: Equatable {
    var kind: JourneyMilestoneKind
    var target: Int
    var value: Int
    var reached: Bool { value >= target }
    var progress: Double { target > 0 ? min(1, Double(value) / Double(target)) : 0 }
}

struct JourneySummary: Equatable {
    var isEmpty: Bool
    var lifts: [JourneyLift]
    var muscles: [JourneyMuscle]
    var consistency: JourneyConsistency
    var bodyWeight: JourneyBodyWeight?
    var reached: [JourneyMilestone]
    var next: JourneyMilestone?
    var goal: String
    var prCount: Int
    var prsLast30: Int
}

// MARK: Engine

enum JourneyEngine {

    static let sessionSteps = [1, 10, 25, 50, 100, 250, 500]
    static let weekSteps = [2, 4, 8, 12, 26, 52]
    static let recordSteps = [1, 5, 10, 25, 50]
    static let heaviestSteps = [20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 250]

    static func build(_ raw: JourneyRaw) -> JourneySummary {
        let lifts = buildLifts(raw.lifts)
        let muscles = raw.muscles.map { muscle($0) }
        let consistency = buildConsistency(raw.weeklyGymDays)
        let weight = buildWeight(raw)

        let runWeeks: Int
        switch consistency.run {
        case .running(let w), .open(let w): runWeeks = w
        case .restart: runWeeks = 1
        case .fresh: runWeeks = 0
        }
        let values: [(JourneyMilestoneKind, Int, [Int])] = [
            (.sessions, raw.totalSessions, sessionSteps),
            (.weeks, runWeeks, weekSteps),
            (.records, raw.prCount, recordSteps),
            (.heaviest, Int(raw.heaviestKg.rounded(.down)), heaviestSteps),
        ]
        var reached: [JourneyMilestone] = []
        var candidates: [JourneyMilestone] = []
        for (kind, value, steps) in values {
            // Highest reached step of this kind, and the next step after it.
            if let top = steps.last(where: { value >= $0 }) {
                reached.append(JourneyMilestone(kind: kind, target: top, value: value))
            }
            if let nextStep = steps.first(where: { value < $0 }) {
                candidates.append(JourneyMilestone(kind: kind, target: nextStep, value: value))
            }
        }
        // The nearest one to reach: highest progress, then the smaller target.
        let next = candidates.max { a, b in
            if a.progress != b.progress { return a.progress < b.progress }
            return a.target > b.target
        }
        let empty = raw.totalSessions == 0 && raw.lifts.isEmpty
        return JourneySummary(isEmpty: empty, lifts: lifts, muscles: muscles, consistency: consistency,
                              bodyWeight: weight, reached: reached, next: next, goal: raw.goal,
                              prCount: raw.prCount, prsLast30: raw.prsLast30)
    }

    // MARK: Lifts

    static func buildLifts(_ raws: [JourneyLiftRaw]) -> [JourneyLift] {
        let built: [JourneyLift] = raws.compactMap { r in
            let weeks = Array(r.weeklyBest.prefix(8))
            let recentBest = weeks.prefix(4).max() ?? 0
            guard recentBest > 0 || weeks.contains(where: { $0 > 0 }) else { return nil }
            let priorBest = weeks.dropFirst(4).max() ?? 0
            var change: Int? = nil
            var trend = JourneyTrend.new
            if recentBest == 0 {
                trend = .idle          // trained before, not in the last 4 weeks
            } else if priorBest > 0 {
                let c = Int(((recentBest / priorBest - 1) * 100).rounded())
                change = c
                trend = c >= 2 ? .up : (c <= -2 ? .lower : .steady)
            }
            let latest = weeks.first(where: { $0 > 0 }) ?? 0
            let points: [Double?] = weeks.reversed().map { $0 > 0 ? $0 : nil }
            return JourneyLift(name: r.name, e1rmKg: DailyCoachRound.nearest(max(recentBest, latest), 2.5),
                               changePct: change, trend: trend, points: points,
                               weeksWithData: weeks.filter { $0 > 0 }.count, prs: r.prs)
        }
        // The most trained lifts first, then the heaviest.
        return built.sorted {
            if $0.weeksWithData != $1.weeksWithData { return $0.weeksWithData > $1.weeksWithData }
            return $0.e1rmKg > $1.e1rmKg
        }.prefix(5).map { $0 }
    }

    // MARK: Muscles

    static func muscle(_ m: JourneyMuscleRaw) -> JourneyMuscle {
        let sets = Int(m.weeklySets.rounded())
        let zone: JourneyZone
        if Double(sets) < Double(m.low) * 0.7 { zone = .roomToAdd }
        else if sets < m.low { zone = .building }
        else if sets <= m.high { zone = .inRange }
        else { zone = .aLot }
        return JourneyMuscle(group: m.group, sets: min(99, sets), low: m.low, high: m.high, zone: zone)
    }

    // MARK: Consistency

    static func buildConsistency(_ weeksNewestFirst: [Int]) -> JourneyConsistency {
        let weeks = Array(weeksNewestFirst.prefix(12))
        let eight = Array(weeks.prefix(8))
        let trained = eight.filter { $0 > 0 }.count
        let bars = Array(eight.reversed())
        guard let thisWeek = weeks.first else {
            return JourneyConsistency(weeksTrainedOf8: 0, run: .fresh, weekBars: bars)
        }
        let lastWeek = weeks.count > 1 ? weeks[1] : 0
        var run: JourneyRun
        if thisWeek > 0 {
            // Count back from this week while each week has a session.
            var n = 0
            for w in weeks { if w > 0 { n += 1 } else { break } }
            let hadEarlier = weeks.dropFirst().contains { $0 > 0 }
            run = (n == 1 && lastWeek == 0 && hadEarlier) ? .restart : .running(weeks: n)
        } else if lastWeek > 0 {
            var n = 0
            for w in weeks.dropFirst() { if w > 0 { n += 1 } else { break } }
            run = .open(weeks: n)
        } else {
            run = .fresh
        }
        return JourneyConsistency(weeksTrainedOf8: trained, run: run, weekBars: bars)
    }

    // MARK: Body weight

    static func buildWeight(_ raw: JourneyRaw) -> JourneyBodyWeight? {
        guard let now = raw.weightRecent, let before = raw.weightBefore, now > 0, before > 0 else { return nil }
        let d = now - before
        let trend: JourneyWeightTrend = abs(d) < 0.4 ? .steady : (d > 0 ? .up : .down)
        let aligned: Bool
        switch raw.goal {
        case "fatLoss": aligned = trend == .down
        case "strength", "hypertrophy": aligned = trend == .up
        default: aligned = trend == .steady
        }
        return JourneyBodyWeight(trend: trend, changeKg: (abs(d) * 10).rounded() / 10, alignedWithGoal: aligned,
                                 points: Array(raw.weightWeekly.prefix(8).reversed()))
    }
}

// MARK: - Words

enum JourneyCopy {
    typealias Translate = (String) -> String
    static func muscleLabel(_ group: String, _ tr: Translate) -> String {
        let k = "muscle." + group
        let v = tr(k)
        return v == k ? tr(group) : v
    }

    private static func fmt(_ format: String, _ args: CVarArg...) -> String {
        String(format: format, arguments: args)
    }

    static func trendWords(_ l: JourneyLift, _ tr: Translate) -> String {
        switch l.trend {
        case .up: return fmt(tr("Up %lld%% in 8 weeks"), l.changePct ?? 0)
        case .steady: return tr("Holding steady")
        case .lower: return tr("A bit lower, which can happen in a lighter week")
        case .new: return tr("New. Keep logging to see the trend")
        case .idle: return tr("Not trained in the last 4 weeks")
        }
    }

    static func zoneWords(_ z: JourneyZone, _ tr: Translate) -> String {
        switch z {
        case .roomToAdd: return tr("Room to add")
        case .building: return tr("Building")
        case .inRange: return tr("In range")
        case .aLot: return tr("A lot")
        }
    }

    static func runWords(_ r: JourneyRun, _ tr: Translate) -> String {
        switch r {
        case .running(let w): return fmt(tr("%lld weeks in a row"), w)
        case .open(let w): return fmt(tr("%lld weeks in a row. This week is still open."), w)
        case .restart: return tr("Welcome back. Your run restarts this week.")
        case .fresh: return tr("A fresh start is one session away.")
        }
    }

    static func milestoneTitle(_ m: JourneyMilestone, _ tr: Translate) -> String {
        switch m.kind {
        case .sessions: return m.target == 1 ? tr("Your first workout") : fmt(tr("%lld workouts"), m.target)
        case .weeks: return fmt(tr("%lld weeks in a row"), m.target)
        case .records: return m.target == 1 ? tr("Your first record") : fmt(tr("%lld records"), m.target)
        case .heaviest: return fmt(tr("First time you lifted %lld kg"), m.target)
        }
    }

    /// `amount` is the change already formatted in the person's unit, for example "1.2 kg".
    static func weightLine(_ w: JourneyBodyWeight, amount: String, _ tr: Translate) -> String {
        if w.trend == .steady { return tr("Your weight is holding steady.") }
        if w.alignedWithGoal { return fmt(tr("Moving the way you planned: %@ over 4 weeks."), amount) }
        return fmt(tr("Your weight changed by %@ over 4 weeks. Small swings are normal."), amount)
    }

    /// One coach line, first match wins. Always positive.
    static func coachLine(_ s: JourneySummary, _ tr: Translate) -> String {
        if s.isEmpty { return tr("Your journey starts with one session. Log it and your progress will show here.") }
        if s.prsLast30 > 0 { return fmt(tr("You set %lld new records in the last month. That is real progress."), s.prsLast30) }
        if let up = s.lifts.filter({ $0.trend == .up }).max(by: { ($0.changePct ?? 0) < ($1.changePct ?? 0) }) {
            return fmt(tr("%@ is up %lld%% in 8 weeks. Keep it going."), up.name, up.changePct ?? 0)
        }
        switch s.consistency.run {
        case .running(let w) where w >= 2:
            return fmt(tr("You have trained %lld weeks in a row. That is the base of all progress."), w)
        case .restart:
            return tr("Welcome back. One session this week and you are on your way.")
        default: break
        }
        let majors: Set<String> = ["Chest", "Back", "Quads", "Hamstrings", "Shoulders"]
        if let m = s.muscles.first(where: { $0.zone == .roomToAdd && majors.contains($0.group) }) {
            return fmt(tr("Your %@ has room to grow. Adding 2 sets a week is a good next step."), muscleLabel(m.group, tr))
        }
        return tr("You are building the habit. Every logged session counts.")
    }

    /// Every fixed sentence, for the banned-word test.
    static func allSentences(_ tr: Translate) -> [String] {
        var out: [String] = []
        let lift = JourneyLift(name: "Bench", e1rmKg: 100, changePct: 8, trend: .up, points: [], weeksWithData: 4, prs: 0)
        for t in [JourneyTrend.up, .steady, .lower, .new, .idle] {
            var l = lift; l.trend = t
            out.append(trendWords(l, tr))
        }
        for z in [JourneyZone.roomToAdd, .building, .inRange, .aLot] { out.append(zoneWords(z, tr)) }
        for r in [JourneyRun.running(weeks: 3), .open(weeks: 3), .restart, .fresh] { out.append(runWords(r, tr)) }
        for k in [(JourneyMilestoneKind.sessions, 1), (.sessions, 10), (.weeks, 4), (.records, 1), (.records, 5), (.heaviest, 100)] {
            out.append(milestoneTitle(JourneyMilestone(kind: k.0, target: k.1, value: 0), tr))
        }
        for t in [JourneyWeightTrend.up, .down, .steady] {
            for a in [true, false] {
                out.append(weightLine(JourneyBodyWeight(trend: t, changeKg: 1.2, alignedWithGoal: a, points: []), amount: "1.2 kg", tr))
            }
        }
        let base = JourneySummary(isEmpty: false, lifts: [], muscles: [], consistency: JourneyConsistency(weeksTrainedOf8: 0, run: .fresh, weekBars: []),
                                  bodyWeight: nil, reached: [], next: nil, goal: "stayFit", prCount: 0, prsLast30: 0)
        out.append(coachLine(base, tr))
        var e = base; e.isEmpty = true; out.append(coachLine(e, tr))
        var p = base; p.prsLast30 = 2; out.append(coachLine(p, tr))
        var u = base; u.lifts = [lift]; out.append(coachLine(u, tr))
        var r = base; r.consistency.run = .running(weeks: 3); out.append(coachLine(r, tr))
        var rs = base; rs.consistency.run = .restart; out.append(coachLine(rs, tr))
        var m = base; m.muscles = [JourneyMuscle(group: "Back", sets: 4, low: 14, high: 22, zone: .roomToAdd)]; out.append(coachLine(m, tr))
        return out
    }
}
