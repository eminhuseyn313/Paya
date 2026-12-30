import Foundation

// MARK: - One icon per food (G5)
//
// The regional lists (AzeFoodsData / TrFoodsData / RuFoodsData) have no picture of their own, so
// the "Add food" grid used to show the CATEGORY icon on every food: a fish on chicken, beef and eggs,
// a milk glass on süzmə and cheese, wheat on rice and bread, an apple on walnuts.
//
// Order of lookup:
//   1. `byID`     - one hand-picked emoji for every regional food (all AZ, TR and RU ids).
//   2. `keywords` - for a regional food added later and not in `byID`: words in its id / names.
//   3. category   - last resort only, and never a fish or a fruit (see `categoryFallback`).
// The bundled world foods (CommonFoodsData / ExtraFoodsData) carry their own emoji in the row.
// Full list for review: docs/FOOD-ICONS.md

enum FoodIcon {

    /// Emoji for a regional food. `id` is the raw id ("az_walnuts"), without the "reg_" prefix.
    static func emoji(id: String, name: String, localName: String, categoryIcon: String) -> String {
        if let e = byID[id] { return e }
        if let e = keywordMatch(id: id, name: name, localName: localName) { return e }
        return categoryFallback(categoryIcon)
    }

    /// True when the food has its own icon (not the category's). Used by the review list.
    static func hasOwnIcon(id: String, name: String, localName: String) -> Bool {
        byID[id] != nil || keywordMatch(id: id, name: name, localName: localName) != nil
    }

    // MARK: 1. Hand-picked, every regional food

    static let byID: [String: String] = [
        // Azerbaijan
        "az_chicken_breast": "🍗",
        "az_beef_lean": "🥩",
        "az_lamb_kebab": "🍢",
        "az_lule_chicken": "🍢",
        "az_fish_kutum": "🐟",
        "az_eggs": "🥚",
        "az_kuku": "🍳",
        "az_suzme": "🫙",
        "az_qatiq": "🥣",
        "az_ayran": "🥛",
        "az_motal": "🧀",
        "az_white_cheese": "🧀",
        "az_cottage": "🥣",
        "az_plov_rice": "🍚",
        "az_buckwheat": "🥣",
        "az_lavash": "🫓",
        "az_tandir": "🍞",
        "az_oats": "🥣",
        "az_choban": "🥗",
        "az_greens": "🌿",
        "az_grilled_veg": "🫑",
        "az_badimjan": "🍆",
        "az_pomegranate": "🍎",
        "az_walnuts": "🌰",
        "az_hazelnuts": "🌰",
        "az_dried_apricot": "🍑",
        "az_apple": "🍎",
        "az_feijoa": "🥝",
        "az_merci": "🍲",
        "az_dovga": "🥣",
        "az_chicken_soup": "🍲",
        // Türkiye
        "tr_chicken_breast": "🍗",
        "tr_kofte": "🧆",
        "tr_adana": "🍢",
        "tr_fish_sea_bass": "🐟",
        "tr_eggs": "🥚",
        "tr_kuru_fasulye": "🫘",
        "tr_yogurt": "🥣",
        "tr_ayran": "🥛",
        "tr_beyaz_peynir": "🧀",
        "tr_kasar": "🧀",
        "tr_lor": "🧀",
        "tr_bulgur": "🥣",
        "tr_pilav": "🍚",
        "tr_ekmek": "🍞",
        "tr_simit": "🥯",
        "tr_gozleme": "🫓",
        "tr_coban": "🥗",
        "tr_zeytinyagli": "🫛",
        "tr_mercimek_cig": "🧆",
        "tr_menemen": "🍳",
        "tr_sucuklu_yumurta": "🍳",
        "tr_acma": "🥐",
        "tr_fig": "🍐",
        "tr_cherry": "🍒",
        "tr_pistachios": "🥜",
        "tr_dried_mulberry": "🫐",
        "tr_mercimek": "🍲",
        "tr_tarhana": "🍲",
        "tr_iskembe": "🍲",
        // Russia / CIS
        "ru_chicken_breast": "🍗",
        "ru_beef_stew": "🥘",
        "ru_pelmeni": "🥟",
        "ru_salmon": "🐟",
        "ru_eggs": "🥚",
        "ru_kotlety": "🍗",
        "ru_tvorog": "🥣",
        "ru_kefir": "🥛",
        "ru_ryazhenka": "🥛",
        "ru_smetana": "🫙",
        "ru_adygeysky": "🧀",
        "ru_buckwheat": "🥣",
        "ru_ovsyanka": "🥣",
        "ru_black_bread": "🍞",
        "ru_rice": "🍚",
        "ru_blini": "🥞",
        "ru_vinegret": "🥗",
        "ru_olivye": "🥗",
        "ru_svekolnik": "🥗",
        "ru_kapusta": "🥬",
        "ru_apple": "🍎",
        "ru_berries": "🫐",
        "ru_sunflower_seeds": "🌻",
        "ru_cedar_nuts": "🌰",
        "ru_borsch": "🍲",
        "ru_shchi": "🍲",
        "ru_solyanka": "🍲",
        "ru_ukha": "🍲",
    ]

    // MARK: 2. Words in the id or names (first match wins, so dishes come before ingredients)

    private static let keywords: [(words: [String], emoji: String)] = [
        (["dovğa", "dovga"], "🥣"),
        (["soup", "şorba", "sorba", "çorba", "corba", "суп", "борщ", "щи", "уха", "piti", "bozbaş", "bozbash"], "🍲"),
        (["salad", "salat", "салат", "винегрет", "оливье"], "🥗"),
        (["dolma", "dolması", "düşbərə", "dushbara", "pelmeni", "пельмени", "dumpling", "manti", "mantı"], "🥟"),
        (["qutab", "gözleme", "gozleme", "lavash", "lavaş", " pita"], "🫓"),
        (["kebab", "kabab", "lülə", "lule", "tikə", "шашлык", "adana"], "🍢"),
        (["köfte", "kofte", "kotlet", "котлет"], "🧆"),
        (["plov", "pilav", "pilaf", "düyü", " rice", "рис"], "🍚"),
        (["eggplant", "badımcan", "patlıcan", "баклажан"], "🍆"),
        (["kükü", "kuku", "omelet", "omlet", "menemen", "scrambled", "fried egg", "qayganaq", "омлет"], "🍳"),
        (["egg", "yumurta", "яйц"], "🥚"),
        (["chicken", "toyuq", "tavuk", "куриц", "курин", "turkey", "hindi"], "🍗"),
        (["beef", "mal əti", "dana", "говяд", "steak", "veal"], "🥩"),
        (["lamb", "quzu", "qoyun", "kuzu", "баран", "mutton"], "🍖"),
        (["fish", "balıq", "balığı", "balik", "levrek", "salmon", "лосос", "рыб", "kütüm", "sturgeon", "nərə"], "🐟"),
        (["ayran", "kefir", "кефир", "milk", "süd", "süt", "молок", "ряженк"], "🥛"),
        (["süzmə", "suzme", "labneh", "smetana", "сметан", "sour cream", "qaymaq", "kaymak"], "🫙"),
        (["yogurt", "yoğurt", "qatıq", "qatiq", "kəsmik", "kesmik", "cottage", "творог", "tvorog"], "🥣"),
        (["cheese", "pendir", "peynir", "сыр", "brynza", "brınza"], "🧀"),
        (["bread", "çörək", "ekmek", "хлеб", "tandir", "təndir"], "🍞"),
        (["simit", "bagel"], "🥯"),
        (["blini", "блин", "pancake"], "🥞"),
        ([" oat", "yulaf", "овся", "buckwheat", "qarabaşaq", "греч", "bulgur", "porridge", "sıyıq", "каша"], "🥣"),
        (["walnut", "qoz", "hazelnut", "fındıq", "chestnut", "şabalıd", "pine nut", "кедр"], "🌰"),
        (["pistachio", "peanut", "almond", "badam", "fıstık", " nut"], "🥜"),
        (["sunflower", "семечк", "günəbaxan"], "🌻"),
        (["bean", "lobya", "fasulye", "фасол", "lentil", "mərci", "mercimek", "чечевиц", "chickpea", "noxud", "nohut"], "🫘"),
        (["herb", "göyərti", "greens", "зелень", "dill", "şüyüd", "parsley", "cəfəri"], "🌿"),
        (["cabbage", "kələm", "lahana", "капуст", "sauerkraut"], "🥬"),
        (["tomato", "pomidor", "domates", "помидор"], "🍅"),
        (["cucumber", "xiyar", "salatalık", "огур"], "🥒"),
        (["pepper", "bibər", "biber", "перец"], "🫑"),
        (["potato", "kartof", "patates", "картоф"], "🥔"),
        (["apricot", "ərik", "kayısı", "абрикос", "peach", "şaftalı"], "🍑"),
        (["apple", "alma", "яблок"], "🍎"),
        ([" pear", "armud", "armut", "груш", "quince", "heyva"], "🍐"),
        (["grape", "üzüm", "виноград", "raisin", "kişmiş"], "🍇"),
        (["cherry", "albalı", "gilas", "kiraz", "вишн", "черешн", "zoğal"], "🍒"),
        (["berry", "berries", "ягод", "mulberry", " tut ", " dut "], "🫐"),
        (["watermelon", "qarpız", "karpuz", "арбуз"], "🍉"),
        (["melon", "yemiş", "qovun", "kavun", "дын"], "🍈"),
        (["banana", "banan"], "🍌"),
        (["orange", "portağal", "mandarin", "апельсин"], "🍊"),
        (["lemon", "limon", "лимон"], "🍋"),
        (["kiwi", "feijoa", "feyxoa", "фейхоа"], "🥝"),
        ([" fig", "əncir", "incir", "инжир"], "🍐"),
        (["plum", "gavalı", "чернослив", "prune"], "🍑"),
        (["pomegranate", " nar ", "гранат"], "🍎"),
        (["honey", " bal ", " jam", "mürəbbə", "мёд", "варень"], "🍯"),
        (["paxlava", "baklava", "şəkərbura", "shakarbura", "halva", "dessert"], "🥮"),
        ([" tea", "çay", "чай"], "🍵"),
        (["coffee", "qəhvə", "kahve", "кофе"], "☕"),
        (["olive", "zeytun", "zeytin", "олив"], "🫒"),
    ]

    private static func keywordMatch(id: String, name: String, localName: String) -> String? {
        let hay = " " + [id.replacingOccurrences(of: "_", with: " "), name, localName]
            .joined(separator: " ").lowercased() + " "
        for rule in keywords where rule.words.contains(where: { hay.contains($0) }) {
            return rule.emoji
        }
        return nil
    }

    // MARK: 3. Category, last resort (neutral: never a fish or a fruit on the wrong food)

    static func categoryFallback(_ symbol: String) -> String {
        switch symbol {
        case "cup.and.saucer": return "🥛"
        case "takeoutbag.and.cup.and.straw": return "🍲"
        case "sun.horizon": return "🍳"
        default: return "🍽️"
        }
    }
}
