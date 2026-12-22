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
        modelContext.insert(meal)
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

// MARK: - Create Meal Template Sheet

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

    var onSaved: () -> Void

    private let slots = ["Breakfast", "Lunch", "Dinner", "Snack", "Pre-workout", "Post-workout"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Meal info") {
                    TextField("Name (e.g. Post-workout shake)", text: $name)
                    TextField("Description (e.g. 40g whey + banana)", text: $food)
                    Picker("Meal slot", selection: $selectedSlot) {
                        ForEach(slots, id: \.self) { Text(Tr.t($0)).tag($0) }
                    }
                }

                Section("Macros") {
                    HStack {
                        Text("Protein (g)")
                        Spacer()
                        TextField("0", text: $protein)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    HStack {
                        Text("Calories")
                        Spacer()
                        TextField("0", text: $calories)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    HStack {
                        Text("Fat (g)")
                        Spacer()
                        TextField("0", text: $fat)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    HStack {
                        Text("Carbs (g)")
                        Spacer()
                        TextField("0", text: $carbs)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }

                Section("Price (optional)") {
                    HStack {
                        Text("Price per serving")
                        Spacer()
                        TextField("0", text: $price)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    Text("Used to show protein per price, so you can find your cheapest ways to hit protein.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }

                Section {
                    Text("Save meals you eat often. Log them with one tap — no retyping. Most people eat the same 10-15 meals regularly.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .navigationTitle(Tr.t("Save meal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        save()
                        dismiss()
                    }
                    .disabled(name.isEmpty || (Double(protein) ?? 0) <= 0)
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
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
            protein: Double(protein) ?? 0,
            calories: Self.caloriesOrEstimate(calories, protein: protein, fat: fat, carbs: carbs),
            fatG: Double(fat) ?? 0,
            carbsG: Double(carbs) ?? 0,
            mealSlot: selectedSlot
        )
        template.price = Double(price.replacingOccurrences(of: ",", with: ".")) ?? 0
        modelContext.insert(template)
        try? modelContext.save()
        onSaved()
    }
}
