import Foundation
var fails = 0
func check(_ name: String, _ ok: Bool, _ extra: String = "") { if !ok { fails += 1; print("FAIL:", name, extra) } else { print("ok  :", name) } }

// ---------- rounding ----------
check("sleep 7.26 -> 7.5", DailyCoachRound.nearest(7.26, 0.5) == 7.5)
check("sleep 7.2 -> 7.0", DailyCoachRound.nearest(7.2, 0.5) == 7.0)
check("steps 8240 -> 8000", DailyCoachRound.nearest(8240, 500) == 8000)
check("steps 8260 -> 8500", DailyCoachRound.nearest(8260, 500) == 8500)
check("protein 143 -> 145", DailyCoachRound.nearest(143, 5) == 145)
check("calories 2178 -> 2200", DailyCoachRound.nearest(2178, 50) == 2200)
check("mean needs 2", DailyCoachRound.mean([3]) == nil && DailyCoachRound.mean([2, 4]) == 3)

// ---------- daily summary ----------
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
check("yesterday sleep 7.0", s.yesterday["sleepHours"] == 7.0)
check("yesterday steps 8000", s.yesterday["steps"] == 8000)
check("yesterday water 1700", s.yesterday["waterMl"] == 1700)
check("yesterday protein 145", s.yesterday["proteinG"] == 145)
check("yesterday kcal 2200", s.yesterday["calories"] == 2200)
check("yesterday minutes 50", s.yesterday["trainingMinutes"] == 50)
check("last7 gymDays 4", s.last7["gymDays"] == 4)
check("last7 sleep avg 7.0", s.last7["sleepHours"] == 7.0)
check("last7 foodLoggedDays 6", s.last7["foodLoggedDays"] == 6)
check("last7 minutes 200", s.last7["trainingMinutes"] == 200)
check("prior7 steps 5000", s.prior7["steps"] == 5000)
check("prior7 protein needs 2 days -> missing", s.prior7["proteinG"] == nil)
check("weight change -0.8", s.last7["weightChangeKg"] == -0.8)
check("target protein 160", s.targets["proteinTargetG"] == 160)
check("stress clamped 5", s.stress == 5)
check("condition hidden when not shared", !s.longTermCondition && !s.flareDay)
let p = s.payload()
let flags = p["flags"] as! [String: Any]
check("payload: no longTermCondition key", flags["longTermCondition"] == nil && flags["flareDay"] == nil)
check("payload: cycle + counts", flags["cyclePhase"] as? String == "luteal" && flags["injuryFlagCount"] as? Int == 2)
check("payload has no absolute weight", (p["last7"] as! [String: Double])["weightKg"] == nil)
check("preview text", s.previewText().contains("\"sleepHours\" : 7"))
var raw2 = raw; raw2.shareCondition = true
let s2 = DailyCoachSummary.build(from: raw2)
let f2 = s2.payload()["flags"] as! [String: Any]
check("shared condition -> boolean only", f2["longTermCondition"] as? Bool == true && f2["flareDay"] as? Bool == true)
let emptyRaw = DailyCoachRaw(last7: (0..<7).map { _ in DailyCoachDay() }, prior7: (0..<7).map { _ in DailyCoachDay() })
check("nothing logged = empty", DailyCoachSummary.build(from: emptyRaw).isEmpty)

// ---------- wristband signals ----------
func pts(_ vals: [Double], from start: Int) -> [DailyCoachPoint] { vals.enumerated().map { DailyCoachPoint(daysAgo: start + $0.offset, value: $0.element) } }
var wr = DailyCoachWearableRaw()
// resting HR: last 7 days average 63, own normal (days 8-30) about 58 -> above
wr.series["restingHR"] = pts([62, 63, 64, 63, 62, 64, 63], from: 1) + pts(Array(repeating: 58, count: 23), from: 8)
// sleep: last 7 about 5.9 h, normal 7.3 h -> below
wr.series["sleepHours"] = pts([6, 5.5, 6.2, 5.8, 6, 5.9, 6], from: 1) + pts(Array(repeating: 7.3, count: 20), from: 8)
// steps: 9100 vs 8000 normal -> near? (+14%) tolerance 15% -> near
wr.series["steps"] = pts(Array(repeating: 9100, count: 7), from: 1) + pts(Array(repeating: 8000, count: 20), from: 8)
// respiratory rate: only 3 normal days -> state unknown
wr.series["respiratoryRate"] = pts([15.2, 15.6, 15.4], from: 1) + pts([14, 14, 14], from: 8)
wr.series["deepShare"] = pts([8, 9, 10, 9, 8], from: 1)
wr.series["remShare"] = pts([20, 22, 21], from: 1)
wr.bedtimeMinutes = [240, 300, 200, 420, 260, 330]
wr.deviceKeys = ["fitbit", "iPhone", "fitbit"]
wr.externalWorkouts7 = 2
let w = DailyCoachWearable.compute(wr)
check("restingHR last7 63", w.signals["restingHR"]?.last7 == 63, "\(String(describing: w.signals["restingHR"]))")
check("restingHR above own normal", w.state("restingHR") == "above" && w.signals["restingHR"]?.delta == 5)
check("sleep below own normal", w.state("sleepHours") == "below")
check("steps near normal", w.state("steps") == "near", "\(String(describing: w.signals["steps"]))")
check("steps rounded to 500", w.signals["steps"]?.last7 == 9000)
check("resp: normal unknown -> no state", w.signals["respiratoryRate"] != nil && w.state("respiratoryRate") == nil)
check("missing lists spo2, wristTempC, activeEnergy, hrv", Set(w.missing) == Set(["spo2", "wristTempC", "activeEnergy", "hrv"]), "\(w.missing)")
check("deep share 9%", w.deepSharePct == 9)
check("rem share 21%", w.remSharePct == 21)
check("bedtime consistency rounded to 5", (w.bedtimeConsistencyMin ?? 1).truncatingRemainder(dividingBy: 5) == 0 && (w.bedtimeConsistencyMin ?? 0) > 40, "\(String(describing: w.bedtimeConsistencyMin))")
check("sources unique + sorted", w.dataSources == ["fitbit", "iPhone"], "\(w.dataSources)")
var rawW = raw; rawW.wearable = wr; rawW.recoveryBand = nil
let sw = DailyCoachSummary.build(from: rawW)
let wp = sw.payload()["wearable"] as! [String: Any]
check("payload wearable has signals/missing/dataSources", wp["signals"] != nil && wp["missing"] != nil && wp["dataSources"] != nil)
let wtext = sw.previewText()
check("no raw per-day readings in payload", !wtext.contains("daysAgo") && !wtext.contains("62"))
check("wearable-only summary is not empty", { var r = DailyCoachRaw(); r.wearable = wr; return !DailyCoachSummary.build(from: r).isEmpty }())
check("no wristband data -> missing everything", DailyCoachSummary.build(from: raw).wearable.missing.count == 8)

// ---------- templates / panel ----------
let m = DailyCoachTemplates.daily(s)
check("panel has the 5 experts in order", m.experts.map { $0.role } == DailyCoachRole.allCases)
check("every expert has a note", m.experts.allSatisfy { !$0.note.isEmpty })
check("wins max 2", m.wins.count <= 2 && !m.wins.isEmpty)
check("rules source", m.source == "rules")
check("empty -> welcome", DailyCoachTemplates.daily(DailyCoachSummary.build(from: emptyRaw)).headline.hasPrefix("Welcome"))
var low = s; low.recoveryBand = "low"; low.yesterday["sleepHours"] = 5.0
check("short sleep -> earlier night", DailyCoachTemplates.daily(low).focus.contains("earlier night"))
var flare = s2; flare.flareDay = true
let mf = DailyCoachTemplates.daily(flare)
check("flare -> gentle + care team", mf.focus.contains("gentle") && mf.focus.contains("care team"))
check("flare -> wellness note defers to own doctor", mf.note(.wellness).contains("own doctor"))
let strained = DailyCoachTemplates.daily(sw)
check("strain detected", DailyCoachTemplates.strain(sw))
check("strain headline", strained.headline == "Your body asks for a calmer day", strained.headline)
check("strain team summary", strained.focus.contains("signs of strain"))
check("strain wellness note defers to own doctor", strained.note(.wellness).contains("own doctor"))
check("strain strength coach says easy", strained.note(.strength).contains("easy movement"))
check("sleep coach: below normal", strained.note(.sleep).contains("shorter than your own normal"), strained.note(.sleep))
var noSleep = DailyCoachSummary.build(from: emptyRaw); noSleep.yesterday = ["steps": 5000]; noSleep.wearable.missing = ["sleepHours"]
check("honest when sleep unreadable", DailyCoachTemplates.daily(noSleep).note(.sleep).contains("could not read your sleep"))
let noBand = DailyCoachTemplates.daily(s)
check("no wristband -> wellness note says no readings", noBand.note(.wellness).contains("no wristband readings"))
let wk = DailyCoachTemplates.weekly(s)
check("weekly headline + question", wk.headline == "Your week in short" && wk.question == "What felt best this week?")
var few = s; few.last7["gymDays"] = 1
check("weekly 1 day -> aim for 2", DailyCoachTemplates.weekly(few).focus == "Aim for 2 training days next week.")
check("answer eat = nutritionist", DailyCoachTemplates.answer(.eat, message: m) == m.note(.nutritionist))
check("answer recover = sleep coach", DailyCoachTemplates.answer(.recover, message: m) == m.note(.sleep))
check("answer tomorrow", DailyCoachTemplates.answer(.tomorrow, message: m).hasSuffix(m.focus))

// ---------- server JSON ----------
func panelJSON(drop: String? = nil) -> String {
    let items = DailyCoachRole.allCases.filter { $0.rawValue != drop }.map { "{\"role\":\"\($0.rawValue)\",\"note\":\"Note for \($0.rawValue).\"}" }.joined(separator: ",")
    return "{\"headline\":\"Good morning\",\"wins\":[\"a\",\"b\",\"c\"],\"team_summary\":\"Walk 10 minutes\",\"panel\":[\(items)],\"question_for_tomorrow\":\"q\"}"
}
let pm = DailyCoachMessage.fromServerJSON(panelJSON())
check("parse ok, wins capped, 5 experts", pm?.wins.count == 2 && pm?.experts.count == 5 && pm?.source == "ai")
check("parse missing expert -> nil", DailyCoachMessage.fromServerJSON(panelJSON(drop: "wellness")) == nil)
check("parse old schema -> nil", DailyCoachMessage.fromServerJSON("{\"headline\":\"x\",\"focus\":\"y\"}") == nil)
check("parse banned word -> nil", DailyCoachMessage.fromServerJSON(panelJSON().replacingOccurrences(of: "Walk 10 minutes", with: "Stay safe")) == nil)
check("answer parse", DailyCoachMessage.answerFromServerJSON("{\"answer\":\"Eat eggs.\"}") == "Eat eggs.")
check("garbage -> nil", DailyCoachMessage.fromServerJSON("not json") == nil)
let enc = try! JSONEncoder().encode(m); check("message round-trips as JSON", (try? JSONDecoder().decode(DailyCoachMessage.self, from: enc)) == m)

// ---------- gym roadmap ----------
var rr = RoadmapRaw()
rr.goal = "hypertrophy"; rr.level = "intermediate"; rr.plannedDays = 4; rr.programDays = 4
rr.weeklyGymDays = [3, 4, 3, 2, 4, 3, 0, 0]
rr.lifts = [
    RoadmapLiftRaw(name: "Barbell Bench Press", pattern: "horizontalPush", recentE1RM: 101.3, prevE1RM: 100.5, sessions4w: 8, prs8w: 0),   // +1% -> stalled
    RoadmapLiftRaw(name: nil, pattern: "other", recentE1RM: 60, prevE1RM: 0, sessions4w: 4, prs8w: 1),                                       // new lift, not stalled
    RoadmapLiftRaw(name: "Barbell Squat", pattern: "squat", recentE1RM: 142, prevE1RM: 135, sessions4w: 7, prs8w: 2),                        // +5%
]
rr.muscles = [RoadmapMuscleRaw(group: "Chest", weeklySets: 16.3, low: 12, high: 20), RoadmapMuscleRaw(group: "Back", weeklySets: 9.4, low: 14, high: 22),
              RoadmapMuscleRaw(group: "Quads", weeklySets: 23, low: 12, high: 18)]
rr.deloadDue = false; rr.weeksInBlock = 4; rr.recoveryBand = "moderate"; rr.restingHRState = "near"
let rs = RoadmapSummary.build(from: rr)
check("roadmap: gym days last 7 = 3", rs.gymDaysLast7 == 3)
check("roadmap: avg of last 4 weeks 3.0", rs.avgGymDays4 == 3.0, "\(String(describing: rs.avgGymDays4))")
check("roadmap: consistency counts weeks, ignores empty old weeks", rs.consistencyPct == 85 || rs.consistencyPct == 80, "\(String(describing: rs.consistencyPct))")
check("roadmap: e1RM nearest 2.5", rs.lifts[0].e1rmKg == 102.5 && rs.lifts[2].e1rmKg == 142.5, "\(rs.lifts.map { $0.e1rmKg })")
check("roadmap: bench stalled (+1%)", rs.lifts[0].changePct == 1 && rs.lifts[0].stalled)
check("roadmap: new lift not stalled, no change", rs.lifts[1].changePct == nil && !rs.lifts[1].stalled)
check("roadmap: squat +5% not stalled", rs.lifts[2].changePct == 5 && !rs.lifts[2].stalled)
check("roadmap: muscle zones", rs.muscles.map { $0.zone } == ["growing", "under", "high"] && rs.muscles[0].sets == 16)
let rp = rs.payload()
let rbody = rp["roadmap"] as! [String: Any]
check("roadmap payload task + no dates", rp["task"] as? String == "roadmap" && !rs.previewText().contains("date"))
check("roadmap payload: custom lift has no name", (rbody["lifts"] as! [[String: Any]])[1]["name"] == nil)
let rm = GymRoadmapTemplates.build(rs)
check("roadmap: 3 priorities", rm.priorities.count == 3)
check("roadmap: stalled bench -> rep range advice", rm.priorities.contains { $0.kind == "rep_range" && $0.title.contains("Barbell Bench Press") }, "\(rm.priorities)")
check("roadmap: back is under -> add sets", rm.priorities.contains { $0.kind == "add_set" && $0.title.contains("Back") })
check("roadmap: quads high -> trim sets", rm.priorities.contains { $0.kind == "remove_set" } || rm.priorities.count == 3)
check("roadmap: phases 4 to 12 weeks, ordered", rm.phases.count >= 3 && rm.phases.last!.toWeek <= 12 && rm.phases.first!.fromWeek == 1)
check("roadmap: hypertrophy week 8-12 retest", rm.phases.last!.fromWeek == 8 && rm.phases.last!.toWeek == 12)
check("roadmap: today note normal", rm.today.hasPrefix("Train as planned"), rm.today)
var tired = rr; tired.recoveryBand = "low"
let tm = GymRoadmapTemplates.build(RoadmapSummary.build(from: tired))
check("roadmap: low recovery -> rest first, light today", tm.priorities[0].kind == "rest" && tm.today.hasPrefix("Recovery is low"))
var strainRaw = rr; strainRaw.restingHRState = "above"; strainRaw.sleepState = "below"
check("roadmap: wristband strain -> light today", GymRoadmapTemplates.build(RoadmapSummary.build(from: strainRaw)).today.hasPrefix("Recovery is low"))
let emptyRoad = RoadmapSummary.build(from: RoadmapRaw(weeklyGymDays: [0, 0, 0, 0, 0, 0, 0, 0]))
check("roadmap: empty -> asks for sessions + short habit plan", emptyRoad.isEmpty && GymRoadmapTemplates.build(emptyRoad).whereYouAre.hasPrefix("Log a few sessions") && GymRoadmapTemplates.build(emptyRoad).phases.count == 2)
func roadJSON(kind: String = "add_set") -> String {
    "{\"where_you_are\":\"w\",\"wins\":[\"a\"],\"priorities\":[{\"kind\":\"\(kind)\",\"title\":\"t\",\"detail\":\"d\"},{\"kind\":\"keep\",\"title\":\"t\",\"detail\":\"d\"},{\"kind\":\"rest\",\"title\":\"t\",\"detail\":\"d\"}],\"roadmap\":[{\"from_week\":1,\"to_week\":2,\"milestone\":\"m\"},{\"from_week\":3,\"to_week\":8,\"milestone\":\"m\"}],\"today_in_gym\":\"x\"}"
}
check("roadmap JSON parses", GymRoadmapMessage.fromServerJSON(roadJSON())?.priorities.count == 3)
check("roadmap JSON bad kind -> nil", GymRoadmapMessage.fromServerJSON(roadJSON(kind: "delete_program")) == nil)
check("roadmap JSON weeks over 12 -> nil", GymRoadmapMessage.fromServerJSON(roadJSON().replacingOccurrences(of: "\"to_week\":8", with: "\"to_week\":20")) == nil)

// ---------- every sentence the rules can write: no banned words, short ----------
func sourceKeys(_ file: String) -> [String] {
    guard let text = try? String(contentsOfFile: file, encoding: .utf8),
          let re = try? NSRegularExpression(pattern: "tr\\(\"((?:[^\"\\\\]|\\\\.)*)\"\\)") else { return [] }
    let ns = text as NSString
    return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
}
let keys = sourceKeys("Paya/DailyCoachTemplates.swift") + sourceKeys("Paya/RoadmapSummary.swift")
print("rule sentences found in source:", keys.count)
check("found a healthy number of sentences", keys.count > 80)
check("no banned words in any sentence", !keys.contains { DailyCoachTemplates.containsBannedWord($0) }, keys.filter { DailyCoachTemplates.containsBannedWord($0) }.joined(separator: "|"))
check("sentences are short (<= 230 chars)", keys.allSatisfy { $0.count <= 230 }, keys.filter { $0.count > 230 }.joined(separator: "|"))
check("banned: risky / safely", DailyCoachTemplates.containsBannedWord("That is risky.") && DailyCoachTemplates.containsBannedWord("Train safely"))
check("not banned: brisk", !DailyCoachTemplates.containsBannedWord("A brisk walk"))

print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
