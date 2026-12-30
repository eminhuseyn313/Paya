import SwiftUI
import SwiftData

// MARK: - Qidalanma E2 · Ağıllı (approved prototype)
// Strip "N q zülal qalıb · kkal" → Şəkil çək + ••• → 5 method tiles → Bu gün / Şablonlar / Təhlillər →
// clock line (meals at their real time, now line, next food, empty slots with ≈ q) → İçkilər glasses →
// Yenidən qeyd et → Sürətli → 3 tiles → rows. Every element acts on tap.

enum NutritionE2 {
    static let palette: [Color] = ["F5B544", "FF7A45", "4ADE80", "60A5FA", "A594F9", "2DD4BF", "F87171"].map { Color(hex: $0) }
    static let protein = Color(hex: "F5B544")
    static let accent = Color(hex: "FF7A45")

    /// Supplements are tracked in their own row and never shown as meals (same rule as LoggedMealsCard).
    static func isSupplement(_ m: MealLog) -> Bool {
        let n = m.name.lowercased()
        return n == "supplement" || n == "əlavə" || n.hasPrefix("supplement")
    }

    /// Dec 30 (Emin: "icons are not matching", a boiled egg showed a black oval): the same picture the food
    /// has in the food list, found by its name. nil when the name isn't a catalog food (then `icon(for:)`).
    @MainActor static func emoji(for food: String) -> String? {
        let name = (food.components(separatedBy: " ·").first ?? food).trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty else { return nil }
        if let hit = emojiMemo[name] { return hit.isEmpty ? nil : hit }
        func find(_ n: String) -> String? {
            (QuickFoodCatalog.all.first { $0.name.lowercased() == n }
                ?? QuickFoodCatalog.all.first { f in f.aliases.contains { $0.lowercased() == n } }
                ?? QuickFoodCatalog.all.first { FoodLabel.name($0.name).lowercased() == n })?.emoji
        }
        // Dec 30 (Emin: icons not matching): a meal of two foods ("Yumurta, qaynadılmış + Bal") takes the first
        // food's picture; a name with a note ("Toyuq, qızardılmış (ev)") is tried without it.
        var hit = find(name)
        if hit == nil, let first = name.components(separatedBy: " + ").first, first != name {
            hit = find(first.trimmingCharacters(in: .whitespaces))
        }
        if hit == nil, let cut = name.firstIndex(of: "(") {
            hit = find(String(name[..<cut]).trimmingCharacters(in: .whitespaces))
        }
        emojiMemo[name] = hit ?? ""
        return hit
    }
    @MainActor private static var emojiMemo: [String: String] = [:]

    static func icon(for food: String) -> String {
        let n = food.lowercased()
        if n.contains("whey") || n.contains("protein") || n.contains("shake") || n.contains("kokteyl") { return "takeoutbag.and.cup.and.straw.fill" }
        if n.contains("egg") || n.contains("yumurta") { return "oval.portrait.fill" }
        if n.contains("oat") || n.contains("yulaf") || n.contains("rice") || n.contains("düyü") || n.contains("honey") || n.contains("bal") { return "takeoutbag.and.cup.and.straw" }
        if n.contains("beef") || n.contains("steak") || n.contains("chicken") || n.contains("toyuq") || n.contains("ət") || n.contains("sausage") || n.contains("kolbasa") { return "flame.fill" }
        if n.contains("tea") || n.contains("çay") || n.contains("coffee") || n.contains("qəhvə") || n.contains("milk") || n.contains("süd") { return "cup.and.saucer.fill" }
        if n.contains("apple") || n.contains("banana") || n.contains("alma") || n.contains("banan") { return "leaf.fill" }
        return "fork.knife"
    }

    /// Display only: the food's name in the app language ("Beef steak, cooked" → "Mal bifşteksi, bişmiş").
    static func shortName(_ food: String) -> String {
        FoodLabel.name(food.components(separatedBy: " ·").first?.trimmingCharacters(in: .whitespaces) ?? food)
    }

    /// The four meal windows of the day (start hour, end hour), Səhər · Günorta · Axşam · Gecə.
    static let slots: [(key: String, label: String, start: Int, end: Int)] = [
        ("Breakfast", "Morning", 4, 11), ("Lunch", "Midday", 11, 16), ("Dinner", "Evening", 16, 21), ("Snack", "Night", 21, 28)
    ]
    static func slotIndex(hour: Int) -> Int {
        let h = hour < 4 ? hour + 24 : hour
        return slots.firstIndex(where: { h >= $0.start && h < $0.end }) ?? 3
    }
}

/// Sticky strip: "121 q zülal qalıb" + protein bar + "2 689 kkal". Tap opens the Zülal sheet.
struct NutritionStrip: View {
    let proteinLeft: Int
    let progress: Double
    let kcalLeft: Int
    let action: () -> Void

    var body: some View {
        Button { Haptics.light(); action() } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    if proteinLeft > 0 {
                        Text(verbatim: "\(proteinLeft)")
                            .font(.pulse(size: 26, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                        Text(Tr.t("g protein left"))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    } else {
                        Text(Tr.t("Protein goal reached"))
                            .font(.pulse(size: 18, weight: .bold, design: .rounded)).foregroundColor(Pulse.positive)
                    }
                    Spacer(minLength: 4)
                    // Never lead with a negative number: calories show only while there is room.
                    if kcalLeft >= 0 {
                        Text(verbatim: "\(kcalLeft.formatted()) \(Tr.t("kcal"))")
                            .font(.pulse(size: 14, weight: .semibold)).monospacedDigit()
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Pulse.ink.opacity(0.08))
                        Capsule().fill(NutritionE2.protein)
                            .frame(width: geo.size.width * max(0.02, min(1, progress)))
                    }
                }
                .frame(height: 8)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Pulse.ink.opacity(0.06), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// "Şəkil çək" + ••• (all logging ways) and 5 method tiles: Yaz / de, Son, Barkod, Etiket, Kalori.
struct NutritionLogMethods<MoreMenu: View>: View {
    let onPhoto: () -> Void
    let onText: () -> Void
    let onRecent: () -> Void
    let onBarcode: () -> Void
    let onLabel: () -> Void
    let onKcal: () -> Void
    @ViewBuilder let moreMenu: () -> MoreMenu

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button { Haptics.light(); onPhoto() } label: {
                    Label(Tr.t("Take a photo"), systemImage: "camera.fill")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Color(hex: "1A0E08"))
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(NutritionE2.accent))
                }
                .buttonStyle(PulsePress())
                Menu { moreMenu() } label: {
                    Image(systemName: "ellipsis")
                        .font(.pulse(size: 19, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        .frame(width: 64, height: 64)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
                }
                .accessibilityLabel(Text(Tr.t("More ways to log food")))
            }
            HStack(spacing: 6) {
                tile("pencil", Tr.t("Type / say"), onText)
                tile("square.grid.2x2.fill", Tr.t("Recent"), onRecent)
                tile("barcode.viewfinder", Tr.t("Barcode"), onBarcode)
                tile("tag.fill", Tr.t("Label"), onLabel)
                tile("flame.fill", Tr.t("Calories"), onKcal)
            }
        }
    }

    private func tile(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.pulse(size: 18, weight: .semibold)).foregroundColor(NutritionE2.protein)
                Text(verbatim: title).font(.pulse(size: 13, weight: .medium)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
    }
}

/// Bu gün as a clock line: meals at their logged time, the line filled up to now, an orange "now" pill
/// with the next-food card, and empty meal windows still ahead with "≈ N q" each.
struct NutritionClockLine: View {
    var vm: NutritionViewModel
    let proteinLeft: Int
    let onAdd: () -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var detailMeal: MealLog?
    @State private var sugIndex = 0
    @State private var showLegend = false
    @AppStorage("paya_meal_legend_seen") private var legendSeen = false

    private struct Item: Identifiable {
        enum Kind { case meal(MealLog, Int), slot(String), now }
        let id: String
        let time: Date
        let kind: Kind
    }

    private var foodMeals: [MealLog] { vm.meals.filter { !NutritionE2.isSupplement($0) }.sorted { $0.loggedAt < $1.loggedAt } }

    private var openSlots: [(label: String, time: Date)] {
        let cal = Calendar.current
        let now = Date()
        let nowH = cal.component(.hour, from: now)
        let nowIdx = NutritionE2.slotIndex(hour: nowH)
        let used = Set(foodMeals.map { NutritionE2.slotIndex(hour: cal.component(.hour, from: $0.loggedAt)) })
        let start = cal.startOfDay(for: now)
        return NutritionE2.slots.enumerated().compactMap { i, s in
            guard i >= nowIdx, !used.contains(i) else { return nil }
            let midHour = i == 3 ? 22 : (s.start + s.end) / 2
            let t = cal.date(byAdding: .hour, value: midHour, to: start) ?? now
            return (Tr.t(s.label), max(t, now.addingTimeInterval(60)))
        }
    }

    private var items: [Item] {
        var out: [Item] = foodMeals.enumerated().map { Item(id: $0.element.id.uuidString, time: $0.element.loggedAt, kind: .meal($0.element, $0.offset)) }
        out += openSlots.map { Item(id: "slot-\($0.label)", time: $0.time, kind: .slot($0.label)) }
        out.append(Item(id: "now", time: Date(), kind: .now))
        return out.sorted { $0.time < $1.time }
    }

    /// His frequent foods, the ones that bring the most protein toward what is left first.
    private var suggestions: [FoodMemoryEntry] {
        let ranked = FoodMemoryStore.ranked(limit: 12)
        let left = Double(max(0, proteinLeft))
        return ranked.sorted { a, b in
            let pa = a.nutrients.protein, pb = b.nutrients.protein
            let fa = pa <= left + 10 ? pa : pa * 0.3, fb = pb <= left + 10 ? pb : pb * 0.3
            return fa > fb
        }
    }

    var body: some View {
        let perSlot = openSlots.isEmpty ? 0 : Int((Double(max(0, proteinLeft)) / Double(openSlots.count)).rounded())
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(Tr.t("Today")).font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: "\(foodMeals.count)").font(.pulse(size: 15)).foregroundColor(Pulse.textTertiary)
                Spacer()
                Button { withAnimation(.easeInOut(duration: 0.2)) { showLegend.toggle() } } label: {
                    Image(systemName: "info.circle").font(.pulse(size: 16)).foregroundColor(Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Tr.t("P = Protein · F = Fat · C = Carbs")))
            }
            if showLegend || (!legendSeen && !foodMeals.isEmpty) {
                HStack(spacing: 8) {
                    Text(Tr.t("P = Protein · F = Fat · C = Carbs"))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Spacer(minLength: 0)
                    Button(Tr.t("Got it")) { legendSeen = true; showLegend = false }
                        .font(.pulse(size: 13, weight: .semibold)).frame(minHeight: 44)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    row(item, perSlot: perSlot)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
        }
        .sheet(item: $detailMeal) { MealNutrientDetailView(meal: $0) }
    }

    @ViewBuilder
    private func row(_ item: Item, perSlot: Int) -> some View {
        let past = item.time <= Date()
        switch item.kind {
        case .now:
            HStack(spacing: 8) {
                Text(verbatim: Date().clock24)
                    .font(.pulse(size: 13, weight: .bold)).monospacedDigit()
                    .foregroundColor(Color(hex: "1A0E08"))
                    .padding(.horizontal, 8).frame(height: 24)
                    .background(Capsule().fill(NutritionE2.accent))
                    .frame(width: 56, alignment: .leading)
                Circle().fill(NutritionE2.accent).frame(width: 10, height: 10)
                    .overlay(Circle().stroke(NutritionE2.accent.opacity(0.25), lineWidth: 4))
                Capsule().fill(NutritionE2.accent.opacity(0.5)).frame(height: 2)
            }
            .frame(minHeight: 32)
            nextCard
        case .slot(let label):
            HStack(spacing: 8) {
                Text(verbatim: item.time.clock24).font(.pulse(size: 13)).monospacedDigit()
                    .foregroundColor(Pulse.textTertiary).frame(width: 56, alignment: .leading)
                lineDot(color: Pulse.track2, filled: false)
                Button { Haptics.select(); onAdd() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.pulse(size: 14, weight: .bold)).foregroundColor(NutritionE2.accent)
                        Text(verbatim: label).font(.pulse(size: 15, weight: .medium)).foregroundColor(Pulse.textSecondary)
                        Spacer(minLength: 4)
                        if perSlot > 0 {
                            Text(verbatim: "≈\(perSlot) \(Tr.t("g"))").font(.pulse(size: 13, weight: .semibold))
                                .foregroundColor(NutritionE2.protein)
                        }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14).stroke(Pulse.ink.opacity(0.10), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        case .meal(let meal, let i):
            let tint = NutritionE2.palette[i % NutritionE2.palette.count]
            HStack(spacing: 8) {
                Text(verbatim: meal.loggedAt.clock24).font(.pulse(size: 13, weight: .semibold)).monospacedDigit()
                    .foregroundColor(Pulse.textSecondary).frame(width: 44, alignment: .leading)
                lineDot(color: tint, filled: past)
                Button { detailMeal = meal } label: {
                    HStack(spacing: 10) {
                        // Dec 30 (Emin 6A ③): every meal shows the food's own picture (one helper, MealIcon), never the
                        // old SF symbols (black oval for eggs, fork for şaurma).
                        MealIconTile(emoji: MealIcon.emoji(for: meal.food), name: meal.food)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: NutritionE2.shortName(meal.food))
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                            Text(verbatim: "\(Tr.t("P")) \(Int(meal.protein)) \(Tr.t("g")) · \(Int(meal.calories))")
                                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Menu {
                    Button { detailMeal = meal } label: { Label(Tr.t("View"), systemImage: "eye") }
                    Button { vm.logMealFromRecent(meal, context: modelContext) } label: {
                        Label(Tr.t("Log again"), systemImage: "arrow.counterclockwise")
                    }
                    Button { vm.saveMealAsTemplate(meal, context: modelContext) } label: {
                        Label(Tr.t("Save as template"), systemImage: "star")
                    }
                    Button(role: .destructive) { vm.deleteMeal(meal, context: modelContext) } label: {
                        Label(Tr.t("Delete"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis").foregroundColor(Pulse.textTertiary).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text(Tr.t("Meal options")))
            }
            .padding(.vertical, 6)
        }
    }

    /// Vertical line segment with a dot. Filled up to now.
    private func lineDot(color: Color, filled: Bool) -> some View {
        ZStack {
            Rectangle().fill(filled ? NutritionE2.protein.opacity(0.6) : Pulse.ink.opacity(0.08)).frame(width: 2)
            Circle().fill(color).frame(width: 10, height: 10)
        }
        .frame(width: 12)
        .frame(maxHeight: .infinity)
    }

    /// The next food, at the now line: his frequent food that best fits the protein still left. ↻ next, + logs it.
    @ViewBuilder
    private var nextCard: some View {
        let list = suggestions
        HStack(spacing: 8) {
            Color.clear.frame(width: 56)
            lineDot(color: .clear, filled: false)
            if list.isEmpty {
                Button { onAdd() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundColor(NutritionE2.accent)
                        Text(Tr.t("Add food")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 12).frame(minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: 16).fill(NutritionE2.accent.opacity(0.10)))
                }
                .buttonStyle(.plain)
            } else {
                let e = list[sugIndex % list.count]
                HStack(spacing: 10) {
                    Text(verbatim: e.emoji).font(.system(size: 24))
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(NutritionE2.accent.opacity(0.35)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Tr.t(e.name)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                        Text(verbatim: "+\(Int(e.nutrients.protein.rounded())) \(Tr.t("g"))").font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(NutritionE2.protein)
                    }
                    Spacer(minLength: 0)
                    Button { Haptics.select(); sugIndex += 1 } label: {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary).frame(width: 44, height: 44)
                            .background(Circle().fill(Pulse.ink.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(Tr.t("Another suggestion")))
                    Button {
                        _ = vm.logQuickFood(food: "\(e.name) · \(e.amountText)", nutrients: e.nutrients,
                                            micros: FoodMicros.forFood(id: e.key, grams: e.grams), context: modelContext)
                        if let food = QuickFoodCatalog.food(id: e.key) {
                            FoodMemoryStore.remember(food: food, grams: e.grams, amountText: e.amountText)
                        }
                        Haptics.success()
                    } label: {
                        Image(systemName: "plus").font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(Color(hex: "1A0E08")).frame(width: 44, height: 44)
                            .background(Circle().fill(NutritionE2.accent))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(Tr.f("Add %@", Tr.t(e.name))))
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 16).fill(NutritionE2.accent.opacity(0.10)))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(NutritionE2.accent.opacity(0.3), lineWidth: 1))
            }
        }
        .padding(.bottom, 6)
    }
}

/// İçkilər: "0 / 2,5 L", +250, +500 and ten glasses (tap one = +250 ml). Same water store as Əsas.
struct NutritionGlassesCard: View {
    let onOpenDrinks: () -> Void
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var water = 0
    @State private var lastFilled = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { onOpenDrinks() } label: {
                    HStack(spacing: 8) {
                        Text(Tr.t("Drinks")).font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: "\(litres(water)) / 2,5 L").font(.pulse(size: 14)).monospacedDigit()
                            .foregroundColor(Pulse.textSecondary)
                        Image(systemName: "chevron.right").font(.pulse(size: 12, weight: .bold)).foregroundColor(Pulse.textTertiary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                Spacer()
                chip(250); chip(500)
            }
            HStack(spacing: 5) {
                ForEach(0..<10, id: \.self) { i in
                    let filled = i < water / 250
                    Button { add(250) } label: {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6).stroke(Pulse.hydration.opacity(0.35), lineWidth: 1.5)
                            if filled {
                                RoundedRectangle(cornerRadius: 6).fill(Pulse.hydration)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .scaleEffect(filled && i == lastFilled ? 1.08 : 1)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(Tr.f("Glass %lld", i + 1)))
                }
            }
        }
        .pulseSurface()
        .onAppear(perform: load)
        .onChange(of: appState.dataRefreshTrigger) { _, _ in load() }
    }

    private func chip(_ ml: Int) -> some View {
        Button { add(ml) } label: {
            Text(verbatim: "+\(ml)").font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.hydration)
                .padding(.horizontal, 12).frame(minHeight: 34)
                .background(Capsule().fill(Pulse.hydration.opacity(0.14)))
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private func add(_ ml: Int) {
        Haptics.light()
        _ = WaterStore.addWater(ml, context: modelContext)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            water = WaterStore.todayTotal(context: modelContext)
            lastFilled = water / 250 - 1
        }
        appState.dataRefreshTrigger = UUID()
    }

    private func load() { water = WaterStore.todayTotal(context: modelContext) }

    private func litres(_ ml: Int) -> String {
        let v = Double(ml) / 1000
        return (v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v).replacingOccurrences(of: "0$", with: "", options: .regularExpression))
            .replacingOccurrences(of: ".", with: ",")
    }
}

/// One of the three analytics tiles (Kalori balansı · Qida balansı · Həftə zülal).
/// Dec 30 (Emin 4B ④): 72 pt high, the full title on one line (never cut off), the value, and a thin bar
/// (or 5 segments for the nutrient balance) under it.
struct NutritionStatTile: View {
    let title: String
    let value: String
    let tint: Color
    /// 0…1 for a bar under the value; nil draws none.
    var progress: Double? = nil
    /// (filled, total) small segments instead of a bar.
    var segments: (Int, Int)? = nil
    /// Bar colour when it differs from the value's colour.
    var barTint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button { Haptics.select(); action() } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: title).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(verbatim: value).font(.pulse(size: 18, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundColor(tint).lineLimit(1).minimumScaleFactor(0.6)
                if let segments {
                    HStack(spacing: 3) {
                        ForEach(0..<max(1, segments.1), id: \.self) { k in
                            Capsule().fill(k < segments.0 ? tint : Pulse.ink.opacity(0.10)).frame(height: 4)
                        }
                    }
                } else if let progress {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Pulse.ink.opacity(0.10))
                            Capsule().fill(barTint ?? tint).frame(width: g.size.width * max(0, min(1, progress)))
                        }
                    }
                    .frame(height: 4)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: title + ", " + value))
    }
}

/// A sheet that just holds an existing card (Kalori balansı, Qida balansı, Həftə zülal, Əlavə qidalar, Zülal).
struct NutritionCardSheet<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) { content() }.padding(16)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { dismiss() } } }
        }
    }
}


// MARK: - One food picture everywhere a meal is drawn (Dec 30, Emin 6A ③)

/// The logged food's own emoji: the food catalog first (name, alias or translated name, a meal of two foods takes
/// the first), then the same word list the food picker uses, then 🍽️. Never an SF Symbol.
enum MealIcon {
    @MainActor static func emoji(for food: String) -> String {
        if let e = NutritionE2.emoji(for: food) { return e }
        let name = (food.components(separatedBy: " ·").first ?? food).trimmingCharacters(in: .whitespaces)
        return FoodIcon.emoji(id: "", name: name, localName: "", categoryIcon: "")
    }

    /// Soft background by kind of food, as in the mock.
    static func tint(for emoji: String) -> Color {
        let eggsDairy: Set<String> = ["🥚", "🍳", "🥛", "🧀", "🥣", "🫙", "🧈"]
        let meat: Set<String> = ["🍗", "🥩", "🍖", "🥓", "🌭", "🍔", "🌯", "🍕", "🍢", "🧆", "🥟", "🍟", "🦃", "🦆", "🐟", "🍤"]
        let veg: Set<String> = ["🥗", "🥬", "🥦", "🥒", "🍅", "🫑", "🥕", "🌿", "🫛", "🍆", "🥔", "🌽", "🧅", "🍄", "🫘"]
        let sweet: Set<String> = ["🍯", "🍫", "🍰", "🍪", "🍩", "🧁", "🍬", "🍨", "🥮", "🥧"]
        if eggsDairy.contains(emoji) { return Color.adaptive(dark: "2F2A1C", light: "F3EAD3") }
        if meat.contains(emoji) { return Color.adaptive(dark: "33231A", light: "F4E1D6") }
        if veg.contains(emoji) { return Color.adaptive(dark: "1F2F22", light: "DDEFDF") }
        if sweet.contains(emoji) { return Color.adaptive(dark: "33280F", light: "F6E8C6") }
        return Pulse.surfaceElevatedFallback
    }
}

/// 44 pt tile with the food's emoji at 24 pt.
struct MealIconTile: View {
    let emoji: String
    var name: String = ""
    var body: some View {
        Text(verbatim: emoji).font(.system(size: 24))
            .frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MealIcon.tint(for: emoji)))
            .accessibilityHidden(true)
    }
}

/// Dec 30 (Emin 5A ①): the "Əlavə et" sheet of the + button: 4 columns, all 8 ways to log.
struct NutritionAddSheet<MoreMenu: View>: View {
    let onPhoto: () -> Void
    let onText: () -> Void
    let onRecent: () -> Void
    let onBarcode: () -> Void
    let onLabel: () -> Void
    let onKcal: () -> Void
    let onPlate: () -> Void
    @ViewBuilder let moreMenu: () -> MoreMenu

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: NCopy.t("Add", "Əlavə et"))
                .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                item("camera.fill", Tr.t("Take a photo"), main: true, onPhoto)
                item("pencil", Tr.t("Type / say"), onText)
                item("square.grid.2x2.fill", Tr.t("Recent"), onRecent)
                item("barcode.viewfinder", Tr.t("Barcode"), onBarcode)
                item("tag.fill", Tr.t("Label"), onLabel)
                item("flame.fill", Tr.t("Calories"), onKcal)
                item("circle.circle", NCopy.t("Plate", "Boşqab"), onPlate)
                Menu { moreMenu() } label: { label("ellipsis", NCopy.t("More", "Daha çox"), main: false) }
                    .accessibilityLabel(Text(Tr.t("More ways to log food")))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .presentationBackground(Pulse.canvasFallback)
    }

    private func item(_ icon: String, _ title: String, main: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: { label(icon, title, main: main) }
            .buttonStyle(PulsePress())
    }

    private func label(_ icon: String, _ title: String, main: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.pulse(size: 20, weight: .semibold))
                .foregroundColor(main ? Pulse.energyText : NutritionE2.protein)
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(main ? Pulse.energy.opacity(0.22) : Pulse.surfaceElevatedFallback))
            Text(verbatim: title).font(.pulse(size: 12, weight: .medium)).foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .contentShape(Rectangle())
    }
}
