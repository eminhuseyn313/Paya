import Foundation
// Jan 2 2027: Home's week streak showed 4, then 0 (Emin). Run: SWIFT_BIN=... tools/streak_logic_test/run.sh
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  : \(n)" : "FAIL: \(n)"); if !ok { fails += 1 } }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Baku")!; cal.firstWeekday = 2
let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"; f.timeZone = cal.timeZone
func D(_ s: String) -> Date { f.date(from: s)! }
let now = D("2027-01-06 20:00")   // Wednesday
let thisMon = cal.dateInterval(of: .weekOfYear, for: now)!.start
func day(_ weeksBack: Int, _ offset: Int) -> Date { cal.date(byAdding: .day, value: -7*weeksBack + offset, to: thisMon)!.addingTimeInterval(18*3600) }
// 4 past weeks, 3 gym days each (Mon, Wed, Fri); this week 1 day so far.
var dates: [Date] = []
for w in 1...4 { dates += [day(w, 0), day(w, 2), day(w, 4)] }
dates.append(day(0, 0))

check("goal 3: 4 full past weeks -> streak 4", WeekStreak.compute(dates: dates, planned: 3, calendar: cal, now: now) == 4)
check("this week counts once its goal is hit", WeekStreak.compute(dates: dates + [day(0, 1), day(0, 2)], planned: 3, calendar: cal, now: now) == 5)
check("old rule: raising the plan to 5 wiped the streak (the 4 -> 0 bug)", WeekStreak.compute(dates: dates, planned: 5, calendar: cal, now: now) == 0)

let mem = UserDefaults(suiteName: "streak-test")!; mem.removePersistentDomain(forName: "streak-test")
WeekGoalHistory.defaults = mem
for w in 1...4 { WeekGoalHistory.record(3, weekStart: cal.date(byAdding: .day, value: -7*w, to: thisMon)!, calendar: cal) }
WeekGoalHistory.record(5, weekStart: thisMon, calendar: cal)
let goal: (Date) -> Int? = { WeekGoalHistory.goal(weekStart: $0, calendar: cal) }
check("new rule: plan raised to 5 this week, past weeks keep goal 3 -> streak stays 4", WeekStreak.compute(dates: dates, planned: 5, calendar: cal, now: now, goal: goal) == 4)
check("this week needs 5 now: 3 days is not enough yet", WeekStreak.compute(dates: dates + [day(0, 1), day(0, 2)], planned: 5, calendar: cal, now: now, goal: goal) == 4)
check("this week hits 5 -> 5", WeekStreak.compute(dates: dates + [day(0, 1), day(0, 2), day(0, 3), day(0, 4)], planned: 5, calendar: cal, now: now, goal: goal) == 5)
check("a week below its own goal still breaks it", WeekStreak.compute(dates: dates.filter { $0 != day(2, 0) && $0 != day(2, 2) }, planned: 3, calendar: cal, now: now, goal: goal) == 1)
// One short week a month is forgiven (frozen) between two real weeks.
let shortWeek = dates.filter { $0 != day(2, 4) }
let det = WeekStreak.detail(dates: shortWeek, planned: 3, calendar: cal, now: now, goal: goal)
check("one short week per month is saved, not counted", det.weeks == 3 && det.frozen.count == 1)
check("same-day double sessions count once", WeekStreak.compute(dates: dates + dates, planned: 3, calendar: cal, now: now, goal: goal) == 4)
check("goal is capped at 7 days", WeekStreak.compute(dates: dates, planned: 99, calendar: cal, now: now, goal: { _ in 99 }) == 0)
print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
