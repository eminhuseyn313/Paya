import SwiftUI
import SwiftData

// MARK: - Quick Add support (catalog, memory, logging)
//
// Glue between the pure logic in FoodQuickLogic.swift and the app:
//   QuickFoodCatalog  - bundled world foods + the regional list (AZ / TR / RU)
//   FoodMemoryStore   - "Again" list: what you ate, how much, how often (on this device only)
//   NutritionViewModel.logQuickFood - one place that writes a MealLog WITH fat, carbs and fibre

@MainActor
enum QuickFoodCatalog {

    /// Bundled world foods first, then the foods for the person's region.
    static let all: [CommonFood] = CommonFoodsData.all + regional()

    private static func regional() -> [CommonFood] {
        let base = CommonFoodsData.all.count
        return RegionalFoodRouter.foods().enumerated().map { index, f in
            CommonFood(
                id: "reg_" + f.id,
                name: f.name,
                emoji: FoodIcon.emoji(id: f.id, name: f.name, localName: f.localName, categoryIcon: f.categoryIcon),
                category: "Local",
                per100: FoodNutrients(kcal: f.caloriesPer100g, protein: f.proteinPer100g,
                                      carbs: f.carbsPer100g, fat: f.fatPer100g, fiber: 0),
                eachG: nil,
                isLiquid: false,
                hasAlcohol: false,
                portions: [FoodPortion(unit: "serving", grams: f.typicalPortionG)],
                aliases: [f.localName],
                order: base + index
            )
        }
    }

    static func food(id: String) -> CommonFood? { all.first { $0.id == id } }

    /// Icon for a remembered food ("Again" / "Recent"). Uses today's catalog icon, so foods saved
    /// before G5 (fish on chicken, milk glass on cheese ...) show their own icon too.
    static func emoji(forMemoryKey key: String, stored: String) -> String {
        food(id: key)?.emoji ?? stored
    }

    /// Tile text: "Yağsız mal əti (qaynadılmış/qril)" -> ("Yağsız mal əti", "qaynadılmış/qril"),
    /// so the cooking note sits on a smaller second line instead of being cut with "…".
    static func tileName(_ food: CommonFood) -> (title: String, note: String?) {
        var full = Tr.t(food.name)
        // The shared strings file has "Küküdən (göyərtili omlet)" for this one; show the right word.
        if food.id == "kuku" || food.id == "reg_az_kuku" {
            full = DeepL10n.t(full, az: "Kükü (göyərtili omlet)", tr: full, ru: full)
        }
        return splitNote(full)
    }

    static func splitNote(_ full: String) -> (title: String, note: String?) {
        let s = full.trimmingCharacters(in: .whitespaces)
        if s.hasSuffix(")"), let open = s.range(of: " (") {
            let title = String(s[..<open.lowerBound])
            let note = String(s[open.upperBound..<s.index(before: s.endIndex)])
            if !title.isEmpty && !note.isEmpty { return (title, note) }
        }
        if s.count > 18, let comma = s.range(of: ", ") {
            let title = String(s[..<comma.lowerBound])
            let note = String(s[comma.upperBound...])
            if !title.isEmpty && !note.isEmpty { return (title, note) }
        }
        return (s, nil)
    }

    /// Foods shown first in the picture grid (ids from CommonFoodsData).
    static let popularIDs: [String] = [
        "egg_boiled", "chicken_breast", "rice_white", "bread_white", "banana", "apple", "milk_whole", "yogurt_greek",
        "oats_dry", "coffee", "tea", "water", "pasta", "potato_boiled", "tomato", "cucumber", "cheddar", "tuna_water",
        "salmon", "whey", "almonds", "olive_oil", "honey", "pizza", "orange", "avocado", "lentils", "beef_steak",
    ]

    static var popular: [CommonFood] { popularIDs.compactMap { food(id: $0) } }

    static let categoryOrder: [String] = [
        "Popular", "Protein", "Dairy", "Grains", "Fruit", "Veg", "Legumes", "Nuts", "Drinks", "Sweets", "Snacks", "Meals", "Fats", "Local",
    ]

    static func foods(inCategory category: String) -> [CommonFood] {
        if category == "Popular" { return popular }
        return all.filter { $0.category == category }
    }

    /// Only categories that have foods.
    static var categories: [String] {
        categoryOrder.filter { cat in cat == "Popular" || all.contains(where: { $0.category == cat }) }
    }
}

// MARK: - Open Food Facts / USDA product -> CommonFood

extension FoodDatabaseService.FoodProduct {
    var asCommonFood: CommonFood {
        var portions: [FoodPortion] = []
        if let s = servingSize, s > 0 { portions.append(FoodPortion(unit: "serving", grams: s)) }
        let isUSDA = source == "USDA"
        PackagedExtras.remember(id: isUSDA ? id : "off_" + id, sugarPer100: sugarGPer100g, sodiumPer100: sodiumMgPer100g)
        return CommonFood(
            id: isUSDA ? id : "off_" + id,
            name: displayName,
            emoji: isUSDA ? "🥗" : "🛒",
            category: isUSDA ? "USDA" : "Packaged",
            per100: FoodNutrients(kcal: caloriesPer100g, protein: proteinPer100g, carbs: carbsPer100g,
                                  fat: fatPer100g, fiber: fiberGPer100g ?? 0),
            eachG: nil, isLiquid: false, hasAlcohol: false,
            portions: portions, aliases: [], order: 5000)
    }
}

// MARK: - Memory (recent + frequent + last portion)

@MainActor
enum FoodMemoryStore {
    private static let key = "paya_food_memory_v1"

    static func all() -> [FoodMemoryEntry] {
        guard let d = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([FoodMemoryEntry].self, from: d) else { return [] }
        // Dec 30 (Emin's screenshot "4 eggs (200 g)"): portions saved before the Azerbaijani unit words
        // keep their English text. Rebuild "N unit(s) (G g)" in the app language when it reads.
        return list.map { e in
            var e = e
            e.amountText = relabel(e.amountText, liquid: e.isLiquid)
            return e
        }
    }

    /// "4 eggs (200 g)" -> "4 yumurta (200 q)" in Azerbaijani. Anything else is left as it is.
    static func relabel(_ text: String, liquid: Bool) -> String {
        guard PortionUnitAz.isOn else { return text }
        let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, let qty = Double(parts[0].replacingOccurrences(of: ",", with: ".")),
              let open = parts[1].firstIndex(of: "("), let close = parts[1].lastIndex(of: ")"), open < close else { return text }
        var unit = parts[1][..<open].trimmingCharacters(in: .whitespaces)
        let inside = parts[1][parts[1].index(after: open)..<close]
        guard let grams = Double(inside.split(separator: " ").first.map(String.init)?.replacingOccurrences(of: ",", with: ".") ?? "") else { return text }
        if PortionUnitAz.word[unit] == nil, unit.hasSuffix("s"), PortionUnitAz.word[String(unit.dropLast())] != nil {
            unit = String(unit.dropLast())
        }
        // Saved as the older Azerbaijani words ("4 yumurta (200 q)"): find the unit by its word.
        if unit == "yumurta" { unit = "egg" }
        if PortionUnitAz.word[unit] == nil, let key = PortionUnitAz.word.first(where: { $0.value == unit })?.key { unit = key }
        guard PortionUnitAz.word[unit] != nil else { return text }
        return FoodTextParser.amountText(quantity: qty, unit: unit, grams: grams, liquid: liquid)
    }

    static func ranked(limit: Int = 12) -> [FoodMemoryEntry] {
        let hour = Calendar.current.component(.hour, from: Date())
        return FoodMemoryRanker.rank(all(), hour: hour, limit: limit)
    }

    static func lastGrams(for foodID: String) -> Double? {
        all().first { $0.key == foodID }?.grams
    }

    static func remember(food: CommonFood, grams: Double, amountText: String) {
        let hour = Calendar.current.component(.hour, from: Date())
        let entry = FoodMemoryEntry(key: food.id, name: food.name, emoji: food.emoji, grams: grams,
                                    amountText: amountText, per100: food.per100, isLiquid: food.isLiquid,
                                    count: 1, lastUsed: Date())
        let updated = FoodMemoryRanker.record(all(), entry, hour: hour)
        if let d = try? JSONEncoder().encode(updated) { UserDefaults.standard.set(d, forKey: key) }
    }

    static func forget(key k: String) {
        let updated = all().filter { $0.key != k }
        if let d = try? JSONEncoder().encode(updated) { UserDefaults.standard.set(d, forKey: key) }
    }

    /// "Clear All Data" calls this.
    static func wipe() { UserDefaults.standard.removeObject(forKey: key) }
}

// MARK: - Logging with full macros

extension NutritionViewModel {

    /// English slot name by time of day. Same words the rest of the app already stores.
    /// Yemək qeydi A: the slot the person picked (Səhər / Günorta / Axşam / Gecə). nil = by the clock.
    static var slotOverride: String? = nil

    static func mealSlot(hour: Int = Calendar.current.component(.hour, from: Date())) -> String {
        if let o = slotOverride { return o }
        return hour < 11 ? "Breakfast" : (hour < 16 ? "Lunch" : (hour < 21 ? "Dinner" : "Snack"))
    }

    /// Writes one MealLog with protein, calories, fat, carbs and fibre (the older paths dropped fat and carbs).
    /// Returns the new meal's id so the screen can offer Undo.
    @discardableResult
    func logQuickFood(name: String? = nil, food: String, nutrients n: FoodNutrients, micros: FoodMicros? = nil,
                      sugarG: Double = 0, sodiumMg: Double = 0, context: ModelContext) -> UUID? {
        guard let log = todaysLog else { return nil }
        let meal = MealLog(
            name: name ?? Self.mealSlot(),
            food: food,
            protein: n.protein.rounded(),
            calories: n.kcal.rounded(),
            fatG: (n.fat * 10).rounded() / 10,
            carbsG: (n.carbs * 10).rounded() / 10,
            fiberG: (n.fiber * 10).rounded() / 10
        )
        meal.applyMicros(micros)   // backlog S2: minerals and vitamins travel with quick logs
        // Dec 27 (backlog "save sugar and sodium from products"): packaged foods carry their label values.
        if sugarG > 0 { meal.sugarG = (sugarG * 10).rounded() / 10 }
        if sodiumMg > 0 { meal.sodiumMg = sodiumMg.rounded() }
        context.insert(meal)
        DoseAnchors.mealLogged(context: context)   // backlog T5 A: meal doses remind now
        DoseStore.foodLogged(food, context: context)   // Dec 27: whey as food ticks the whey supplement
        meal.nutritionLog = log
        log.meals.append(meal)
        log.recalculateTotals()
        try? context.save()
        load(context: context)
        mealVersion += 1
        appStateRef?.dataRefreshTrigger = UUID()
        Haptics.medium()
        return meal.id
    }

    /// Removes meals by id (the Undo button).
    func undoQuickFoods(ids: [UUID], context: ModelContext) {
        for id in ids {
            if let meal = meals.first(where: { $0.id == id }) { deleteMeal(meal, context: context) }
        }
    }
}


// MARK: - Sugar and sodium of packaged foods (Dec 27)
/// Open Food Facts / USDA give sugar and sodium per 100 g; CommonFood has no room for them,
/// so they are kept here by food id until the food is logged.
@MainActor
enum PackagedExtras {
    private static var per100: [String: (sugar: Double, sodium: Double)] = [:]
    static func remember(id: String, sugarPer100: Double?, sodiumPer100: Double?) {
        let s = max(0, sugarPer100 ?? 0), n = max(0, sodiumPer100 ?? 0)
        guard s > 0 || n > 0 else { return }
        if per100.count > 300 { per100.removeAll() }
        per100[id] = (s, n)
    }
    static func amounts(id: String, grams: Double) -> (sugarG: Double, sodiumMg: Double) {
        guard let v = per100[id], grams > 0 else { return (0, 0) }
        return (v.sugar * grams / 100, v.sodium * grams / 100)
    }
}

// MARK: - Food picker chips (Dec 30, Emin's pick 8B)

/// Hamısı · Yerli · Səhər · Ət · Süd · Şirin, then the catalog's own categories.
@MainActor
enum FoodPickerFilter {
    static let all = "_all", local = "_local", breakfast = "_breakfast", meat = "_meat", dairy = "_dairy", sweet = "_sweet"

    static var chips: [String] {
        [all, local, breakfast, meat, dairy, sweet]
            + QuickFoodCatalog.categories.filter { !["Dairy", "Sweets", "Local"].contains($0) }
    }

    static func title(_ chip: String) -> String {
        switch chip {
        case all: return NCopy.t("All", "Hamısı")
        case local: return NCopy.t("Local", "Yerli")
        case breakfast: return NCopy.t("Breakfast", "Səhər")
        case meat: return NCopy.t("Meat", "Ət")
        case dairy: return NCopy.t("Dairy", "Süd")
        case sweet: return NCopy.t("Sweet", "Şirin")
        default: return Tr.t(chip)
        }
    }

    /// Foods added on Dec 30, 2026 ("Yeni" for 14 days).
    static let newIDs: Set<String> = ["kete", "xangal", "fasali", "sabzi_qovurma", "chighirtma", "kufta_bozbash",
                                      "lahmacun", "pide", "manti", "borsch", "syrniki", "tarragon"]
    private static let newUntil = DateComponents(calendar: .current, year: 2027, month: 1, day: 13).date ?? .distantPast
    static func isNew(_ id: String) -> Bool { newIDs.contains(id) && Date() < newUntil }

    private static let meatEmoji: Set<String> = ["🍗", "🥩", "🍖", "🥓", "🌭", "🦃", "🦆", "🍢"]
    private static let breakfastWords = ["egg", "oat", "porridge", "bread", "toast", "yogurt", "cottage", "honey", "jam",
                                         "tea", "coffee", "milk", "butter", "croissant", "pancake", "simit", "bagel",
                                         "kuku", "syrniki", "granola", "corn_flakes", "cheese", "kaymak", "suzme", "qatiq"]

    private static func isLocal(_ f: CommonFood) -> Bool {
        if f.category == "Local" { return true }
        let az: Set<Character> = ["ə", "ı", "ğ", "Ə"]
        return f.name.contains(where: { az.contains($0) }) || f.aliases.contains { $0.contains(where: { az.contains($0) }) }
    }

    static func foods(_ chip: String) -> [CommonFood] {
        let list = QuickFoodCatalog.all
        switch chip {
        case all:
            // Popular foods first, then the rest in catalog order.
            let pop = QuickFoodCatalog.popular
            let ids = Set(pop.map(\.id))
            return pop + list.filter { !ids.contains($0.id) }
        case local: return list.filter(isLocal)
        case breakfast: return list.filter { f in breakfastWords.contains { f.id.contains($0) } }
        case meat: return list.filter { meatEmoji.contains($0.emoji) }
        case dairy: return list.filter { $0.category == "Dairy" }
        case sweet: return list.filter { $0.category == "Sweets" }
        default: return QuickFoodCatalog.foods(inCategory: chip)
        }
    }
}
