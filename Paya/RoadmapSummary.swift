import Foundation
#if canImport(SwiftData) && canImport(SwiftUI)
import SwiftData
import SwiftUI
#endif

// MARK: - Gym roadmap: the private summary
//
// Built from the training history. Rounded numbers only: no dates, no notes, no session
// names. Lifts are sent by their STANDARD library name (for example "Barbell Bench Press") or
// by movement pattern only (custom or renamed exercises never leave the phone as names).
// Part 1 is pure Foundation (tested on Linux). Part 2 reads SwiftData.
//
// Rules:
//   e1RM (estimated one-rep max) -> nearest 2.5 kg, from working sets only (warm-ups never count,
//   one-sided, per-hand, assisted and bodyweight moves use the shared load logic)
//   change % between the last 4 weeks and the 4 weeks before -> whole percent
//   a lift is "stalled" when it was trained 3+ times in 4 weeks and gained 1% or less
//   weekly sets per muscle = average of the last 4 weeks, whole sets, warm-ups excluded
//   consistency = share of the last 8 weeks that were "on plan" (trained at least planned days minus 1), nearest 5%

struct RoadmapLiftRaw {
    var name: String? = nil
    var localName: String? = nil      // the user's own exercise name: on-device text only, never sent to AI
    var pattern: String = "other"
    var recentE1RM: Double = 0
    var prevE1RM: Double = 0
    var sessions4w: Int = 0
    var prs8w: Int = 0
}

struct RoadmapMuscleRaw {
    var group: String
    var weeklySets: Double
    var low: Int
    var high: Int
}

struct RoadmapRaw {
    var language = "en"
    var goal = "stayFit"
    var level = "beginner"
    var plannedDays = 3
    var programDays = 3
    /// Gym days per week, newest week first (up to 8 weeks).
    var weeklyGymDays: [Int] = []
    var muscles: [RoadmapMuscleRaw] = []
    var lifts: [RoadmapLiftRaw] = []
    var deloadActive = false
    var deloadDue = false
    var weeksInBlock = 0
    var recoveryBand: String? = nil
    var restingHRState: String? = nil
    var sleepState: String? = nil
    var plannedToday = true
}

struct RoadmapSummary: Equatable {
    struct Lift: Equatable {
        var name: String?
        var localName: String? = nil   // on-device only
        var pattern: String
        var e1rmKg: Double
        var changePct: Double?
        var stalled: Bool
        var prs: Int
        var sessions4w: Int
    }
    struct Muscle: Equatable {
        var group: String
        var sets: Int
        var low: Int
        var high: Int
        var zone: String      // under / growing / high
    }

    var language = "en"
    var goal = "stayFit"
    var level = "beginner"
    var plannedDays = 3
    var programDays = 3
    var gymDaysLast7 = 0
    var avgGymDays4: Double? = nil
    var consistencyPct: Double? = nil
    var weeklyGymDays: [Int] = []
    var muscles: [Muscle] = []
    var lifts: [Lift] = []
    var deloadActive = false
    var deloadDue = false
    var weeksInBlock = 0
    var recoveryBand: String? = nil
    var restingHRState: String? = nil
    var sleepState: String? = nil
    var plannedToday = true

    /// Nothing trained in 8 weeks: the card asks for a first session instead.
    var isEmpty: Bool { weeklyGymDays.allSatisfy { $0 == 0 } && lifts.isEmpty }

    static func build(from raw: RoadmapRaw) -> RoadmapSummary {
        var s = RoadmapSummary()
        s.language = ["en", "az", "tr"].contains(raw.language) ? raw.language : "en"
        s.goal = raw.goal
        s.level = raw.level
        s.plannedDays = min(7, max(1, raw.plannedDays))
        s.programDays = min(7, max(0, raw.programDays))
        let weeks = Array(raw.weeklyGymDays.prefix(8)).map { min(7, max(0, $0)) }
        s.weeklyGymDays = weeks
        s.gymDaysLast7 = weeks.first ?? 0
        if weeks.count >= 2 {
            let four = Array(weeks.prefix(4))
            s.avgGymDays4 = DailyCoachRound.nearest(Double(four.reduce(0, +)) / Double(four.count), 0.5)
            // Weeks before the first trained week are not counted against the person.
            var considered = weeks
            while let last = considered.last, last == 0, considered.count > 1 { considered.removeLast() }
            let need = max(1, s.plannedDays - 1)
            let hit = considered.filter { $0 >= need }.count
            s.consistencyPct = DailyCoachRound.nearest(Double(hit) / Double(considered.count) * 100, 5)
        }
        s.lifts = raw.lifts.filter { $0.recentE1RM > 0 }.prefix(8).map { l in
            var change: Double? = nil
            if l.prevE1RM > 0 { change = ((l.recentE1RM / l.prevE1RM - 1) * 100).rounded() }
            let stalled = l.sessions4w >= 3 && (change ?? 100) <= 1
            return Lift(name: l.name, localName: l.localName, pattern: l.pattern, e1rmKg: DailyCoachRound.nearest(l.recentE1RM, 2.5),
                        changePct: change, stalled: stalled, prs: max(0, min(20, l.prs8w)), sessions4w: min(60, l.sessions4w))
        }
        s.muscles = raw.muscles.map { m in
            let sets = Int(m.weeklySets.rounded())
            let zone = sets < m.low ? "under" : (sets <= m.high ? "growing" : "high")
            return Muscle(group: m.group, sets: min(60, sets), low: m.low, high: m.high, zone: zone)
        }
        s.deloadActive = raw.deloadActive
        s.deloadDue = raw.deloadDue
        s.weeksInBlock = min(30, max(0, raw.weeksInBlock))
        s.recoveryBand = ["high", "moderate", "low"].contains(raw.recoveryBand ?? "") ? raw.recoveryBand : nil
        s.restingHRState = ["above", "near", "below"].contains(raw.restingHRState ?? "") ? raw.restingHRState : nil
        s.sleepState = ["above", "near", "below"].contains(raw.sleepState ?? "") ? raw.sleepState : nil
        s.plannedToday = raw.plannedToday
        return s
    }

    /// The exact object that is sent for the server task "roadmap".
    func payload() -> [String: Any] {
        var r: [String: Any] = ["level": level, "plannedDays": plannedDays, "programDays": programDays,
                                "gymDaysLast7": gymDaysLast7, "weeklyGymDays": weeklyGymDays]
        if let a = avgGymDays4 { r["avgGymDays4"] = a }
        if let c = consistencyPct { r["consistencyPct"] = c }
        r["muscles"] = muscles.map { ["group": $0.group, "sets": $0.sets, "low": $0.low, "high": $0.high, "zone": $0.zone] as [String: Any] }
        r["lifts"] = lifts.map { l -> [String: Any] in
            var o: [String: Any] = ["pattern": l.pattern, "e1rmKg": l.e1rmKg, "stalled": l.stalled, "prs": l.prs, "sessions4w": l.sessions4w]
            if let n = l.name { o["name"] = n }
            if let c = l.changePct { o["changePct"] = c }
            return o
        }
        r["deload"] = ["active": deloadActive, "due": deloadDue, "weeksInBlock": weeksInBlock] as [String: Any]
        var f: [String: Any] = ["plannedToday": plannedToday]
        if let b = recoveryBand { f["recoveryBand"] = b }
        if let h = restingHRState { f["restingHRState"] = h }
        if let sl = sleepState { f["sleepState"] = sl }
        r["flags"] = f
        return ["task": "roadmap", "language": language, "goal": goal, "roadmap": r]
    }

    func previewText() -> String {
        let obj = payload()
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }
}

// MARK: - The roadmap answer

struct GymRoadmapPriority: Codable, Equatable {
    /// add_set, remove_set, swap_exercise, rep_range, rest, frequency, keep
    var kind: String
    var title: String
    var detail: String
    /// Muscle group (add_set / remove_set) or exercise name (rep_range). Lets "Apply" edit the plan. On-device only.
    var target: String? = nil
}

struct GymRoadmapPhase: Codable, Equatable {
    var fromWeek: Int
    var toWeek: Int
    var milestone: String
}

struct GymRoadmapMessage: Codable, Equatable {
    var whereYouAre: String
    var wins: [String]
    var priorities: [GymRoadmapPriority]
    var phases: [GymRoadmapPhase]
    var today: String
    /// "ai" or "rules"
    var source: String = "rules"

    static let kinds: Set<String> = ["add_set", "remove_set", "swap_exercise", "rep_range", "rest", "frequency", "keep"]

    /// Tolerant like the daily parser: fences, other key names, missing parts. Missing parts come
    /// from `fill` (the rule-based roadmap). A sentence with a banned word is dropped, not the answer.
    static func fromServerJSON(_ text: String, fill: GymRoadmapMessage? = nil) -> GymRoadmapMessage? {
        guard let o = AIJSON.object(text) else { return nil }
        func clean(_ keys: [String], _ max: Int) -> String? {
            for k in keys {
                if let t = AIJSON.string(o[k], max), !DailyCoachTemplates.containsBannedWord(t) { return t }
            }
            return nil
        }
        func pickText(_ d: [String: Any], _ keys: [String], _ max: Int) -> String? {
            for k in keys {
                if let t = AIJSON.string(d[k], max), !DailyCoachTemplates.containsBannedWord(t) { return t }
            }
            return nil
        }
        func int(_ v: Any?) -> Int? { (v as? Int) ?? (v as? Double).map { Int($0) } ?? (v as? String).flatMap { Int($0) } }
        let w = clean(["where_you_are", "whereYouAre", "summary"], 260)
        let today = clean(["today_in_gym", "todayInGym", "today"], 220)
        var priorities: [GymRoadmapPriority] = []
        for p in ((o["priorities"] as? [[String: Any]]) ?? []).prefix(3) {
            guard let t = pickText(p, ["title", "name"], 70), let d = pickText(p, ["detail", "details", "why"], 180) else { continue }
            let k = (p["kind"] as? String) ?? "keep"
            priorities.append(GymRoadmapPriority(kind: kinds.contains(k) ? k : "keep", title: t, detail: d))
        }
        var phases: [GymRoadmapPhase] = []
        let ph = (o["roadmap"] as? [[String: Any]]) ?? (o["phases"] as? [[String: Any]]) ?? []
        for p in ph.prefix(5) {
            guard let f = int(p["from_week"] ?? p["from"]), let t = int(p["to_week"] ?? p["to"]),
                  let m = pickText(p, ["milestone", "goal"], 150), f >= 1, t <= 12, f <= t else { continue }
            phases.append(GymRoadmapPhase(fromWeek: f, toWeek: t, milestone: m))
        }
        if w == nil && today == nil && priorities.isEmpty { return nil }
        let wins = ((o["wins"] as? [Any]) ?? []).compactMap { AIJSON.string($0, 120) }
            .filter { !DailyCoachTemplates.containsBannedWord($0) }.prefix(2)
        return GymRoadmapMessage(
            whereYouAre: w ?? fill?.whereYouAre ?? "",
            wins: wins.isEmpty ? (fill?.wins ?? []) : Array(wins),
            priorities: priorities.isEmpty ? (fill?.priorities ?? []) : priorities,
            phases: phases.isEmpty ? (fill?.phases ?? []) : phases,
            today: today ?? fill?.today ?? "",
            source: "ai")
    }

    var allText: String {
        ([whereYouAre, today] + wins + priorities.flatMap { [$0.title, $0.detail] } + phases.map { $0.milestone }).joined(separator: " ")
    }
}

// MARK: - Rule-based roadmap (no AI)
//
// Advice only in v1: the roadmap never changes the program by itself. Each priority names the
// change in words (add a set, swap an exercise, change the rep range, rest).

enum GymRoadmapTemplates {

    typealias Translate = (String) -> String
    static func muscleLabel(_ group: String, _ tr: Translate) -> String {
        let k = "muscle." + group
        let v = tr(k)
        return v == k ? tr(group) : v
    }

    private static func fmt(_ format: String, _ args: CVarArg...) -> String { String(format: format, arguments: args) }

    private static func patternLabel(_ p: String, _ tr: Translate) -> String {
        switch p {
        case "squat", "lunge": return tr("your squat lift")
        case "hinge", "hipThrust": return tr("your hip-hinge lift")
        case "horizontalPush", "verticalPush": return tr("your pressing lift")
        case "horizontalPull", "verticalPull": return tr("your pulling lift")
        default: return tr("your main lift")
        }
    }

    static func liftName(_ l: RoadmapSummary.Lift, _ tr: Translate) -> String { l.name ?? l.localName ?? patternLabel(l.pattern, tr) }

    static func build(_ s: RoadmapSummary, tr: Translate = { $0 }) -> GymRoadmapMessage {
        GymRoadmapMessage(
            whereYouAre: whereYouAre(s, tr),
            wins: wins(s, tr),
            priorities: priorities(s, tr),
            phases: phases(s, tr),
            today: today(s, tr),
            source: "rules")
    }

    static func whereYouAre(_ s: RoadmapSummary, _ tr: Translate) -> String {
        if s.isEmpty { return tr("Log a few sessions and I will build your roadmap.") }
        let avg = s.avgGymDays4 ?? Double(s.gymDaysLast7)
        let up = s.lifts.filter { ($0.changePct ?? 0) > 0 }.count
        return fmt(tr("You trained about %.1f days a week over the last 4 weeks. %lld of your %lld main lifts went up."), avg, up, s.lifts.count)
    }

    static func wins(_ s: RoadmapSummary, _ tr: Translate) -> [String] {
        var out: [String] = []
        let prs = s.lifts.reduce(0) { $0 + $1.prs }
        if prs > 0 { out.append(fmt(tr("You set %lld new records in the last 8 weeks."), prs)) }
        if let c = s.consistencyPct, c >= 75 { out.append(tr("You stayed on plan in most weeks. That is the base of all progress.")) }
        let up = s.lifts.filter { ($0.changePct ?? 0) > 0 }
        if let best = up.max(by: { ($0.changePct ?? 0) < ($1.changePct ?? 0) }) {
            out.append(fmt(tr("%@ is moving up. Keep it going."), liftName(best, tr)))
        }
        if out.isEmpty && !s.isEmpty { out.append(tr("You are building the habit. Every logged session counts.")) }
        return Array(out.prefix(2))
    }

    static func priorities(_ s: RoadmapSummary, _ tr: Translate) -> [GymRoadmapPriority] {
        var out: [GymRoadmapPriority] = []
        if s.deloadActive {
            out.append(GymRoadmapPriority(kind: "rest", title: tr("Enjoy your lighter week"),
                                          detail: tr("Keep every set a few reps from failure. Strength comes back stronger.")))
        } else if s.deloadDue || s.recoveryBand == "low" {
            out.append(GymRoadmapPriority(kind: "rest", title: tr("Plan a lighter week"),
                                          detail: tr("Cut your sets by about a third for 7 days. Then push again.")))
        }
        if let l = s.lifts.first(where: { $0.stalled }) {
            let name = liftName(l, tr)
            if let c = l.changePct, c < 0 {
                out.append(GymRoadmapPriority(kind: "swap_exercise", title: fmt(tr("Swap a close variation for %@"), name),
                                              detail: tr("Use a similar exercise for 4 weeks, then come back. A fresh angle often restarts progress.")))
            } else {
                out.append(GymRoadmapPriority(kind: "rep_range", title: fmt(tr("Change the rep range on %@"), name),
                                              detail: tr("Try 6 to 8 reps with a slightly heavier weight. Stop one rep before failure."), target: l.localName ?? l.name))
            }
        }
        let majors: Set<String> = ["Chest", "Back", "Quads", "Hamstrings", "Shoulders"]
        let under = s.muscles.filter { $0.zone == "under" && ($0.sets > 0 || majors.contains($0.group)) }
            .max(by: { ($0.low - $0.sets) < ($1.low - $1.sets) })
        if let m = under {
            out.append(GymRoadmapPriority(kind: "add_set", title: fmt(tr("Add 2 sets for %@"), muscleLabel(m.group, tr)),
                                          detail: fmt(tr("You do about %lld sets a week. A good range is %lld to %lld."), m.sets, m.low, m.high), target: m.group))
        }
        if let m = s.muscles.filter({ $0.zone == "high" }).max(by: { ($0.sets - $0.high) < ($1.sets - $1.high) }) {
            out.append(GymRoadmapPriority(kind: "remove_set", title: fmt(tr("Trim 2 sets for %@"), muscleLabel(m.group, tr)),
                                          detail: fmt(tr("You do about %lld sets a week, above the range of %lld to %lld. Less can recover better."), m.sets, m.low, m.high), target: m.group))
        }
        if let a = s.avgGymDays4, a < Double(s.plannedDays) - 0.5 {
            out.append(GymRoadmapPriority(kind: "frequency", title: tr("Lock in your training days"),
                                          detail: fmt(tr("You planned %lld days and trained about %.1f. Pick fixed days and times."), s.plannedDays, a)))
        }
        out.append(GymRoadmapPriority(kind: "keep", title: tr("Add one rep when it feels smooth"),
                                      detail: tr("When you finish all sets with a rep to spare, add one rep next time, then a little weight.")))
        out.append(GymRoadmapPriority(kind: "keep", title: tr("Log every working set"),
                                      detail: tr("Clean logs make this roadmap sharper each week.")))
        out.append(GymRoadmapPriority(kind: "keep", title: tr("Warm up well"),
                                      detail: tr("Two lighter sets before your first heavy lift. They do not count as work.")))
        return Array(out.prefix(3))
    }

    static func phases(_ s: RoadmapSummary, _ tr: Translate) -> [GymRoadmapPhase] {
        if s.isEmpty || (s.consistencyPct ?? 100) < 50 {
            return [GymRoadmapPhase(fromWeek: 1, toWeek: 2, milestone: tr("Train on your planned days. Showing up is the whole goal.")),
                    GymRoadmapPhase(fromWeek: 3, toWeek: 4, milestone: tr("Hit your planned days twice in a row, then start adding reps."))]
        }
        let middle: String
        switch s.goal {
        case "strength": middle = tr("Add a little weight to your main lifts each week they feel smooth.")
        case "hypertrophy": middle = tr("Bring every muscle into its weekly set range and add reps.")
        case "fatLoss": middle = tr("Hold your weights steady to keep your muscle while you lean out.")
        default: middle = tr("Keep the same days every week and add reps slowly.")
        }
        var out = [GymRoadmapPhase(fromWeek: 1, toWeek: 2, milestone: tr("Do your 3 priorities and hit your planned training days.")),
                   GymRoadmapPhase(fromWeek: 3, toWeek: 6, milestone: middle),
                   GymRoadmapPhase(fromWeek: 7, toWeek: 7, milestone: tr("Lighter week: cut sets by a third and let your body catch up."))]
        if s.goal == "strength" || s.goal == "hypertrophy" {
            out.append(GymRoadmapPhase(fromWeek: 8, toWeek: 12, milestone: tr("Test your estimated best on your main lifts and compare it with today.")))
        } else {
            out.append(GymRoadmapPhase(fromWeek: 8, toWeek: 8, milestone: tr("Check in: compare your lifts with today and choose the next goal.")))
        }
        return out
    }

    static func today(_ s: RoadmapSummary, _ tr: Translate) -> String {
        if s.recoveryBand == "low" || (s.restingHRState == "above" && s.sleepState == "below") {
            return tr("Recovery is low today. Train light or rest: use lighter weights and skip hard sets.")
        }
        if s.deloadActive { return tr("Lighter week: stay a few reps from failure today.") }
        if !s.plannedToday { return tr("No session planned today. A walk or some mobility is a great use of the day.") }
        if s.recoveryBand == "high" { return tr("You look ready. Try to beat last time by one rep on your first main lift.") }
        return tr("Train as planned. Warm up well and stop each set one rep before failure.")
    }
}

// MARK: - Part 2: read the phone (SwiftData)

#if canImport(SwiftData) && canImport(SwiftUI)
enum RoadmapGather {

    private static let majors = ["Chest", "Back", "Quads", "Hamstrings", "Shoulders"]
    private static let tracked = ["Chest", "Back", "Quads", "Hamstrings", "Glutes", "Shoulders",
                                  "Rear Delts", "Biceps", "Triceps", "Calves", "Core"]

    @MainActor
    static func raw(context: ModelContext,
                    profile: PersonProfile?,
                    goal: TrainingGoal,
                    wearable: DailyCoachWearable,
                    recoveryBand: String?) -> RoadmapRaw {
        let cal = Calendar.current
        let now = Date()
        func ago(_ days: Int) -> Date { cal.date(byAdding: .day, value: -days, to: now) ?? now }
        let pid = ActiveProfile.id
        let from = ago(56)
        let sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true && $0.date >= from }))) ?? []

        var raw = RoadmapRaw()
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        raw.language = ["en", "az", "tr"].contains(lang) ? lang : "en"
        raw.goal = goal.rawValue
        raw.level = profile?.experienceLevelRaw ?? "beginner"
        raw.plannedDays = profile?.preferredTrainingDaysPerWeek ?? 3
        raw.programDays = TrainingDayStore.allSnapshots(context: context).count
        raw.plannedToday = TrainingDayStore.today(context: context) != nil

        // Gym days per week, newest first.
        for w in 0..<8 {
            let end = ago(7 * w), start = ago(7 * (w + 1))
            let days = Set(sessions.filter { GymWeek.isGym($0) && $0.date > start && $0.date <= end }.map { cal.startOfDay(for: $0.date) })
            raw.weeklyGymDays.append(days.count)
        }

        // Per-lift progression (working sets only, shared load logic) and weekly sets per muscle.
        let recentStart = ago(28)
        var displayName: [String: String] = [:]
        var recentBest: [String: Double] = [:], prevBest: [String: Double] = [:]
        var sessionsOf: [String: Set<UUID>] = [:], prs: [String: Int] = [:]
        var setsByGroup: [String: Int] = [:]
        for session in sessions where GymWeek.isGym(session) {
            for ex in session.exercises {
                let key = ex.exerciseName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                displayName[key] = ex.exerciseName
                let best = ex.workingSets.map { $0.e1RMKg }.max() ?? 0
                if session.date >= recentStart {
                    if best > 0 { recentBest[key] = max(recentBest[key] ?? 0, best) }
                    if !ex.workingSets.isEmpty { sessionsOf[key, default: []].insert(session.id) }
                    var group = ex.muscleGroup
                    if group == "Side Delts" { group = "Shoulders" }
                    if tracked.contains(group) { setsByGroup[group, default: 0] += ex.workingSets.count }
                } else if best > 0 {
                    prevBest[key] = max(prevBest[key] ?? 0, best)
                }
                if ex.isPersonalBest { prs[key, default: 0] += 1 }
            }
        }
        var lifts: [RoadmapLiftRaw] = []
        for (key, recent) in recentBest {
            var l = RoadmapLiftRaw()
            let pool = ExercisePool.all.first { $0.name.lowercased() == key }
            l.name = pool?.name                       // standard library name only (the AI sees this)
            l.localName = displayName[key]            // user's own name, on-device text only
            l.pattern = pool?.pattern.rawValue ?? "other"
            l.recentE1RM = recent
            l.prevE1RM = prevBest[key] ?? 0
            l.sessions4w = sessionsOf[key]?.count ?? 0
            l.prs8w = prs[key] ?? 0
            lifts.append(l)
        }
        raw.lifts = lifts.sorted { $0.sessions4w > $1.sessions4w }
        for g in tracked {
            let sets = Double(setsByGroup[g] ?? 0) / 4
            guard sets > 0 || majors.contains(g), let lm = VolumeLandmarkEngine.landmarks[g] else { continue }
            raw.muscles.append(RoadmapMuscleRaw(group: g, weeklySets: sets, low: lm.mavLow, high: lm.mavHigh))
        }

        let dl = DeloadEngine.evaluate(context: context)
        raw.deloadActive = DeloadEngine.isDeloadActive
        raw.deloadDue = dl.isDue
        raw.weeksInBlock = dl.weeksTrained
        raw.recoveryBand = recoveryBand
        raw.restingHRState = wearable.state("restingHR")
        raw.sleepState = wearable.state("sleepHours")
        return raw
    }
}
#endif
