import Foundation
var fails = 0
func check(_ name: String, _ ok: Bool, _ extra: String = "") { if !ok { fails += 1; print("FAIL:", name, extra) } else { print("ok  :", name) } }

// --- rounding ---
check("sleep 7.26 -> 7.5", DailyCoachRound.nearest(7.26, 0.5) == 7.5)
check("sleep 7.2 -> 7.0", DailyCoachRound.nearest(7.2, 0.5) == 7.0)
check("steps 8240 -> 8000", DailyCoachRound.nearest(8240, 500) == 8000)
check("steps 8260 -> 8500", DailyCoachRound.nearest(8260, 500) == 8500)
check("protein 143 -> 145", DailyCoachRound.nearest(143, 5) == 145)
check("calories 2178 -> 2200", DailyCoachRound.nearest(2178, 50) == 2200)
check("mean needs 2", DailyCoachRound.mean([3]) == nil && DailyCoachRound.mean([2, 4]) == 3)

// --- build ---
var raw = DailyCoachRaw()
raw.language = "az"; raw.goal = "strength"
raw.yesterday = DailyCoachDay(sleepHours: 6.8, steps: 8240, waterMl: 1740, proteinG: 143, calories: 2178, trainingMinutes: 52, sessions: 1, energy: 2.0, soreness: 3.0, foodLogged: true)
func d(sleep: Double?, steps: Int?, food: Bool, sessions: Int, w: Double?) -> DailyCoachDay {
    DailyCoachDay(sleepHours: sleep, steps: steps, waterMl: 1500, proteinG: food ? 140 : nil, calories: food ? 2100 : nil, trainingMinutes: sessions * 50, sessions: sessions, energy: 2, soreness: 2, weightKg: w, foodLogged: food)
}
raw.last7 = [d(sleep: 7, steps: 8000, food: true, sessions: 1, w: 80.4), d(sleep: 7.4, steps: 9000, food: true, sessions: 0, w: nil),
             d(sleep: nil, steps: nil, food: false, sessions: 1, w: 80.2), d(sleep: 6.6, steps: 7000, food: true, sessions: 1, w: nil),
             d(sleep: 7, steps: 7600, food: true, sessions: 0, w: nil), d(sleep: 7, steps: 8000, food: true, sessions: 0, w: nil), d(sleep: 7, steps: 8000, food: true, sessions: 1, w: nil)]
raw.prior7 = [d(sleep: 6, steps: 5000, food: true, sessions: 1, w: 81.0), d(sleep: 6.2, steps: 4800, food: false, sessions: 0, w: 81.2)]
raw.proteinTargetG = 162; raw.calorieTarget = 2210; raw.waterTargetMl = 2000; raw.sleepTargetHours = 8
raw.recoveryBand = "moderate"; raw.stress1to5 = 9
raw.hasCondition = true; raw.shareCondition = false; raw.flareDay = true
raw.injuryFlagCount = 2; raw.supplementCount = 3; raw.cyclePhase = "luteal"
let s = DailyCoachSummary.build(from: raw)
check("language az", s.language == "az")
check("yesterday sleep 7.0", s.yesterday["sleepHours"] == 7.0, "\(s.yesterday)")
check("yesterday steps 8000", s.yesterday["steps"] == 8000)
check("yesterday water 1700", s.yesterday["waterMl"] == 1700)
check("yesterday protein 145", s.yesterday["proteinG"] == 145)
check("yesterday kcal 2200", s.yesterday["calories"] == 2200)
check("yesterday minutes 50", s.yesterday["trainingMinutes"] == 50)
check("last7 gymDays 4", s.last7["gymDays"] == 4, "\(s.last7)")
check("last7 sleep avg 7.0 (6 days)", s.last7["sleepHours"] == 7.0, "\(s.last7["sleepHours"] ?? -1)")
check("last7 foodLoggedDays 6", s.last7["foodLoggedDays"] == 6)
check("last7 minutes 200", s.last7["trainingMinutes"] == 200, "\(s.last7["trainingMinutes"] ?? -1)")
check("prior7 steps avg 4900 -> 5000", s.prior7["steps"] == 5000, "\(s.prior7["steps"] ?? -1)")
check("prior7 protein needs 2 days -> missing", s.prior7["proteinG"] == nil)
check("weight change -0.8", s.last7["weightChangeKg"] == -0.8, "\(s.last7["weightChangeKg"] ?? 99)")
check("target protein 160", s.targets["proteinTargetG"] == 160)
check("target kcal 2200", s.targets["calorieTarget"] == 2200)
check("stress clamped 5", s.stress == 5)
check("condition hidden when not shared", !s.longTermCondition && !s.flareDay)
let p = s.payload()
let flags = p["flags"] as! [String: Any]
check("payload: no longTermCondition key", flags["longTermCondition"] == nil && flags["flareDay"] == nil)
check("payload: cycle + counts", flags["cyclePhase"] as? String == "luteal" && flags["injuryFlagCount"] as? Int == 2)
check("payload has no absolute weight", (p["last7"] as! [String: Double])["weightKg"] == nil)
let text = s.previewText()
check("preview valid JSON text", text.contains("\"sleepHours\" : 7") && !text.lowercased().contains("name"))

var raw2 = raw; raw2.shareCondition = true
let s2 = DailyCoachSummary.build(from: raw2)
let f2 = s2.payload()["flags"] as! [String: Any]
check("shared condition -> boolean only", f2["longTermCondition"] as? Bool == true && f2["flareDay"] as? Bool == true)

let emptyRaw = DailyCoachRaw(last7: (0..<7).map { _ in DailyCoachDay() }, prior7: (0..<7).map { _ in DailyCoachDay() })
check("nothing logged = empty", DailyCoachSummary.build(from: emptyRaw).isEmpty)

// --- templates ---
let m = DailyCoachTemplates.daily(s)
print(m)
check("wins max 2", m.wins.count <= 2 && !m.wins.isEmpty)
check("rules source", m.source == "rules")
let hs = DailyCoachTemplates.daily(DailyCoachSummary.build(from: emptyRaw))
check("empty -> welcome", hs.headline.hasPrefix("Welcome"), hs.headline)

var low = s; low.recoveryBand = "low"; low.yesterday["sleepHours"] = 5.0
let ml = DailyCoachTemplates.daily(low)
check("short sleep -> earlier night focus", ml.focus.contains("earlier night"), ml.focus)
var flare = s2; flare.flareDay = true
let mf = DailyCoachTemplates.daily(flare)
check("flare -> gentle + care team", mf.focus.contains("gentle") && mf.focus.contains("care team"))
check("flare -> doctor line", mf.recoveryTip.contains("doctor"))
check("flare headline gentle", mf.headline.contains("gentle"))
var prot = s; prot.yesterday["proteinG"] = 100
check("low protein focus", DailyCoachTemplates.daily(prot).focus.contains("protein"))
let wk = DailyCoachTemplates.weekly(s)
check("weekly headline", wk.headline == "Your week in short" && wk.question == "What felt best this week?")
check("weekly focus mentions training days", wk.focus.contains("Aim for") || wk.focus.contains("Repeat") || wk.focus.contains("bedtime") || wk.focus.contains("protein"), wk.focus)
var few = s; few.last7["gymDays"] = 1
check("weekly 1 day -> aim for 2", DailyCoachTemplates.weekly(few).focus == "Aim for 2 training days next week.", DailyCoachTemplates.weekly(few).focus)
check("answer eat", DailyCoachTemplates.answer(.eat, message: m) == m.nutritionTip)
check("answer tomorrow", DailyCoachTemplates.answer(.tomorrow, message: m).hasSuffix(m.focus))

// all wording: banned words, 13pt irrelevant, length
let keys = DailyCoachTemplates.allKeysForTests()
print("template strings:", keys.count)
for k in keys { if DailyCoachTemplates.containsBannedWord(k) { check("banned word in: " + k, false) } }
check("no banned words in any template", !keys.contains { DailyCoachTemplates.containsBannedWord($0) })
check("banned: risky", DailyCoachTemplates.containsBannedWord("That is risky."))
check("banned: safely", DailyCoachTemplates.containsBannedWord("Train safely"))
check("not banned: brisk", !DailyCoachTemplates.containsBannedWord("A brisk walk"))
check("headline/tips short", keys.allSatisfy { $0.count <= 130 }, keys.filter { $0.count > 130 }.joined(separator: "|"))

// --- server JSON parsing ---
let good = #"{"headline":"Good morning","wins":["a","b","c"],"focus":"Walk 10 minutes","nutrition_tip":"n","training_tip":"t","recovery_tip":"r","question_for_tomorrow":"q"}"#
let pm = DailyCoachMessage.fromServerJSON(good)
check("parse ok, wins capped at 2", pm?.wins.count == 2 && pm?.source == "ai")
check("parse missing key -> nil", DailyCoachMessage.fromServerJSON(#"{"headline":"x"}"#) == nil)
check("parse banned word -> nil", DailyCoachMessage.fromServerJSON(good.replacingOccurrences(of: "Walk 10 minutes", with: "Stay safe")) == nil)
check("answer parse", DailyCoachMessage.answerFromServerJSON(#"{"answer":"Eat eggs."}"#) == "Eat eggs.")
check("garbage -> nil", DailyCoachMessage.fromServerJSON("not json") == nil)

print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
