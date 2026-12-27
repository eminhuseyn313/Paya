import SwiftUI
import SwiftData

/// Backlog V1 A (Emin, 24 Dec): log a meal by dropping foods on a plate.
/// Tap a food → it lands on the plate and the ring fills toward this meal's calories.
/// Foods come from the person's own recent foods (FoodMemoryStore), topped up with common ones.
/// One hero action: "Naharı qeyd et · N kkal". Every other way of logging food stays as it was.
struct PlateLogView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    var vm: NutritionViewModel

    private struct PlateFood: Identifiable, Hashable {
        let id: String
        let name: String
        let emoji: String
        let grams: Double
        let amountText: String
        let nutrients: FoodNutrients
    }

    @State private var foods: [PlateFood] = []
    @State private var onPlate: [String] = []
    @State private var logged = false
    // Dec 27 (Emin: "boşqabda search yoxdu, limitli yemək sayı var"): search the whole food list (~600 foods).
    @State private var query = ""
    @State private var loggedKcal = 0

    private static let starters = ["egg_boiled", "chicken_breast", "rice_white", "avocado",
                                   "broccoli", "tomato", "feta", "banana", "cucumber", "apple",
                                   "bread_white", "yogurt_greek", "oats_dry", "potato_boiled", "salmon", "beef_steak",
                                   "pasta", "cheddar"]

    private var hour: Int { Calendar.current.component(.hour, from: Date()) }

    private var mealName: String {
        switch hour {
        case 4..<11: return NCopy.t("Breakfast", "Səhər yeməyi")
        case 11..<16: return NCopy.t("Lunch", "Nahar")
        case 16..<21: return NCopy.t("Dinner", "Şam yeməyi")
        default: return NCopy.t("Snack", "Qəlyanaltı")
        }
    }

    /// This meal's share of the day, never more than what is left today (and never below 150).
    private var budget: Int {
        let target = appState.todayCalorieTarget
        let share: Double
        switch hour {
        case 4..<11: share = 0.25
        case 11..<16: share = 0.35
        case 16..<21: share = 0.30
        default: share = 0.10
        }
        let left = max(0, target - (vm.todaysLog?.totalCalories ?? 0))
        let meal = target * share
        let b = left > 0 ? min(meal, left) : meal
        return max(150, Int(b.rounded()))
    }

    private var chosen: [PlateFood] { onPlate.compactMap { id in foods.first { $0.id == id } } }
    private var kcal: Int { Int(chosen.reduce(0) { $0 + $1.nutrients.kcal }.rounded()) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if logged { doneView } else { plateCard; searchField; if query.isEmpty { foodGrid } else { searchResults } }
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(mealName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NCopy.t("Close", "Bağla")) { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { if !logged { logButton } }
        }
        .onAppear(perform: loadFoods)
    }

    // MARK: Plate

    private var plateCard: some View {
        let p = min(1, Double(kcal) / Double(max(1, budget)))
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "\(kcal)").font(.pulse(size: 34, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary).contentTransition(.numericText())
                Text(verbatim: NCopy.f("/ %lld kcal", "/ %lld kkal", budget))
                    .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: NCopy.f("%lld left", "%lld qalıb", max(0, budget - kcal)))
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
            ZStack {
                Circle().stroke(Pulse.track, lineWidth: 10)
                Circle().trim(from: 0, to: p)
                    .stroke(kcal > budget ? Pulse.energy : Pulse.positive,
                            style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.4), value: p)
                Circle().fill(Color(.systemBackground))
                    .padding(26)
                    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                Circle().fill(Pulse.track.opacity(0.5)).padding(40)
                ForEach(Array(chosen.enumerated()), id: \.element.id) { i, f in
                    Button { toggle(f.id) } label: {
                        Text(verbatim: f.emoji).font(.system(size: 36)).frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: NCopy.f("Remove %@", "%@ çıxar", Tr.t(f.name))))
                    .offset(spot(i))
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 220, height: 220)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: onPlate)
            if !chosen.isEmpty {
                // Dec 26: the plate also says in words what is on it.
                Text(verbatim: chosen.map { Tr.t($0.name) }.joined(separator: " · "))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center).lineLimit(3)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
    }

    /// First food in the middle, the rest in a ring around it.
    private func spot(_ i: Int) -> CGSize {
        guard i > 0 else { return .zero }
        let ring = i <= 6 ? 0 : 1
        let r: Double = ring == 0 ? 42 : 62
        let n = ring == 0 ? min(6, max(1, onPlate.count - 1)) : max(1, onPlate.count - 7)
        let k = ring == 0 ? i - 1 : i - 7
        let a = Double(k) / Double(n) * 2 * .pi - .pi / 2
        return CGSize(width: cos(a) * r, height: sin(a) * r)
    }

    // MARK: Search (Dec 27)

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(Pulse.textSecondary)
            TextField(NCopy.t("Search all foods", "Bütün yeməklərdə axtar"), text: $query)
                .font(.pulse(size: 16))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(Pulse.textTertiary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: NCopy.t("Clear", "Təmizlə")))
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceFallback))
    }

    private var matches: [CommonFood] {
        let q = TextFold.fold(query.trimmingCharacters(in: .whitespaces))
        guard q.count >= 2 else { return [] }
        let hits = QuickFoodCatalog.all.filter { f in
            TextFold.fold(Tr.t(f.name)).contains(q) || TextFold.fold(f.name).contains(q)
                || f.aliases.contains { TextFold.fold($0).contains(q) }
        }
        // Names that start with the words come first.
        return hits.sorted { a, b in
            let sa = TextFold.fold(Tr.t(a.name)).hasPrefix(q), sb = TextFold.fold(Tr.t(b.name)).hasPrefix(q)
            return sa != sb ? sa : a.order < b.order
        }.prefix(40).map { $0 }
    }

    @ViewBuilder private var searchResults: some View {
        let list = matches
        if list.isEmpty {
            Text(verbatim: query.count < 2 ? NCopy.t("Type at least 2 letters", "Ən azı 2 hərf yaz")
                                           : NCopy.t("Nothing found", "Heç nə tapılmadı"))
                .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary).frame(maxWidth: .infinity, minHeight: 60)
        } else {
            VStack(spacing: 6) {
                ForEach(list) { f in
                    let p = f.defaultPortion
                    let text = FoodTextParser.amountText(quantity: 1, unit: p.unit, grams: p.grams, liquid: f.isLiquid)
                    let n = f.nutrients(grams: p.grams)
                    let on = onPlate.contains(f.id)
                    Button { addFromSearch(f, grams: p.grams, text: text, nutrients: n) } label: {
                        HStack(spacing: 12) {
                            Text(verbatim: f.emoji).font(.system(size: 24))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: Tr.t(f.name)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Text(verbatim: "\(text) · " + NCopy.f("%lld kcal", "%lld kkal", Int(n.kcal.rounded())))
                                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                                .font(.pulse(size: 22)).foregroundColor(on ? Pulse.positive : Pulse.textSecondary)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceFallback))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func addFromSearch(_ f: CommonFood, grams: Double, text: String, nutrients: FoodNutrients) {
        if !foods.contains(where: { $0.id == f.id }) {
            foods.insert(PlateFood(id: f.id, name: f.name, emoji: f.emoji, grams: grams, amountText: text, nutrients: nutrients), at: 0)
        }
        toggle(f.id)
    }

    // MARK: Foods

    private var foodGrid: some View {
        // Dec 26 (Emin #8: "sırf şəkillər, eyni şəkillər... ayırd etmək olmur"): every tile now says
        // what the food is and how much, not only an emoji (many foods share the same emoji).
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(foods) { f in
                let on = onPlate.contains(f.id)
                Button { toggle(f.id) } label: {
                    VStack(spacing: 3) {
                        Text(verbatim: f.emoji).font(.system(size: 24))
                        Text(verbatim: Tr.t(f.name))
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .lineLimit(2).multilineTextAlignment(.center)
                            .minimumScaleFactor(0.85)
                        Text(verbatim: "\(f.amountText) · \(Int(f.nutrients.kcal.rounded()))")
                            .font(.pulse(size: 13, design: .rounded))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 4).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 96)
                    .background(RoundedRectangle(cornerRadius: 14)
                        .fill(on ? Pulse.energy.opacity(0.18) : Pulse.surfaceFallback))
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .stroke(on ? Pulse.energy : Color.clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(Tr.t(f.name)), \(f.amountText)"))
            }
        }
    }

    private var logButton: some View {
        Button(action: log) {
            Text(verbatim: onPlate.isEmpty
                 ? NCopy.t("Pick a food", "Yemək seç")
                 : NCopy.f("Log %@ · %lld kcal", "%@ qeyd et · %lld kkal", mealName, kcal))
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(onPlate.isEmpty ? Pulse.textSecondary : .black)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 18)
                    .fill(onPlate.isEmpty ? Pulse.track : Pulse.nutrition))
        }
        .buttonStyle(.plain)
        .disabled(onPlate.isEmpty)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var doneView: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 54)).foregroundColor(Pulse.positive)
            Text(verbatim: NCopy.f("%@ logged · %lld kcal", "%@ qeyd olundu · %lld kkal", mealName, loggedKcal))
                .font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
            Button { dismiss() } label: {
                Text(NCopy.t("Done", "Hazır")).font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.black).frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.positive))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 60)
    }

    // MARK: Actions

    private func toggle(_ id: String) {
        Haptics.light()
        if let i = onPlate.firstIndex(of: id) { onPlate.remove(at: i) } else { onPlate.append(id) }
    }

    private func loadFoods() {
        guard foods.isEmpty else { return }
        var list: [PlateFood] = FoodMemoryStore.ranked(limit: 18).map {
            PlateFood(id: $0.key, name: $0.name, emoji: $0.emoji, grams: $0.grams,
                      amountText: $0.amountText, nutrients: $0.nutrients)
        }
        for id in Self.starters where list.count < 18 && !list.contains(where: { $0.id == id }) {
            guard let f = QuickFoodCatalog.food(id: id) else { continue }
            let p = f.defaultPortion
            let text = FoodTextParser.amountText(quantity: 1, unit: p.unit, grams: p.grams, liquid: f.isLiquid)
            list.append(PlateFood(id: f.id, name: f.name, emoji: f.emoji, grams: p.grams,
                                  amountText: text, nutrients: f.nutrients(grams: p.grams)))
        }
        // Dec 26: the same food saved twice (two keys) showed as two identical tiles.
        var seen = Set<String>()
        foods = list.filter { seen.insert($0.name.lowercased()).inserted }
    }

    private func log() {
        let items = chosen
        guard !items.isEmpty else { return }
        var total = FoodNutrients.zero
        for f in items {
            total = FoodNutrients(kcal: total.kcal + f.nutrients.kcal, protein: total.protein + f.nutrients.protein,
                                  carbs: total.carbs + f.nutrients.carbs, fat: total.fat + f.nutrients.fat,
                                  fiber: total.fiber + f.nutrients.fiber)
            if let food = QuickFoodCatalog.food(id: f.id) {
                FoodMemoryStore.remember(food: food, grams: f.grams, amountText: f.amountText)
            }
        }
        let text = items.map { "\(Tr.t($0.name)) · \($0.amountText)" }.joined(separator: ", ")
        _ = vm.logQuickFood(name: mealName, food: text, nutrients: total,
                            micros: FoodMicros.sum(items.map { (id: $0.id, grams: $0.grams) }), context: modelContext)
        loggedKcal = Int(total.kcal.rounded())
        Haptics.success()
        withAnimation { logged = true }
    }
}
