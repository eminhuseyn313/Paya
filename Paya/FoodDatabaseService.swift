import Foundation

// MARK: - Food Database Service
// Free tier: Open Food Facts (3M+ products worldwide, no API key needed)

@MainActor
@Observable
class FoodDatabaseService {

    static let shared = FoodDatabaseService()

    var isSearching: Bool = false
    var searchResults: [FoodProduct] = []
    var lastError: String? = nil

    // Be polite to the free services: remember answers and cap searches per minute.
    // Open Food Facts asks apps to keep searches low (about 10 a minute), so we allow 8.
    private var searchGate = RequestGate(limit: 8, window: 60)
    private var searchCache = SearchCache<[FoodProduct]>(capacity: 40)
    private var barcodeCache: [String: FoodProduct] = [:]

    /// Generic name, no personal info. Open Food Facts asks every app to identify itself.
    static let userAgent = "Paya/1.0 (iOS app, food search)"

    private func makeRequest(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    /// Only the fields we use, so answers stay small.
    private static let offFields = "code,product_name,product_name_en,brands,nutriments,serving_quantity,serving_size,image_front_thumb_url,image_thumb_url"

    // MARK: - Food Product

    struct FoodProduct: Identifiable, Hashable {
        let id: String
        let name: String
        let brand: String
        let proteinPer100g: Double
        let caloriesPer100g: Double
        let carbsPer100g: Double
        let fatPer100g: Double
        let servingSize: Double?
        let imageURL: String?
        let barcode: String?
        /// "Open Food Facts" (default, crowdsourced, strong for packaged
        /// products) or "USDA" (government-verified, strong for generic
        /// whole foods) — shown as a badge in search results so the user
        /// knows which kind of source they're looking at.
        var source: String = "Open Food Facts"
        /// Sodium/sugar per 100g — both already present in Open Food
        /// Facts' response, just never extracted before. Used to flag
        /// items against SymptomDietEngine's anti-inflammatory guidance
        /// (refined sugar, high sodium) at the point of logging, not after.
        var sodiumMgPer100g: Double? = nil
        var sugarGPer100g: Double? = nil
        var fiberGPer100g: Double? = nil
        /// Text from the package, e.g. "1 bar (40 g)". Only shown, never used for maths.
        var servingLabel: String? = nil

        /// FDA "high" threshold is ≥20%DV per serving (≥460mg sodium); WHO
        /// added-sugar guidance caps daily intake around 25g, so ≥15g/100g
        /// is a reasonable "notably high" bar for a single food. Both are
        /// per-100g heuristics (serving size varies and isn't always known
        /// at search time), so this is a caution flag, not a precise
        /// per-serving verdict — resolved to something more exact once a
        /// serving size is chosen.
        var isHighSodium: Bool { (sodiumMgPer100g ?? 0) >= 460 }
        var isHighSugar: Bool { (sugarGPer100g ?? 0) >= 15 }

        var displayName: String {
            brand.isEmpty ? name : "\(brand) — \(name)"
        }

        func nutritionFor(grams: Double) -> (protein: Double, calories: Double) {
            let factor = grams / 100.0
            return (proteinPer100g * factor, caloriesPer100g * factor)
        }
    }

    // MARK: - Barcode Lookup

    func lookupBarcode(_ code: String) async -> FoodProduct? {
        let digits = code.filter { $0.isNumber }
        guard digits.count >= 6, digits.count <= 14 else { return nil }
        if let cached = barcodeCache[digits] { return cached }
        var comps = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(digits).json")
        comps?.queryItems = [URLQueryItem(name: "fields", value: Self.offFields)]
        guard let url = comps?.url else { return nil }
        lastError = nil
        do {
            let (data, _) = try await URLSession.shared.data(for: makeRequest(url))
            let product = parseProduct(from: data)
            if let product { barcodeCache[digits] = product }
            return product
        } catch {
            lastError = Tr.f("Network error: %@", error.localizedDescription)
            return nil
        }
    }

    // MARK: - Text Search

    /// `usdaAPIKey` optional — pass it when available (AppState.usdaAPIKey)
    /// to also search USDA FoodData Central in parallel and merge results.
    /// USDA results are listed first: for a generic query like "chicken
    /// breast" they're the more authoritative, lab-verified answer, while
    /// Open Food Facts shines for specific branded products.
    func search(query: String, usdaAPIKey: String = "") async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            searchResults = []
            return
        }
        lastError = nil
        if let cached = searchCache.get(q) {
            searchResults = cached
            return
        }
        guard searchGate.allow() else {
            lastError = Tr.t("Too many online searches. Wait a minute, or pick from the list.")
            return
        }

        isSearching = true
        searchResults = []

        async let openFoodFacts = searchOpenFoodFacts(query: q)
        async let usda = searchUSDAAny(query: q, apiKey: usdaAPIKey)

        let (offResults, usdaResults) = await (openFoodFacts, usda)
        let merged = usdaResults + offResults
        if !Task.isCancelled { searchCache.set(q, merged) }
        searchResults = merged

        isSearching = false
    }

    /// Own key typed in Settings (old way) or, better, the Paya server function that holds the key.
    private func searchUSDAAny(query: String, apiKey: String) async -> [FoodProduct] {
        if !apiKey.isEmpty { return await searchUSDA(query: query, apiKey: apiKey) }
        let rows = await SupabaseClient.shared.searchFoodsUSDA(query: query)
        return rows.compactMap { row in
            guard let name = row["name"] as? String else { return nil }
            func num(_ k: String) -> Double { (row[k] as? Double) ?? Double(row[k] as? Int ?? 0) }
            let kcal = num("kcal"), protein = num("protein")
            guard kcal > 0 || protein > 0 else { return nil }
            let id = (row["id"] as? Int).map { "usda_\($0)" } ?? "usda_\(name)"
            var p = FoodProduct(id: id, name: name, brand: "", proteinPer100g: protein, caloriesPer100g: kcal,
                                carbsPer100g: num("carbs"), fatPer100g: num("fat"), servingSize: nil,
                                imageURL: nil, barcode: nil, source: "USDA")
            p.fiberGPer100g = num("fiber")
            return p
        }
    }

    private func searchOpenFoodFacts(query: String) async -> [FoodProduct] {
        var comps = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")
        comps?.queryItems = [
            URLQueryItem(name: "search_terms", value: query),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: "20"),
            URLQueryItem(name: "fields", value: Self.offFields),
        ]
        guard let url = comps?.url else { return [] }

        do {
            let (data, _) = try await URLSession.shared.data(for: makeRequest(url))
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let products = json["products"] as? [[String: Any]] else { return [] }
            return products.compactMap { parseProductDict($0) }
        } catch {
            lastError = Tr.t("Could not reach the online food list. Offline foods still work.")
            return []
        }
    }

    /// USDA FoodData Central — free API, requires a key from
    /// api.data.gov/signup (a real account signup the user does once,
    /// unlike Gemini's key this can't be provisioned automatically).
    /// Foundation/SR-Legacy data types are lab-analyzed government data —
    /// filtered to those two, skipping "Branded" (USDA also mirrors some
    /// branded products, but Open Food Facts already covers that ground
    /// better with fresher crowdsourced data).
    private func searchUSDA(query: String, apiKey: String) async -> [FoodProduct] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let urlString = "https://api.nal.usda.gov/fdc/v1/foods/search?query=\(encoded)&dataType=Foundation,SR%20Legacy&pageSize=10&api_key=\(apiKey)"
        guard let url = URL(string: urlString) else { return [] }

        do {
            let (data, response) = try await URLSession.shared.data(for: makeRequest(url))
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                lastError = http.statusCode == 403 ? Tr.t("USDA API key was rejected — check it in Settings.") : Tr.f("USDA search failed (HTTP %lld).", http.statusCode)
                return []
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let foods = json["foods"] as? [[String: Any]] else { return [] }
            return foods.compactMap { parseUSDAFood($0) }
        } catch {
            return [] // best-effort — Open Food Facts results still show even if USDA fails
        }
    }

    private func parseUSDAFood(_ dict: [String: Any]) -> FoodProduct? {
        guard let name = dict["description"] as? String,
              let nutrients = dict["foodNutrients"] as? [[String: Any]] else { return nil }

        func value(forNutrientNumber number: String) -> Double? {
            nutrients.first { ($0["nutrientNumber"] as? String) == number }?["value"] as? Double
        }

        // USDA nutrient numbers (per 100g, standard FDC nutrient IDs):
        // 203 protein, 204 fat, 205 carbohydrate, 208 energy (kcal)
        let protein = value(forNutrientNumber: "203") ?? 0
        let fat = value(forNutrientNumber: "204") ?? 0
        let carbs = value(forNutrientNumber: "205") ?? 0
        let calories = value(forNutrientNumber: "208") ?? value(forNutrientNumber: "957") ?? value(forNutrientNumber: "958") ?? 0
        guard protein > 0 || calories > 0 else { return nil }

        let fdcId = dict["fdcId"] as? Int ?? 0
        return FoodProduct(
            id: "usda_\(fdcId)",
            name: name.capitalized,
            brand: "",
            proteinPer100g: protein,
            caloriesPer100g: calories,
            carbsPer100g: carbs,
            fatPer100g: fat,
            servingSize: nil,
            imageURL: nil,
            barcode: nil,
            source: "USDA"
        )
    }

    // MARK: - Parsing

    private func parseProduct(from data: Data) -> FoodProduct? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = json["status"] as? Int,
              status == 1,
              let product = json["product"] as? [String: Any] else {
            return nil
        }
        return parseProductDict(product)
    }

    private func parseProductDict(_ dict: [String: Any]) -> FoodProduct? {
        guard let nutriments = dict["nutriments"] as? [String: Any] else { return nil }

        let name = (dict["product_name"] as? String)
            ?? (dict["product_name_en"] as? String)
            ?? "Unknown Product"

        guard !name.isEmpty, name != "Unknown Product" || (dict["code"] as? String) != nil else {
            return nil
        }

        let brand = (dict["brands"] as? String)?.components(separatedBy: ",").first?
            .trimmingCharacters(in: .whitespaces) ?? ""

        let protein = (nutriments["proteins_100g"] as? Double) ?? 0
        let calories: Double = {
            if let kcal = nutriments["energy-kcal_100g"] as? Double { return kcal }
            if let kj = nutriments["energy_100g"] as? Double { return (kj / 4.184).rounded() }   // some products only list kJ
            return 0
        }()
        let carbs = (nutriments["carbohydrates_100g"] as? Double) ?? 0
        let fat = (nutriments["fat_100g"] as? Double) ?? 0
        // OFF reports sodium in grams — convert to mg to match how sodium
        // is expressed everywhere else in this app (MealLog.sodiumMg etc.).
        let sodiumMg = (nutriments["sodium_100g"] as? Double).map { $0 * 1000 }
        let sugarG = nutriments["sugars_100g"] as? Double

        // Skip products with no useful nutrition data
        guard protein > 0 || calories > 0 else { return nil }

        let servingSize: Double? = {
            if let serving = dict["serving_quantity"] as? Double { return serving }
            if let servingStr = dict["serving_quantity"] as? String,
               let val = Double(servingStr) { return val }
            return nil
        }()

        return FoodProduct(
            id: (dict["code"] as? String) ?? UUID().uuidString,
            name: name,
            brand: brand,
            proteinPer100g: protein,
            caloriesPer100g: calories,
            carbsPer100g: carbs,
            fatPer100g: fat,
            servingSize: servingSize,
            imageURL: dict["image_front_thumb_url"] as? String
                ?? dict["image_thumb_url"] as? String,
            barcode: dict["code"] as? String,
            sodiumMgPer100g: sodiumMg,
            sugarGPer100g: sugarG,
            fiberGPer100g: nutriments["fiber_100g"] as? Double,
            servingLabel: dict["serving_size"] as? String
        )
    }

    // MARK: - Clear

    func clearResults() {
        searchResults = []
        lastError = nil
    }
}
