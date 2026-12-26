import Foundation

var fails = 0
func check(_ name: String, _ ok: Bool, _ extra: String = "") { if !ok { fails += 1; print("FAIL:", name, extra) } else { print("ok  :", name) } }

// ---------- helpers ----------
func cal(_ tz: String) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: tz)!; return c }
let baku = cal("Asia/Baku")      // UTC+4, no DST
let ny = cal("America/New_York")
func D(_ s: String, _ c: Calendar = baku) -> Date {
    let f = DateFormatter(); f.calendar = c; f.timeZone = c.timeZone; f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: s)!
}
func asleep(_ a: String, _ b: String, _ src: String = "watch", _ c: Calendar = baku) -> SleepInterval {
    SleepInterval(start: D(a, c), end: D(b, c), kind: .asleep, source: src)
}
func inBed(_ a: String, _ b: String, _ src: String = "phone") -> SleepInterval {
    SleepInterval(start: D(a), end: D(b), kind: .inBed, source: src)
}
func hours(_ s: TimeInterval) -> Double { s / 3600 }

// ======================= WakeDetector =======================

// 1. A normal night, split into stages by one watch.
let night = [asleep("2026-12-15 23:00", "2026-12-16 01:30"), asleep("2026-12-16 01:30", "2026-12-16 04:00"),
             asleep("2026-12-16 04:00", "2026-12-16 06:30")]
var r = WakeDetector.evaluate(intervals: night, now: D("2026-12-16 07:30"))
check("normal night: ready", r.state == .ready)
check("normal night: wake 06:30", r.wake == D("2026-12-16 06:30"))
check("normal night: 7.5 h asleep", abs(hours(r.main!.asleepSeconds) - 7.5) < 0.001)
check("normal night: one session", r.sessions.count == 1)
check("normal night: brief day is wake day", WakeDetector.dayStamp(r.wake!, calendar: baku) == "2026-12-16")

// 2. Still writing: 15 minutes after the last sample.
r = WakeDetector.evaluate(intervals: night, now: D("2026-12-16 06:45"))
check("settling at +15 min", r.state == .settling)
r = WakeDetector.evaluate(intervals: night, now: D("2026-12-16 07:00"))
check("ready at +30 min", r.state == .ready)

// 3. Midnight crossing 23:30 -> 07:00
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 23:30", "2026-12-16 07:00")], now: D("2026-12-16 08:00"))
check("midnight: one session", r.sessions.count == 1 && r.state == .ready)
check("midnight: 7.5 h", abs(hours(r.main!.asleepSeconds) - 7.5) < 0.001)

// 4. Gap rule: 60 min stays joined, 61 min splits.
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 23:00", "2026-12-16 03:00"), asleep("2026-12-16 04:00", "2026-12-16 07:00")], now: D("2026-12-16 08:00"))
check("gap exactly 60 min: one session", r.sessions.count == 1)
check("gap 60: asleep excludes the awake hour (6 h)", abs(hours(r.main!.asleepSeconds) - 7.0) < 0.001, "got \(hours(r.main!.asleepSeconds))")
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 23:00", "2026-12-16 03:00"), asleep("2026-12-16 04:01", "2026-12-16 07:00")], now: D("2026-12-16 08:00"))
check("gap 61 min: two sessions", r.sessions.count == 2)
check("gap 61: main is the longer first part (4 h vs 3 h)", r.main!.end == D("2026-12-16 03:00"), "wake \(String(describing: r.wake))")

// 5. Two sources writing the same night: counted once.
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 23:00", "2026-12-16 06:30", "watch"), asleep("2026-12-15 23:10", "2026-12-16 06:40", "fitbit")], now: D("2026-12-16 08:00"))
check("overlap: one session", r.sessions.count == 1)
check("overlap: union 7 h 40", abs(hours(r.main!.asleepSeconds) - (7 + 40.0 / 60)) < 0.001, "got \(hours(r.main!.asleepSeconds))")
check("overlap: wake is the later end", r.wake == D("2026-12-16 06:40"))
check("overlap: both sources named", Set(r.main!.sources) == ["watch", "fitbit"])

// 6. Nap and night.
let nap = asleep("2026-12-15 14:00", "2026-12-15 14:45")
r = WakeDetector.evaluate(intervals: [nap] + night, now: D("2026-12-16 07:30"))
check("nap + night: main is the night", r.main?.end == D("2026-12-16 06:30") && r.sessions.count == 2)
r = WakeDetector.evaluate(intervals: [asleep("2026-12-16 14:00", "2026-12-16 14:45")], now: D("2026-12-16 16:00"))
check("nap only: .napOnly", r.state == .napOnly && r.main != nil)
r = WakeDetector.evaluate(intervals: [asleep("2026-12-16 14:00", "2026-12-16 15:30")], now: D("2026-12-16 17:00"))
check("exactly 90 min is a real sleep, still incomplete 1.5 h later", r.state == .incomplete)
r = WakeDetector.evaluate(intervals: [asleep("2026-12-16 14:00", "2026-12-16 15:30")], now: D("2026-12-16 18:00"))
check("exactly 90 min counts as a real sleep, ready after 2 h", r.state == .ready)
r = WakeDetector.evaluate(intervals: [asleep("2026-12-16 14:00", "2026-12-16 15:29")], now: D("2026-12-16 17:00"))
check("89 min is a nap", r.state == .napOnly)

// 7. Half a night.
let half = [asleep("2026-12-16 01:00", "2026-12-16 03:20")]
check("incomplete at +40 min", WakeDetector.evaluate(intervals: half, now: D("2026-12-16 04:00")).state == .incomplete)
check("ready after 2 h", WakeDetector.evaluate(intervals: half, now: D("2026-12-16 05:30")).state == .ready)

// 8. Late-arriving sync: first only the start of the night, later the whole night.
let partial = [asleep("2026-12-15 23:00", "2026-12-16 03:00")]
r = WakeDetector.evaluate(intervals: partial, now: D("2026-12-16 07:10"))
check("late sync: partial data looks ready (known limit)", r.state == .ready && r.wake == D("2026-12-16 03:00"))
let r2 = WakeDetector.evaluate(intervals: partial + [asleep("2026-12-16 03:00", "2026-12-16 06:30")], now: D("2026-12-16 07:40"))
check("late sync: the wake moves to 06:30", r2.wake == D("2026-12-16 06:30"))
check("late sync: both are the SAME wake for seen/notified marks", BriefNotifier.same(r.wake, r2.wake!))

// 9. Shift worker: sleeps by day.
r = WakeDetector.evaluate(intervals: [asleep("2026-12-16 09:00", "2026-12-16 16:30")], now: D("2026-12-16 17:00"))
check("shift worker: ready, wake 16:30", r.state == .ready && r.wake == D("2026-12-16 16:30"))
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 09:00", "2026-12-15 16:30"), asleep("2026-12-16 09:30", "2026-12-16 15:30")], now: D("2026-12-16 16:30"))
check("shift worker: yesterday's day sleep is outside 20 h or shorter", r.main?.end == D("2026-12-16 15:30"))

// 10. Time zone: the wake is one absolute moment; only the day label depends on the calendar.
r = WakeDetector.evaluate(intervals: night, now: D("2026-12-16 07:30"))
check("tz: Baku day", WakeDetector.dayStamp(r.wake!, calendar: baku) == "2026-12-16")
check("tz: New York shows the previous evening", WakeDetector.dayStamp(r.wake!, calendar: ny) == "2026-12-15")
check("tz: wake moment unchanged", r.wake!.timeIntervalSince1970 == D("2026-12-16 06:30").timeIntervalSince1970)

// 11. DST jump in New York (clocks skip 02:00 -> 03:00 on 2026-03-08): the night is 7 real hours.
let nyNight = SleepInterval(start: D("2026-03-07 23:00", ny), end: D("2026-03-08 07:00", ny), kind: .asleep, source: "watch")
r = WakeDetector.evaluate(intervals: [nyNight], now: D("2026-03-08 08:30", ny))
check("dst: 7 real hours, not 8", abs(hours(r.main!.asleepSeconds) - 7.0) < 0.001, "got \(hours(r.main!.asleepSeconds))")

// 12. Bad and old data.
check("empty -> noData", WakeDetector.evaluate(intervals: [], now: D("2026-12-16 08:00")).state == .noData)
check("older than 20 h -> noData", WakeDetector.evaluate(intervals: [asleep("2026-12-15 00:00", "2026-12-15 07:00")], now: D("2026-12-16 08:00")).state == .noData)
check("backwards interval ignored", WakeDetector.evaluate(intervals: [asleep("2026-12-16 06:00", "2026-12-15 23:00")], now: D("2026-12-16 08:00")).state == .noData)
check("future sample ignored", WakeDetector.evaluate(intervals: [asleep("2026-12-16 09:00", "2026-12-16 11:00")], now: D("2026-12-16 08:00")).state == .noData)
check("10 minutes is noise", WakeDetector.evaluate(intervals: [asleep("2026-12-16 06:00", "2026-12-16 06:10")], now: D("2026-12-16 08:00")).state == .noData)

// 13. iPhone only (in bed samples) and in-bed next to a watch.
r = WakeDetector.evaluate(intervals: [inBed("2026-12-15 23:00", "2026-12-16 07:00")], now: D("2026-12-16 08:00"))
check("phone only: ready and flagged", r.state == .ready && r.main!.inBedOnly)
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 23:30", "2026-12-16 06:30"), inBed("2026-12-15 23:00", "2026-12-16 07:00")], now: D("2026-12-16 08:00"))
check("in bed does not move the wake", r.wake == D("2026-12-16 06:30") && !r.main!.inBedOnly)

// 14. Two sleeps in one night: the longest is the main sleep (documented).
r = WakeDetector.evaluate(intervals: [asleep("2026-12-15 23:00", "2026-12-16 03:00"), asleep("2026-12-16 05:00", "2026-12-16 08:00")], now: D("2026-12-16 09:00"))
check("split sleep: longest is main", r.main!.end == D("2026-12-16 03:00") && r.sessions.count == 2)

// ======================= BriefNotifier =======================
var prefs = BriefPrefs(); prefs.enabled = true
let mem0 = BriefMemory()
func wakeAt(_ start: String, _ end: String, now: String) -> WakeResult {
    WakeDetector.evaluate(intervals: [asleep(start, end)], now: D(now))
}
var wk = wakeAt("2026-12-15 22:40", "2026-12-16 06:10", now: "2026-12-16 07:00")
check("send now after earliest", BriefNotifier.decide(prefs: prefs, memory: mem0, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .send(at: D("2026-12-16 07:00")))
wk = wakeAt("2026-12-15 21:00", "2026-12-16 05:00", now: "2026-12-16 05:40")
check("before earliest waits until 06:30", BriefNotifier.decide(prefs: prefs, memory: mem0, wake: wk, now: D("2026-12-16 05:40"), calendar: baku) == .send(at: D("2026-12-16 06:30")))
var anyP = prefs; anyP.anyTime = true
check("any time (shift work) sends now", BriefNotifier.decide(prefs: anyP, memory: mem0, wake: wk, now: D("2026-12-16 05:40"), calendar: baku) == .send(at: D("2026-12-16 05:40")))
var quiet = prefs; quiet.quietOn = true; quiet.quietStartMinutes = 22 * 60; quiet.quietEndMinutes = 7 * 60
wk = wakeAt("2026-12-15 22:40", "2026-12-16 06:10", now: "2026-12-16 06:40")
check("quiet hours delay to 07:00", BriefNotifier.decide(prefs: quiet, memory: mem0, wake: wk, now: D("2026-12-16 06:40"), calendar: baku) == .send(at: D("2026-12-16 07:00")))
wk = wakeAt("2026-12-15 15:00", "2026-12-15 21:50", now: "2026-12-15 23:30")
check("quiet across midnight, over 8 h late -> skip", BriefNotifier.decide(prefs: quiet, memory: mem0, wake: wk, now: D("2026-12-15 23:30"), calendar: baku) == .skip(.tooLate))
wk = wakeAt("2026-12-15 22:40", "2026-12-16 06:10", now: "2026-12-16 07:00")
var m = mem0; m.seenWake = D("2026-12-16 06:10")
check("seen -> skip", BriefNotifier.decide(prefs: prefs, memory: m, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .skip(.alreadySeen))
m = mem0; m.activeWake = D("2026-12-16 06:10")
check("app was open with brief ready -> skip", BriefNotifier.decide(prefs: prefs, memory: m, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .skip(.appWasOpen))
m = mem0; m.notifiedWake = D("2026-12-16 06:00"); m.notifiedAt = D("2026-12-16 06:50")
check("already notified for this wake -> skip", BriefNotifier.decide(prefs: prefs, memory: m, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .skip(.alreadyNotified))
m = mem0; m.notifiedWake = D("2026-12-15 06:00"); m.notifiedAt = D("2026-12-15 20:00")
check("max one in 18 h", BriefNotifier.decide(prefs: prefs, memory: m, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .skip(.tooSoonAfterLast))
m = mem0; m.notifiedWake = D("2026-12-15 06:00"); m.notifiedAt = D("2026-12-15 06:30")
check("next day is fine again", BriefNotifier.decide(prefs: prefs, memory: m, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .send(at: D("2026-12-16 07:00")))
var off = prefs; off.enabled = false
check("switch off -> skip", BriefNotifier.decide(prefs: off, memory: mem0, wake: wk, now: D("2026-12-16 07:00"), calendar: baku) == .skip(.off))
let napWake = WakeDetector.evaluate(intervals: [asleep("2026-12-16 14:00", "2026-12-16 14:45")], now: D("2026-12-16 16:00"))
check("nap -> skip", BriefNotifier.decide(prefs: prefs, memory: mem0, wake: napWake, now: D("2026-12-16 16:00"), calendar: baku) == .skip(.nap))
check("settling -> skip", BriefNotifier.decide(prefs: prefs, memory: mem0, wake: WakeDetector.evaluate(intervals: night, now: D("2026-12-16 06:45")), now: D("2026-12-16 06:45"), calendar: baku) == .skip(.notReady))
check("no data -> skip", BriefNotifier.decide(prefs: prefs, memory: mem0, wake: WakeDetector.evaluate(intervals: [], now: D("2026-12-16 07:00")), now: D("2026-12-16 07:00"), calendar: baku) == .skip(.notReady))
// quiet start == end means no quiet window
check("quiet start==end is no window", !BriefNotifier.inQuiet(minute: 600, start: 600, end: 600))
check("quiet wraps", BriefNotifier.inQuiet(minute: 23 * 60, start: 22 * 60, end: 6 * 60) && BriefNotifier.inQuiet(minute: 3 * 60, start: 22 * 60, end: 6 * 60) && !BriefNotifier.inQuiet(minute: 12 * 60, start: 22 * 60, end: 6 * 60))

// ======================= BriefStatus =======================
wk = wakeAt("2026-12-15 22:40", "2026-12-16 06:10", now: "2026-12-16 07:00")
check("status off", BriefStatus.resolve(prefs: off, memory: mem0, wake: wk) == .off)
check("status ready shows hero", BriefStatus.resolve(prefs: prefs, memory: mem0, wake: wk).showsHero)
m = mem0; m.seenWake = D("2026-12-16 06:15")
check("status seen: no hero, can open", !BriefStatus.resolve(prefs: prefs, memory: m, wake: wk).showsHero && BriefStatus.resolve(prefs: prefs, memory: m, wake: wk).canOpen)
check("status waiting", BriefStatus.resolve(prefs: prefs, memory: mem0, wake: WakeDetector.evaluate(intervals: [], now: D("2026-12-16 07:00"))) == .waiting(.noData))
check("waiting cannot open", !BriefStatus.waiting(.settling).canOpen && !BriefStatus.waiting(.settling).showsHero)

// ======================= FeelEngine =======================
check("feel: more sleep + high recovery = push", FeelEngine.band(FeelInput(sleepHours: 8, usualSleepHours: 7.2, recoveryBand: "high")) == .push)
check("feel: ordinary = steady", FeelEngine.band(FeelInput(sleepHours: 7.2, usualSleepHours: 7.2, recoveryBand: "moderate")) == .steady)
check("feel: 1.5 h short = easy", FeelEngine.band(FeelInput(sleepHours: 5.7, usualSleepHours: 7.2)) == .easy)
check("feel: nothing known = unknown", FeelEngine.band(FeelInput()) == .unknown)
check("feel: short night, no baseline = easy", FeelEngine.band(FeelInput(sleepHours: 4.9)) == .easy)
check("feel: no baseline normal night = steady", FeelEngine.band(FeelInput(sleepHours: 7.5)) == .steady)
check("feel: HR above + low energy = easy", FeelEngine.band(FeelInput(sleepHours: 7, usualSleepHours: 7, restingHRState: "above", checkInEnergy: 1)) == .easy)
check("feel: flare day = easy", FeelEngine.band(FeelInput(sleepHours: 8, usualSleepHours: 7, flareDay: true)) == .easy)

// ======================= SleepCompare and copy =======================
check("compare learning", SleepCompare.make(sleepHours: 7, usualHours: nil) == .learning)
check("compare same (10 min)", SleepCompare.make(sleepHours: 7.1, usualHours: 7.0) == .same)
check("compare more 25", SleepCompare.make(sleepHours: 7.5, usualHours: 7.083) == .more(minutes: 25), "\(SleepCompare.make(sleepHours: 7.5, usualHours: 7.083))")
check("compare less 35", SleepCompare.make(sleepHours: 6.5, usualHours: 7.083) == .less(minutes: 35), "\(SleepCompare.make(sleepHours: 6.5, usualHours: 7.083))")
let id: BriefCopy.Translate = { $0 }
check("duration 7 h 20 min", BriefCopy.duration(7 * 3600 + 20 * 60, id) == "7 h 20 min", BriefCopy.duration(7 * 3600 + 20 * 60, id))
check("duration 45 min", BriefCopy.duration(45 * 60, id) == "45 min")
check("duration 8 h", BriefCopy.duration(8 * 3600, id) == "8 h")
check("compare line text", BriefCopy.compareLine(.more(minutes: 25), id) == "About 25 min more than your usual", BriefCopy.compareLine(.more(minutes: 25), id))
check("greeting morning", BriefCopy.greeting(hour: 7, id) == "Good morning" && BriefCopy.greeting(hour: 15, id) == "Welcome back")
check("no jargon: Session A shows the focus", BriefCopy.sessionLabel(name: "Session A", focus: "Push · Pull") == "Push · Pull")
check("custom name stays", BriefCopy.sessionLabel(name: "Upper Body", focus: "Chest") == "Upper Body")
check("plan: rest day", BriefCopy.planLine(hasSession: false, deloadActive: false, band: .push, id).hasPrefix("No session planned"))
check("plan: deload wins", BriefCopy.planLine(hasSession: true, deloadActive: true, band: .push, id).hasPrefix("Lighter week"))
check("notification text has no digits", !BriefCopy.notificationBody.contains { $0.isNumber })
var banned: [String] = []
for s in BriefCopy.allSentences(id) + JourneyCopy.allSentences(id) where DailyCoachTemplates.containsBannedWord(s) { banned.append(s) }
check("no banned word in any brief or journey sentence", banned.isEmpty, banned.joined(separator: " | "))
let allLen = (BriefCopy.allSentences(id) + JourneyCopy.allSentences(id)).count
check("sentence count sanity", allLen > 30, "\(allLen)")

// ======================= JourneyEngine =======================
func lift(_ n: String, _ w: [Double], prs: Int = 0) -> JourneyLiftRaw { JourneyLiftRaw(name: n, weeklyBest: w, prs: prs) }
var jr = JourneyRaw()
jr.goal = "hypertrophy"
jr.weeklyGymDays = [3, 3, 2, 3, 1, 0, 0, 2]
jr.totalSessions = 24
jr.lifts = [lift("Bench Press", [102, 100, 0, 100, 94, 92, 0, 90], prs: 2),
            lift("Squat", [140, 140, 138, 0, 140, 139, 0, 0]),
            lift("Row", [0, 0, 0, 0, 70, 0, 0, 0]),
            lift("Press", [50, 0, 0, 0, 60, 0, 0, 0]),
            lift("Curl", [0, 30, 0, 0, 0, 0, 0, 0])]
jr.muscles = [JourneyMuscleRaw(group: "Chest", weeklySets: 14, low: 12, high: 20), JourneyMuscleRaw(group: "Back", weeklySets: 6, low: 14, high: 22),
              JourneyMuscleRaw(group: "Quads", weeklySets: 11, low: 12, high: 18), JourneyMuscleRaw(group: "Biceps", weeklySets: 30, low: 14, high: 20)]
jr.weightRecent = 81.0; jr.weightBefore = 80.0; jr.weightWeekly = [81, 80.8, 80.5, 80.2, 80, 80, 79.9, 80]
jr.prCount = 6; jr.prsLast30 = 1
let js = JourneyEngine.build(jr)
check("journey: not empty", !js.isEmpty)
let bench = js.lifts.first { $0.name == "Bench Press" }!
check("bench: up 9% (102 vs 94)", bench.trend == .up && bench.changePct == 9, "\(String(describing: bench.changePct))")
check("bench e1RM rounds to 2.5", bench.e1rmKg == 102.5, "\(bench.e1rmKg)")
check("bench points oldest first", bench.points.first! == 90 && bench.points.last! == 102 && bench.points[1] == nil)
check("squat steady", js.lifts.first { $0.name == "Squat" }!.trend == .steady)
check("press lower", js.lifts.first { $0.name == "Press" }!.trend == .lower)
check("row is idle (not trained in 4 weeks)", js.lifts.first { $0.name == "Row" }!.trend == .idle)
check("curl is new", js.lifts.first { $0.name == "Curl" }!.trend == .new)
check("lifts sorted by weeks with data", js.lifts.map { $0.name }.prefix(2) == ["Bench Press", "Squat"], "\(js.lifts.map { $0.name })")
check("max 5 lifts", js.lifts.count <= 5)
check("muscle chest in range", js.muscles[0].zone == .inRange)
check("muscle back room to add", js.muscles[1].zone == .roomToAdd)
check("muscle quads building", js.muscles[2].zone == .building)
check("muscle biceps a lot", js.muscles[3].zone == .aLot)
check("run: 5 weeks in a row from this week", { if case .running(let w) = js.consistency.run { return w == 5 }; return false }(), "\(js.consistency.run)")
check("weeks trained of 8: 6", js.consistency.weeksTrainedOf8 == 6, "\(js.consistency.weeksTrainedOf8)")
check("bars oldest first", js.consistency.weekBars.first == 2 && js.consistency.weekBars.last == 3)
check("weight up 1.0 aligned with build goal", js.bodyWeight?.trend == .up && js.bodyWeight?.alignedWithGoal == true && js.bodyWeight?.changeKg == 1.0)
check("weight points oldest first", js.bodyWeight?.points.first == 80 && js.bodyWeight?.points.last == 81)
check("milestones reached include 10 workouts", js.reached.contains { $0.kind == .sessions && $0.target == 10 })
check("milestones reached include 4 weeks", js.reached.contains { $0.kind == .weeks && $0.target == 4 })
check("milestones reached include 5 records", js.reached.contains { $0.kind == .records && $0.target == 5 })
check("next milestone is the nearest (25 workouts, 24 done)", js.next == JourneyMilestone(kind: .sessions, target: 25, value: 24), "\(String(describing: js.next))")
check("coach line mentions PRs first", JourneyCopy.coachLine(js, id).contains("new records"))

// consistency states
check("run open: no session this week yet", { if case .open(let w) = JourneyEngine.buildConsistency([0, 2, 3, 1]).run { return w == 3 }; return false }())
check("run restart after a gap", JourneyEngine.buildConsistency([1, 0, 2, 3]).run == .restart)
check("run fresh", JourneyEngine.buildConsistency([0, 0, 0]).run == .fresh)
check("run first week is running(1), not restart", JourneyEngine.buildConsistency([2, 0, 0, 0]).run == .running(weeks: 1))
check("empty weeks list", JourneyEngine.buildConsistency([]).run == .fresh)
check("run words never say lost", !JourneyCopy.allSentences(id).contains { $0.lowercased().contains("lost") || $0.lowercased().contains("broke") })

// weights
var wr = JourneyRaw(); wr.goal = "fatLoss"; wr.weightRecent = 79.0; wr.weightBefore = 80.5
check("fat loss, down 1.5: aligned", JourneyEngine.buildWeight(wr)?.trend == .down && JourneyEngine.buildWeight(wr)?.alignedWithGoal == true)
check("weight line never starts with a minus", !JourneyCopy.weightLine(JourneyEngine.buildWeight(wr)!, amount: "1.5 kg", id).hasPrefix("-"))
wr.weightRecent = 80.2
check("under 0.4 kg is steady", JourneyEngine.buildWeight(wr)?.trend == .steady)
wr.weightBefore = nil
check("no earlier weight -> nil", JourneyEngine.buildWeight(wr) == nil)

// empty user
let es = JourneyEngine.build(JourneyRaw())
check("empty journey", es.isEmpty && es.lifts.isEmpty)
check("empty coach line is kind", JourneyCopy.coachLine(es, id).hasPrefix("Your journey starts"))
check("empty next milestone is the first workout", es.next?.kind == .sessions && es.next?.target == 1, "\(String(describing: es.next))")

print(fails == 0 ? "ALL PASSED" : "FAILED: \(fails)")
exit(fails == 0 ? 0 : 1)
