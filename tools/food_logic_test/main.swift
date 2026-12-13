import Foundation
let foods = CommonFoodsData.all
print("foods:", foods.count)
var bad = 0
var ids = Set<String>()
for f in foods {
    if !ids.insert(f.id).inserted { print("DUP id", f.id); bad += 1 }
    let n = f.per100
    let atw = 4*n.protein + 4*n.carbs + 9*f.per100.fat
    let diff = abs(atw - n.kcal)
    let tol = max(25.0, n.kcal * 0.22)
    if diff > tol && !f.hasAlcohol { print("ATWATER", f.id, n.kcal, "vs", atw); bad += 1 }
    if f.portions.isEmpty { print("NOPORTION", f.id); bad += 1 }
    for p in f.portions where p.grams <= 0 || p.grams > 1000 { print("PORTION?", f.id, p); bad += 1 }
    if n.protein + n.carbs + n.fat > 100.5 { print("MACRO>100", f.id); bad += 1 }
    if f.eachG == nil && f.aliases.isEmpty { print("noalias", f.id) }
}
print("data issues:", bad)
func t(_ s: String) {
    let r = FoodTextParser.parse(s, foods: foods)
    print("\n> \(s)")
    for i in r.items { let n = i.nutrients.rounded; print("  \(i.food.name) | \(i.amountText) | \(Int(n.kcal)) kcal P\(n.protein) C\(n.carbs) F\(n.fat)\(i.approximate ? " ~" : "")") }
    if !r.unmatched.isEmpty { print("  UNMATCHED:", r.unmatched) }
    let tot = r.total.rounded; print("  total \(Int(tot.kcal)) kcal P\(tot.protein)")
}
for s in ["2 eggs and toast", "2 eggs and 3 slices of toast", "200g chicken breast with rice", "a banana", "half a cup of oats", "1 cup rice, 2 tbsp olive oil", "3 tbsp honey",
          "large coffee with milk", "2 cups of tea", "yumurta və çörək", "2 yumurta ve ekmek", "2 яйца и хлеб", "100 g feta", "a handful of almonds", "10 almonds", "bread 2 slices", "rice 150g",
          "2 slices pizza", "mac and cheese", "chicken", "1.5 l water", "1,5 cups milk", "banana, apple, greek yogurt", "protein shake 1 scoop", "bananna", "300 ml orange juice", "1/2 avocado", "two eggs", "a couple of eggs", "glass of milk", "cup of rice", "xyzzy and 2 eggs", "1 can tuna", "2 beers", "5 dates", "salmon 200 g"] { t(s) }
print("\n--- search")
for q in ["chick", "egg", "yog", "milk", "sud", "mercimek", "tomat", "bread", "rice", "choc", "tea", "çay", "hamb", "olive", "protein"] {
    let r = FoodSearch.rank(q, in: foods, limit: 4).map { $0.food.name }
    print(q, "->", r)
}
print("\n--- picker")
var p = PortionPicker(food: foods.first { $0.id == "bread_white" }!)
print(p.amountText, p.nutrients.rounded.kcal); p.increase(); print(p.amountText, p.nutrients.rounded.kcal); p.decrease(); p.decrease(); print(p.amountText); p.preset100(); print(p.amountText); p.increase(); print(p.amountText); p.select(portion: 0); print(p.amountText)
let rice = foods.first { $0.id == "rice_white" }!
var p2 = PortionPicker(food: rice, lastGrams: 316); print(p2.amountText)
var p3 = PortionPicker(food: rice, lastGrams: 123); print(p3.amountText)
print("\n--- memory")
let now = Date()
var mem: [FoodMemoryEntry] = []
let e = FoodMemoryEntry(key: "egg_boiled", name: "Egg", emoji: "🥚", grams: 100, amountText: "2 eggs", per100: foods[0].per100, count: 0, lastUsed: now)
mem = FoodMemoryRanker.record(mem, e, now: now, hour: 8)
mem = FoodMemoryRanker.record(mem, e, now: now.addingTimeInterval(-86400), hour: 8)
var old = FoodMemoryEntry(key: "rice", name: "Rice", emoji: "🍚", grams: 150, amountText: "1 cup", per100: rice.per100, count: 5, lastUsed: now.addingTimeInterval(-86400*60)); old.hours = [13]
mem.append(old)
print(FoodMemoryRanker.rank(mem, now: now, hour: 8).map { $0.name })
var gate = RequestGate(limit: 3, window: 60)
print((0..<5).map { _ in gate.allow(now: now) })
var cache = SearchCache<[String]>(capacity: 2); cache.set("Egg ", ["a"]); cache.set("milk", ["b"]); cache.set("rice", ["c"]); print(cache.get("egg") as Any, cache.get("MILK") as Any)
