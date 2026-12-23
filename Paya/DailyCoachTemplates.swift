import Foundation

// MARK: - Daily coach: the no-AI message (a small panel of experts)
//
// Pure Foundation (no SwiftUI, no SwiftData) so it is tested with the Linux compiler.
// Builds a useful daily (or weekly) message from the SAME summary that would be sent to
// the AI: yesterday, the last 7 days, and the real wristband / watch signals compared with
// the person's own normal. Used when AI is off, the phone is offline, the allowance is used
// up, the server is not deployed, or the AI answer fails the checks below.
//
// The panel: Nutritionist, Strength coach, Sleep and recovery coach, Wellness note
// (always defers to the person's own doctor), Habit coach, plus ONE team summary.
// Voice: warm, short, positive, no red, no scary words. Always "Estimate, not medical."

enum DailyCoachRole: String, CaseIterable, Codable {
    case nutritionist, strength, sleep, wellness, habit

    /// English title (the app translates it with Tr.t / the catalog).
    var title: String {
        switch self {
        case .nutritionist: return Tr.t("Nutritionist")
        case .strength: return Tr.t("Strength coach")
        case .sleep: return Tr.t("Sleep and recovery coach")
        case .wellness: return Tr.t("Wellness note (not a doctor)")
        case .habit: return Tr.t("Habit coach")
        }
    }
    /// Loose match for names a model may use ("Sleep and recovery coach", "sleep_recovery", ...).
    static func from(_ text: String) -> DailyCoachRole? {
        let r = text.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { r.contains($0) } }
        if has(["nutri", "food", "diet"]) { return .nutritionist }
        if has(["strength", "train", "fitness"]) { return .strength }
        if has(["sleep", "recover"]) { return .sleep }
        if has(["well", "doctor", "health"]) { return .wellness }
        if has(["habit", "behav"]) { return .habit }
        return nil
    }
    var icon: String {
        switch self {
        case .nutritionist: return "fork.knife"
        case .strength: return "figure.strengthtraining.traditional"
        case .sleep: return "bed.double"
        case .wellness: return "stethoscope"
        case .habit: return "checkmark.seal"
        }
    }
}

/// Reads what a model returns: code fences, text around the JSON, a plain object.
enum AIJSON {
    static func object(_ text: String) -> [String: Any]? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            if let nl = t.firstIndex(of: "\n") { t = String(t[t.index(after: nl)...]) }
            if t.hasSuffix("```") { t = String(t.dropLast(3)) }
            t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func parse(_ x: String) -> [String: Any]? {
            guard let d = x.data(using: .utf8) else { return nil }
            return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        }
        if let o = parse(t) { return o }
        if let a = t.firstIndex(of: "{"), let b = t.lastIndex(of: "}"), a < b { return parse(String(t[a...b])) }
        return nil
    }
    static func string(_ v: Any?, _ max: Int) -> String? {
        guard let v = v as? String else { return nil }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : String(t.prefix(max))
    }
}

struct DailyCoachExpert: Codable, Equatable {
    var role: DailyCoachRole
    var note: String
}

struct DailyCoachMessage: Codable, Equatable {
    var headline: String
    var wins: [String]
    /// "Team summary: do this today". One thing.
    var focus: String
    var experts: [DailyCoachExpert]
    var question: String
    /// "ai" or "rules".
    var source: String = "rules"

    func note(_ role: DailyCoachRole) -> String { experts.first { $0.role == role }?.note ?? "" }

    // MARK: Server JSON -> message (length caps again on the phone)

    /// Tolerant on SHAPE (code fences, text around the JSON, other key names, a panel with
    /// missing experts), strict on SAFETY (a sentence with a banned word is dropped, not the whole
    /// answer). Anything missing is taken from `fill` (the rule-based note), so a good answer is
    /// never thrown away because one field is missing. Nil only when nothing usable is left.
    static func fromServerJSON(_ text: String, fill: DailyCoachMessage? = nil) -> DailyCoachMessage? {
        guard let o = AIJSON.object(text) else { return nil }
        func clean(_ keys: [String], _ max: Int) -> String? {
            for k in keys {
                if let t = AIJSON.string(o[k], max), !DailyCoachTemplates.containsBannedWord(t) { return t }
            }
            return nil
        }
        let h = clean(["headline", "title"], 80)
        let f = clean(["team_summary", "teamSummary", "focus", "summary"], 160)
        let q = clean(["question_for_tomorrow", "questionForTomorrow", "question"], 120)
        var items: [[String: Any]] = []
        if let a = (o["panel"] as? [[String: Any]]) ?? (o["experts"] as? [[String: Any]]) {
            items = a
        } else if let d = o["panel"] as? [String: Any] {
            for (k, v) in d {
                if let t = v as? String { items.append(["role": k, "note": t]) }
                else if var m = v as? [String: Any] { m["role"] = k; items.append(m) }
            }
        }
        var found: [DailyCoachRole: String] = [:]
        for item in items {
            let roleText = (item["role"] as? String) ?? (item["name"] as? String) ?? (item["expert"] as? String) ?? ""
            guard let role = DailyCoachRole.from(roleText), found[role] == nil else { continue }
            for k in ["note", "text", "advice", "message"] {
                if let t = AIJSON.string(item[k], 260), !DailyCoachTemplates.containsBannedWord(t) { found[role] = t; break }
            }
        }
        if h == nil && f == nil && found.isEmpty { return nil }
        let wins = ((o["wins"] as? [Any]) ?? []).compactMap { AIJSON.string($0, 120) }
            .filter { !DailyCoachTemplates.containsBannedWord($0) }.prefix(2)
        var experts: [DailyCoachExpert] = []
        for role in DailyCoachRole.allCases {
            if let n = found[role] { experts.append(DailyCoachExpert(role: role, note: n)) }
            else if let n = fill?.experts.first(where: { $0.role == role }) { experts.append(n) }
        }
        return DailyCoachMessage(headline: h ?? fill?.headline ?? "", wins: Array(wins),
                                 focus: f ?? fill?.focus ?? "", experts: experts,
                                 question: q ?? fill?.question ?? "", source: "ai")
    }

    static func answerFromServerJSON(_ text: String) -> String? {
        guard let o = AIJSON.object(text) else { return nil }
        for k in ["answer", "text", "reply"] {
            if let t = AIJSON.string(o[k], 400), !DailyCoachTemplates.containsBannedWord(t) { return t }
        }
        return nil
    }

    var allText: String {
        ([headline, focus, question] + experts.map { $0.note } + wins).joined(separator: " ")
    }
}

/// The preset follow-up questions (no free chat).
enum DailyCoachQuestion: String, CaseIterable, Identifiable {
    case eat, train, recover, why, tomorrow
    var id: String { rawValue }
    var title: String {
        switch self {
        case .eat: return Tr.t("What should I eat today?")
        case .train: return Tr.t("Should I train today?")
        case .recover: return Tr.t("How can I recover better?")
        case .why: return Tr.t("Why this focus?")
        case .tomorrow: return Tr.t("One small win for tomorrow?")
        }
    }
}

enum DailyCoachTemplates {

    typealias Translate = (String) -> String

    // MARK: Words we never show (also checked on AI answers)

    static let bannedStems = ["lapse", "danger", "optimal", "immediately", "overreaching", "risk", "safe"]

    static func containsBannedWord(_ text: String) -> Bool {
        let words = text.lowercased().split(whereSeparator: { !$0.isLetter })
        for w in words {
            for stem in bannedStems where w.hasPrefix(stem) { return true }
        }
        return false
    }

    // MARK: Daily

    static func daily(_ s: DailyCoachSummary, tr: Translate = { $0 }) -> DailyCoachMessage {
        DailyCoachMessage(
            headline: headline(s, tr),
            wins: wins(s, tr, weekly: false),
            focus: focus(s, tr),
            experts: panel(s, tr),
            question: question(s, tr),
            source: "rules")
    }

    // MARK: Weekly (Sunday)

    static func weekly(_ s: DailyCoachSummary, tr: Translate = { $0 }) -> DailyCoachMessage {
        let gym = Int(s.last7["gymDays"] ?? 0)
        let sleep = s.last7["sleepHours"] ?? s.wearable.signals["sleepHours"]?.last7
        let focusText: String
        if s.isEmpty {
            focusText = tr("Log a little each day next week. Then your summary gets sharper.")
        } else if gym < 3 {
            focusText = fmt(tr("Aim for %lld training days next week."), min(3, gym + 1))
        } else if let sl = sleep, sl < 7 {
            focusText = tr("Move your bedtime 20 minutes earlier next week.")
        } else if proteinLow(s) {
            focusText = tr("Add one protein-rich snack each day next week.")
        } else {
            focusText = tr("Repeat what worked this week. Steady beats perfect.")
        }
        return DailyCoachMessage(
            headline: s.isEmpty ? tr("Your week is just starting") : tr("Your week in short"),
            wins: wins(s, tr, weekly: true),
            focus: focusText,
            experts: panel(s, tr),
            question: tr("What felt best this week?"),
            source: "rules")
    }

    // MARK: Follow-up answers without AI

    static func answer(_ q: DailyCoachQuestion, message m: DailyCoachMessage, tr: Translate = { $0 }) -> String {
        switch q {
        case .eat: return m.note(.nutritionist)
        case .train: return m.note(.strength)
        case .recover: return m.note(.sleep)
        case .why: return tr("Today's focus comes from your sleep, recovery, food and movement. It is the one step that helps most right now.")
        case .tomorrow: return tr("A small win for tomorrow:") + " " + m.focus
        }
    }

    // MARK: Pieces

    private static func fmt(_ format: String, _ args: CVarArg...) -> String {
        String(format: format, arguments: args)
    }

    private static func sleepYesterday(_ s: DailyCoachSummary) -> Double? {
        s.yesterday["sleepHours"] ?? s.wearable.signals["sleepHours"].map { $0.last7 }
    }
    private static func lowBand(_ s: DailyCoachSummary) -> Bool { s.recoveryBand == "low" }

    /// The body shows signs of strain: resting heart rate above the person's own normal AND
    /// (sleep below normal, breathing above normal, or HRV below normal).
    static func strain(_ s: DailyCoachSummary) -> Bool {
        let w = s.wearable
        guard w.state("restingHR") == "above" else { return false }
        return w.state("sleepHours") == "below" || w.state("respiratoryRate") == "above" || w.state("hrv") == "below"
    }

    private static func proteinLow(_ s: DailyCoachSummary) -> Bool {
        guard let target = s.targets["proteinTargetG"], target > 0,
              let p = s.last7["proteinG"] ?? s.yesterday["proteinG"] else { return false }
        return p < target * 0.85
    }

    static func headline(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.isEmpty { return tr("Welcome. Log one thing today and I will start.") }
        if s.flareDay || lowBand(s) { return tr("A gentle day helps you rebuild") }
        if strain(s) { return tr("Your body asks for a calmer day") }
        if s.recoveryBand == "high" { return tr("You look ready for a good day") }
        return tr("A steady day. Small steps add up.")
    }

    static func wins(_ s: DailyCoachSummary, _ tr: Translate, weekly: Bool) -> [String] {
        var out: [String] = []
        let gym = Int(s.last7["gymDays"] ?? 0)
        let gymPrev = Int(s.prior7["gymDays"] ?? 0)
        if gym >= 1 && gym >= gymPrev { out.append(fmt(tr("You trained on %lld days this week."), gym)) }
        let sleepAvg = s.last7["sleepHours"] ?? s.wearable.signals["sleepHours"]?.last7
        if let sl = sleepAvg, sl >= 7 { out.append(fmt(tr("Your sleep averaged about %@. Solid base."), DurationText.hm(sl))) }
        if let b = s.wearable.bedtimeConsistencyMin, b <= 30 {
            out.append(fmt(tr("Your bedtime is steady, within about %lld minutes. That helps recovery."), Int(b)))
        }
        if s.wearable.state("restingHR") == "below" { out.append(tr("Your resting heart rate is lower than your own normal. A good sign.")) }
        if let t = s.targets["proteinTargetG"], t > 0, let p = s.yesterday["proteinG"], p >= t * 0.9 {
            out.append(tr("You reached your protein yesterday."))
        }
        if let t = s.targets["waterTargetMl"], t > 0, let w = s.yesterday["waterMl"], w >= t * 0.9 {
            out.append(tr("You drank well yesterday."))
        }
        let steps = s.yesterday["steps"] ?? s.wearable.signals["steps"]?.last7
        if let st = steps, st >= 7000 { out.append(fmt(tr("About %lld steps yesterday. Nice movement."), Int(st))) }
        if let f = s.last7["foodLoggedDays"], f >= 5 { out.append(fmt(tr("You logged food on %lld of 7 days. Consistency counts."), Int(f))) }
        if !weekly, (s.yesterday["sessions"] ?? 0) > 0 { out.append(tr("You trained yesterday. Well done.")) }
        if out.isEmpty { out.append(tr("You showed up. That is the habit that matters.")) }
        return Array(out.prefix(2))
    }

    /// Team summary: the ONE thing to do today.
    static func focus(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.isEmpty { return tr("Log your sleep, a meal or a walk today. One log is enough.") }
        if s.flareDay { return tr("Keep today gentle: easy movement and plenty of rest. If pain lasts, see your doctor.") }
        if strain(s) { return tr("Your body shows signs of strain. Keep training light today and go to bed early.") }
        if let sl = sleepYesterday(s), sl < 6 { return tr("Aim for an earlier night tonight. Even 30 minutes helps.") }
        if lowBand(s) { return tr("Keep today light: a walk or easy stretching, and let your body catch up.") }
        if s.deloadActive { return tr("Enjoy your lighter week. Keep weights easy and focus on good form.") }
        if let t = s.targets["proteinTargetG"], t > 0, let p = s.yesterday["proteinG"], p < t * 0.75 {
            return tr("Add one protein-rich meal or snack today.")
        }
        if let t = s.targets["waterTargetMl"], t > 0, let w = s.yesterday["waterMl"], w < t * 0.6 {
            return tr("Sip water steadily through the day. Keep a bottle close.")
        }
        let steps = s.yesterday["steps"] ?? s.wearable.signals["steps"]?.last7
        if let st = steps, st < 4000 { return tr("Take a 10-minute walk after a meal.") }
        if (s.last7["gymDays"] ?? 0) == 0 && !s.last7.isEmpty { return tr("Book one short session today. Twenty minutes is enough.") }
        return tr("Keep your routine going. Steady days build results.")
    }

    static func panel(_ s: DailyCoachSummary, _ tr: Translate) -> [DailyCoachExpert] {
        [DailyCoachExpert(role: .nutritionist, note: nutritionTip(s, tr)),
         DailyCoachExpert(role: .strength, note: trainingTip(s, tr)),
         DailyCoachExpert(role: .sleep, note: sleepNote(s, tr)),
         DailyCoachExpert(role: .wellness, note: wellnessNote(s, tr)),
         DailyCoachExpert(role: .habit, note: habitNote(s, tr))]
    }

    static func nutritionTip(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if (s.last7["foodLoggedDays"] ?? 0) < 3 && !s.last7.isEmpty {
            return tr("Log your meals for a few days and I can give sharper food ideas.")
        }
        if let t = s.targets["proteinTargetG"], t > 0, proteinLow(s) {
            let perMeal = max(5, DailyCoachRound.nearest(t / 4, 5))
            return fmt(tr("Spread protein across your meals. Around %lld g per meal gets you to your target."), Int(perMeal))
        }
        if s.wearable.state("activeEnergy") == "above" && s.goal != "fatLoss" {
            return tr("You are more active than your normal. Eat enough: add carbs and protein around training.")
        }
        if let t = s.targets["waterTargetMl"], t > 0, let w = s.last7["waterMl"], w < t * 0.7 {
            return tr("Drink a glass of water with each meal.")
        }
        if s.goal == "fatLoss" { return tr("Keep meals simple and filling: protein, vegetables and a slow carb.") }
        return tr("Eat regular meals with protein at each one, and drink water through the day.")
    }

    static func trainingTip(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.flareDay || lowBand(s) || strain(s) { return tr("Choose easy movement today: walking, mobility or a light stretch.") }
        if s.deloadActive { return tr("Lighter week: finish each set with a few reps left in the tank.") }
        if let so = s.yesterday["soreness1to5"], so >= 4 { return tr("Your muscles feel sore. Train a different area or go lighter today.") }
        let gym = Int(s.last7["gymDays"] ?? 0)
        if gym >= 5 { return tr("You have trained a lot. Plan one full rest day this week.") }
        if s.recoveryBand == "high" && gym < 3 { return tr("You look ready. A solid session today fits well.") }
        return tr("Stay with your plan. Add a little weight or one rep when it feels smooth.")
    }

    static func sleepNote(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        let w = s.wearable
        if sleepYesterday(s) == nil && w.missing.contains("sleepHours") {
            return tr("I could not read your sleep yet. Check that sleep is shared with Apple Health, or log it in Paya.")
        }
        if w.state("sleepHours") == "below" {
            return tr("Your sleep is shorter than your own normal. Protect tonight: screens off 30 minutes earlier.")
        }
        if let b = w.bedtimeConsistencyMin, b > 45 {
            return fmt(tr("Your bedtime moves around by about %lld minutes. A steadier bedtime improves sleep quality."), Int(b))
        }
        if let d = w.deepSharePct, d < 10 {
            return tr("Deep sleep looks light on your wristband. A cool, dark room and no late caffeine can help.")
        }
        var t: String
        if let sl = s.last7["sleepHours"], sl < 7 {
            t = tr("Keep a steady bedtime this week. A 20-minute wind-down without screens helps.")
        } else if let st = s.stress, st >= 4 {
            t = tr("Take 5 slow breaths: in for four, out for six. Do it twice today.")
        } else {
            t = tr("Your recovery habits look steady. Keep a regular bedtime and wake time.")
        }
        if s.longTermCondition { t += " " + tr("Your doctor knows you best.") }
        return t
    }

    /// Always gentle, never a diagnosis. The card also shows "Your own doctor has the final say."
    static func wellnessNote(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.flareDay {
            return tr("Today looks like a day for rest and gentle movement. If pain or tiredness lasts, tell your own doctor.")
        }
        if strain(s) {
            return tr("Your resting heart rate is above your normal while sleep or breathing also moved. That often follows poor sleep, stress or a cold. Rest, drink water, and tell your own doctor if you feel unwell or it lasts.")
        }
        if s.wearable.signals.isEmpty {
            return tr("I have no wristband readings to look at yet, so this note stays general. If something feels wrong, ask your own doctor.")
        }
        return tr("Nothing in your numbers stands out today. If something feels wrong, trust that feeling and ask your own doctor.")
    }

    static func habitNote(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if (s.last7["foodLoggedDays"] ?? 0) < 3 { return tr("Log one meal right after you eat today. Two taps is enough.") }
        if s.yesterday["sleepHours"] == nil && s.wearable.signals["sleepHours"] == nil {
            return tr("Pick one cue: after your morning drink, check your sleep. Small and daily beats big and rare.")
        }
        return tr("Do today's team summary first, before anything else. Then the day is already a win.")
    }

    static func question(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.yesterday["sleepHours"] == nil && s.wearable.signals["sleepHours"] == nil { return tr("How did you sleep last night?") }
        if s.yesterday["energy1to3"] == nil { return tr("How is your energy today, from 1 to 3?") }
        if s.yesterday["waterMl"] == nil { return tr("Will you log your water today?") }
        return tr("What is one thing that would make today easier?")
    }
}
