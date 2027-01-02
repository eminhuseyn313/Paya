import Foundation
// Jan 2 2027 (Emin: phone start doesn't start the Watch; Watch Start workout shows the same buttons again).
// Run: SWIFT_BIN=/path/to/swift/usr/bin tools/watch_logic_test/run.sh
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  : \(name)" : "FAIL: \(name)"); if !ok { fails += 1 } }
typealias R = WatchStartRules

// 1. Watch "Start workout · With iPhone": every answer ends in a running workout.
check("phone started -> linked", R.afterPhoneAsk(reachable: true, phoneReply: "started", hasPlan: true) == .linkedToPhone)
check("phone not on Train -> Watch plan", R.afterPhoneAsk(reachable: true, phoneReply: "unavailable", hasPlan: true) == .watchPlan)
check("phone away -> Watch plan", R.afterPhoneAsk(reachable: false, phoneReply: nil, hasPlan: true) == .watchPlan)
check("phone away, no plan -> plain workout", R.afterPhoneAsk(reachable: false, phoneReply: nil, hasPlan: false) == .watchOnly)
check("send error -> plain workout", R.afterPhoneAsk(reachable: true, phoneReply: nil, hasPlan: false) == .watchOnly)

// 2. Phone start calls start twice (launch + context): only one may run.
check("first start allowed", R.mayStart(workoutActive: false, starting: false))
check("second start while starting refused", !R.mayStart(workoutActive: false, starting: true))
check("start while running refused", !R.mayStart(workoutActive: true, starting: false))

// 3. Phone session running: start, retry after a failed try, never fight the person's End.
check("phone running, nothing on Watch -> start", R.shouldAutoStart(phoneSessionActive: true, workoutActive: false, starting: false, endedOnWatch: false, secondsSinceLastTry: nil))
check("failed 5 s ago -> wait", !R.shouldAutoStart(phoneSessionActive: true, workoutActive: false, starting: false, endedOnWatch: false, secondsSinceLastTry: 5))
check("failed 40 s ago -> retry", R.shouldAutoStart(phoneSessionActive: true, workoutActive: false, starting: false, endedOnWatch: false, secondsSinceLastTry: 40))
check("ended on Watch -> no restart", !R.shouldAutoStart(phoneSessionActive: true, workoutActive: false, starting: false, endedOnWatch: true, secondsSinceLastTry: nil))
check("already running -> nothing", !R.shouldAutoStart(phoneSessionActive: true, workoutActive: true, starting: false, endedOnWatch: false, secondsSinceLastTry: nil))
check("phone idle -> nothing", !R.shouldAutoStart(phoneSessionActive: false, workoutActive: false, starting: false, endedOnWatch: false, secondsSinceLastTry: nil))

// 4. A Watch plan session without a workout behind it is released.
check("offline on, workout off -> stuck", R.offlineSessionIsStuck(offlineActive: true, workoutActive: false, starting: false))
check("offline on, workout starting -> fine", !R.offlineSessionIsStuck(offlineActive: true, workoutActive: false, starting: true))
check("offline on, workout on -> fine", !R.offlineSessionIsStuck(offlineActive: true, workoutActive: true, starting: false))

// 5. A refused second session doesn't end the first.
check("other session's failure ignored", !R.failureCounts(failedIsCurrent: false))
check("own failure counts", R.failureCounts(failedIsCurrent: true))

print(fails == 0 ? "ALL WATCH START CHECKS PASS" : "\(fails) FAILED")
exit(fails == 0 ? 0 : 1)
