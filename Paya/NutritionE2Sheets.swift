import SwiftUI
import SwiftData

// MARK: - Qidalanma E2 · rows 14–15 sheets (FIXES-23DEC §6, mock docs/mocks/qida.html)
//
// Kalori balansı · Qida balansı · Bu həftə zülal · Əlavə qidalar, rebuilt to the approved mock:
// tiles with one number and one short label, bars, one short line per card.
// Nothing from the old cards is dropped: every number they showed is here, in the new layout
// (streak, burn estimate, days on target, per-day balance, why-this-target, nutrient rows with
// today / 7-day / food breakdown, macros, supplement advice, food sources, data source,
// copy yesterday, per-meal hint, supplement streak, dose and timing, manager).
// The old cards (CalorieDeficitCard, NutrientDashboardCard, NutritionWeekCard,
// NutritionSupplementsCard) stay as they were for the places that still use them.

// MARK: - Strings for these sheets (kept here so this rebuild never collides on Localizable.xcstrings)

enum FoodSheetsL10n {
    private static var lang: String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return code.hasPrefix("az") ? "az" : "en"   // Dec 25: only az and en
    }

    /// English in, active language out. Keys not in the table go through `Tr.t` (Localizable.xcstrings).
    static func t(_ en: String) -> String {
        guard let row = table[en] else { return Tr.t(en) }
        switch lang {
        case "az": return row.0
        case "tr": return row.1
        case "ru": return row.2
        default: return en
        }
    }

    static func f(_ en: String, _ args: CVarArg...) -> String {
        String(format: t(en), arguments: args)
    }

    // en: (az, tr, ru)
    private static let table: [String: (String, String, String)] = [
        // Kalori balansı
        "eaten": ("yeyilib", "yenildi", "съедено"),
        "target": ("hədəf", "hedef", "цель"),
        "left": ("qalıb", "kaldı", "осталось"),
        "over": ("artıq", "fazla", "сверх"),
        "burned": ("yandırılıb", "yakıldı", "сожжено"),
        "day streak": ("gün ardıcıl", "gün üst üste", "дней подряд"),
        "days on target": ("gün hədəfdə", "gün hedefte", "дней в цели"),
        "On target": ("Hədəfdə", "Hedefte", "В цели"),
        "Off target": ("Hədəfdən kənar", "Hedef dışı", "Вне цели"),
        "Last 7 days": ("Son 7 gün", "Son 7 gün", "Последние 7 дней"),
        "Day by day": ("Gün-gün", "Gün gün", "По дням"),
        "Why this target?": ("Niyə bu hədəf?", "Neden bu hedef?", "Почему такая цель?"),
        "Target: 300–700 kcal under burn": ("Hədəf: yandırılandan 300–700 kkal az", "Hedef: yakılandan 300–700 kcal az", "Цель: на 300–700 ккал меньше расхода"),
        "Target: 200–500 kcal over burn": ("Hədəf: yandırılandan 200–500 kkal artıq", "Hedef: yakılandan 200–500 kcal fazla", "Цель: на 200–500 ккал больше расхода"),
        "Target: within ±300 kcal of burn": ("Hədəf: yandırılanın ±300 kkal yaxınında", "Hedef: yakılanın ±300 kcal yakınında", "Цель: ±300 ккал от расхода"),
        "Target: within ±200 kcal of burn": ("Hədəf: yandırılanın ±200 kkal yaxınında", "Hedef: yakılanın ±200 kcal yakınında", "Цель: ±200 ккал от расхода"),
        "Log food to see your balance": ("Balans üçün yemək yaz", "Denge için yemek ekle", "Добавьте еду, чтобы увидеть баланс"),
        // Qida balansı
        "low": ("az", "düşük", "мало"),
        "good": ("yaxşı", "iyi", "в норме"),
        "Very low": ("Çox az", "Çok düşük", "Очень мало"),
        "Low": ("Az", "Düşük", "Мало"),
        "Good": ("Yaxşı", "İyi", "Норма"),
        "High": ("Çox", "Yüksek", "Много"),
        "no data": ("məlumat yoxdur", "veri yok", "нет данных"),
        "Today": ("Bu gün", "Bugün", "Сегодня"),
        "7-day avg": ("7 gün orta", "7 gün ort.", "Среднее за 7 дней"),
        "From your food log": ("Yediklərindən", "Yediklerinden", "Из вашего дневника"),
        "Macros": ("Makrolar", "Makrolar", "Макросы"),
        "Fiber": ("Lif", "Lif", "Клетчатка"),
        "kcal eaten": ("kkal yeyilib", "kcal yenildi", "ккал съедено"),
        "%@ left": ("%@ qalıb", "%@ kaldı", "осталось %@"),
        "%@ over": ("%@ artıq", "%@ fazla", "%@ сверх"),
        "Consider a supplement": ("Əlavə qida düşün", "Takviye düşün", "Подумайте о добавке"),
        "7-day avg %@ from food": ("Qidadan 7 gün orta %@", "Yiyecekten 7 gün ort. %@", "Из еды за 7 дней %@"),
        "Review your supplements": ("Əlavələrini yoxla", "Takviyelerini gözden geçir", "Проверьте добавки"),
        "Food already gives %@": ("Qida artıq %@ verir", "Yiyecek zaten %@ veriyor", "Еда уже даёт %@"),
        "Where to get it": ("Haradan almaq olar", "Nereden alınır", "Где взять"),
        "Source": ("Mənbə", "Kaynak", "Источник"),
        "supplement": ("əlavə qida", "takviye", "добавка"),
        // Həftə zülal
        "This week protein": ("Bu həftə zülal", "Bu hafta protein", "Белок за неделю"),
        "avg": ("orta", "ort.", "в среднем"),
        "days near target": ("gün hədəfdə", "gün hedefte", "дней у цели"),
        // Əlavə qidalar
        "today": ("bu gün", "bugün", "сегодня"),
        "taken": ("içildi", "alındı", "принято"),
        "not yet": ("içmədim", "alınmadı", "не принято"),
        "Edit": ("Düzəlt", "Düzenle", "Изменить"),
        "No supplements yet": ("Hələ əlavə qida yoxdur", "Henüz takviye yok", "Добавок пока нет"),
        "Add supplements": ("Əlavə qida əlavə et", "Takviye ekle", "Добавить добавки"),
        "Plan: 1 000–2 000 IU": ("Plan: 1 000–2 000 IU", "Plan: 1 000–2 000 IU", "План: 1 000–2 000 МЕ"),
        "%lld d": ("%lld gün", "%lld gün", "%lld дн"),
    ]

    /// Unit words inside a logged food's amount ("1¼ serving (100 g)") → active language.
    static let unitWords: [String: (String, String, String)] = [
        "serving": ("porsiya", "porsiyon", "порция"), "servings": ("porsiya", "porsiyon", "порции"),
        "slice": ("dilim", "dilim", "ломтик"), "slices": ("dilim", "dilim", "ломтика"),
        "piece": ("ədəd", "adet", "шт"), "pieces": ("ədəd", "adet", "шт"),
        "cup": ("fincan", "fincan", "чашка"), "cups": ("fincan", "fincan", "чашки"),
        "glass": ("stəkan", "bardak", "стакан"), "glasses": ("stəkan", "bardak", "стакана"),
        "bowl": ("kasa", "kase", "миска"), "bowls": ("kasa", "kase", "миски"),
        "handful": ("ovuc", "avuç", "горсть"), "handfuls": ("ovuc", "avuç", "горсти"),
        "can": ("banka", "kutu", "банка"), "cans": ("banka", "kutu", "банки"),
        "bottle": ("şüşə", "şişe", "бутылка"), "bottles": ("şüşə", "şişe", "бутылки"),
        "scoop": ("ölçü", "ölçek", "мерная ложка"), "scoops": ("ölçü", "ölçek", "мерные ложки"),
        "bar": ("batonçik", "bar", "батончик"), "bars": ("batonçik", "bar", "батончика"),
        "pot": ("qab", "kap", "стаканчик"), "pots": ("qab", "kap", "стаканчика"),
        "tbsp": ("x.q.", "y.k.", "ст.л."), "tsp": ("ç.q.", "ç.k.", "ч.л."),
        "egg": ("yumurta", "yumurta", "яйцо"), "eggs": ("yumurta", "yumurta", "яйца"),
        "wing": ("qanad", "kanat", "крылышко"), "wings": ("qanad", "kanat", "крылышка"),
        "steak": ("bifşteks", "biftek", "стейк"),
        "g": ("q", "g", "г"), "kg": ("kq", "kg", "кг"), "mg": ("mq", "mg", "мг"), "mcg": ("mkq", "mcg", "мкг"),
        "ml": ("ml", "ml", "мл"), "l": ("l", "l", "л"), "kcal": ("kkal", "kcal", "ккал"),
        "cooked": ("bişmiş", "pişmiş", "готовый"), "raw": ("çiy", "çiğ", "сырой"),
    ]

    /// Single-word food names typed or imported in English ("eggs", "protein").
    static let foodWords: [String: (String, String, String)] = [
        "egg": ("Yumurta", "Yumurta", "Яйцо"), "eggs": ("Yumurta", "Yumurta", "Яйца"),
        "protein": ("Zülal kokteyli", "Protein shake", "Протеин"),
        "whey": ("Zərdab zülalı", "Whey protein", "Сывороточный протеин"),
        "oats": ("Yulaf", "Yulaf", "Овсянка"), "rice": ("Düyü", "Pirinç", "Рис"),
        "banana": ("Banan", "Muz", "Банан"), "apple": ("Alma", "Elma", "Яблоко"),
        "milk": ("Süd", "Süt", "Молоко"), "bread": ("Çörək", "Ekmek", "Хлеб"),
        "chicken": ("Toyuq", "Tavuk", "Курица"), "beef": ("Mal əti", "Dana eti", "Говядина"),
        "tea": ("Çay", "Çay", "Чай"), "coffee": ("Qəhvə", "Kahve", "Кофе"),
        "supplement": ("Əlavə qida", "Takviye", "Добавка"),
    ]

    static func pick(_ row: (String, String, String)?) -> String? {
        guard let row else { return nil }
        switch lang {
        case "az": return row.0
        case "tr": return row.1
        case "ru": return row.2
        default: return nil
        }
    }
}

// MARK: - Numbers and food labels

enum FoodNum {
    /// "3 230" (space for thousands), never "3,230" or "3.230".
    static func int(_ v: Double) -> String { int(Int(v.rounded())) }
    static func int(_ v: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
    /// "12,5" (comma for decimals); whole numbers without decimals.
    static func dec(_ v: Double, _ digits: Int = 1) -> String {
        if v >= 10 || v == v.rounded() { return int(v) }
        return String(format: "%.\(digits)f", v).replacingOccurrences(of: ".", with: ",")
    }
    /// Signed kcal balance: "−470", "+300", "0".
    static func signed(_ v: Double) -> String {
        let n = Int(v.rounded())
        if n == 0 { return "0" }
        return (n < 0 ? "−" : "+") + int(abs(n))
    }
    static var g: String { FoodSheetsL10n.pick(FoodSheetsL10n.unitWords["g"]) ?? "g" }
    static var kcal: String { FoodSheetsL10n.pick(FoodSheetsL10n.unitWords["kcal"]) ?? "kcal" }
    static func unit(_ u: String) -> String { FoodSheetsL10n.pick(FoodSheetsL10n.unitWords[u]) ?? u }
}

enum FoodLabel {
    private static let wordRegex = try! NSRegularExpression(pattern: #"[A-Za-z]+"#)  // preflight-ok: constant pattern

    /// A logged food line in the app language: "Beef steak, cooked · 1¼ serving (100 g)" →
    /// "Mal bifşteksi, bişmiş · 1¼ porsiya (100 q)". Display only; never use as a data key.
    static func display(_ food: String) -> String {
        let parts = food.components(separatedBy: " · ")
        guard let first = parts.first else { return food }
        let label = name(first.trimmingCharacters(in: .whitespaces))
        guard parts.count > 1 else { return label }
        let rest = parts.dropFirst().map { amount($0) }
        return ([label] + rest).joined(separator: " · ")
    }

    /// Food name: Localizable.xcstrings has the food database names; single English words use a small table.
    static func name(_ raw: String) -> String {
        let t = Tr.t(raw)
        if t != raw { return t }
        if let w = FoodSheetsL10n.pick(FoodSheetsL10n.foodWords[raw.lowercased()]) { return w }
        // "Cottage Cheese" vs "Cottage cheese": try the sentence-case and title-case spelling too.
        let sentence = raw.prefix(1).uppercased() + raw.dropFirst().lowercased()
        let ts = Tr.t(sentence)
        if ts != sentence { return ts }
        let title = raw.capitalized
        let tt = Tr.t(title)
        if tt != title { return tt }
        return raw
    }

    /// Amount part: unit words translated, "3.5mg" → "3,5 mq", "1.5 g" → "1,5 q".
    static func amount(_ raw: String) -> String {
        var s = raw
        // Split numbers glued to units ("3.5mg", "100g") so the unit can be translated.
        s = s.replacingOccurrences(of: #"(\d)([A-Za-z])"#, with: "$1 $2", options: .regularExpression)
        // Decimal point between digits → comma.
        s = s.replacingOccurrences(of: #"(\d)\.(\d)"#, with: "$1,$2", options: .regularExpression)
        let ns = s as NSString
        var out = s
        for m in wordRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).reversed() {
            let w = ns.substring(with: m.range)
            guard let tr = FoodSheetsL10n.pick(FoodSheetsL10n.unitWords[w.lowercased()]),
                  let r = Range(m.range, in: out) else { continue }
            out.replaceSubrange(r, with: tr)
        }
        return out
    }

    /// Meal slot names stored in English ("Breakfast", "Supplement") → app language.
    static func meal(_ raw: String) -> String {
        if raw.lowercased().hasPrefix("supplement") { return FoodSheetsL10n.t("supplement").capitalizedFirst }
        return Tr.t(raw)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Mock building blocks (.tile, .card, .bar, .chip)

/// Mock `.tile`: big number, one short label under it.
struct E2SheetTile: View {
    let value: String
    let label: String
    var tint: Color = Pulse.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: value)
                .font(.pulse(size: 24, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundColor(tint).lineLimit(1).minimumScaleFactor(0.55)
            Text(verbatim: label)
                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
    }
}

/// Mock `.card`.
struct E2SheetCard<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
    }
}

/// Mock `.bar`: 6 pt track with a fill.
struct E2SheetBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Pulse.track)
                Capsule().fill(color).frame(width: geo.size.width * CGFloat(min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
    }
}

/// Mock `.chip`.
struct E2SheetChip: View {
    let text: String
    var tint: Color = Pulse.textPrimary

    var body: some View {
        Text(verbatim: text)
            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(tint).lineLimit(1)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(Pulse.surfaceElevatedFallback))
    }
}

/// A tappable row inside a card that opens/closes extra detail ("Gün-gün", "Niyə bu hədəf?").
struct E2SheetDisclosure<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.select()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { open.toggle() }
            } label: {
                HStack {
                    Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary).rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open { content().transition(.opacity) }
        }
    }
}

// MARK: - Row 14 sheet 1 · Kalori balansı

struct KcalBalanceSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var report: CalorieDeficitEngine.StreakReport?

    private static let blue = Color(hex: "60A5FA")

    var body: some View {
        VStack(spacing: 12) {
            if let report {
                todayBlock(report)
                statsRow(report)
                weekCard(report)
                whyCard
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .onAppear(perform: load)
        .onChange(of: appState.dataRefreshTrigger) { _, _ in load() }
    }

    // One target for the app: today's target is the same number as Home and the strip
    // (AppState.todayCalorieTarget); earlier days keep the engine's per-day target.
    private func todayTarget(_ r: CalorieDeficitEngine.StreakReport) -> Double {
        appState.todayCalorieTarget > 0 ? appState.todayCalorieTarget : r.today.targetKcal
    }

    @ViewBuilder
    private func todayBlock(_ r: CalorieDeficitEngine.StreakReport) -> some View {
        let eaten = r.today.caloriesIn
        let target = todayTarget(r)
        let left = target - eaten
        HStack(spacing: 10) {
            E2SheetTile(value: FoodNum.int(eaten), label: FoodSheetsL10n.t("eaten"))
            E2SheetTile(value: FoodNum.int(target), label: FoodSheetsL10n.t("target"))
            E2SheetTile(value: FoodNum.int(abs(left)),
                        label: FoodSheetsL10n.t(left >= 0 ? "left" : "over"),
                        tint: left >= 0 ? Self.blue : Pulse.warning)
                .numberSource(title: Tr.t("Calories left today"),
                              source: Tr.t("Your food log, and burned calories from Apple Health"),
                              updated: Tr.t("Today"),
                              meaning: Tr.t("Your target is what you burn plus a small amount for your goal. What is left is the target minus what you ate."))
        }
        E2SheetCard {
            HStack(spacing: 8) {
                Text(verbatim: targetLine())
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if eaten > 0 {
                    E2SheetChip(text: FoodSheetsL10n.t(r.today.isOnTarget ? "On target" : "Off target"),
                                tint: r.today.isOnTarget ? Pulse.positive : Pulse.warning)
                }
            }
            if eaten > 0 {
                E2SheetBar(fraction: eaten / max(1, target), color: color(r.today))
                Text(verbatim: insight(r.today, left: left))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).lineLimit(2)
            } else {
                Text(verbatim: FoodSheetsL10n.t("Log food to see your balance"))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
            }
        }
    }

    @ViewBuilder
    private func statsRow(_ r: CalorieDeficitEngine.StreakReport) -> some View {
        let onTarget = r.last7Days.filter { $0.isOnTarget }.count
        HStack(spacing: 10) {
            E2SheetTile(value: FoodNum.int(r.today.caloriesOut), label: FoodSheetsL10n.t("burned"),
                        tint: Pulse.energyText)
            E2SheetTile(value: "\(r.streakDays)", label: FoodSheetsL10n.t("day streak"),
                        tint: r.streakDays > 0 ? .orange : Pulse.textPrimary)
            E2SheetTile(value: "\(onTarget)/7", label: FoodSheetsL10n.t("days on target"),
                        tint: onTarget >= 5 ? Pulse.positive : Pulse.textPrimary)
        }
    }

    @ViewBuilder
    private func weekCard(_ r: CalorieDeficitEngine.StreakReport) -> some View {
        let maxIn = max(1, r.last7Days.map(\.caloriesIn).max() ?? 1)
        E2SheetCard(spacing: 12) {
            Text(verbatim: FoodSheetsL10n.t("Last 7 days"))
                .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(r.last7Days, id: \.date) { day in
                    weekBar(day, maxIn: maxIn)
                }
            }
            .frame(height: 96)
            E2SheetDisclosure(title: FoodSheetsL10n.t("Day by day")) {
                VStack(spacing: 8) {
                    ForEach(r.last7Days.reversed(), id: \.date) { day in dayRow(day) }
                }
            }
        }
    }

    private func weekBar(_ day: CalorieDeficitEngine.DayResult, maxIn: Double) -> some View {
        let isToday = Calendar.current.isDateInToday(day.date)
        let h = day.caloriesIn > 0 ? max(6, 60 * CGFloat(day.caloriesIn / maxIn)) : 4
        return VStack(spacing: 4) {
            Spacer(minLength: 0)
            Text(verbatim: day.caloriesIn > 0 ? FoodNum.int(day.caloriesIn) : " ")
                .font(.pulse(size: 11, weight: .bold)).monospacedDigit()
                .foregroundColor(day.caloriesIn > 0 ? color(day) : .clear)
                .lineLimit(1).minimumScaleFactor(0.5)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(day.caloriesIn > 0 ? (isToday ? Self.blue : color(day)) : Pulse.track2)
                .frame(maxWidth: 28).frame(height: h)
            Text(verbatim: payaWeekdayShort(day.date))
                .font(.pulse(size: 12)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(isToday ? Pulse.textPrimary : Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func dayRow(_ day: CalorieDeficitEngine.DayResult) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: payaWeekdayShort(day.date))
                .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .frame(width: 44, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: day.caloriesIn > 0 ? "\(FoodNum.int(day.caloriesIn)) \(FoodNum.kcal)" : "—")
                .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).monospacedDigit()
            Spacer(minLength: 4)
            Text(verbatim: day.caloriesIn > 0 ? FoodNum.signed(day.balance) : "—")
                .font(.pulse(size: 14, weight: .bold)).foregroundColor(color(day)).monospacedDigit()
            Image(systemName: "checkmark.circle.fill")
                .font(.pulse(size: 13)).foregroundColor(Pulse.positive)
                .opacity(day.isOnTarget && day.caloriesIn > 0 ? 1 : 0)
        }
        .frame(minHeight: 28)
    }

    private var whyCard: some View {
        E2SheetCard {
            E2SheetDisclosure(title: FoodSheetsL10n.t("Why this target?")) {
                Text(verbatim: whyText)
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var whyText: String {
        // Same explanations as the old detail view (with the study source, as in other "why" sheets).
        switch appState.profile.goal {
        case .fatLoss:
            return Tr.source("Your goal is fat loss. Eating 300-700 kcal/day under your burn targets ~0.5-1% bodyweight loss per week — the evidence-based range that preserves lean mass while losing fat (Helms ER, et al. JISSN 2014).")
        case .hypertrophy:
            return Tr.source("Your goal is muscle growth. A moderate surplus of 200-500 kcal/day provides the energy for new tissue synthesis without excessive fat gain (Iraki J, et al. JISSN 2019).")
        case .strength:
            return Tr.source("Your goal is strength. Staying within ±300 kcal of expenditure balances performance and body composition — enough fuel for hard sessions without drifting far from weight.")
        case .stayFit, .endurance:
            return Tr.source("Your goal is maintenance. Staying within ±200 kcal of expenditure keeps weight stable while supporting daily activity and training recovery.")
        }
    }

    /// The engine's long target text → the mock's short line (same goal rule as the engine).
    private func targetLine() -> String {
        switch appState.profile.goal {
        case .fatLoss: return FoodSheetsL10n.t("Target: 300–700 kcal under burn")
        case .hypertrophy: return FoodSheetsL10n.t("Target: 200–500 kcal over burn")
        case .strength: return FoodSheetsL10n.t("Target: within ±300 kcal of burn")
        case .stayFit, .endurance: return FoodSheetsL10n.t("Target: within ±200 kcal of burn")
        }
    }

    private func insight(_ day: CalorieDeficitEngine.DayResult, left: Double) -> String {
        if day.isOnTarget { return Tr.t("On track — within target range") }
        let gain = appState.profile.goal == .hypertrophy || appState.profile.goal == .strength
        if left >= 0 {
            return gain ? Tr.f("%lld kcal still to eat today", Int(left)) : Tr.f("%lld kcal room left today", Int(left))
        }
        if gain { return Tr.t("Target reached — no need to force more") }
        if left < -300 { return Tr.t("Over target — consider lighter next meal") }
        return Tr.t("Slightly over — still close")
    }

    private func color(_ day: CalorieDeficitEngine.DayResult) -> Color {
        guard day.caloriesIn > 0 else { return Pulse.textTertiary }
        if day.isOnTarget { return Pulse.positive }
        return day.balance > 0 ? Pulse.warning : Pulse.hydration
    }

    private func load() {
        report = CalorieDeficitEngine.analyze(context: modelContext, profile: appState.profile)
    }
}

// MARK: - Row 14 sheet 2 · Qida balansı

struct NutrientBalanceSheet: View {
    let log: NutritionLog?
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var report: NutrientDeficitEngine.Report?

    var body: some View {
        VStack(spacing: 12) {
            if let report {
                if hasIntake(report) {
                    summaryTiles(report)
                    barsCard(report)
                } else {
                    E2SheetCard {
                        Text(verbatim: Tr.t("Log a meal to see your nutrient balance"))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    }
                }
                NutrientMacrosCard(log: log)
                adviceCards(report)
                sourcesCard(report)
                dataSourceCard
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .onAppear(perform: load)
        .onChange(of: appState.dataRefreshTrigger) { _, _ in load() }
    }

    private func hasIntake(_ r: NutrientDeficitEngine.Report) -> Bool {
        !r.todaysMeals.isEmpty || r.nutrients.contains { $0.todayIntake > 0 || $0.weekAvgIntake > 0 }
    }

    @ViewBuilder
    private func summaryTiles(_ r: NutrientDeficitEngine.Report) -> some View {
        let known = r.nutrients.filter { !$0.isIncomplete }
        let ok = known.filter { $0.level == .adequate }.count
        let low = r.deficits.count
        HStack(spacing: 10) {
            E2SheetTile(value: "\(low)", label: FoodSheetsL10n.t("low"),
                        tint: low == 0 ? Pulse.positive : Color(hex: "FBBF24"))
            E2SheetTile(value: "\(ok)/\(known.count)", label: FoodSheetsL10n.t("good"))
        }
    }

    @ViewBuilder
    private func barsCard(_ r: NutrientDeficitEngine.Report) -> some View {
        E2SheetCard(spacing: 12) {
            ForEach(r.nutrients) { n in
                NutrientBarRow(nutrient: n, todaysMeals: r.todaysMeals)
                    // Backlog S1: tap a nutrient to see where its % comes from.
                    .numberSource(title: NCopy.t("Nutrient %", "Qida maddəsi %"),
                                  source: NCopy.t("Foods you logged today, from their labels or the USDA food list. Meals with no nutrient data count as no data, not 0.",
                                                  "Bu gün yazdığın yeməklər: etiketdən və ya USDA qida siyahısından. Məlumatı olmayan yemək 0 sayılmır, \"məlumat yoxdur\" sayılır."),
                                  meaning: NCopy.t("Share of the daily amount an adult needs (RDA).", "Böyüklər üçün gündəlik normanın (RDA) payı."))
            }
            legend
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendDot(FoodSheetsL10n.t("Good"), "22C55E")
            legendDot(FoodSheetsL10n.t("Low"), "FFB547")
            legendDot(FoodSheetsL10n.t("Very low"), "A8A29E")
            legendDot(FoodSheetsL10n.t("High"), "3B82F6")
        }
        .padding(.top, 2)
    }

    private func legendDot(_ label: String, _ hex: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Color(hex: hex)).frame(width: 6, height: 6)
            Text(verbatim: label).font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary).lineLimit(1)
        }
    }

    /// Old "Consider supplementing" and "Review your supplements" lists, rebuilt in the app language
    /// from the same rule as the engine (not supplemented + low → consider; supplemented + high → review).
    @ViewBuilder
    private func adviceCards(_ r: NutrientDeficitEngine.Report) -> some View {
        let consider = r.deficits.filter { !$0.isSupplemented && $0.target.id != "sodium" }
        let review = r.nutrients.filter { $0.isSupplemented && ($0.level == .high || $0.level == .excessive) }
        if !consider.isEmpty {
            E2SheetCard {
                Text(verbatim: FoodSheetsL10n.t("Consider a supplement"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                ForEach(consider) { n in
                    adviceRow(icon: "plus.circle.fill", tint: Pulse.positive, title: Tr.t(n.target.name),
                              value: FoodSheetsL10n.f("7-day avg %@ from food", "\(Int(n.weekPercentRDA))%"))
                }
            }
        }
        if !review.isEmpty {
            E2SheetCard {
                Text(verbatim: FoodSheetsL10n.t("Review your supplements"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                ForEach(review) { n in
                    adviceRow(icon: "minus.circle.fill", tint: Pulse.warning,
                              title: n.supplementName ?? Tr.t(n.target.name),
                              value: FoodSheetsL10n.f("Food already gives %@", "\(Int(n.weekPercentRDA))%"))
                }
            }
        }
    }

    private func adviceRow(icon: String, tint: Color, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.pulse(size: 15)).foregroundColor(tint)
            Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
            Spacer(minLength: 6)
            Text(verbatim: value).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(minHeight: 36)
    }

    /// Old "Top food sources" for each low nutrient.
    @ViewBuilder
    private func sourcesCard(_ r: NutrientDeficitEngine.Report) -> some View {
        let low = r.nutrients.filter { ($0.level == .critical || $0.level == .low) && !NutrientFoodSources.sources(for: $0.target.id).isEmpty }
        if !low.isEmpty {
            E2SheetCard {
                Text(verbatim: FoodSheetsL10n.t("Where to get it"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                ForEach(low) { n in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: Tr.t(n.target.name))
                            .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        ForEach(NutrientFoodSources.sources(for: n.target.id), id: \.food) { src in
                            HStack(spacing: 8) {
                                Text(src.emoji).font(.pulse(size: 16))
                                Text(verbatim: FoodLabel.name(src.food))
                                    .font(.pulse(size: 14)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Text(verbatim: FoodLabel.amount(src.portion))
                                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(verbatim: FoodLabel.amount(src.amount))
                                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Color(hex: "22C55E"))
                            }
                        }
                    }
                }
            }
        }
    }

    private var dataSourceCard: some View {
        E2SheetCard {
            E2SheetDisclosure(title: FoodSheetsL10n.t("Source")) {
                Text(verbatim: Tr.f("RDA values from the Institute of Medicine / National Academies \"Dietary Reference Intakes\" (2019 consolidated tables), adjusted for your age (%lld) and sex (%@). Nutrient amounts are AI-estimated from food descriptions — not lab-measured. Use as directional guidance, not clinical data.",
                                    appState.profile.age, Tr.t(appState.profile.sexRaw).lowercased()))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func load() {
        report = NutrientDeficitEngine.analyze(context: modelContext, age: appState.profile.age, sex: appState.profile.sexRaw)
    }
}

/// Mock row: name · % · bar. Tap opens today's amount, the 7-day average and the foods it came from
/// (all kept from the old nutrient detail).
struct NutrientBarRow: View {
    let nutrient: NutrientDeficitEngine.NutrientStatus
    let todaysMeals: [MealLog]
    @State private var open = false

    private var color: Color { Color(hex: nutrient.level.color) }
    private var contributions: [NutrientDeficitEngine.FoodContribution] {
        NutrientDeficitEngine.contributions(for: nutrient.target, from: todaysMeals)
    }
    private static let palette: [Color] = ["22C55E", "3B82F6", "F59E0B", "8B5CF6", "EC4899", "14B8A6", "F97316", "6366F1"].map { Color(hex: $0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                Haptics.select()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { open.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(verbatim: Tr.t(nutrient.target.name))
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                        if nutrient.isSupplemented {
                            Image(systemName: "pills.fill").font(.pulse(size: 12)).foregroundColor(Pulse.ai)
                        }
                        Spacer(minLength: 4)
                        Text(verbatim: nutrient.isIncomplete ? "—" : "\(Int(nutrient.percentRDA.rounded()))%")
                            .font(.pulse(size: 14, weight: .semibold)).monospacedDigit()
                            .foregroundColor(nutrient.isIncomplete ? Pulse.textTertiary : Pulse.textSecondary)
                    }
                    if open && contributions.count > 1 && !nutrient.isIncomplete {
                        stackedBar
                    } else {
                        E2SheetBar(fraction: nutrient.isIncomplete ? 0 : nutrient.percentRDA / 100, color: color)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open { detail.transition(.opacity) }
        }
    }

    private var stackedBar: some View {
        GeometryReader { geo in
            let total = max(nutrient.todayIntake, 0.0001)
            let barW = geo.size.width * CGFloat(min(1, nutrient.percentRDA / 100))
            ZStack(alignment: .leading) {
                Capsule().fill(Pulse.track)
                HStack(spacing: 0) {
                    ForEach(Array(contributions.enumerated()), id: \.element.id) { i, item in
                        Rectangle().fill(Self.palette[i % Self.palette.count])
                            .frame(width: max(1, barW * CGFloat(item.amount / total)))
                    }
                }
                .frame(width: barW, alignment: .leading)
                .clipShape(Capsule())
            }
        }
        .frame(height: 6)
    }

    @ViewBuilder
    private var detail: some View {
        let unit = FoodNum.unit(nutrient.target.unit)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                if nutrient.isIncomplete {
                    Text(verbatim: FoodSheetsL10n.t("no data")).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                } else {
                    figure(FoodSheetsL10n.t("Today"),
                           "\(FoodNum.dec(nutrient.todayIntake)) / \(FoodNum.dec(nutrient.target.rda)) \(unit)")
                }
                if nutrient.weekAvgIntake > 0 {
                    figure(FoodSheetsL10n.t("7-day avg"),
                           "\(FoodNum.dec(nutrient.weekAvgIntake)) \(unit) · \(Int(nutrient.weekPercentRDA))%")
                }
            }
            if !contributions.isEmpty {
                Text(verbatim: FoodSheetsL10n.t("From your food log"))
                    .font(.pulse(size: 12, weight: .bold)).foregroundColor(Pulse.textTertiary).textCase(.uppercase)
                ForEach(Array(contributions.enumerated()), id: \.element.id) { i, item in
                    contributionRow(i, item, unit: unit)
                }
            }
        }
        .padding(.top, 2)
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: value).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
            Text(verbatim: label).font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
        }
    }

    @ViewBuilder
    private func contributionRow(_ i: Int, _ item: NutrientDeficitEngine.FoodContribution, unit: String) -> some View {
        let pct = nutrient.target.rda > 0 ? Int((item.amount / nutrient.target.rda * 100).rounded()) : 0
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Circle().fill(Self.palette[i % Self.palette.count]).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: FoodLabel.display(item.foodDescription))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textPrimary).lineLimit(2)
                    Text(verbatim: FoodLabel.meal(item.mealName))
                        .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                }
                Spacer(minLength: 4)
                Text(verbatim: "\(FoodNum.dec(item.amount)) \(unit) · \(pct)%")
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                    .lineLimit(1)
            }
            let extras = otherNutrients(for: item)
            if !extras.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(extras, id: \.self) { e in
                            Text(verbatim: e).font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Capsule().fill(Pulse.surfaceElevatedFallback))
                        }
                    }
                }
                .padding(.leading, 16)
            }
        }
    }

    /// The other nutrients this food gave (old chips "Protein 25g · Iron 2.1mg"), in the app language.
    private func otherNutrients(for item: NutrientDeficitEngine.FoodContribution) -> [String] {
        guard let meal = todaysMeals.first(where: { $0.food == item.foodDescription && $0.name == item.mealName }) else { return [] }
        let current = nutrient.target.id
        let rows: [(String, String, Double, String)] = [
            ("protein", "Protein", meal.protein, "g"), ("fat", "Fat", meal.fatG, "g"), ("carbs", "Carbs", meal.carbsG, "g"),
            ("fiber", "Fiber", meal.fiberG, "g"), ("iron", "Iron", meal.ironMg, "mg"), ("calcium", "Calcium", meal.calciumMg, "mg"),
            ("magnesium", "Magnesium", meal.magnesiumMg, "mg"), ("zinc", "Zinc", meal.zincMg, "mg"),
            ("vitaminD", "Vitamin D", meal.vitaminDMcg, "mcg"), ("potassium", "Potassium", meal.potassiumMg, "mg"),
            ("vitaminC", "Vitamin C", meal.vitaminCMg, "mg"),
        ]
        let floor: [String: Double] = ["fiber": 1, "iron": 0.5, "calcium": 10, "magnesium": 5, "zinc": 0.3,
                                       "vitaminD": 0.5, "potassium": 20, "vitaminC": 2]
        return rows
            .filter { $0.0 != current && $0.2 > (floor[$0.0] ?? 0) }
            .sorted { $0.2 > $1.2 }
            .prefix(5)
            .map { "\(Tr.t($0.1)) \(FoodNum.dec($0.2)) \(FoodNum.unit($0.3))" }
    }
}

/// Old MacroBalanceCard numbers (kcal left, protein/carbs/fat grams and share, fibre) in the mock style.
struct NutrientMacrosCard: View {
    let log: NutritionLog?

    private var protein: Double { log?.meals.reduce(0) { $0 + $1.protein } ?? 0 }
    private var carbs: Double { log?.meals.reduce(0) { $0 + $1.carbsG } ?? 0 }
    private var fat: Double { log?.meals.reduce(0) { $0 + $1.fatG } ?? 0 }
    private var fiber: Double { log?.meals.reduce(0) { $0 + $1.fiberG } ?? 0 }
    private var kcal: Double { log?.totalCalories ?? 0 }

    private var parts: [(name: String, grams: Double, share: Double, color: Color)] {
        let p = protein * 4, c = carbs * 4, f = fat * 9
        let total = max(p + c + f, 1)
        return [(Tr.t("Protein"), protein, p / total, NutritionE2.protein),
                (Tr.t("Carbs"), carbs, c / total, Pulse.positive),
                (Tr.t("Fat"), fat, f / total, Color(hex: "60A5FA"))]
    }

    var body: some View {
        E2SheetCard(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: FoodSheetsL10n.t("Macros"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: kcalLine).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                        Rectangle().fill(kcal > 0 ? p.color : Pulse.track)
                            .frame(width: max(2, (geo.size.width - 4) * CGFloat(kcal > 0 ? p.share : 1.0 / 3)))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 10)
            HStack(spacing: 8) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Circle().fill(p.color).frame(width: 7, height: 7)
                            Text(verbatim: p.name).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Text(verbatim: "\(FoodNum.int(p.grams)) \(FoodNum.g)")
                            .font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                        Text(verbatim: "\(Int((p.share * 100).rounded()))%")
                            .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: FoodSheetsL10n.t("Fiber")).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: "\(FoodNum.dec(fiber)) \(FoodNum.g)")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                    Text(verbatim: " ").font(.pulse(size: 12))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var kcalLine: String {
        let goal = log?.calorieTarget ?? 0
        let eaten = "\(FoodNum.int(kcal)) \(FoodSheetsL10n.t("kcal eaten"))"
        guard goal > 0 else { return eaten }
        let left = goal - kcal
        let tail = left >= 0 ? FoodSheetsL10n.f("%@ left", FoodNum.int(left)) : FoodSheetsL10n.f("%@ over", FoodNum.int(abs(left)))
        return "\(eaten) · \(tail)"
    }
}

// MARK: - Row 14 sheet 3 · Bu həftə zülal

struct WeekProteinSheet: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext
    @Environment(AppState.self) private var appState

    @State private var days: [(date: Date, protein: Double, target: Double, logged: Bool)] = []
    @State private var yesterdayMeals: [MealLog] = []

    /// Same rule as the Həftə zülal tile: average over days that have food logged.
    private var avg: Int {
        let logged = days.filter { $0.logged }
        guard !logged.isEmpty else { return 0 }
        return Int(logged.map(\.protein).reduce(0, +) / Double(logged.count))
    }
    private var hit: Int { days.filter { $0.target > 0 && $0.protein >= $0.target * 0.9 }.count }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                E2SheetTile(value: "\(avg) \(FoodNum.g)", label: FoodSheetsL10n.t("avg"))
                E2SheetTile(value: "\(hit)/7", label: FoodSheetsL10n.t("days near target"),
                            tint: hit >= 5 ? Pulse.positive : Pulse.textPrimary)
            }
            E2SheetCard(spacing: 12) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(days.enumerated()), id: \.offset) { _, d in bar(d) }
                }
                .frame(height: 104)
                if let hint = mealHint {
                    Text(verbatim: hint).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if vm.meals.isEmpty, !yesterdayMeals.isEmpty {
                Button(action: copyYesterday) {
                    Label(Tr.f("Copy yesterday's %lld meals", yesterdayMeals.count), systemImage: "doc.on.doc")
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(NutritionE2.protein)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Pulse.surfaceFallback))
                }
                .buttonStyle(PulsePress())
            }
        }
        .task { load() }
    }

    private func bar(_ d: (date: Date, protein: Double, target: Double, logged: Bool)) -> some View {
        let frac = d.target > 0 ? min(1, d.protein / d.target) : 0
        let met = d.target > 0 && d.protein >= d.target * 0.9
        let isToday = Calendar.current.isDateInToday(d.date)
        return VStack(spacing: 4) {
            Text(verbatim: d.protein > 0 ? FoodNum.int(d.protein) : " ")
                .font(.pulse(size: 11, weight: .bold)).monospacedDigit()
                .foregroundColor(met ? NutritionE2.protein : Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.5)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Pulse.track2.opacity(0.45))
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(met ? NutritionE2.protein : Pulse.track2)
                    .frame(height: max(4, 60 * CGFloat(frac)))
            }
            .frame(maxWidth: 30).frame(height: 60)
            Text(verbatim: payaWeekdayShort(d.date))
                .font(.pulse(size: 12)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(isToday ? Pulse.textPrimary : Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// Kept from the old card: soft per-meal range (0.25–0.4 g/kg), never pass/fail.
    private var mealHint: String? {
        let bw = appState.profile.currentWeightKg
        guard bw > 0, let log = vm.todaysLog, log.totalProtein < log.proteinTarget else { return nil }
        let lo = Int((0.25 * bw).rounded()), hi = Int((0.4 * bw).rounded())
        let left = Int(log.proteinTarget - log.totalProtein)
        if let big = vm.meals.map(\.protein).max(), big > Double(hi) * 1.6 {
            return Tr.f("Tip: spreading protein over 3-5 meals (about %lld-%lld g each) works well. Your daily total matters most.", lo, hi)
        }
        return Tr.f("Next meal: about %lld-%lld g protein fits well. %lld g left today.", lo, hi, left)
    }

    private func copyYesterday() {
        for m in yesterdayMeals {
            vm.addMeal(name: m.name, food: m.food, protein: m.protein, calories: m.calories,
                       context: modelContext, copyingMacrosFrom: m)
        }
        yesterdayMeals = []
        Haptics.success()
        appState.dataRefreshTrigger = UUID()
    }

    private func load() {
        let cal = Calendar.current
        let pid = ActiveProfile.id
        let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now)) ?? .now
        let logs = (try? modelContext.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= start }))) ?? []
        var out: [(date: Date, protein: Double, target: Double, logged: Bool)] = []
        for i in 0..<7 {
            let day = cal.date(byAdding: .day, value: i, to: start) ?? start
            let l = logs.first { cal.isDate($0.date, inSameDayAs: day) }
            let target = (l?.proteinTarget ?? 0) > 0 ? (l?.proteinTarget ?? 0) : appState.profile.proteinTargetG
            out.append((day, l?.totalProtein ?? 0, target, !(l?.meals.isEmpty ?? true)))
        }
        days = out
        if let y = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: .now)),
           let yl = logs.first(where: { cal.isDate($0.date, inSameDayAs: y) }) {
            yesterdayMeals = yl.meals.sorted { $0.loggedAt < $1.loggedAt }   // same as the old card: every entry, supplements too
        }
    }
}

// MARK: - Row 15 sheet · Əlavə qidalar

/// Today's supplement log. Shared by the old NutritionSupplementsCard and the new sheet so a tick
/// writes the same HealthLog and the same supplement meal either way.
enum SupplementDayStore {
    @MainActor
    static func todaysLog(createIfMissing: Bool, context: ModelContext) -> HealthLog? {
        let pid = ActiveProfile.id
        let startOfDay = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate { $0.profileId == pid && $0.date >= startOfDay },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        if let existing = (try? context.fetch(descriptor))?.first { return existing }
        guard createIfMissing else { return nil }
        let log = HealthLog()
        log.profileId = pid
        context.insert(log)
        try? context.save()
        return log
    }

    /// Ticks or unticks one supplement; returns the new taken set.
    @MainActor
    static func toggle(_ name: String, taken: Set<String>, context: ModelContext) -> Set<String> {
        guard let log = todaysLog(createIfMissing: true, context: context) else { return taken }
        var set = taken
        if set.contains(name) {
            set.remove(name)
            removeMeal(name: name, context: context)
        } else {
            set.insert(name)
            addMeal(name: name, context: context)
        }
        log.supplementsTaken = Array(set)
        try? context.save()
        return set
    }

    @MainActor
    private static func todaysNutrition(_ context: ModelContext) -> NutritionLog? {
        let pid = ActiveProfile.id
        let today = Calendar.current.startOfDay(for: Date())
        let d = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= today },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return (try? context.fetch(d))?.first
    }

    @MainActor
    static func addMeal(name: String, context: ModelContext) {
        guard let nutLog = todaysNutrition(context) else { return }
        let info = SupplementNutrition.lookup(name)
        guard info.calories > 0 || info.protein > 0 || info.hasAnyMicro else { return }
        let meal = MealLog(
            name: "Supplement", food: name, protein: info.protein, calories: info.calories,
            ironMg: info.ironMg, calciumMg: info.calciumMg, magnesiumMg: info.magnesiumMg,
            zincMg: info.zincMg, vitaminDMcg: info.vitaminDMcg, potassiumMg: info.potassiumMg,
            vitaminCMg: info.vitaminCMg
        )
        context.insert(meal)
        DoseAnchors.mealLogged(context: context)   // backlog T5 A: meal doses remind now
        meal.nutritionLog = nutLog
        nutLog.meals.append(meal)
        nutLog.recalculateTotals()
        try? context.save()
    }

    @MainActor
    static func removeMeal(name: String, context: ModelContext) {
        guard let nutLog = todaysNutrition(context) else { return }
        if let meal = nutLog.meals.first(where: { $0.name == "Supplement" && $0.food == name }) {
            nutLog.meals.removeAll { $0.id == meal.id }
            context.delete(meal)
            nutLog.recalculateTotals()
            try? context.save()
        }
    }

    /// Days in a row with at least one supplement ticked (today counts once ticked).
    @MainActor
    static func streak(context: ModelContext) -> Int {
        let pid = ActiveProfile.id
        let calendar = Calendar.current
        let monthAgo = calendar.date(byAdding: .day, value: -35, to: Date()) ?? Date()
        let descriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate { $0.profileId == pid && $0.date >= monthAgo },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let logs = (try? context.fetch(descriptor)) ?? []
        let byDay = Dictionary(grouping: logs) { calendar.startOfDay(for: $0.date) }
        var cursor = calendar.startOfDay(for: Date())
        if byDay[cursor]?.first?.supplementsTaken.isEmpty ?? true {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        var streak = 0
        while let log = byDay[cursor]?.first, !log.supplementsTaken.isEmpty {
            streak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return streak
    }
}

struct SupplementsSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var supplements: [UserSupplement] = []
    @State private var taken: Set<String> = []
    @State private var streak = 0
    @State private var showManager = false

    private static let violet = Color(hex: "A594F9")

    var body: some View {
        VStack(spacing: 12) {
            header
            if supplements.isEmpty {
                E2SheetCard {
                    Text(verbatim: FoodSheetsL10n.t("No supplements yet"))
                        .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                    Button { showManager = true } label: {
                        Text(verbatim: FoodSheetsL10n.t("Add supplements"))
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Self.violet)
                            .frame(minHeight: 44)
                    }
                }
            } else {
                rows
            }
        }
        .sheet(isPresented: $showManager) { SupplementsManagerView(onSave: { reload() }) }
        .onAppear(perform: reload)
        .onChange(of: appState.dataRefreshTrigger) { _, _ in reload() }
    }

    private var header: some View {
        let done = supplements.filter { taken.contains($0.name) }.count
        let frac = supplements.isEmpty ? 0 : Double(done) / Double(supplements.count)
        return HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Self.violet.opacity(0.18), lineWidth: 6)
                Circle().trim(from: 0, to: frac)
                    .stroke(Self.violet, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(PayaAnimation.dataChange, value: frac)
                Image(systemName: "pills.fill").font(.pulse(size: 15)).foregroundColor(Self.violet)
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(done) / \(supplements.count)")
                    .font(.pulse(size: 26, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                Text(verbatim: FoodSheetsL10n.t("today")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 6)
            if streak > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill").font(.pulse(size: 12))
                    Text(verbatim: FoodSheetsL10n.f("%lld d", streak)).font(.pulse(size: 13, weight: .bold))
                }
                .foregroundColor(Pulse.warning)
                .padding(.horizontal, 10).frame(height: 30)
                .background(Capsule().fill(Pulse.warning.opacity(0.12)))
            }
            Button { showManager = true } label: {
                Text(verbatim: FoodSheetsL10n.t("Edit"))
                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(Capsule().fill(Pulse.surfaceElevatedFallback))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(supplements.enumerated()), id: \.element.id) { i, s in
                if i > 0 { Rectangle().fill(Pulse.ink.opacity(0.06)).frame(height: 1) }
                row(s)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private func row(_ s: UserSupplement) -> some View {
        let isTaken = taken.contains(s.name)
        let sub = [s.dose, Tr.t(s.timing)].filter { !$0.isEmpty }.joined(separator: " · ")
        return Button {
            taken = SupplementDayStore.toggle(s.name, taken: taken, context: modelContext)
            if taken.contains(s.name) { Haptics.light() }
            streak = SupplementDayStore.streak(context: modelContext)
            appState.dataRefreshTrigger = UUID()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: s.name).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(1)
                    if !sub.isEmpty {
                        Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).lineLimit(1)
                    }
                    if Self.vitaminDAbovePlan(s) {
                        Text(verbatim: FoodSheetsL10n.t("Plan: 1 000–2 000 IU"))
                            .font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.warning)
                    }
                }
                Spacer(minLength: 6)
                E2SheetChip(text: isTaken ? "✓ " + FoodSheetsL10n.t("taken") : FoodSheetsL10n.t("not yet"),
                            tint: isTaken ? Pulse.positive : Pulse.textSecondary)
            }
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// FIXES-23DEC §5: D3 5 000 IU here vs 1 000–2 000 IU in Həyat tərzi planı. Show the plan's
    /// range next to a vitamin D dose above it (nothing changed, the dose is his to confirm).
    static func vitaminDAbovePlan(_ s: UserSupplement) -> Bool {
        let n = s.name.lowercased()
        guard n.contains("d3") || n.contains("vitamin d") || n.contains("d vitamini") else { return false }
        let dose = s.dose.lowercased()
        guard dose.contains("iu") || dose.contains("bv") || dose.contains("ме") else { return false }
        let digits = dose.replacingOccurrences(of: #"[\s,.\u{202F}]"#, with: "", options: .regularExpression)
        guard let r = digits.range(of: #"\d+"#, options: .regularExpression), let iu = Int(digits[r]) else { return false }
        return iu > 2000
    }

    private func reload() {
        UserSupplementStore.seedIfNeeded(goal: appState.profile.goal, context: modelContext)
        supplements = UserSupplementStore.active(context: modelContext)
        taken = Set(SupplementDayStore.todaysLog(createIfMissing: false, context: modelContext)?.supplementsTaken ?? [])
        streak = SupplementDayStore.streak(context: modelContext)
    }
}

// MARK: - Row 15 · rows card (mock: one card, Əlavə qidalar with "2 / 4" under the title)

struct NutritionE2RowsCard: View {
    let supplementsLine: String
    let showDietPlan: Bool
    let onSupplements: () -> Void
    let onDietPlan: () -> Void
    let onShareCards: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            row(icon: "pills.fill", tint: Color(hex: "A594F9"), title: Tr.t("Supplements"),
                sub: supplementsLine.isEmpty ? nil : supplementsLine, action: onSupplements)
            if showDietPlan {
                divider
                row(icon: "list.bullet", tint: Color(hex: "2DD4BF"), title: Tr.t("Diet plan"), sub: nil, action: onDietPlan)
            }
            divider
            row(icon: "square.and.arrow.up", tint: Color(hex: "9AA1AE"), title: Tr.t("Share cards"), sub: nil, action: onShareCards)
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private var divider: some View {
        Rectangle().fill(Pulse.ink.opacity(0.06)).frame(height: 1).padding(.leading, 50)
    }

    private func row(icon: String, tint: Color, title: String, sub: String?, action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.pulse(size: 16, weight: .semibold)).foregroundColor(tint)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Pulse.surfaceElevatedFallback))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    if let sub {
                        Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }
}
