import SwiftUI
import SwiftData

// MARK: - Quick Meal Templates
// Addresses the #1 nutrition tracking pain point: logging friction.
// Instead of typing every meal from scratch, users save their common meals
// as templates and log them with one tap. Most people eat the same 10-15
// meals on rotation (Wansink & Sobal 2007), so templates eliminate
// 80%+ of manual entry after the first week.
//
// This is the pragmatic alternative to AI photo scanning — zero API cost,
// zero accuracy issues, and actually faster for repeat meals.

// MARK: - Saved Meal Template Model

@Model
class SavedMealTemplate {
    var id: UUID
    var name: String           // "Post-workout shake"
    var food: String           // "40g whey + banana + 300ml milk"
    var protein: Double
    var calories: Double
    var fatG: Double = 0
    var carbsG: Double = 0
    var fiberG: Double = 0
    var mealSlot: String       // "Breakfast", "Lunch", "Dinner", "Snack"
    var useCount: Int = 0
    var lastUsed: Date?
    var profileId: UUID? = nil
    /// Optional price per serving (your currency); powers "protein per price".
    var price: Double = 0
    // Backlog S2 (Dec 24 sweep): minerals and vitamins, copied from the meal it was saved from.
    var ironMg: Double = 0
    var calciumMg: Double = 0
    var magnesiumMg: Double = 0
    var zincMg: Double = 0
    var vitaminDMcg: Double = 0
    var potassiumMg: Double = 0
    var vitaminCMg: Double = 0
    var sodiumMg: Double = 0

    func setMicros(_ m: FoodMicros?) {
        guard let m else { return }
        ironMg = m.ironMg; calciumMg = m.calciumMg; magnesiumMg = m.magnesiumMg; zincMg = m.zincMg
        vitaminDMcg = m.vitaminDMcg; potassiumMg = m.potassiumMg; vitaminCMg = m.vitaminCMg; sodiumMg = m.sodiumMg
    }
    var microsValue: FoodMicros {
        FoodMicros(ironMg: ironMg, calciumMg: calciumMg, magnesiumMg: magnesiumMg, zincMg: zincMg,
                   vitaminDMcg: vitaminDMcg, potassiumMg: potassiumMg, vitaminCMg: vitaminCMg, sodiumMg: sodiumMg)
    }

    init(
        name: String,
        food: String,
        protein: Double,
        calories: Double,
        fatG: Double = 0,
        carbsG: Double = 0,
        fiberG: Double = 0,
        mealSlot: String = "Snack"
    ) {
        self.id = UUID()
        self.name = name
        self.food = food
        self.protein = protein
        self.calories = calories
        self.fatG = fatG
        self.carbsG = carbsG
        self.fiberG = fiberG
        self.mealSlot = mealSlot
        self.profileId = ActiveProfile.id
    }
}

// MARK: - Quick Meal Templates Card (shown in Nutrition tab)

struct QuickSavedMealTemplatesCard: View {

    @Environment(\.modelContext) private var modelContext
    @State private var templates: [SavedMealTemplate] = []
    @State private var showCreateSheet = false
    var onMealLogged: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "bolt.circle.fill")
                    .foregroundColor(Pulse.nutrition)
                Text(Tr.t("Quick meals"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if !templates.isEmpty {
                    Button {
                        showCreateSheet = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.pulse(.caption))
                            Text(Tr.t("Save meal"))
                                .font(.pulse(.caption))
                        }
                        .foregroundColor(Pulse.nutrition)
                    }
                }
            }

            if templates.isEmpty {
                VStack(spacing: 8) {
                    Text("No saved meals yet")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    Text("Save a meal you eat often to log it again with one tap.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                    Button {
                        showCreateSheet = true
                    } label: {
                        Label("Save your first meal", systemImage: "plus")
                            .font(.pulse(.caption))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(Pulse.nutrition)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else {
                // Show top 4 most-used templates as quick-tap chips
                let sorted = templates.sorted { ($0.useCount, $0.lastUsed ?? .distantPast) > ($1.useCount, $1.lastUsed ?? .distantPast) }
                let topTemplates = Array(sorted.prefix(4))

                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6)
                ], spacing: 6) {
                    ForEach(topTemplates) { template in
                        Button {
                            logTemplate(template)
                        } label: {
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(template.name)
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textPrimary)
                                        .lineLimit(1)
                                    HStack(spacing: 4) {
                                        Text(Tr.f("%lld g protein", Int(template.protein)))
                                            .font(.pulse(.caption))
                                            .foregroundColor(Pulse.hydrationText)
                                        if template.calories > 0 || template.protein > 0 {
                                            Text("·")
                                                .foregroundColor(Pulse.textTertiary)
                                        }
                                        if template.calories > 0 {
                                            Text(Tr.f("%lld kcal", Int(template.calories)))
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.textTertiary)
                                        } else if template.protein > 0 {
                                            // Old templates saved with an empty calorie field: show the macro estimate.
                                            Text("≈ " + Tr.f("%lld kcal", Int((4 * template.protein + 4 * template.carbsG + 9 * template.fatG).rounded())))
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.textTertiary)
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "plus.circle.fill")
                                    .font(.pulse(size: 16))
                                    .foregroundColor(Pulse.positive)
                            }
                            .padding(8)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                        .buttonStyle(PulsePress())
                    }
                }

                if templates.count > 4 {
                    Text(Tr.f("%lld more saved meals", templates.count - 4))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .payaCard(padding: 14)
        .onAppear { loadTemplates() }
        .sheet(isPresented: $showCreateSheet) {
            CreateSavedMealTemplateSheet(onSaved: {
                loadTemplates()
            })
        }
    }

    private func loadTemplates() {
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<SavedMealTemplate>(
            predicate: #Predicate<SavedMealTemplate> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.useCount, order: .reverse)]
        )
        templates = (try? modelContext.fetch(descriptor)) ?? []
    }

    private func logTemplate(_ template: SavedMealTemplate) {
        // Find or create today's nutrition log
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let pid = ActiveProfile.id

        let descriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> {
                $0.profileId == pid && $0.date >= today
            }
        )
        let existingLog = (try? modelContext.fetch(descriptor))?.first

        let log: NutritionLog
        if let existing = existingLog {
            log = existing
        } else {
            log = NutritionLog(date: today)
            log.profileId = pid
            modelContext.insert(log)
        }

        // Create the meal from template
        let meal = MealLog(
            name: template.mealSlot,
            food: template.food,
            protein: template.protein,
            calories: template.calories,
            fatG: template.fatG,
            carbsG: template.carbsG,
            fiberG: template.fiberG
        )
        meal.applyMicros(template.microsValue)   // backlog S2
        modelContext.insert(meal)
        DoseAnchors.mealLogged(context: modelContext)   // backlog T5 A: meal doses remind now
        meal.nutritionLog = log
        log.recalculateTotals()

        // Update template usage
        template.useCount += 1
        template.lastUsed = Date()

        try? modelContext.save()
        Haptics.success()
        onMealLogged()
    }
}

// MARK: - Create Meal Template Sheet (G4 A, Dec 23: big fields, type chips, macro tiles, price card, big Save)

struct CreateSavedMealTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name = ""
    @State private var food = ""
    @State private var protein = ""
    @State private var calories = ""
    @State private var fat = ""
    @State private var carbs = ""
    @State private var selectedSlot = "Snack"
    @State private var price = ""
    @FocusState private var focus: Field?

    var onSaved: () -> Void

    private enum Field: Hashable { case name, food, protein, calories, fat, carbs, price }

    private let slots = ["Breakfast", "Lunch", "Dinner", "Snack", "Pre-workout", "Post-workout"]

    private static func icon(_ slot: String) -> String {
        switch slot {
        case "Breakfast": return "sunrise.fill"
        case "Lunch": return "fork.knife"
        case "Dinner": return "moon.stars.fill"
        case "Pre-workout": return "bolt.fill"
        case "Post-workout": return "figure.strengthtraining.traditional"
        default: return "leaf.fill"
        }
    }

    /// Accepts "34,5" as well as "34.5".
    private static func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

    private var canSave: Bool { !name.isEmpty && Self.num(protein) > 0 }
    private var currency: String { Locale.current.currencySymbol ?? "₼" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    nameCard
                    sectionLabel(Tr.t("Meal slot"))
                    slotGrid
                    HStack(alignment: .firstTextBaseline) {
                        sectionLabel(Tr.t("Macros"))
                        Spacer()
                        Text(verbatim: DeepL10n.t("empty calories are calculated", az: "kalori boşdursa, hesablanır",
                                                  tr: "kalori boşsa hesaplanır", ru: "пустые калории посчитаем"))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    macroGrid
                    priceCard
                    Text(verbatim: DeepL10n.t("Save what you eat often — log it with one tap",
                                              az: "Tez-tez yediklərini saxla — bir toxunuşla qeyd et",
                                              tr: "Sık yediklerini kaydet — tek dokunuşla ekle",
                                              ru: "Сохрани частые блюда — добавляй в одно касание"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            // Save moved from the top bar to one big button at the bottom (Emin's pick G4 A); it stays above the keyboard.
            .safeAreaInset(edge: .bottom) { saveButton }
            .navigationTitle(Tr.t("Save meal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(Tr.t("Cancel")) { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(Tr.t("Done")) { focus = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Pieces

    private func sectionLabel(_ s: String) -> some View {
        Text(verbatim: s).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textSecondary)
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(Tr.t("Name (e.g. Post-workout shake)"), text: $name)
                .font(.pulse(size: 22, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                .focused($focus, equals: .name)
                .submitLabel(.next)
                .onSubmit { focus = .food }
                .frame(minHeight: 44)
            Divider().overlay(Pulse.ink.opacity(0.08))
            TextField(Tr.t("Description (e.g. 40g whey + banana)"), text: $food, axis: .vertical)
                .font(.pulse(size: 16))
                .foregroundColor(Pulse.textSecondary)
                .lineLimit(1...3)
                .focused($focus, equals: .food)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private var slotGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(slots, id: \.self) { slot in
                let on = slot == selectedSlot
                Button { selectedSlot = slot; Haptics.select() } label: {
                    VStack(spacing: 4) {
                        Image(systemName: Self.icon(slot)).font(.pulse(size: 17, weight: .semibold))
                        Text(verbatim: Tr.t(slot)).font(.pulse(size: 13, weight: on ? .semibold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .foregroundColor(on ? Pulse.energy : Pulse.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(on ? Pulse.energy.opacity(0.16) : Pulse.surfaceFallback))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(on ? Pulse.energy.opacity(0.6) : .clear, lineWidth: 1.5))
                }
                .buttonStyle(PulsePress())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var caloriePlaceholder: String {
        let p = Self.num(protein), f = Self.num(fat), c = Self.num(carbs)
        let est = (4 * p + 4 * c + 9 * f).rounded()
        return est > 0 ? "≈ \(Int(est))" : "0"
    }

    private var macroGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: HomeSpace.gridGap), GridItem(.flexible(), spacing: HomeSpace.gridGap)], spacing: HomeSpace.gridGap) {
            macroTile(Tr.t("Protein") + " *", unit: DeepL10n.t("g", az: "q", tr: "g", ru: "г"), text: $protein,
                      color: Pulse.positive, field: .protein, placeholder: "0")
            macroTile(Tr.t("Calories"), unit: Tr.t("kcal"), text: $calories,
                      color: Pulse.energy, field: .calories, placeholder: caloriePlaceholder)
            macroTile(Tr.t("Fat"), unit: DeepL10n.t("g", az: "q", tr: "g", ru: "г"), text: $fat,
                      color: Pulse.nutrition, field: .fat, placeholder: "0")
            macroTile(Tr.t("Carbs"), unit: DeepL10n.t("g", az: "q", tr: "g", ru: "г"), text: $carbs,
                      color: Pulse.hydration, field: .carbs, placeholder: "0")
        }
    }

    private func macroTile(_ title: String, unit: String, text: Binding<String>, color: Color,
                           field: Field, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(color)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField(placeholder, text: text)
                    .keyboardType(.decimalPad)
                    .font(.pulse(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                    .focused($focus, equals: field)
                Text(verbatim: unit).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(color.opacity(focus == field ? 0.8 : 0.28), lineWidth: focus == field ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focus = field }
    }

    private var priceCard: some View {
        let p = Self.num(price), pr = Self.num(protein)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Tr.t("Price per serving")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                TextField("0", text: $price)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.pulse(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                    .focused($focus, equals: .price)
                    .frame(maxWidth: 110)
                Text(verbatim: currency).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
            .frame(minHeight: 44)
            HStack(alignment: .center, spacing: 8) {
                Text(verbatim: DeepL10n.t("To find your cheapest protein · optional",
                                          az: "Ən ucuz zülalı tapmaq üçün · istəyə bağlı",
                                          tr: "En ucuz proteini bulmak için · isteğe bağlı",
                                          ru: "Чтобы найти самый дешёвый белок · по желанию"))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if p > 0, pr > 0 {
                    // Live: price of 10 g protein from this portion's price and protein.
                    Text(verbatim: String(format: "%.2f %@ / 10 %@ %@", p / pr * 10, currency,
                                          DeepL10n.t("g", az: "q", tr: "g", ru: "г"),
                                          DeepL10n.t("protein", az: "zülal", tr: "protein", ru: "белка")))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Pulse.positive.opacity(0.14)))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private var saveButton: some View {
        Button {
            save()
            dismiss()
        } label: {
            Text(Tr.t("Save")).font(.pulse(size: 17, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(canSave ? Pulse.energy : Pulse.ink.opacity(0.08)))
                .foregroundColor(canSave ? Pulse.onFill : Pulse.textTertiary)
        }
        .buttonStyle(PulsePress())
        .disabled(!canSave)
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
        .background(Pulse.canvasFallback.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }

    /// Empty calorie field: estimate from macros (4 per g protein/carbs, 9 per g fat) so a template never shows 0 kcal.
    private static func caloriesOrEstimate(_ kcalText: String, protein: String, fat: String, carbs: String) -> Double {
        if let k = Double(kcalText.replacingOccurrences(of: ",", with: ".")), k > 0 { return k }
        let p = Double(protein.replacingOccurrences(of: ",", with: ".")) ?? 0
        let f = Double(fat.replacingOccurrences(of: ",", with: ".")) ?? 0
        let c = Double(carbs.replacingOccurrences(of: ",", with: ".")) ?? 0
        return (4 * p + 4 * c + 9 * f).rounded()
    }

    private func save() {
        let template = SavedMealTemplate(
            name: name,
            food: food,
            protein: Self.num(protein),
            calories: Self.caloriesOrEstimate(calories, protein: protein, fat: fat, carbs: carbs),
            fatG: Self.num(fat),
            carbsG: Self.num(carbs),
            mealSlot: selectedSlot
        )
        template.price = Self.num(price)
        modelContext.insert(template)
        try? modelContext.save()
        onSaved()
    }
}
