var total = 0, within1 = 0, exact = 0
for L in lifts {
    var w = 0, e = 0
    for _ in 0..<20 {
        let s = simulate(L)
        let got = runNew(s)?.reps ?? 0
        if abs(got - L.reps) <= 1 { w += 1 }; if got == L.reps { e += 1 }
    }
    total += 20; within1 += w; exact += e
    print("\(L.name): within 1 rep \(w)/20, exact \(e)/20")
}
var falseSets = 0
for k in 0..<3 { for _ in 0..<10 { if let r = runNew(fidget(k)), r.reps >= 3 { falseSets += 1 } } }
print("TOTAL within 1 rep \(within1)/\(total), exact \(exact)/\(total); false sets from fidgeting \(falseSets)/30")
