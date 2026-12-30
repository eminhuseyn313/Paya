import Foundation

// MARK: - Quick food logic (pure Foundation)
//
// No SwiftUI, no SwiftData, no network, no Tr. Everything here runs on the Linux
// Swift compiler so it can be tested with real examples (see docs/design/18).
// It does four jobs:
//   1. TextFold    - make text easy to compare ("Süd" -> "sud", "Yumurta" -> "yumurta")
//   2. FoodSearch  - rank foods for a typed query (instant, offline)
//   3. FoodTextParser - turn "2 eggs and 3 slices of toast" into foods + grams
//   4. PortionPicker / FoodMemoryRanker / RequestGate - small rules used by the screens

// MARK: Nutrition numbers

struct FoodNutrients: Hashable, Codable {
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0

    static let zero = FoodNutrients()

    func scaled(_ factor: Double) -> FoodNutrients {
        FoodNutrients(kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor,
                      fat: fat * factor, fiber: fiber * factor)
    }

    static func + (a: FoodNutrients, b: FoodNutrients) -> FoodNutrients {
        FoodNutrients(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs,
                      fat: a.fat + b.fat, fiber: a.fiber + b.fiber)
    }

    /// Same numbers rounded the way people read them (whole kcal, one decimal for grams).
    var rounded: FoodNutrients {
        func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        return FoodNutrients(kcal: kcal.rounded(), protein: r1(protein), carbs: r1(carbs), fat: r1(fat), fiber: r1(fiber))
    }
}

struct FoodPortion: Hashable, Codable {
    let unit: String      // "slice", "cup", "egg", "tbsp" ...
    let grams: Double     // grams (or ml for drinks) in ONE of this unit
}

struct CommonFood: Identifiable, Hashable {
    let id: String
    let name: String
    let emoji: String
    let category: String
    let per100: FoodNutrients      // per 100 g (or per 100 ml for drinks)
    let eachG: Double?             // grams of one single piece ("10 almonds"), if it makes sense
    let isLiquid: Bool
    let hasAlcohol: Bool
    let portions: [FoodPortion]    // first one is the default
    let aliases: [String]
    let order: Int                 // position in the bundled list (popular first)
    var original: String = ""      // English source name when `name` is translated

    var defaultPortion: FoodPortion { portions.first ?? FoodPortion(unit: "serving", grams: 100) }
    var unitSuffix: String { isLiquid ? "ml" : "g" }

    func nutrients(grams: Double) -> FoodNutrients { per100.scaled(grams / 100.0) }

    // Pre-computed search keys (folded + stemmed). Filled once at init.
    let keys: [[String]]

    init(id: String, name: String, emoji: String, category: String, per100: FoodNutrients,
         eachG: Double?, isLiquid: Bool, hasAlcohol: Bool, portions: [FoodPortion],
         aliases: [String], order: Int, original: String = "") {
        self.original = original
        self.id = id; self.name = name; self.emoji = emoji; self.category = category
        self.per100 = per100; self.eachG = eachG; self.isLiquid = isLiquid; self.hasAlcohol = hasAlcohol
        self.portions = portions; self.aliases = aliases; self.order = order
        var k: [[String]] = []
        for text in [name] + aliases {
            let t = TextFold.stemmedTokens(text).filter { !FoodSearch.stopWords.contains($0) }
            if !t.isEmpty { k.append(t) }
        }
        self.keys = k
    }

    static func == (a: CommonFood, b: CommonFood) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

// MARK: - Text folding

enum TextFold {
    private static let map: [Character: String] = [
        "ə": "e", "ı": "i", "ö": "o", "ü": "u", "ş": "s", "ç": "c", "ğ": "g",
        "â": "a", "î": "i", "û": "u", "é": "e", "è": "e", "ê": "e", "á": "a", "à": "a",
        "ó": "o", "ú": "u", "í": "i", "ñ": "n", "ё": "е", "й": "и",
        "½": " 1/2 ", "¼": " 1/4 ", "¾": " 3/4 ", "⅓": " 1/3 ", "⅔": " 2/3 ",
    ]

    /// Lowercase + remove accents (also Azerbaijani/Turkish letters). Keeps punctuation.
    static func fold(_ s: String) -> String {
        var out = ""
        for ch in s.lowercased() {
            if ch == "\u{307}" { continue }   // dot left over from İ
            if let m = map[ch] { out += m } else { out.append(ch) }
        }
        return out
    }

    static func isWordChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber
    }

    /// Words only. "Chicken breast, cooked" -> ["chicken","breast","cooked"]
    static func words(_ s: String) -> [String] {
        var result: [String] = []
        var cur = ""
        for ch in fold(s) {
            if isWordChar(ch) { cur.append(ch) } else if !cur.isEmpty { result.append(cur); cur = "" }
        }
        if !cur.isEmpty { result.append(cur) }
        return result
    }

    /// Very small plural remover so "eggs" == "egg" and "tomatoes" == "tomato".
    /// It is applied to BOTH sides of every comparison, so odd results (hummus -> hummu) still match.
    static func stem(_ w: String) -> String {
        guard w.count > 3 else { return w }
        if w.hasSuffix("ies"), w.count > 4 { return String(w.dropLast(3)) + "y" }
        if w.hasSuffix("oes") { return String(w.dropLast(2)) }
        if w.hasSuffix("ss") { return w }
        if w.hasSuffix("s") { return String(w.dropLast()) }
        return w
    }

    static func stemmedTokens(_ s: String) -> [String] { words(s).map { stem($0) } }

    /// Small edit-distance check (<= 1 change) used for typos like "bananna".
    static func withinOneEdit(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        if abs(x.count - y.count) > 1 { return false }
        if x == y { return true }
        var i = 0, j = 0, edits = 0
        while i < x.count && j < y.count {
            if x[i] == y[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if x.count > y.count { i += 1 }
            else if y.count > x.count { j += 1 }
            else { i += 1; j += 1 }
        }
        edits += (x.count - i) + (y.count - j)
        return edits <= 1
    }
}

// MARK: - Search ranking

enum FoodSearch {
    static let stopWords: Set<String> = [
        "a", "an", "the", "of", "some", "my", "with", "fresh", "plain", "big", "small", "large",
        "medium", "little", "about", "around", "approx", "x", "and"
    ]

    /// Ranks foods for a typed query. `livePrefix` lets the last word be unfinished ("chick" finds chicken).
    static func rank(_ query: String, in foods: [CommonFood], livePrefix: Bool = true, limit: Int = 30) -> [(food: CommonFood, score: Double)] {
        let q = TextFold.stemmedTokens(query).filter { !stopWords.contains($0) }
        guard !q.isEmpty else { return [] }
        var scored: [(CommonFood, Double)] = []
        for food in foods {
            var best = 0.0
            for (ki, key) in food.keys.enumerated() {
                let s = score(q, key: key, livePrefix: livePrefix) - (ki == 0 ? 0 : 3)
                if s > best { best = s }
            }
            guard best >= 200 else { continue }
            // Popular foods first when the match is equal; shorter names beat long ones.
            best += max(0, 4 - Double(food.order) / 80.0)
            scored.append((food, best))
        }
        scored.sort { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.order < b.0.order
        }
        return Array(scored.prefix(limit)).map { (food: $0.0, score: $0.1) }
    }

    static func best(_ query: String, in foods: [CommonFood]) -> CommonFood? {
        rank(query, in: foods, livePrefix: false, limit: 1).first?.food
    }

    private static func score(_ q: [String], key: [String], livePrefix: Bool) -> Double {
        if q == key { return 1000 }
        if Set(q) == Set(key) { return 950 }
        if key.count >= q.count, Array(key.prefix(q.count)) == q { return 880 - Double(key.count - q.count) * 8 }

        var matched = 0.0
        for (i, t) in q.enumerated() {
            if key.contains(t) { matched += 1; continue }
            if livePrefix, i == q.count - 1, t.count >= 2, key.contains(where: { $0.hasPrefix(t) }) { matched += 0.9; continue }
            if t.count >= 4, key.contains(where: { TextFold.withinOneEdit($0, t) }) { matched += 0.75; continue }
        }
        let ratio = matched / Double(q.count)
        if ratio >= 0.999 { return 640 + 120 * (Double(q.count) / Double(max(key.count, q.count))) }
        if ratio >= 0.5 { return 300 * ratio + 60 * (matched / Double(max(key.count, 1))) }
        return 0
    }
}

// MARK: - Text parser ("2 eggs and 3 slices of toast")

struct ParsedFoodItem: Identifiable {
    let id = UUID()
    let raw: String
    let food: CommonFood
    let quantity: Double
    let unit: String        // what the person said, in plain words: "slice", "g", "egg"
    let grams: Double
    /// True when the unit could not be converted exactly (we guessed from the default portion).
    let approximate: Bool

    var nutrients: FoodNutrients { food.nutrients(grams: grams) }
    var amountText: String { FoodTextParser.amountText(quantity: quantity, unit: unit, grams: grams, liquid: food.isLiquid) }
    var logText: String { "\(food.name) · \(amountText)" }
}

struct ParseResult {
    var items: [ParsedFoodItem]
    var unmatched: [String]       // pieces of text we could not match to any food
    var total: FoodNutrients { items.reduce(.zero) { $0 + $1.nutrients } }
}

enum FoodTextParser {

    // Unit words (already folded) -> canonical unit
    static let unitWords: [String: String] = {
        var m: [String: String] = [:]
        func add(_ canon: String, _ words: [String]) { for w in words { m[w] = canon } }
        add("g", ["g", "gr", "gram", "grams", "gramm", "grm", "qram", "г", "гр", "грамм", "грамма", "грамм"])
        add("kg", ["kg", "kilo", "kilos", "kilogram", "kilograms", "кг"])
        add("oz", ["oz", "ounce", "ounces"])
        add("lb", ["lb", "lbs", "pound", "pounds"])
        add("ml", ["ml", "milliliter", "milliliters", "millilitre", "millilitres", "мл"])
        add("l", ["l", "liter", "liters", "litre", "litres", "litr", "л", "литр"])
        add("cup", ["cup", "cups", "fincan", "chashka", "чашка", "чашки"])
        add("glass", ["glass", "glasses", "stekan", "stakan", "bardak", "стакан", "стакана"])
        add("tbsp", ["tbsp", "tbs", "tablespoon", "tablespoons", "qasiq", "kasik", "ложка", "ложки", "ст.л"])
        add("tsp", ["tsp", "teaspoon", "teaspoons", "ч.л"])
        add("slice", ["slice", "slices", "dilim", "ломтик", "ломтика", "кусочек"])
        add("piece", ["piece", "pieces", "pcs", "pc", "adet", "eded", "шт", "штук", "штуки", "штука", "кусок", "куска"])
        add("bowl", ["bowl", "bowls", "kase", "kasa", "миска", "тарелка"])
        add("handful", ["handful", "handfuls", "ovuc", "горсть"])
        add("can", ["can", "cans", "tin", "tins", "banka", "konserve"])
        add("bottle", ["bottle", "bottles", "shishe", "sise", "бутылка"])
        add("scoop", ["scoop", "scoops", "olcu"])
        add("serving", ["serving", "servings", "portion", "portions", "porsiya", "porsiyon", "порция"])
        add("bar", ["bar", "bars"])
        add("pot", ["pot", "pots", "tub"])
        add("tbsp", ["spoon", "spoons"])
        return m
    }()

    static let numberWords: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
        "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "half": 0.5, "quarter": 0.25, "couple": 2, "few": 3,
        "dozen": 12,
        // Azerbaijani (folded)
        "bir": 1, "iki": 2, "uc": 3, "dord": 4, "bes": 5, "alti": 6, "yeddi": 7, "sekiz": 8, "doqquz": 9, "yarim": 0.5,
        // Turkish (folded)
        "dort": 4, "yedi": 7, "dokuz": 9,
        // Russian
        "один": 1, "одна": 1, "одно": 1, "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5, "шесть": 6,
        "полтора": 1.5, "половина": 0.5,
    ]

    private static let filler: Set<String> = ["of", "a", "an", "the", "some", "my", "x", "about", "around", "approx", "approximately", "and", "with", "və", "ve", "и", "ile", "da", "de"]

    /// Split on separators. "2 eggs + toast, tea" -> ["2 eggs", "toast", "tea"]
    static func segments(_ text: String) -> [String] {
        var s = TextFold.fold(text)
        // decimal comma: "1,5 cups" -> "1.5 cups"
        let chars = Array(s)
        var fixed = ""
        for (i, c) in chars.enumerated() {
            if c == ",", i > 0, i + 1 < chars.count, chars[i - 1].isNumber, chars[i + 1].isNumber { fixed.append(".") } else { fixed.append(c) }
        }
        s = fixed
        for sep in [" and ", " plus ", " with ", " və ", " ve ", " и ", " ile ", " then ", " & ", "\n", ";", ",", "+", " + "] {
            s = s.replacingOccurrences(of: sep, with: "|")
        }
        return s.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Splits "200g" -> "200 g" and "2x" -> "2 x" so numbers and units are separate tokens.
    static func tokens(_ segment: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var curIsDigit: Bool? = nil
        func flush() { if !cur.isEmpty { out.append(cur); cur = "" }; curIsDigit = nil }
        for ch in segment {
            if ch == "." && curIsDigit == true { cur.append(ch); continue }
            if ch == "/" && curIsDigit == true { cur.append(ch); continue }
            if ch == "." && curIsDigit == nil { flush(); continue }
            if ch.isNumber {
                if curIsDigit == false { flush() }
                curIsDigit = true; cur.append(ch)
            } else if ch.isLetter || ch == "%" {
                if curIsDigit == true { flush() }
                curIsDigit = false; cur.append(ch)
            } else { flush() }
        }
        flush()
        return out
    }

    static func number(_ t: String) -> Double? {
        if let d = Double(t) { return d }
        if t.contains("/") {
            let p = t.split(separator: "/")
            if p.count == 2, let a = Double(p[0]), let b = Double(p[1]), b != 0 { return a / b }
        }
        return numberWords[t]
    }

    /// Parses one piece of text. Returns nil when no food in the list matches.
    static func parseSegment(_ segment: String, foods: [CommonFood]) -> ParsedFoodItem? {
        let toks = tokens(segment)
        guard !toks.isEmpty else { return nil }

        var quantity: Double? = nil
        var unitCanon: String? = nil
        var unitSaid: String? = nil
        var explicitGrams: (Double, String)? = nil   // second "30g" later in the text wins

        var i = 0
        var removed = Set<Int>()
        func tryQuantity(at start: Int) -> (value: Double, next: Int)? {
            guard start < toks.count else { return nil }
            let t = toks[start]
            if (t == "a" || t == "an") && start == 0 {
                // "a couple of eggs", "a few nuts": the number word comes next
                if start + 1 < toks.count, numberWords[toks[start + 1]] != nil { return nil }
                return (1, start + 1)
            }
            guard let n = number(t), !(t == "bir" && start > 0) else { return nil }
            var value = n
            var next = start + 1
            // "1 1/2"
            if next < toks.count, toks[next].contains("/"), let f = number(toks[next]), !t.contains("/") { value += f; next += 1 }
            if t == "dozen" { value = 12 }
            return (value, next)
        }

        while i < toks.count {
            // "cup of rice" (no number): one cup
            if quantity == nil, i == 0, toks.count > 1, let u = unitWords[toks[0]] {
                quantity = 1; unitCanon = u; unitSaid = toks[0]; removed.insert(0)
                i = 1
                while i < toks.count, ["a", "an", "of"].contains(toks[i]) { removed.insert(i); i += 1 }
                continue
            }
            if quantity == nil, let q = tryQuantity(at: i) {
                quantity = q.value
                for k in i..<q.next { removed.insert(k) }
                var j = q.next
                // skip "a", "of" after half/couple ("half a cup", "a couple of")
                while j < toks.count, ["a", "an", "of"].contains(toks[j]) { removed.insert(j); j += 1 }
                if j < toks.count, let u = unitWords[toks[j]] {
                    unitCanon = u; unitSaid = toks[j]; removed.insert(j); j += 1
                }
                i = j
                continue
            }
            // A later "30 g" / "250 ml" is an exact amount for the food mentioned before it.
            if quantity != nil, let q = tryQuantity(at: i), q.next < toks.count, let u = unitWords[toks[q.next]], ["g", "kg", "ml", "l", "oz", "lb"].contains(u) {
                explicitGrams = (q.value, u)
                for k in i...q.next { removed.insert(k) }
                i = q.next + 1
                continue
            }
            i += 1
        }
        let remaining = toks.enumerated().filter { !removed.contains($0.offset) }.map { $0.element }
        let cleaned = remaining.filter { !filler.contains($0) && !(unitWords[$0] != nil && quantity != nil) }
        guard !cleaned.isEmpty else { return nil }

        guard let food = FoodSearch.best(cleaned.joined(separator: " "), in: foods) else { return nil }

        let qty = quantity ?? 1
        var grams = 0.0
        var approx = false
        var said = unitSaid ?? ""
        if let (v, u) = explicitGrams {
            grams = convertMetric(v, unit: u) ?? v
            said = u
            return ParsedFoodItem(raw: segment, food: food, quantity: v, unit: u, grams: grams, approximate: false)
        }
        if let u = unitCanon {
            let r = gramsFor(food: food, quantity: qty, unit: u)
            grams = r.grams; approx = r.approximate
            said = canonicalLabel(u)
        } else if let each = food.eachG {
            grams = qty * each; said = food.portions.first(where: { abs($0.grams - each) < 0.01 })?.unit ?? "piece"
        } else {
            grams = qty * food.defaultPortion.grams; said = food.defaultPortion.unit
        }
        return ParsedFoodItem(raw: segment, food: food, quantity: qty, unit: said, grams: grams, approximate: approx)
    }

    static func canonicalLabel(_ u: String) -> String { u }

    static func convertMetric(_ v: Double, unit: String) -> Double? {
        switch unit {
        case "g", "ml": return v
        case "kg", "l": return v * 1000
        case "oz": return v * 28.3495
        case "lb": return v * 453.592
        default: return nil
        }
    }

    /// Grams for "quantity of unit" of this food.
    static func gramsFor(food: CommonFood, quantity: Double, unit: String) -> (grams: Double, approximate: Bool) {
        if let g = convertMetric(quantity, unit: unit) { return (g, false) }
        // exact match with one of this food's own portions ("slice", "cup", "can" ...)
        if let p = food.portions.first(where: { TextFold.stem(TextFold.fold($0.unit)) == TextFold.stem(unit) }) {
            return (quantity * p.grams, false)
        }
        // "piece" -> one single piece
        if unit == "piece", let each = food.eachG { return (quantity * each, false) }
        if unit == "piece", let p = food.portions.first { return (quantity * p.grams, false) }
        // kitchen volumes for drinks and oils (1 ml is about 1 g)
        if food.isLiquid {
            switch unit {
            case "cup": return (quantity * 240, true)
            case "glass": return (quantity * 250, true)
            case "tbsp": return (quantity * 15, true)
            case "tsp": return (quantity * 5, true)
            case "bottle": return (quantity * 500, true)
            case "can": return (quantity * 330, true)
            default: break
            }
        }
        if unit == "tbsp" { return (quantity * 15, true) }
        if unit == "tsp" { return (quantity * 5, true) }
        return (quantity * food.defaultPortion.grams, true)
    }

    static func parse(_ text: String, foods: [CommonFood]) -> ParseResult {
        var items: [ParsedFoodItem] = []
        var unmatched: [String] = []
        // Whole text is one known dish name? ("mac and cheese", "coffee with milk") keep it together.
        let whole = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !whole.isEmpty, !whole.contains(","), FoodSearch.rank(whole, in: foods, livePrefix: false, limit: 1).first.map({ $0.score >= 940 }) == true,
           let one = parseSegment(TextFold.fold(whole), foods: foods) {
            return ParseResult(items: [one], unmatched: [])
        }
        for seg in segments(text) {
            if let item = parseSegment(seg, foods: foods) { items.append(item) } else { unmatched.append(seg) }
        }
        return ParseResult(items: items, unmatched: unmatched)
    }

    private static let noPlural: Set<String> = ["g", "kg", "ml", "l", "oz", "lb", "tbsp", "tsp", "ml", "serving"]

    static func numberText(_ v: Double) -> String {
        if v == v.rounded() { return String(Int(v)) }
        let fractions: [(Double, String)] = [(0.25, "¼"), (0.5, "½"), (0.75, "¾")]
        let whole = floor(v)
        let frac = v - whole
        for (f, s) in fractions where abs(frac - f) < 0.001 { return whole == 0 ? s : "\(Int(whole))\(s)" }
        return String(format: "%.1f", v)
    }

    /// "2 slices (56 g)", "150 g", "1 cup (158 g)"
    static func amountText(quantity: Double, unit: String, grams: Double, liquid: Bool) -> String {
        let suffix = liquid ? "ml" : (PortionUnitAz.isOn ? "q" : "g")
        let gramsInt = Int(grams.rounded())
        if unit == "g" || unit == "ml" { return "\(gramsInt) \(suffix)" }
        // Dec 27 (backlog "localise portion unit words"): Azerbaijani words, no plural after a number.
        if PortionUnitAz.isOn, let az = PortionUnitAz.word[unit] {
            if noPlural.contains(unit) && unit != "serving" { return "\(numberText(quantity)) \(az)" }
            // Dec 30 (Emin 5A ③): "4 ədəd · 200 q" (was "4 eggs (200 g)", then "4 yumurta (200 q)").
            return "\(numberText(quantity)) \(az) · \(gramsInt) \(suffix)"
        }
        let u = (quantity > 1 && !noPlural.contains(unit) && !unit.hasSuffix("s")) ? unit + "s" : unit
        if noPlural.contains(unit) && unit != "serving" { return "\(numberText(quantity)) \(u)" }
        return "\(numberText(quantity)) \(u) (\(gramsInt) \(suffix))"
    }
}

// MARK: - Portion picker (big steppers + presets)

struct PortionPicker {
    enum Mode: Equatable { case portion(Int), grams }

    let food: CommonFood
    private(set) var mode: Mode
    private(set) var quantity: Double

    /// `lastGrams` is what the person ate last time (remembered), if any.
    init(food: CommonFood, lastGrams: Double? = nil) {
        self.food = food
        if let last = lastGrams, last > 0 {
            // express the remembered amount in the default portion when it is a clean multiple
            let p = food.defaultPortion
            let q = last / p.grams
            if !food.portions.isEmpty, q >= 0.25, q <= 20, abs(q * 4 - (q * 4).rounded()) < 0.02 {
                self.mode = .portion(0); self.quantity = (q * 4).rounded() / 4
            } else {
                self.mode = .grams; self.quantity = last.rounded()
            }
        } else if food.portions.isEmpty {
            self.mode = .grams; self.quantity = 100
        } else {
            self.mode = .portion(0); self.quantity = 1
        }
    }

    var unitLabel: String {
        switch mode {
        case .portion(let i): return food.portions[i].unit
        case .grams: return food.unitSuffix
        }
    }

    var grams: Double {
        switch mode {
        case .portion(let i): return quantity * food.portions[i].grams
        case .grams: return quantity
        }
    }

    var nutrients: FoodNutrients { food.nutrients(grams: grams) }

    var step: Double {
        switch mode {
        case .portion: return 0.5
        case .grams: return quantity >= 200 ? 25 : (quantity >= 50 ? 10 : 5)
        }
    }

    var minimum: Double {
        switch mode { case .portion: return 0.25; case .grams: return 5 }
    }

    mutating func increase() { quantity = min(quantity + stepUp, 5000) }
    mutating func decrease() { quantity = max(minimum, quantity - stepDown) }

    private var stepUp: Double { step }
    private var stepDown: Double {
        if case .grams = mode { return quantity > 200 ? 25 : (quantity > 50 ? 10 : 5) }
        return quantity <= 1 ? 0.25 : 0.5
    }

    /// Switch unit and keep roughly the same amount of food.
    mutating func select(portion index: Int) {
        let g = grams
        mode = .portion(index)
        let q = g / food.portions[index].grams
        quantity = max(0.25, (q * 4).rounded() / 4)
    }

    mutating func selectGrams() {
        let g = grams
        mode = .grams
        quantity = max(5, g.rounded())
    }

    /// The "100 g" preset.
    mutating func preset100() { mode = .grams; quantity = 100 }

    mutating func setQuantity(_ q: Double) { quantity = max(minimum, q) }

    var amountText: String {
        FoodTextParser.amountText(quantity: quantity, unit: unitLabel, grams: grams, liquid: food.isLiquid)
    }
}

// MARK: - Catalog (bundled list)

enum CommonFoodCatalog {
    /// One row per food: id|name|emoji|category|kcal|protein|carbs|fat|fiber|eachG|flags|portions|aliases
    static func parse(rows: String) -> [CommonFood] {
        var out: [CommonFood] = []
        for line in rows.split(whereSeparator: { $0 == "\n" }) {
            let f = line.split(separator: "|", omittingEmptySubsequences: false).map { String($0) }
            guard f.count >= 13, let kcal = Double(f[4]), let p = Double(f[5]), let c = Double(f[6]),
                  let fat = Double(f[7]), let fib = Double(f[8]) else { continue }
            let portions: [FoodPortion] = f[11].split(separator: ";").compactMap { part in
                let kv = part.split(separator: "=")
                guard kv.count == 2, let g = Double(kv[1]) else { return nil }
                return FoodPortion(unit: String(kv[0]), grams: g)
            }
            let aliases = f[12].split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            out.append(CommonFood(
                id: f[0], name: Tr.t(f[1]), emoji: f[2], category: f[3],
                per100: FoodNutrients(kcal: kcal, protein: p, carbs: c, fat: fat, fiber: fib),
                eachG: Double(f[9]), isLiquid: f[10].contains("L"), hasAlcohol: f[10].contains("A"),
                portions: portions, aliases: aliases + (Tr.t(f[1]) == f[1] ? [] : [f[1]]), order: out.count, original: Tr.t(f[1]) == f[1] ? "" : f[1]))
        }
        return out
    }
}

// MARK: - Remembered foods (recent + frequent, remembers last portion)

struct FoodMemoryEntry: Codable, Hashable, Identifiable {
    var key: String            // catalog id, or "off_<barcode>"
    var name: String
    var emoji: String
    var grams: Double          // last portion
    var amountText: String     // "2 eggs (100 g)"
    var per100: FoodNutrients
    var isLiquid: Bool = false
    var count: Int
    var lastUsed: Date
    var hours: [Int] = []      // hours of day it was logged (last 12)

    var id: String { key }
    var nutrients: FoodNutrients { per100.scaled(grams / 100.0) }
}

enum FoodMemoryRanker {
    /// Score = how often, with older logs counting less (half-life about 3 weeks),
    /// plus a bonus when it is usually eaten at this time of day.
    static func score(_ e: FoodMemoryEntry, now: Date, hour: Int) -> Double {
        let ageDays = max(0, now.timeIntervalSince(e.lastUsed) / 86_400)
        var s = Double(e.count) * pow(0.5, ageDays / 21.0) + (ageDays < 1 ? 0.6 : 0)
        let near = e.hours.filter { abs($0 - hour) <= 1 || abs($0 - hour) >= 23 }.count
        if near > 0 { s += 0.4 * Double(min(near, 4)) }
        return s
    }

    static func rank(_ entries: [FoodMemoryEntry], now: Date = Date(), hour: Int, limit: Int = 12) -> [FoodMemoryEntry] {
        entries.sorted { score($0, now: now, hour: hour) > score($1, now: now, hour: hour) }.prefix(limit).map { $0 }
    }

    /// Adds or updates one entry. Keeps the 80 most useful.
    static func record(_ list: [FoodMemoryEntry], _ entry: FoodMemoryEntry, now: Date = Date(), hour: Int) -> [FoodMemoryEntry] {
        var l = list
        if let i = l.firstIndex(where: { $0.key == entry.key }) {
            var e = l[i]
            e.count += 1; e.lastUsed = now; e.grams = entry.grams; e.amountText = entry.amountText
            e.per100 = entry.per100; e.name = entry.name
            e.hours = Array((e.hours + [hour]).suffix(12))
            l[i] = e
        } else {
            var e = entry
            e.count = 1; e.lastUsed = now; e.hours = [hour]
            l.append(e)
        }
        if l.count > 80 { l = rank(l, now: now, hour: hour, limit: 80) }
        return l
    }
}

// MARK: - Request gate (keeps us polite to free services)

/// Allows at most `limit` requests in any `window` seconds. Open Food Facts asks apps to keep search
/// requests low (about 10 a minute), so we cap at 8 and answer the rest from the offline list.
struct RequestGate {
    let limit: Int
    let window: TimeInterval
    private(set) var stamps: [Date] = []

    init(limit: Int, window: TimeInterval) { self.limit = limit; self.window = window }

    mutating func allow(now: Date = Date()) -> Bool {
        stamps = stamps.filter { now.timeIntervalSince($0) < window }
        guard stamps.count < limit else { return false }
        stamps.append(now)
        return true
    }
}

/// Small least-recently-used cache for search answers.
struct SearchCache<Value> {
    private var store: [String: Value] = [:]
    private var order: [String] = []
    let capacity: Int
    init(capacity: Int = 60) { self.capacity = capacity }

    static func key(_ query: String) -> String { TextFold.words(query).joined(separator: " ") }

    mutating func get(_ query: String) -> Value? {
        let k = Self.key(query)
        guard let v = store[k] else { return nil }
        order.removeAll { $0 == k }; order.append(k)
        return v
    }

    mutating func set(_ query: String, _ value: Value) {
        let k = Self.key(query)
        store[k] = value
        order.removeAll { $0 == k }; order.append(k)
        while order.count > capacity { let old = order.removeFirst(); store[old] = nil }
    }
}


// MARK: - Portion unit words in Azerbaijani (Dec 27)
// Kept here (not in the strings file) so the Linux food test still compiles this file alone.
enum PortionUnitAz {
    static var isOn: Bool {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return code.hasPrefix("az")
    }
    /// Shown label for a unit ("slice" -> "dilim"); English when not listed.
    static func label(_ unit: String) -> String { isOn ? (word[unit] ?? unit) : unit }

    static let word: [String: String] = [
        "serving": "porsiya", "piece": "ədəd", "slice": "dilim", "cup": "stəkan", "glass": "stəkan", "mug": "fincan",
        "tbsp": "xörək qaşığı", "tsp": "çay qaşığı", "spoon": "qaşıq", "scoop": "ölçü qaşığı", "handful": "ovuc",
        "bowl": "kasa", "plate": "boşqab", "small": "kiçik", "medium": "orta", "large": "böyük", "half": "yarım",
        "egg": "ədəd", "2 eggs": "2 ədəd", "white": "ağ hissə", "yolk": "sarı", "breast": "döş", "thigh": "bud",
        "drumstick": "baldır", "wing": "qanad", "fillet": "fileto", "steak": "steyk", "chop": "kotlet", "patty": "kotlet",
        "link": "sosiska", "sausage": "kolbasa", "skewer": "şiş", "nugget": "naget", "heart": "ürək", "palm": "ovuc boyda",
        "bar": "batonçik", "block": "blok", "bottle": "butulka", "can": "banka", "bag": "paket", "pot": "qazan",
        "pint": "pint", "shot": "qədəh", "stick": "çubuq", "cube": "kub", "square": "kvadrat", "sheet": "vərəq",
        "pat": "parça", "ball": "kürəcik", "clove": "diş", "bunch": "dəstə", "stalk": "saplaq", "spear": "zoğ", "ear": "qıça",
        "apple": "alma", "apricot": "ərik", "avocado": "avokado", "banana": "banan", "cherry": "albalı", "date": "xurma",
        "feijoa": "feyxoa", "fig": "əncir", "kiwi": "kivi", "lemon": "limon", "lime": "laym", "lychee": "liçi",
        "mandarin": "naringi", "mango": "manqo", "nectarine": "nektarin", "orange": "portağal", "peach": "şaftalı",
        "pear": "armud", "persimmon": "xurma", "plum": "gavalı", "pomelo": "pomelo", "prune": "qara gavalı qurusu",
        "quince": "heyva", "strawberry": "çiyələk", "almond": "badam", "cashew": "keşyu", "hazelnut": "fındıq",
        "peanut": "araxis", "pistachio": "püstə", "walnut": "qoz", "olive": "zeytun", "artichoke": "artişok",
        "carrot": "yerkökü", "cucumber": "xiyar", "kohlrabi": "kələm turpu", "leek": "pırasa", "onion": "soğan",
        "pepper": "bibər", "pickle": "duzlu xiyar", "potato": "kartof", "radish": "turp", "tomato": "pomidor",
        "zucchini": "balqabaq", "bagel": "beyql", "burger": "burger", "cake": "tort dilimi", "cookie": "peçenye",
        "cracker": "kraker", "croissant": "kruassan", "donut": "ponçik", "dumpling": "düşbərə", "hot dog": "hot-doq",
        "muffin": "keks", "pancake": "blin", "pita": "pita", "sandwich": "sendviç", "tortilla": "tortilla", "wrap": "dürmək",
        "qutab": "qutab", "armudu": "armudu stəkan", "armudu glass": "armudu stəkan",
    ]
}
