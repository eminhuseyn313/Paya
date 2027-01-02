import Foundation
// Jan 2 2027 (Emin: "expand the testing"): Tidy my days and the gym statistics behind Gym Brain insights.
// Run: SWIFT_BIN=/path/to/swift/usr/bin tools/gym_logic_test/run.sh
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  : \(name)" : "FAIL: \(name)"); if !ok { fails += 1 } }
func near(_ a: Double?, _ b: Double, _ tol: Double = 0.01) -> Bool { a.map { abs($0 - b) < tol } ?? false }

// 1. Tidy my days: same movement written two ways is one exercise.
typealias T = TidyDaysEngine
check("word order does not matter", T.tidyKey("Press, Bench") == T.tidyKey("Bench Press"))
check("butterfly = pec deck", T.tidyKey("Butterfly Machine") == T.tidyKey("Pec Deck"))
check("'with the' ignored", T.tidyKey("Row with the Cable") == T.tidyKey("Cable Row"))
check("different movements stay different", T.tidyKey("Bench Press") != T.tidyKey("Incline Bench Press"))

func row(_ id: String, _ ex: String, _ name: String, _ order: Int, sets: Int = 3, source: String = "program", ss: Int? = nil) -> TidyRow {
    TidyRow(rowId: id, exerciseId: ex, name: name, orderIndex: order, sets: sets, repMin: 8, repMax: 12,
            startWeightKg: 20, restSeconds: 90, isJointSensitive: false, notes: "", muscleGroup: "chest",
            sourceRaw: source, supersetGroup: ss, alternatives: [])
}
let day = TidyDay(code: "A", name: "Push", rows: [
    row("r1", "bench", "Bench Press", 0),
    row("r2", "fly", "Cable Fly", 1, sets: 2),
    row("r3", "bench2", "Press, Bench", 2),        // duplicate of r1 by name
    row("r4", "dips", "Dips", 3),
])
func sess(_ names: [(String, String)]) -> Set<String> { Set(names.flatMap { T.tokens(name: $0.0, exerciseId: $0.1) }) }
// Bench done once, Dips three times, Cable Fly never.
let history = [sess([("Bench Press", "bench"), ("Dips", "dips")]),
               sess([("Cable Fly", "flyX"), ("Dips", "dips")]),
               sess([("Dips", "dips")])]
let plan = T.plan(days: [day], sessions: history)
let d0 = plan.days[0]
check("repeated exercise done at most once: the extra copy is removed", d0.removals.map(\.row.rowId) == ["r3"])
check("the first copy is kept", d0.after.contains { $0.rowId == "r1" })
check("most used first: Dips (3 sessions) on top", d0.after.first?.rowId == "r4")
check("nothing else removed", d0.after.count == 3)
check("plan reports a change", plan.hasChanges)

// The copy used more than once is never removed silently.
let heavy = history + [sess([("Press, Bench", "bench2")]), sess([("Bench Press", "bench")])]
let p2 = T.plan(days: [day], sessions: heavy)
let u3 = p2.days[0].usage["r3"] ?? 0
check("heavily used copy counts its own sessions", u3 >= 2)
check("a copy used twice or more is kept and flagged", !p2.days[0].removals.contains { $0.row.rowId == "r3" } && !p2.days[0].keptDuplicates.isEmpty)

// With no history nothing moves and nothing goes.
let p3 = T.plan(days: [TidyDay(code: "B", name: "Legs", rows: [row("a", "sq", "Squat", 0), row("b", "lp", "Leg Press", 1)])], sessions: [])
check("no history: no change", !p3.hasChanges)

// A manual tick removes only that row.
let p4 = T.plan(days: [day], sessions: history, manualRemovals: [T.choiceKey(day: "A", rowId: "r2")])
check("manual removal honoured", p4.days[0].removals.contains { $0.row.rowId == "r2" && $0.kind == .manual })

// Undo: restore brings every removed row back and keeps rows added since.
var current = T.applied(d0); current.append(row("r9", "pushup", "Push-Up", 9))
let restored = T.restored(current: current, snapshot: day.rows)
check("undo restores all 4 rows plus the new one", restored.count == 5 && restored.map(\.rowId).prefix(4) == ["r1", "r2", "r3", "r4"])
check("undo keeps the new row at the end", restored.last?.rowId == "r9" && restored.last?.orderIndex == 4)
let backup = TidyBackup(date: Date(timeIntervalSince1970: 1_800_000_000), days: [TidyDaySnapshot(code: "A", rows: day.rows, wasBuiltIn: false, supersetPrefs: ["bench": 1])])
check("backup survives save and load", T.encode(backup).flatMap(T.decode) == backup)

// 2. Gym statistics
typealias M = GymBrainMath
check("e1RM 100 kg x 5 at RPE 10 = 116.7", near(M.adjustedE1RM(weightKg: 100, reps: 5, rpe: 10), 116.67))
check("RPE 8 adds 2 reps in reserve", near(M.adjustedE1RM(weightKg: 100, reps: 5, rpe: 8), 123.33))
check("reps capped at 12", near(M.adjustedE1RM(weightKg: 100, reps: 30, rpe: 0), 140))
check("no weight -> no e1RM", M.adjustedE1RM(weightKg: 0, reps: 5, rpe: 8) == nil)
check("mean", near(M.mean([1, 2, 3, 4]), 2.5))
check("median of even list", near(M.median([4, 1, 3, 2]), 2.5))
check("empty mean is nil, not 0", M.mean([]) == nil)
check("perfect correlation = 1", near(M.pearson([1, 2, 3, 4, 5], [2, 4, 6, 8, 10]), 1))
check("reverse order spearman = -1", near(M.spearman([1, 2, 3, 4, 5], [50, 40, 30, 20, 10]), -1))
let pStrong = M.spearmanP(rho: 0.9, n: 20), pWeak = M.spearmanP(rho: 0.1, n: 20)
check("strong link has a small p, weak link a large one", pStrong < 0.01 && pWeak > 0.5)
let bh = M.benjaminiHochberg([0.01, 0.04, 0.03, 0.5])
check("multiple-test correction never lowers a p value", zip([0.01, 0.04, 0.03, 0.5], bh).allSatisfy { $1 >= $0 - 1e-12 } && bh.count == 4)
check("identical groups: no effect", near(M.cohenD([5, 6, 7, 5, 6], [5, 6, 7, 5, 6]), 0))

print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
