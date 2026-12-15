import Foundation

// MARK: - Daily coach: the no-AI message
//
// Pure Foundation (no SwiftUI, no SwiftData) so it is tested with the Linux compiler.
// Builds a useful daily (or weekly) message from the SAME summary that would be sent to
// the AI. Used when AI is off, the phone is offline, the AI allowance is used up, the
// server is not deployed, or the AI answer fails the checks below.
//
// Rules of the voice: warm, short, positive, no red, no scary words. The card always
// shows "Estimate, not medical."

struct DailyCoachMessage: Codable, Equatable {
    var headline: String
    var wins: [String]
    var focus: String
    var nutritionTip: String
    var trainingTip: String
    var recoveryTip: String
    var question: String
    /// "ai" or "rules".
    var source: String = "rules"

    // MARK: Server JSON -> message (length caps again on the phone)

    static func fromServerJSON(_ text: String) -> DailyCoachMessage? {
        guard let data = text.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func s(_ k: String, _ max: Int) -> String? {
            guard let v = o[k] as? String else { return nil }
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : String(t.prefix(max))
        }
        guard let h = s("headline", 80), let f = s("focus", 160), let n = s("nutrition_tip", 220),
              let t = s("training_tip", 220), let r = s("recovery_tip", 220), let q = s("question_for_tomorrow", 120)
        else { return nil }
        let wins = ((o["wins"] as? [Any]) ?? []).compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.prefix(2).map { String($0.prefix(120)) }
        let m = DailyCoachMessage(headline: h, wins: Array(wins), focus: f, nutritionTip: n,
                                  trainingTip: t, recoveryTip: r, question: q, source: "ai")
        return DailyCoachTemplates.containsBannedWord(m.allText) ? nil : m
    }

    static func answerFromServerJSON(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let a = (o["answer"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty else { return nil }
        let t = String(a.prefix(400))
        return DailyCoachTemplates.containsBannedWord(t) ? nil : t
    }

    var allText: String {
        ([headline, focus, nutritionTip, trainingTip, recoveryTip, question] + wins).joined(separator: " ")
    }
}

/// The preset follow-up questions (no free chat).
enum DailyCoachQuestion: String, CaseIterable, Identifiable {
    case eat, train, recover, why, tomorrow
    var id: String { rawValue }
    var title: String {
        switch self {
        case .eat: return "What should I eat today?"
        case .train: return "Should I train today?"
        case .recover: return "How can I recover better?"
        case .why: return "Why this focus?"
        case .tomorrow: return "One small win for tomorrow?"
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
            nutritionTip: nutritionTip(s, tr),
            trainingTip: trainingTip(s, tr),
            recoveryTip: recoveryTip(s, tr),
            question: question(s, tr),
            source: "rules")
    }

    // MARK: Weekly (Sunday)

    static func weekly(_ s: DailyCoachSummary, tr: Translate = { $0 }) -> DailyCoachMessage {
        let gym = Int(s.last7["gymDays"] ?? 0)
        let sleep = s.last7["sleepHours"]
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
            nutritionTip: nutritionTip(s, tr),
            trainingTip: trainingTip(s, tr),
            recoveryTip: recoveryTip(s, tr),
            question: tr("What felt best this week?"),
            source: "rules")
    }

    // MARK: Follow-up answers without AI

    static func answer(_ q: DailyCoachQuestion, message m: DailyCoachMessage, tr: Translate = { $0 }) -> String {
        switch q {
        case .eat: return m.nutritionTip
        case .train: return m.trainingTip
        case .recover: return m.recoveryTip
        case .why: return tr("Today's focus comes from your sleep, recovery, food and movement. It is the one step that helps most right now.")
        case .tomorrow: return tr("A small win for tomorrow:") + " " + m.focus
        }
    }

    // MARK: Pieces

    private static func fmt(_ format: String, _ args: CVarArg...) -> String {
        String(format: format, arguments: args)
    }

    private static func sleepYesterday(_ s: DailyCoachSummary) -> Double? { s.yesterday["sleepHours"] }
    private static func lowBand(_ s: DailyCoachSummary) -> Bool { s.recoveryBand == "low" }

    private static func proteinLow(_ s: DailyCoachSummary) -> Bool {
        guard let target = s.targets["proteinTargetG"], target > 0,
              let p = s.last7["proteinG"] ?? s.yesterday["proteinG"] else { return false }
        return p < target * 0.85
    }

    static func headline(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.isEmpty { return tr("Welcome. Log one thing today and I will start.") }
        if s.flareDay || lowBand(s) { return tr("A gentle day helps you rebuild") }
        if s.recoveryBand == "high" { return tr("You look ready for a good day") }
        return tr("A steady day. Small steps add up.")
    }

    static func wins(_ s: DailyCoachSummary, _ tr: Translate, weekly: Bool) -> [String] {
        var out: [String] = []
        let gym = Int(s.last7["gymDays"] ?? 0)
        let gymPrev = Int(s.prior7["gymDays"] ?? 0)
        if gym >= 1 && gym >= gymPrev { out.append(fmt(tr("You trained on %lld days this week."), gym)) }
        if let sl = s.last7["sleepHours"], sl >= 7 { out.append(fmt(tr("Your sleep averaged about %.1f hours. Solid base."), sl)) }
        if let t = s.targets["proteinTargetG"], t > 0, let p = s.yesterday["proteinG"], p >= t * 0.9 {
            out.append(tr("You reached your protein yesterday."))
        }
        if let t = s.targets["waterTargetMl"], t > 0, let w = s.yesterday["waterMl"], w >= t * 0.9 {
            out.append(tr("You drank well yesterday."))
        }
        if let st = s.yesterday["steps"], st >= 7000 { out.append(fmt(tr("About %lld steps yesterday. Nice movement."), Int(st))) }
        if let f = s.last7["foodLoggedDays"], f >= 5 { out.append(fmt(tr("You logged food on %lld of 7 days. Consistency counts."), Int(f))) }
        if !weekly, (s.yesterday["sessions"] ?? 0) > 0 { out.append(tr("You trained yesterday. Well done.")) }
        if out.isEmpty { out.append(tr("You showed up. That is the habit that matters.")) }
        return Array(out.prefix(2))
    }

    static func focus(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.isEmpty { return tr("Log your sleep, a meal or a walk today. One log is enough.") }
        if s.flareDay { return tr("Keep today gentle: easy movement and plenty of rest. If it stays hard, talk with your care team.") }
        if let sl = sleepYesterday(s), sl < 6 { return tr("Aim for an earlier night tonight. Even 30 minutes helps.") }
        if lowBand(s) { return tr("Keep today light: a walk or easy stretching, and let your body catch up.") }
        if s.deloadActive { return tr("Enjoy your lighter week. Keep weights easy and focus on good form.") }
        if let t = s.targets["proteinTargetG"], t > 0, let p = s.yesterday["proteinG"], p < t * 0.75 {
            return tr("Add one protein-rich meal or snack today.")
        }
        if let t = s.targets["waterTargetMl"], t > 0, let w = s.yesterday["waterMl"], w < t * 0.6 {
            return tr("Sip water steadily through the day. Keep a bottle close.")
        }
        if let st = s.yesterday["steps"], st < 4000 { return tr("Take a 10-minute walk after a meal.") }
        if (s.last7["gymDays"] ?? 0) == 0 && !s.last7.isEmpty { return tr("Book one short session today. Twenty minutes is enough.") }
        return tr("Keep your routine going. Steady days build results.")
    }

    static func nutritionTip(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if (s.last7["foodLoggedDays"] ?? 0) < 3 && !s.last7.isEmpty {
            return tr("Log your meals for a few days and I can give sharper food ideas.")
        }
        if let t = s.targets["proteinTargetG"], t > 0, proteinLow(s) {
            let perMeal = max(5, DailyCoachRound.nearest(t / 4, 5))
            return fmt(tr("Spread protein across your meals. Around %lld g per meal gets you to your target."), Int(perMeal))
        }
        if let t = s.targets["waterTargetMl"], t > 0, let w = s.last7["waterMl"], w < t * 0.7 {
            return tr("Drink a glass of water with each meal.")
        }
        if s.goal == "fatLoss" { return tr("Keep meals simple and filling: protein, vegetables and a slow carb.") }
        return tr("Eat regular meals with protein at each one, and drink water through the day.")
    }

    static func trainingTip(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.flareDay || lowBand(s) { return tr("Choose easy movement today: walking, mobility or a light stretch.") }
        if s.deloadActive { return tr("Lighter week: finish each set with a few reps left in the tank.") }
        if let so = s.yesterday["soreness1to5"], so >= 4 { return tr("Your muscles feel sore. Train a different area or go lighter today.") }
        let gym = Int(s.last7["gymDays"] ?? 0)
        if gym >= 5 { return tr("You have trained a lot. Plan one full rest day this week.") }
        if s.recoveryBand == "high" && gym < 3 { return tr("You look ready. A solid session today fits well.") }
        return tr("Stay with your plan. Add a little weight or one rep when it feels smooth.")
    }

    static func recoveryTip(_ s: DailyCoachSummary, _ tr: Translate) -> String {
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

    static func question(_ s: DailyCoachSummary, _ tr: Translate) -> String {
        if s.yesterday["sleepHours"] == nil { return tr("How did you sleep last night?") }
        if s.yesterday["energy1to3"] == nil { return tr("How is your energy today, from 1 to 3?") }
        if s.yesterday["waterMl"] == nil { return tr("Will you log your water today?") }
        return tr("What is one thing that would make today easier?")
    }

    /// Every English sentence this file can produce (used by the Linux test to check wording).
    static func allKeysForTests() -> [String] {
        var seen = Set<String>(); var order: [String] = []
        let spy: Translate = { if seen.insert($0).inserted { order.append($0) }; return $0 }
        var rich = DailyCoachSummary()
        rich.yesterday = ["sleepHours": 7, "steps": 8000, "waterMl": 2000, "proteinG": 150, "sessions": 1, "soreness1to5": 4, "energy1to3": 2]
        rich.last7 = ["sleepHours": 7.5, "gymDays": 4, "foodLoggedDays": 6, "waterMl": 1000, "proteinG": 100]
        rich.prior7 = ["gymDays": 2]
        rich.targets = ["proteinTargetG": 160, "waterTargetMl": 2000]
        rich.longTermCondition = true
        _ = daily(rich, tr: spy); _ = weekly(rich, tr: spy)
        var poor = rich
        poor.yesterday = ["sleepHours": 5, "steps": 3000, "waterMl": 500, "proteinG": 60]
        poor.last7 = ["sleepHours": 6, "gymDays": 0, "foodLoggedDays": 1]
        poor.flareDay = true; poor.recoveryBand = "low"; poor.stress = 4; poor.goal = "fatLoss"
        _ = daily(poor, tr: spy); _ = weekly(poor, tr: spy)
        var mid = rich
        mid.recoveryBand = "high"; mid.deloadActive = true; mid.last7["gymDays"] = 2; mid.last7["sleepHours"] = 6.5
        mid.yesterday = ["steps": 3000, "waterMl": 800, "proteinG": 100]
        mid.last7["foodLoggedDays"] = 6; mid.last7["waterMl"] = 900
        _ = daily(mid, tr: spy); _ = weekly(mid, tr: spy)
        var mid2 = rich
        mid2.yesterday = ["steps": 5000]; mid2.last7["gymDays"] = 5; mid2.last7["proteinG"] = 100
        _ = daily(mid2, tr: spy)
        var mid3 = rich; mid3.recoveryBand = "high"; mid3.last7["gymDays"] = 2; mid3.yesterday = [:]
        mid3.last7["foodLoggedDays"] = 6; mid3.last7["proteinG"] = 150; mid3.last7["waterMl"] = 1900; mid3.last7["sleepHours"] = 7.5
        mid3.longTermCondition = false; mid3.stress = 2
        _ = daily(mid3, tr: spy)
        var mid4 = mid3; mid4.last7["sleepHours"] = 7.5; mid4.stress = 4
        _ = daily(mid4, tr: spy)
        var e = DailyCoachSummary(); _ = daily(e, tr: spy); _ = weekly(e, tr: spy)
        e.yesterday = ["steps": 9000]; e.last7 = ["gymDays": 1]; e.goal = "fatLoss"
        _ = daily(e, tr: spy)
        let m = daily(rich)
        for q in DailyCoachQuestion.allCases { _ = answer(q, message: m, tr: spy) }
        return order
    }
}
