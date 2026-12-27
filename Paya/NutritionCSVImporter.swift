import Foundation

// MARK: - Nutrition CSV importer (Foundation only)
// Parses food-log exports from Cronometer (servings + daily summary),
// MacroFactor and any generic CSV that has a date column and calories /
// protein / carbs / fat columns. Detection is by header names, never by file
// name. No SwiftData, no UIKit: this file compiles and is tested on Linux.
// NutritionImportView.swift turns the result into MealLog rows.

struct ImportedMeal: Identifiable, Equatable {
    let id = UUID()
    /// Start of the calendar day this entry belongs to.
    var day: Date
    /// Day + time of day (time defaults by meal slot when the file has none).
    var loggedAt: Date
    /// Meal slot shown in the app: Breakfast / Lunch / Dinner / Snack / Meal / Daily total.
    var slot: String
    /// What was eaten (or "Daily total" style label for day-level rows).
    var food: String
    var calories: Double
    var protein: Double
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var ironMg: Double = 0
    var calciumMg: Double = 0
    var magnesiumMg: Double = 0
    var zincMg: Double = 0
    var vitaminDMcg: Double = 0
    var potassiumMg: Double = 0
    var vitaminCMg: Double = 0
    /// Set by `markDuplicates`: already in the app (same day + name + calories).
    var isDuplicate = false

    static func == (lhs: ImportedMeal, rhs: ImportedMeal) -> Bool { lhs.id == rhs.id }
}

enum NutritionCSVFormat: String {
    case cronometerServings, cronometerDaily, macroFactor, generic
}

enum NutritionCSVProblem: Equatable {
    case emptyFile
    case noDateColumn
    case noNutritionColumns
    case noUsableRows
}

struct NutritionCSVParseResult {
    var format: NutritionCSVFormat = .generic
    var meals: [ImportedMeal] = []
    /// Rows skipped because they had no date or no nutrition (for example unlogged days).
    var skippedRows = 0
    var problem: NutritionCSVProblem? = nil

    var newCount: Int { meals.filter { !$0.isDuplicate }.count }
    var duplicateCount: Int { meals.filter { $0.isDuplicate }.count }
}

enum NutritionCSVParser {

    // MARK: Public entry points

    static func parse(data: Data, calendar: Calendar = .current) -> NutritionCSVParseResult {
        // Dec 27: MacroFactor exports .xlsx; read its first sheet as CSV.
        if XLSXReader.looksLikeXLSX(data) {
            return parse(text: XLSXReader.csv(from: data) ?? "", calendar: calendar)
        }
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        return parse(text: text, calendar: calendar)
    }

    static func parse(text: String, calendar: Calendar = .current) -> NutritionCSVParseResult {
        var result = NutritionCSVParseResult()
        let table = parseCSV(text)
        guard table.rows.count >= 1, let header = table.rows.first, !header.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) else {
            result.problem = .emptyFile
            return result
        }
        let cols = Columns(header: header)
        result.format = detectFormat(header: header, cols: cols)
        guard let dateCol = cols.date else { result.problem = .noDateColumn; return result }
        guard cols.calories != nil || cols.protein != nil || cols.carbs != nil || cols.fat != nil else {
            result.problem = .noNutritionColumns
            return result
        }

        let body = Array(table.rows.dropFirst().prefix(100_000))   // S-19b: row cap
        let dayFirst = detectDayFirst(rows: body, dateCol: dateCol, delimiterIsSemicolon: table.delimiter == ";")
        let decimalComma = table.delimiter == ";"

        for row in body {
            func cell(_ i: Int?) -> String {
                guard let i, i < row.count else { return "" }
                return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            func num(_ i: Int?) -> Double { parseNumber(cell(i), decimalComma: decimalComma) ?? 0 }

            guard let stamp = parseDateTime(cell(dateCol), dayFirst: dayFirst, calendar: calendar) else {
                result.skippedRows += 1
                continue
            }
            let calories = num(cols.calories)
            let protein = num(cols.protein)
            let carbs = num(cols.carbs)
            let fat = num(cols.fat)
            if calories <= 0 && protein <= 0 && carbs <= 0 && fat <= 0 {
                result.skippedRows += 1        // unlogged day / empty row
                continue
            }

            // Time of day: separate column wins, then any time inside the date cell.
            var hour = stamp.hour
            var minute = stamp.minute
            if let t = parseTime(cell(cols.time)) { hour = t.hour; minute = t.minute }

            var slot = cols.slotColumns.lazy.compactMap { normalizeSlot(cell($0)) }.first
            let foodName = cell(cols.food)
            let isItemLevel = cols.food != nil && !foodName.isEmpty
            if slot == nil, let h = hour, isItemLevel { slot = slotForHour(h) }
            let finalSlot: String
            if isItemLevel { finalSlot = slot ?? "Meal" } else { finalSlot = "Daily total" }

            var label: String
            if isItemLevel {
                label = foodName.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
                let amount = cell(cols.amount)
                let unit = cell(cols.unit)
                if let a = parseNumber(amount, decimalComma: decimalComma), a > 0 {
                    label += ", " + formatAmount(a) + (unit.isEmpty ? "" : " " + unit)
                }
            } else {
                label = dailyTotalLabel(result.format)
            }

            let useHour = hour ?? defaultHour(forSlot: finalSlot)
            let useMinute = minute ?? (hour == nil ? defaultMinute(forSlot: finalSlot) : 0)
            let loggedAt = calendar.date(bySettingHour: useHour, minute: useMinute, second: 0, of: stamp.day) ?? stamp.day

            var meal = ImportedMeal(day: stamp.day, loggedAt: loggedAt, slot: finalSlot, food: label,
                                    calories: calories, protein: protein)
            meal.carbs = carbs
            meal.fat = fat
            meal.fiber = num(cols.fiber)
            meal.sugar = num(cols.sugar)
            meal.sodiumMg = num(cols.sodium)
            meal.ironMg = num(cols.iron)
            meal.calciumMg = num(cols.calcium)
            meal.magnesiumMg = num(cols.magnesium)
            meal.zincMg = num(cols.zinc)
            meal.potassiumMg = num(cols.potassium)
            meal.vitaminCMg = num(cols.vitaminC)
            let d = num(cols.vitaminD)
            meal.vitaminDMcg = cols.vitaminDIsIU ? d * 0.025 : d
            result.meals.append(meal)
        }

        if result.meals.isEmpty { result.problem = .noUsableRows }
        result.meals.sort { $0.loggedAt < $1.loggedAt }
        return result
    }

    // MARK: Duplicates

    /// Key used to compare with what is already in the app: day + food name + rounded calories.
    static func duplicateKey(day: Date, food: String, calories: Double, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        let stamp = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let name = food.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(stamp)|\(name)|\(Int(calories.rounded()))"
    }

    /// Marks entries already in the app. `existing` maps key -> how many such entries exist, so
    /// two identical rows in the file only collapse against two identical rows already logged.
    static func markDuplicates(_ meals: [ImportedMeal], existing: [String: Int], calendar: Calendar = .current) -> [ImportedMeal] {
        var remaining = existing
        return meals.map { meal in
            var m = meal
            let key = duplicateKey(day: m.day, food: m.food, calories: m.calories, calendar: calendar)
            if let n = remaining[key], n > 0 {
                remaining[key] = n - 1
                m.isDuplicate = true
            } else {
                m.isDuplicate = false
            }
            return m
        }
    }

    // MARK: CSV tokenizer

    /// RFC 4180 style: quotes, "" escapes, newlines inside quotes, CRLF/LF/CR, UTF-8 BOM,
    /// delimiter auto-detected (comma, semicolon or tab). Works on unicode scalars because
    /// Swift treats CRLF as ONE Character.
    static func parseCSV(_ text: String) -> (rows: [[String]], delimiter: Character) {
        var scalars = Array(text.unicodeScalars)
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
        let delimiter = detectDelimiter(scalars)
        let delimScalar = delimiter.unicodeScalars.first ?? ","

        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var inQuotes = false
        var i = 0

        func endField() { row.append(String(field)); field = String.UnicodeScalarView() }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }   // drop blank lines
            row = []
        }

        while i < scalars.count {
            let s = scalars[i]
            if inQuotes {
                if s == "\"" {
                    if i + 1 < scalars.count, scalars[i + 1] == "\"" { field.append(s); i += 1 }
                    else { inQuotes = false }
                } else {
                    field.append(s)
                }
            } else if s == "\"" {
                if field.isEmpty { inQuotes = true } else { field.append(s) }
            } else if s == delimScalar {
                endField()
            } else if s == "\n" || s == "\r" {
                if s == "\r", i + 1 < scalars.count, scalars[i + 1] == "\n" { i += 1 }
                endRow()
            } else {
                field.append(s)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return (rows, delimiter)
    }

    private static func detectDelimiter(_ scalars: [Unicode.Scalar]) -> Character {
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0]
        var inQuotes = false
        for s in scalars {
            if s == "\"" { inQuotes.toggle(); continue }
            if inQuotes { continue }
            if s == "\n" || s == "\r" { break }
            let ch = Character(s)
            if counts[ch] != nil { counts[ch]! += 1 }
        }
        let best = counts.max { a, b in a.value < b.value }
        if let best, best.value > 0 { return best.key }
        return ","
    }

    // MARK: Headers

    private static func normalizeHeader(_ raw: String) -> (name: String, unit: String) {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var unit = ""
        if let open = name.firstIndex(where: { $0 == "(" || $0 == "[" }) {
            unit = String(name[name.index(after: open)...]).trimmingCharacters(in: CharacterSet(charactersIn: ")] "))
            name = String(name[..<open])
        }
        name = name.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        let parts = name.split(whereSeparator: { $0 == " " }).map(String.init)
        return (parts.joined(separator: " "), unit)
    }

    private struct Columns {
        var date: Int?
        var time: Int?
        var food: Int?
        var amount: Int?
        var unit: Int?
        var slotColumns: [Int] = []
        var calories: Int?, protein: Int?, carbs: Int?, fat: Int?, fiber: Int?, sugar: Int?
        var sodium: Int?, iron: Int?, calcium: Int?, magnesium: Int?, zinc: Int?
        var potassium: Int?, vitaminC: Int?, vitaminD: Int?
        var vitaminDIsIU = false
        var normalized: [String] = []

        init(header: [String]) {
            let heads = header.map { NutritionCSVParser.normalizeHeader($0) }
            normalized = heads.map { $0.name }

            func find(_ names: [String], skipUnits: [String] = []) -> Int? {
                for name in names {
                    for (i, h) in heads.enumerated() where h.name == name {
                        if skipUnits.contains(where: { h.unit.contains($0) }) { continue }
                        return i
                    }
                }
                return nil
            }

            date = find(["date", "day", "date logged", "logged", "logged at", "timestamp", "datetime", "date time", "entry date"])
            time = find(["time", "time of day", "logged time"])
            food = find(["food name", "food", "item", "name", "description", "food item"])
            amount = find(["amount", "quantity", "serving size"])
            unit = find(["unit", "units", "serving unit"])
            for n in ["meal", "group", "meal type", "meal name", "category"] {
                if let i = find([n]) { slotColumns.append(i) }
            }
            calories = find(["energy", "calories", "calorie", "kcal", "energy kcal", "cals", "cal"], skipUnits: ["kj", "kilojoule"])
            protein = find(["protein", "proteins"])
            carbs = find(["carbs", "carbohydrates", "carbohydrate", "total carbs", "total carbohydrates", "total carbohydrate"])
            fat = find(["fat", "fats", "total fat"])
            fiber = find(["fiber", "fibre", "dietary fiber", "dietary fibre"])
            sugar = find(["sugars", "sugar", "total sugars", "total sugar"])
            sodium = find(["sodium"])
            iron = find(["iron"])
            calcium = find(["calcium"])
            magnesium = find(["magnesium"])
            zinc = find(["zinc"])
            potassium = find(["potassium"])
            vitaminC = find(["vitamin c"])
            vitaminD = find(["vitamin d"])
            if let d = vitaminD {
                let u = heads[d].unit
                vitaminDIsIU = u.contains("iu")
            }
        }
    }

    private static func detectFormat(header: [String], cols: Columns) -> NutritionCSVFormat {
        let names = Set(cols.normalized)
        if names.contains("group") && names.contains("food name") && names.contains("day") { return .cronometerServings }
        if names.contains("completed") && names.contains("alcohol") { return .cronometerDaily }
        if names.contains("expenditure") || names.contains("trend weight") || names.contains("target calories")
            || names.contains("macrofactor") { return .macroFactor }
        if names.contains("alcohol") && names.contains("caffeine") && names.contains("water") && cols.food == nil { return .cronometerDaily }
        return .generic
    }

    private static func dailyTotalLabel(_ format: NutritionCSVFormat) -> String {
        switch format {
        case .cronometerDaily, .cronometerServings: return "Daily total (Cronometer)"
        case .macroFactor: return "Daily total (MacroFactor)"
        case .generic: return "Daily total (imported)"
        }
    }

    // MARK: Slots

    private static func normalizeSlot(_ raw: String) -> String? {
        let s = raw.lowercased()
        if s.isEmpty { return nil }
        if s.contains("breakfast") { return "Breakfast" }
        if s.contains("lunch") { return "Lunch" }
        if s.contains("dinner") || s.contains("supper") { return "Dinner" }
        if s.contains("snack") { return "Snack" }
        return nil
    }

    private static func slotForHour(_ h: Int) -> String {
        h < 11 ? "Breakfast" : (h < 16 ? "Lunch" : (h < 21 ? "Dinner" : "Snack"))
    }

    private static func defaultHour(forSlot slot: String) -> Int {
        switch slot {
        case "Breakfast": return 8
        case "Lunch": return 12
        case "Dinner": return 19
        case "Snack": return 16
        default: return 12
        }
    }

    private static func defaultMinute(forSlot slot: String) -> Int { slot == "Lunch" ? 30 : 0 }

    // MARK: Numbers

    static func parseNumber(_ raw: String, decimalComma: Bool = false) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
        if s.isEmpty { return nil }
        // Keep the leading numeric part only ("120g" -> "120").
        var kept = ""
        for ch in s {
            if ch.isNumber || ch == "." || ch == "," || ((ch == "-" || ch == "+") && kept.isEmpty) { kept.append(ch) }
            else { break }
        }
        s = kept
        if s.isEmpty { return nil }
        let hasComma = s.contains(","), hasDot = s.contains(".")
        if hasComma && hasDot {
            if let lastComma = s.lastIndex(of: ","), let lastDot = s.lastIndex(of: "."), lastComma > lastDot {
                s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            } else {
                s = s.replacingOccurrences(of: ",", with: "")
            }
        } else if hasComma {
            let groups = s.split(separator: ",", omittingEmptySubsequences: false)
            let looksThousands = !decimalComma && groups.count > 1 && groups.dropFirst().allSatisfy { $0.count == 3 } && (groups.first?.count ?? 0) <= 3
            s = looksThousands ? s.replacingOccurrences(of: ",", with: "") : s.replacingOccurrences(of: ",", with: ".")
        }
        guard let v = Double(s), v.isFinite else { return nil }
        return v
    }

    private static func formatAmount(_ v: Double) -> String { String(format: "%g", (v * 100).rounded() / 100) }

    // MARK: Dates

    private struct Stamp { var day: Date; var hour: Int?; var minute: Int? }

    private static let monthNames = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// Scans the date column: any "a/b/yyyy" with a > 12 means day-first; b > 12 means month-first.
    private static func detectDayFirst(rows: [[String]], dateCol: Int, delimiterIsSemicolon: Bool) -> Bool {
        var dayFirst = false, monthFirst = false
        for row in rows where dateCol < row.count {
            let datePart = row[dateCol].trimmingCharacters(in: .whitespaces)
                .split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? ""
            let sep: Character? = datePart.contains("/") ? "/" : (datePart.contains("-") ? "-" : nil)
            guard let sep else { continue }
            let p = datePart.split(separator: sep).compactMap { Int($0) }
            guard p.count == 3, p[0] < 1000 else { continue }       // skip yyyy-first
            if p[0] > 12 { dayFirst = true }
            if p[1] > 12 { monthFirst = true }
        }
        if dayFirst { return true }
        if monthFirst { return false }
        return delimiterIsSemicolon      // semicolon CSVs are overwhelmingly European
    }

    private static func parseDateTime(_ raw: String, dayFirst: Bool, calendar: Calendar) -> Stamp? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }

        // Split "date" and "time" parts on space or 'T'.
        var datePart = s
        var timePart = ""
        if let idx = s.firstIndex(where: { $0 == " " || $0 == "T" }), s[..<idx].contains(where: { $0.isNumber }) {
            // "Mar 2, 2026" starts with letters so it is not split here.
            datePart = String(s[..<idx])
            timePart = String(s[s.index(after: idx)...])
        }

        var y = 0, m = 0, d = 0
        let numericSeparators: [Character] = ["-", "/", "."]
        if let sep = numericSeparators.first(where: { datePart.contains($0) }),
           datePart.split(separator: sep).allSatisfy({ Int($0) != nil }) {
            let p = datePart.split(separator: sep).compactMap { Int($0) }
            guard p.count == 3 else { return nil }
            let firstIsYear = datePart.split(separator: sep)[0].count == 4
            if firstIsYear {
                (y, m, d) = (p[0], p[1], p[2])
            } else {
                y = p[2] < 100 ? 2000 + p[2] : p[2]
                if sep == "." || dayFirst { (d, m) = (p[0], p[1]) } else { (m, d) = (p[0], p[1]) }
            }
        } else {
            // "Mar 2, 2026", "2 March 2026"
            let tokens = s.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            var monthIdx: Int?
            var numbers: [Int] = []
            for t in tokens {
                if monthIdx == nil, t.first?.isLetter == true,
                   let mi = monthNames.firstIndex(where: { t.lowercased().hasPrefix($0) }) {
                    monthIdx = mi + 1
                } else if let n = Int(t), numbers.count < 2 {
                    numbers.append(n)
                }
            }
            guard let mi = monthIdx, numbers.count == 2 else { return nil }
            m = mi
            if numbers[0] > 31 { (y, d) = (numbers[0], numbers[1]) } else { (d, y) = (numbers[0], numbers[1]) }
            if y < 100 { y += 2000 }
            timePart = ""
        }

        guard (1900...2200).contains(y), (1...12).contains(m), (1...31).contains(d) else { return nil }
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d
        guard let day = calendar.date(from: comps) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: day)
        guard check.year == y, check.month == m, check.day == d else { return nil }   // rejects Feb 30 etc.

        let t = parseTime(timePart)
        return Stamp(day: calendar.startOfDay(for: day), hour: t?.hour, minute: t?.minute)
    }

    /// "8:30", "08:30:15", "8:30 AM", "8 PM", "2026-01-01T08:30:00Z" tail.
    private static func parseTime(_ raw: String) -> (hour: Int, minute: Int)? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.isEmpty { return nil }
        let digits = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard let h0 = digits.first else { return nil }
        var h = h0
        let minute = digits.count > 1 ? digits[1] : 0
        let isPM = s.contains("pm"), isAM = s.contains("am")
        if isPM && h < 12 { h += 12 }
        if isAM && h == 12 { h = 0 }
        guard (0...23).contains(h), (0...59).contains(minute) else { return nil }
        return (h, minute)
    }
}
