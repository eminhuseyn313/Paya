import Foundation

/// Backlog S2 (Dec 24 sweep, Emin's Dec 19 "Iron 0%, fiber 1%"): approximate minerals and vitamins
/// per 100 g for the most-logged catalog foods (USDA FoodData Central, rounded). Quick Add, the plate,
/// remembered foods and saved meals now carry them, so a day of quick logs no longer reads as 0%.
/// Foods not in this table stay "no data" (never counted as 0).
nonisolated struct FoodMicros: Codable, Hashable {
    var ironMg = 0.0, calciumMg = 0.0, magnesiumMg = 0.0, zincMg = 0.0
    var vitaminDMcg = 0.0, potassiumMg = 0.0, vitaminCMg = 0.0, sodiumMg = 0.0

    var isEmpty: Bool { ironMg + calciumMg + magnesiumMg + zincMg + vitaminDMcg + potassiumMg + vitaminCMg == 0 }

    static func + (a: FoodMicros, b: FoodMicros) -> FoodMicros {
        FoodMicros(ironMg: a.ironMg + b.ironMg, calciumMg: a.calciumMg + b.calciumMg, magnesiumMg: a.magnesiumMg + b.magnesiumMg,
                   zincMg: a.zincMg + b.zincMg, vitaminDMcg: a.vitaminDMcg + b.vitaminDMcg, potassiumMg: a.potassiumMg + b.potassiumMg,
                   vitaminCMg: a.vitaminCMg + b.vitaminCMg, sodiumMg: a.sodiumMg + b.sodiumMg)
    }
    func scaled(_ f: Double) -> FoodMicros {
        FoodMicros(ironMg: ironMg * f, calciumMg: calciumMg * f, magnesiumMg: magnesiumMg * f, zincMg: zincMg * f,
                   vitaminDMcg: vitaminDMcg * f, potassiumMg: potassiumMg * f, vitaminCMg: vitaminCMg * f, sodiumMg: sodiumMg * f)
    }

    /// Micros for `grams` of a catalog food id; nil when the food is not in the table.
    static func forFood(id: String, grams: Double) -> FoodMicros? {
        guard grams > 0, let v = per100[id] ?? per100[aliasOf[id] ?? ""] else { return nil }
        let m = FoodMicros(ironMg: v[0], calciumMg: v[1], magnesiumMg: v[2], zincMg: v[3],
                           vitaminDMcg: v[4], potassiumMg: v[5], vitaminCMg: v[6], sodiumMg: v[7])
        return m.scaled(grams / 100)
    }

    /// Sum over several foods; nil when none of them is known.
    static func sum(_ parts: [(id: String, grams: Double)]) -> FoodMicros? {
        let known = parts.compactMap { forFood(id: $0.id, grams: $0.grams) }
        guard !known.isEmpty else { return nil }
        return known.reduce(FoodMicros(), +)
    }

    private static let aliasOf: [String: String] = [
        "chicken_breast_raw": "chicken_breast", "chicken_tenderloin": "chicken_breast", "chicken_breast_skin": "chicken_breast",
        "chicken_thigh_skinless": "chicken_thigh", "chicken_drumstick": "chicken_thigh", "chicken_drumstick_skinless": "chicken_thigh",
        "beef_ribeye": "beef_steak", "lamb_chop": "lamb", "salmon_raw": "salmon", "tuna_oil": "tuna_water",
        "rice_basmati": "rice_white", "rice_jasmine": "rice_white", "pasta_whole": "pasta", "yogurt_greek_whole": "yogurt_greek",
        "qatiq": "yogurt_whole", "suzme": "yogurt_greek", "skyr": "yogurt_greek", "brynza": "feta", "lavash": "bread_white",
        "tandir_bread": "bread_white", "potato_baked": "potato_boiled", "potato_mashed": "potato_boiled"
    ]

    // [iron mg, calcium mg, magnesium mg, zinc mg, vitamin D µg, potassium mg, vitamin C mg, sodium mg] per 100 g
    private static let per100: [String: [Double]] = [
        "egg_boiled": [1.2, 50, 10, 1.1, 2.2, 126, 0, 124], "egg_fried": [1.9, 62, 13, 1.4, 2.2, 152, 0, 207],
        "egg_scrambled": [1.3, 66, 12, 1.2, 1.8, 132, 0, 145], "egg_white": [0.1, 7, 11, 0, 0, 163, 0, 166],
        "chicken_breast": [1.0, 15, 29, 1.0, 0.1, 256, 0, 74], "chicken_thigh": [1.1, 12, 23, 2.2, 0.1, 240, 0, 95],
        "turkey_breast": [0.7, 10, 30, 1.5, 0.1, 290, 0, 70], "beef_ground": [2.6, 18, 21, 6.3, 0.1, 320, 0, 80],
        "beef_steak": [2.7, 20, 25, 6.0, 0.1, 330, 0, 60], "lamb": [1.9, 17, 23, 4.5, 0.1, 310, 0, 72],
        "pork": [0.9, 19, 25, 2.4, 0.6, 360, 0, 60], "tuna_water": [1.0, 11, 27, 0.8, 1.7, 237, 0, 247],
        "salmon": [0.3, 15, 30, 0.4, 13.1, 384, 0, 61], "cod": [0.5, 14, 42, 0.6, 1.2, 244, 1, 78],
        "shrimp": [0.5, 70, 35, 1.6, 0, 170, 0, 111], "sardines": [2.9, 382, 39, 1.3, 4.8, 397, 0, 307],
        "tofu": [2.7, 350, 30, 0.8, 0, 121, 0, 7], "whey": [0.8, 470, 90, 1.6, 0, 630, 0, 220],
        "milk_whole": [0.03, 113, 10, 0.4, 1.1, 132, 0, 43], "milk_2": [0.02, 120, 11, 0.5, 1.2, 140, 0, 44],
        "milk_skim": [0.03, 122, 11, 0.4, 1.2, 156, 0, 42], "yogurt_whole": [0.05, 121, 12, 0.6, 0.1, 155, 0.5, 46],
        "yogurt_greek": [0.07, 110, 11, 0.5, 0, 141, 0, 36], "kefir": [0.04, 130, 12, 0.5, 1.0, 164, 0, 40],
        "ayran": [0.03, 60, 6, 0.3, 0, 80, 0, 300], "cottage_cheese": [0.1, 83, 8, 0.4, 0.1, 104, 0, 364],
        "cheddar": [0.1, 710, 27, 3.6, 0.6, 76, 0, 650], "mozzarella": [0.4, 505, 20, 2.9, 0.4, 76, 0, 630],
        "feta": [0.6, 490, 19, 2.9, 0.4, 62, 0, 1116], "rice_white": [0.2, 10, 12, 0.5, 0, 35, 0, 1],
        "rice_brown": [0.4, 10, 39, 0.6, 0, 79, 0, 4], "pasta": [0.5, 7, 18, 0.5, 0, 44, 0, 1],
        "oats_dry": [4.7, 54, 177, 4.0, 0, 429, 0, 2], "oatmeal": [0.9, 10, 27, 0.6, 0, 70, 0, 4],
        "bread_white": [3.6, 150, 25, 0.7, 0, 115, 0, 490], "bread_whole": [2.5, 107, 76, 1.9, 0, 250, 0, 450],
        "buckwheat": [0.8, 7, 51, 0.6, 0, 88, 0, 4], "bulgur": [1.0, 10, 32, 0.6, 0, 68, 0, 5],
        "quinoa": [1.5, 17, 64, 1.1, 0, 172, 0, 7], "potato_boiled": [0.3, 8, 20, 0.3, 0, 328, 7.4, 5],
        "sweet_potato": [0.7, 38, 27, 0.3, 0, 475, 19.6, 36], "lentils": [3.3, 19, 36, 1.3, 0, 369, 1.5, 2],
        "chickpeas": [2.9, 49, 48, 1.5, 0, 291, 1.3, 7], "black_beans": [2.1, 27, 70, 1.1, 0, 355, 0, 1],
        "kidney_beans": [2.9, 35, 42, 1.0, 0, 405, 1.2, 2], "hummus": [2.4, 38, 71, 1.8, 0, 228, 0, 380],
        "almonds": [3.7, 269, 270, 3.1, 0, 733, 0, 1], "walnuts": [2.9, 98, 158, 3.1, 0, 441, 1.3, 2],
        "hazelnuts": [4.7, 114, 163, 2.5, 0, 680, 6.3, 0], "cashews": [6.7, 37, 292, 5.8, 0, 660, 0.5, 12],
        "pistachios": [3.9, 105, 121, 2.2, 0, 1025, 5.6, 1], "peanuts": [4.6, 92, 168, 3.3, 0, 705, 0, 18],
        "peanut_butter": [1.7, 49, 154, 2.5, 0, 558, 0, 430], "pumpkin_seeds": [8.8, 46, 592, 7.8, 0, 809, 1.9, 7],
        "chia": [7.7, 631, 335, 4.6, 0, 407, 1.6, 16], "apple": [0.1, 6, 5, 0, 0, 107, 4.6, 1],
        "banana": [0.3, 5, 27, 0.2, 0, 358, 8.7, 1], "orange": [0.1, 40, 10, 0.1, 0, 181, 53, 0],
        "mandarin": [0.2, 37, 12, 0.1, 0, 166, 27, 2], "grapes": [0.4, 10, 7, 0.1, 0, 191, 3.2, 2],
        "strawberries": [0.4, 16, 13, 0.1, 0, 153, 59, 1], "blueberries": [0.3, 6, 6, 0.2, 0, 77, 9.7, 1],
        "watermelon": [0.2, 7, 10, 0.1, 0, 112, 8.1, 1], "pear": [0.2, 9, 7, 0.1, 0, 116, 4.3, 1],
        "peach": [0.3, 6, 9, 0.2, 0, 190, 6.6, 0], "kiwi": [0.3, 34, 17, 0.1, 0, 312, 93, 3],
        "pomegranate": [0.3, 10, 12, 0.4, 0, 236, 10, 3], "avocado": [0.6, 12, 29, 0.6, 0, 485, 10, 7],
        "dates": [1.0, 64, 54, 0.4, 0, 696, 0.4, 2], "raisins": [1.9, 50, 32, 0.2, 0, 749, 2.3, 11],
        "tomato": [0.3, 10, 11, 0.2, 0, 237, 13.7, 5], "cucumber": [0.3, 16, 13, 0.2, 0, 147, 2.8, 2],
        "lettuce": [0.9, 36, 13, 0.2, 0, 194, 9.2, 28], "carrot": [0.3, 33, 12, 0.2, 0, 320, 5.9, 69],
        "onion": [0.2, 23, 10, 0.2, 0, 146, 7.4, 4], "bell_pepper": [0.4, 7, 12, 0.3, 0, 211, 128, 4],
        "broccoli": [0.7, 47, 21, 0.4, 0, 316, 89, 33], "cabbage": [0.5, 40, 12, 0.2, 0, 170, 37, 18],
        "spinach": [2.7, 99, 79, 0.5, 0, 558, 28, 79], "spinach_cooked": [3.6, 136, 87, 0.8, 0, 466, 9.8, 70],
        "mushrooms": [0.5, 3, 9, 0.5, 0.2, 318, 2.1, 5], "zucchini": [0.4, 16, 18, 0.3, 0, 261, 17.9, 8],
        "eggplant": [0.2, 9, 14, 0.2, 0, 229, 2.2, 2], "dark_choc": [11.9, 73, 228, 3.3, 0, 715, 0, 20],
        "butter": [0, 24, 2, 0.1, 1.5, 24, 0, 640], "orange_juice": [0.2, 11, 11, 0.1, 0, 200, 50, 1],
        "honey": [0.4, 6, 2, 0.2, 0, 52, 0.5, 4], "pizza": [2.5, 190, 24, 1.3, 0, 170, 1, 600],
        "burger": [2.4, 60, 22, 2.5, 0, 250, 0, 500],
    ]
}

extension MealLog {
    /// Writes approximate micros onto a meal (S2). Leaves a meal that already has its own data alone.
    func applyMicros(_ m: FoodMicros?) {
        guard let m, !m.isEmpty, ironMg + calciumMg + magnesiumMg + zincMg + vitaminDMcg + potassiumMg + vitaminCMg == 0 else { return }
        ironMg = (m.ironMg * 10).rounded() / 10; calciumMg = m.calciumMg.rounded(); magnesiumMg = m.magnesiumMg.rounded()
        zincMg = (m.zincMg * 10).rounded() / 10; vitaminDMcg = (m.vitaminDMcg * 10).rounded() / 10
        potassiumMg = m.potassiumMg.rounded(); vitaminCMg = m.vitaminCMg.rounded()
        if sodiumMg == 0 { sodiumMg = m.sodiumMg.rounded() }
    }
    var microsValue: FoodMicros {
        FoodMicros(ironMg: ironMg, calciumMg: calciumMg, magnesiumMg: magnesiumMg, zincMg: zincMg,
                   vitaminDMcg: vitaminDMcg, potassiumMg: potassiumMg, vitaminCMg: vitaminCMg, sodiumMg: sodiumMg)
    }
}
