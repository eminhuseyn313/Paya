import Foundation
func at(_ y:Int,_ m:Int,_ d:Int,_ h:Int,_ mi:Int)->Date{ var c=DateComponents();c.year=y;c.month=m;c.day=d;c.hour=h;c.minute=mi; return Calendar.current.date(from:c)! }
var fails = 0
func check(_ c: Bool,_ m: String){ if !c { print("FAIL:",m); fails += 1 } else { print("ok:",m) } }
func base(_ now: Date) -> AdaptiveInputs { AdaptiveInputs(now: now, profile: AdaptiveProfile(), call: .asPlanned, hasWatchData: false, foodDaysLast7: 0, checkedInToday: true, trainedToday: false, daysSinceWorkout: 3) }
// Tuesday 22 Dec 2026
let wk = Calendar.current.component(.weekday, from: at(2026,12,22,8,0)); print("weekday",wk)
// 1 Nigar 08:10
let n = Persona.nigar; let t1 = at(2026,12,22,8,10)
var ni = n.inputs(now: t1, real: base(t1)); ni.checkedInToday = false
let ns = AdaptiveComposer.compose(ni).map(\.slot)
check(ns.contains(.call), "nigar call")
check(ns.contains(.statusRows([.firstWeeks])), "nigar first-4-weeks")
check(ns.contains(.teaching), "nigar lesson")
if case .quickLog(let s, let m) = ns.first(where:{ if case .quickLog = $0 {return true}; return false })! { check(s == [.feel,.weight] && m == [.water], "nigar Hiss, Çəki + Daha çox") }
check(ns.contains(.dataInvite(.watch)), "nigar watch invite")
check(!ns.contains(.remainingToday) && !ns.contains(.weeklyCheckIn), "nigar no food cards")
check(ns.last == .weekStrip, "nigar week strip last")
// 2 Murad 13:30
let t2 = at(2026,12,22,13,30); let mi = Persona.murad.inputs(now: t2, real: base(t2))
let ms = AdaptiveComposer.compose(mi).map(\.slot)
check(ms.contains(.statusRows([.calories,.protein,.weight])), "murad rows")
if case .quickLog(let s, _) = ms.first(where:{ if case .quickLog = $0 {return true}; return false })! { check(s.first == .food, "murad quick starts with food") }
var mw = mi; mw.now = at(2026,12,20,13,30) // Sunday
print("weekday sunday", Calendar.current.component(.weekday, from: mw.now))
check(AdaptiveComposer.compose(mw).map(\.slot).contains(.weeklyCheckIn), "murad weekly check-in on check-in day")
check(!ms.contains(.weeklyCheckIn), "murad no check-in other days")
// 3 Emin 21:02
let t3 = at(2026,12,22,21,2); let ei = Persona.emin.inputs(now: t3, real: base(t3))
let es = AdaptiveComposer.compose(ei).map(\.slot)
check(es.first == .call, "emin call first"); check(!es.contains(.teaching), "emin no lesson")
check(es.contains(.statusRows([.sleep,.protein,.steps])), "emin rows")
check(es.last == .weekStrip, "emin week strip last")
// late night
let t4 = at(2026,12,22,23,30); check(AdaptiveComposer.compose(base(t4)).first?.slot == .windDown, "late wind-down")
// 4 invite dismissed twice
var d = ni; d.inviteDismissals = 2
check(!AdaptiveComposer.compose(d).map(\.slot).contains(.dataInvite(.watch)), "invite gone after 2 dismissals")
// 5 learned rule undo
let ud = UserDefaults(suiteName: "adaptivetest")!; ud.removePersistentDomain(forName: "adaptivetest")
LearnedRules.defaults = ud; BehaviourLog.defaults = ud; AdaptiveStore.defaults = ud
let now = at(2026,12,22,12,0); var prof = Persona.murad.profile(now: now)
for k in 0..<10 { BehaviourLog.record("quickLog","feel", at: now.addingTimeInterval(-Double(k)*3600)) }
let r = AdaptiveLearner.learn(now: now, profile: prof, events: BehaviourLog.all())
check(r?.key == "quickLogOrder", "rule learned after repeats")
check(AdaptiveLearner.learn(now: now, profile: prof, events: BehaviourLog.all()) == nil, "max one visible rule a week")
check(LearnedRules.isActive("quickLogOrder"), "rule active")
LearnedRules.undo(r!.id); check(!LearnedRules.isActive("quickLogOrder"), "undone")
check(AdaptiveLearner.learn(now: now.addingTimeInterval(20*86400), profile: prof, events: BehaviourLog.all()) == nil, "undone rule not re-created")
LearnedRules.resetAll(); check(LearnedRules.all().isEmpty, "reset all")
prof.createdAt = now; check(AdaptiveLearner.learn(now: now, profile: prof, events: []) == nil, "no learning in first week")
let tip = RemoteTip(id:"t1", text:["en":"x"], goals:["cut"], levels:nil, from:nil, to:nil)
check(RemoteTips.pick([tip], profile: Persona.murad.profile(now: now), now: now, dismissed: []) != nil, "tip fits cutter")
check(RemoteTips.pick([tip], profile: Persona.emin.profile(now: now), now: now, dismissed: []) == nil, "tip skips other goal")
check(RemoteTips.pick([tip], profile: Persona.murad.profile(now: now), now: now, dismissed: ["t1"]) == nil, "dismissed tip gone")
var ti = Persona.murad.inputs(now: t2, real: base(t2)); ti.tip = tip; ti.disabledSlots = ["weekStrip","call","quickLog"]
let ts = AdaptiveComposer.compose(ti).map(\.slot.id)
check(ts.contains("tip") && ts.contains("call") && !ts.contains("weekStrip") && !ts.contains("quickLog"), "kill switch works, call stays")
print(fails == 0 ? "ALL PASS" : "FAILURES \(fails)")
exit(fails == 0 ? 0 : 1)
