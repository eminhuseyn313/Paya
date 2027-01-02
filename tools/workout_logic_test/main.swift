import Foundation
// Jan 2 2027 regression: set maths (kg/lb, volume, estimated max, records, plates, one-side sets).
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  : \(n)" : "FAIL: \(n)"); if !ok { fails += 1 } }
func near(_ a: Double, _ b: Double, _ t: Double = 0.01) -> Bool { abs(a - b) <= t }

// Units
check("kg -> lb -> kg round trip", near(WeightUnit.kg(fromLb: WeightUnit.lb(fromKg: 80)), 80))
check("100 kg shows as 220.46 lb", near(WeightUnit.display(100, useLbs: true), 220.46, 0.02))
check("tidy keeps 2 decimals", WeightUnit.tidy(12.3456) == 12.35)

// Estimated max
check("1 rep: e1RM = weight", LoadMath.e1RM(weight: 100, reps: 1) == 100)
check("e1RM grows with reps", LoadMath.e1RM(weight: 100, reps: 8) > LoadMath.e1RM(weight: 100, reps: 5))
check("e1RM capped at 12 reps", LoadMath.e1RM(weight: 50, reps: 30) == LoadMath.e1RM(weight: 50, reps: 12))
check("no weight or no reps -> 0", LoadMath.e1RM(weight: 0, reps: 5) == 0 && LoadMath.e1RM(weight: 50, reps: 0) == 0)

// Records
check("heavier set is a record", LoadMath.isPR(weight: 102.5, reps: 5, prevWeight: 100, prevReps: 5, assisted: false))
check("same weight, more reps is a record", LoadMath.isPR(weight: 100, reps: 6, prevWeight: 100, prevReps: 5, assisted: false))
check("same set is not a record", !LoadMath.isPR(weight: 100, reps: 5, prevWeight: 100, prevReps: 5, assisted: false))
check("first ever set is not a record (nothing to beat)", !LoadMath.isPR(weight: 100, reps: 5, prevWeight: 0, prevReps: 0, assisted: false))
check("assisted: less help is a record", LoadMath.isPR(weight: 20, reps: 5, prevWeight: 30, prevReps: 5, assisted: true))
check("assisted: more help is not", !LoadMath.isPR(weight: 40, reps: 8, prevWeight: 30, prevReps: 5, assisted: true))
check("assisted better weight = lower", LoadMath.isBetterWeight(20, than: 30, assisted: true) && !LoadMath.isBetterWeight(40, than: 30, assisted: true))

// Load profiles and volume
let bench = LoadProfile.infer(name: "Barbell Bench Press")
check("barbell bench: volume = kg x reps", near(LoadMath.volumeKg(entered: 60, reps: 10, repsRight: 0, isWarmUp: false, profile: bench, bodyKg: 80), 600))
check("warm-up sets add no volume", LoadMath.volumeKg(entered: 60, reps: 10, repsRight: 0, isWarmUp: true, profile: bench, bodyKg: 80) == 0)
let db = LoadProfile.infer(name: "Dumbbell Bench Press")
print("info: dumbbell bench entry =", db.entry)
let assisted = LoadProfile.infer(name: "Assisted Pull-Up")
check("assisted pull-up is assisted", assisted.isAssisted)
check("assisted pull-up load = body - help", near(LoadMath.loadPerRepKg(entered: 20, profile: assisted, bodyKg: 80), 60))
check("assisted with no body weight -> 0, not negative", LoadMath.loadPerRepKg(entered: 20, profile: assisted, bodyKg: 0) == 0)
check("help bigger than body -> 0, not negative", LoadMath.loadPerRepKg(entered: 100, profile: assisted, bodyKg: 80) == 0)
check("negative entry never gives negative volume", LoadMath.volumeKg(entered: -20, reps: 10, repsRight: 0, isWarmUp: false, profile: bench, bodyKg: 80) == 0)

// One side at a time
check("left + right reps add up", LoadMath.totalReps(reps: 8, repsRight: 7) == 15)
check("negative reps never count", LoadMath.totalReps(reps: -3, repsRight: 0) == 0)

// Plates
let p = PlateMath.breakdown(total: 100, bar: 20, plates: PlateMath.standardPlatesKg)
check("100 kg on a 20 kg bar = 25 + 15 per side", p.perSide == [25, 15] && p.missing == 0)
let odd = PlateMath.breakdown(total: 101, bar: 20, plates: PlateMath.standardPlatesKg)
check("101 kg can't be built: says what is missing", near(odd.missing, 1) && near(odd.achieved, 100))
check("below the bar: empty bar", PlateMath.breakdown(total: 15, bar: 20, plates: PlateMath.standardPlatesKg).perSide.isEmpty)
check("plates per side", PlateMath.platesPerSide(total: 60, bar: 20) == 20 && PlateMath.total(platesPerSide: 20, bar: 20) == 60)
print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
