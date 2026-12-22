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
                emoji: emoji(forSymbol: f.categoryIcon),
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

    private static func emoji(forSymbol symbol: String) -> String {
        switch symbol {
        case "fish": return "🐟"
        case "cup.and.saucer": return "🥛"
        case "leaf": return "🌾"
        case "carrot": return "🥕"
        case "tree": return "🍎"
        case "takeoutbag.and.cup.and.straw": return "🍲"
        case "sun.horizon": return "🍳"
        default: return "🍽️"
        }
    }

    static func food(id: String) -> CommonFood? { all.first { $0.id == id } }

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
        return list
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
    func logQuickFood(name: String? = nil, food: String, nutrients n: FoodNutrients, context: ModelContext) -> UUID? {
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
        context.insert(meal)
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
