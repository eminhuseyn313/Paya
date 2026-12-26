import Foundation

/// Starred foods from search, kept on device. Shown at the top of an empty search.
struct FavFood: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let brand: String
    let proteinPer100g: Double
    let caloriesPer100g: Double
    let carbsPer100g: Double
    let fatPer100g: Double
    let servingSize: Double?

    var product: FoodDatabaseService.FoodProduct {
        FoodDatabaseService.FoodProduct(id: id, name: name, brand: brand, proteinPer100g: proteinPer100g,
                                        caloriesPer100g: caloriesPer100g, carbsPer100g: carbsPer100g,
                                        fatPer100g: fatPer100g, servingSize: servingSize, imageURL: nil, barcode: nil)
    }
}

enum FoodFavorites {
    private static let key = "paya_food_favorites_v1"

    static func all() -> [FavFood] {
        guard let d = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([FavFood].self, from: d) else { return [] }
        return list
    }
    static func isFavorite(_ id: String) -> Bool { all().contains { $0.id == id } }

    /// Returns the new state (true = now a favorite).
    @discardableResult
    static func toggle(_ p: FoodDatabaseService.FoodProduct) -> Bool {
        var list = all()
        if let i = list.firstIndex(where: { $0.id == p.id }) {
            list.remove(at: i)
            save(list); return false
        }
        list.insert(FavFood(id: p.id, name: p.name, brand: p.brand, proteinPer100g: p.proteinPer100g,
                            caloriesPer100g: p.caloriesPer100g, carbsPer100g: p.carbsPer100g,
                            fatPer100g: p.fatPer100g, servingSize: p.servingSize), at: 0)
        save(Array(list.prefix(60)))
        return true
    }
    private static func save(_ l: [FavFood]) {
        if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: key) }
    }
}
