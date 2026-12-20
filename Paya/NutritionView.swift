import SwiftUI
import SwiftData

// Was a flat scroll of up to 10 stacked cards — the same "wall of cards"
// problem fixed on Progress. The two actual logging actions (progress
// rings + quick-add bar) stay pinned above the picker since logging food
// is this screen's primary job; everything else groups behind tabs.
private enum NutritionSection: String, CaseIterable, Identifiable {
    case today = "Today"
    case templates = "Templates"
    case insights = "Insights"
    var id: String { rawValue }
}

struct NutritionView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var vm = NutritionViewModel()
    @State private var showManualLogSheet = false
    @State private var showAzeQuickAdd = false
    @State private var showLabelScanner = false
    @State private var scannedLabel: ParsedNutritionLabel? = nil
    @State private var showLifestylePlan = false
    @State private var lifestyleProfile: PersonProfile? = nil
    @State private var showDescribeFood = false
    @State private var showPhotoEstimate = false
    @State private var showDrinkManagement = false
    @State private var section: NutritionSection = .today

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {

                    // Progress rings
                    NutritionProgressCard(vm: vm, appState: appState)

                    // Voice log — primary input, always visible
                    DescribeFoodCard(onOpen: { showDescribeFood = true })

                    // Quick action chips — compact horizontal scroll
                    QuickActionBar(
                        onScan: { vm.showBarcodeScanner = true },
                        onSearch: { vm.showSearchSheet = true },
                        onManual: { showManualLogSheet = true },
                        onAze: { showAzeQuickAdd = true },
                        onLabel: { showLabelScanner = true },
                        onPhoto: { showPhotoEstimate = true }
                    )

                    // Loading indicator when looking up barcode
                    if vm.isLookingUpBarcode {
                        HStack {
                            ProgressView()
                            Text("Looking up product…")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Pulse.surfaceFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if let error = vm.lookupError {
                        Text(error)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Pulse.warning.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    Picker("Section", selection: $section) {
                        ForEach(NutritionSection.allCases) { s in
                            Text(Tr.t(s.rawValue)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.top, 4)

                    switch section {
                    case .today:
                        QuickSavedMealTemplatesCard(onMealLogged: {
                            vm.load(context: modelContext)
                        })
                        CalorieDeficitCard()
                        DrinkQuickCard(modelContext: modelContext, onOpenFull: { showDrinkManagement = true })
                        NutritionSupplementsCard()
                        if !vm.meals.isEmpty {
                            LoggedMealsCard(vm: vm, modelContext: modelContext)
                        }
                        NutrientDashboardCard()
                        if !vm.recentMeals.isEmpty {
                            RecentMealsCard(vm: vm, modelContext: modelContext)
                        }

                    case .templates:
                        if !vm.customTemplates.isEmpty {
                            CustomTemplatesCard(vm: vm, modelContext: modelContext)
                        }
                        MealTemplatesCard(vm: vm, modelContext: modelContext)

                    case .insights:
                        NutritionStreakCard()
                        NutritionTrendCard()
                        if let profile = lifestyleProfile {
                            LifestylePlanCard(profile: profile, onOpen: { showLifestylePlan = true })
                                .requiresPro()
                        }
                        MealSuggestionCard(vm: vm, dietPreference: lifestyleProfile?.dietPreference ?? .omnivore, modelContext: modelContext)
                        AISuggestionCard(vm: vm, apiKey: appState.anthropicAPIKey, profile: appState.profile)
                            .requiresPro()
                    }

                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(width: geo.size.width)
            }
            .contentMargins(.bottom, Pulse.tabBarClearance, for: .scrollContent)   // last card always clear of the tab bar
            }
            .navigationTitle("Nutrition")
            .navigationBarTitleDisplayMode(.large)
        }
        .onAppear {
            vm.appStateRef = appState
            vm.load(context: modelContext, profile: appState.profile)
            vm.checkAdaptiveCalories(appState: appState, context: modelContext)
            Task { await vm.loadTDEE(context: modelContext, profile: appState.profile) }
            Task { await vm.checkRecoveryNudge() }
            lifestyleProfile = ProfileStore.current(context: modelContext)
            applyPendingNutritionAction()
        }
        .onChange(of: appState.pendingNutritionAction) { _, action in
            if action != nil { applyPendingNutritionAction() }
        }
        .sheet(isPresented: $showLifestylePlan) {
            if let profile = lifestyleProfile {
                LifestylePlanView(profile: profile)
            }
        }
        .sheet(isPresented: $showDescribeFood) {
            DescribeFoodView(vm: vm)
        }
        .sheet(isPresented: $showDrinkManagement) {
            DrinkManagementView()
        }
        .fullScreenCover(isPresented: $showPhotoEstimate) {
            FoodPhotoEstimateView(vm: vm)
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            vm.load(context: modelContext, profile: appState.profile)
            Task { await vm.loadTDEE(context: modelContext, profile: appState.profile) }
        }
        .onChange(of: vm.mealVersion) { _, _ in
            appState.dataRefreshTrigger = UUID()
        }
        .sheet(isPresented: $vm.showBarcodeScanner) {
            BarcodeScannerView(
                onCodeScanned: { code in
                    Task {
                        await vm.handleScannedCode(code, context: modelContext)
                    }
                },
                onCancel: {
                    vm.showBarcodeScanner = false
                }
            )
        }
        .sheet(isPresented: $vm.showScannedProductSheet) {
                    if let product = vm.scannedProduct {
                        ProductDetailSheet(product: product) { name, protein, calories in
                            vm.addMeal(
                                name: name,
                                food: name,
                                protein: protein,
                                calories: calories,
                                context: modelContext
                            )
                        }
                    }
                }
        .sheet(isPresented: $vm.showSearchSheet) {
            FoodSearchSheet(vm: vm)
        }
        .sheet(isPresented: $vm.showServingSizeSheet) {
            if let product = vm.selectedProduct {
                ServingSizeSheet(vm: vm, product: product)
            }
        }
        .sheet(isPresented: $showManualLogSheet) {
            ManualLogSheet(vm: vm)
        }
        .sheet(isPresented: $showAzeQuickAdd) {
                    AzeQuickAddView { name, protein, calories in
                        vm.addMeal(
                            name: name,
                            food: name,
                            protein: protein,
                            calories: calories,
                            context: modelContext
                        )
                    }
                }
        .fullScreenCover(isPresented: $showLabelScanner) {
            NutritionLabelScannerView { parsed in
                scannedLabel = parsed
            }
        }
        .sheet(item: $scannedLabel) { label in
            LabelScanConfirmSheet(label: label) { name, protein, calories in
                vm.addMeal(
                    name: name,
                    food: name,
                    protein: protein,
                    calories: calories,
                    context: modelContext
                )
            }
        }
            }

    // MARK: - Deep-Link Action

    private func applyPendingNutritionAction() {
        guard let action = appState.pendingNutritionAction else { return }
        appState.pendingNutritionAction = nil
        // Small delay so the tab switch animation completes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            switch action {
            case .search:   vm.showSearchSheet = true
            case .scan:     vm.showBarcodeScanner = true
            case .manual:   showManualLogSheet = true
            case .describe: showDescribeFood = true
            case .label:    showLabelScanner = true
            case .photo:    showPhotoEstimate = true
            }
        }
    }
        }

// MARK: - Progress Card

struct NutritionProgressCard: View {
    var vm: NutritionViewModel
    var appState: AppState

    var proteinProgress: Double {
        guard let log = vm.todaysLog, log.proteinTarget > 0 else { return 0 }
        return min(1.0, log.totalProtein / log.proteinTarget)
    }

    var calorieProgress: Double {
        guard let log = vm.todaysLog, log.calorieTarget > 0 else { return 0 }
        return min(1.0, log.totalCalories / log.calorieTarget)
    }

    var baselineTDEE: Double {
        TDEEEngine.bmr(bodyWeightKg: appState.profile.currentWeightKg, age: appState.profile.age, heightCm: appState.profile.heightCm, sexRaw: appState.profile.sexRaw) * 1.55
    }

    var tdeeDelta: Double? {
        guard let tdee = vm.tdeeToday else { return nil }
        return tdee.total - baselineTDEE
    }

    private func macroStat(label: String, value: String, hex: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.pulse(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(Color(hex: hex))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(appState.calorieTargetLabel())
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)

            if let tdee = vm.tdeeToday {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                    Text("Calories out ~\(Int(tdee.total)) kcal (BMR \(Int(tdee.bmr)) + \(Int(tdee.activityKcal)) activity)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    if let delta = tdeeDelta, abs(delta) >= 50 {
                        Text(delta > 0 ? "+\(Int(delta))" : "\(Int(delta))")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(delta > 0 ? Pulse.positive : Pulse.warning)
                    }
                }
            }

            if let kcal = vm.adaptiveAdjustmentKcal, let reason = vm.adaptiveAdjustmentReason {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.hydration)
                    Text("Target adjusted \(kcal > 0 ? "+" : "")\(Int(kcal)) kcal — \(reason)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.leading)
                }
                .padding(8)
                .background(Pulse.hydration.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if let nudge = vm.recoveryNudge {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.ai)
                    Text(nudge)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.leading)
                }
                .padding(8)
                .background(Pulse.ai.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 20) {

                // Protein ring
                MacroRing(
                    progress: proteinProgress,
                    color: Pulse.hydration,
                    label: Tr.t("Protein"),
                    value: "\(Int(vm.todaysLog?.totalProtein ?? 0))g",
                    target: "\(Int(vm.todaysLog?.proteinTarget ?? 170))g"
                )

                // Calorie ring
                MacroRing(
                    progress: calorieProgress,
                    color: Pulse.positive,
                    label: Tr.t("Calories"),
                    value: "\(Int(vm.todaysLog?.totalCalories ?? 0))",
                    target: "\(Int(vm.todaysLog?.calorieTarget ?? 2200))"
                )
            }

            if let log = vm.todaysLog, (log.totalFat > 0 || log.totalCarbs > 0) {
                HStack(spacing: 0) {
                    macroStat(label: Tr.t("Carbs"), value: "\(Int(log.totalCarbs))g", hex: "F97316")
                    macroStat(label: Tr.t("Fat"), value: "\(Int(log.totalFat))g", hex: "8B5CF6")
                    macroStat(label: Tr.t("Fiber"), value: "\(Int(log.totalFiber))g", hex: "22C55E")
                    macroStat(label: Tr.t("Sugar"), value: "\(Int(log.totalSugar))g", hex: "F59E0B")
                }
            }
        }
        .payaCard(padding: 16)
    }
}

struct MacroRing: View {
    var progress: Double
    var color: Color
    var label: String
    var value: String
    var target: String

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.15), lineWidth: 10)
                    .frame(width: 100, height: 100)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.6), value: progress)
                VStack(spacing: 2) {
                    Text(value)
                        .font(.pulse(size: 20, weight: .bold))
                    Text("/ \(target)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value) of \(target)")
    }
}

// MARK: - Quick Action Bar

struct QuickActionBar: View {
    var onScan: () -> Void
    var onSearch: () -> Void
    var onManual: () -> Void
    var onAze: () -> Void
    var onLabel: () -> Void
    var onPhoto: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                QuickActionChip(icon: "camera.viewfinder", label: "Photo", color: Pulse.vitals, action: onPhoto)
                QuickActionChip(icon: "barcode.viewfinder", label: "Scan", color: Pulse.hydration, action: onScan)
                QuickActionChip(icon: "doc.text.viewfinder", label: "Label", color: Pulse.ai, action: onLabel)
                QuickActionChip(icon: "magnifyingglass", label: "Search", color: Pulse.positive, action: onSearch)
                QuickActionChip(icon: "plus.circle.fill", label: "Manual", color: Pulse.warning, action: onManual)
                QuickActionChip(emoji: "🇦🇿", label: Tr.t("Local"), color: Pulse.positive, action: onAze)
            }
            .padding(.horizontal, 2)
        }
    }
}

struct QuickActionChip: View {
    var icon: String? = nil
    var emoji: String? = nil
    var label: String
    var color: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let emoji {
                    Text(emoji).font(.pulse(size: 14))
                } else if let icon {
                    Image(systemName: icon)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(color)
                }
                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textPrimary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Pulse.surfaceFallback)
            .clipShape(Capsule())
        }
        .buttonStyle(PulsePress())
    }
}


// MARK: - Logged Meals

struct LoggedMealsCard: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext

    @State private var selectedMeal: MealLog?

    /// Supplements are tracked in their own row and never counted as meals.
    private func isSupplement(_ m: MealLog) -> Bool {
        let n = m.name.lowercased()
        return n == "supplement" || n == "əlavə" || n.hasPrefix("supplement")
    }
    private var foodMeals: [MealLog] { vm.meals.filter { !isSupplement($0) } }
    private var supplementMeals: [MealLog] { vm.meals.filter { isSupplement($0) } }

    /// Meals grouped by the clock hour they were eaten ("15:00 · 775 kcal · P 41 g"), in order.
    private var timeGroups: [(name: String, meals: [MealLog])] {
        let ordered = foodMeals.sorted { $0.loggedAt < $1.loggedAt }
        var result: [(name: String, meals: [MealLog])] = []
        for m in ordered {
            let h = Calendar.current.component(.hour, from: m.loggedAt)
            let key = String(format: "%02d:00", h)
            if let i = result.firstIndex(where: { $0.name == key }) { result[i].meals.append(m) } else { result.append((key, [m])) }
        }
        return result
    }

    private func groupSummary(_ g: (name: String, meals: [MealLog])) -> String {
        let kcal = Int(g.meals.reduce(0) { $0 + $1.calories })
        let p = Int(g.meals.reduce(0) { $0 + $1.protein })
        return "\(g.name) · \(kcal) \(Tr.t("kcal")) · \(Tr.t("P")) \(p) \(Tr.t("g"))"
    }

    @AppStorage("paya_meal_legend_seen") private var legendSeen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "checklist")
                    .foregroundColor(Pulse.positive)
                Text(Tr.t("Today's meals"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text("\(foodMeals.count)")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.positive)
            }

            // Legend for the compact "P · F · C" lines: shown until the user dismisses it once.
            if !legendSeen && !vm.meals.isEmpty {
                HStack(spacing: 8) {
                    Text(Tr.t("P = Protein · F = Fat · C = Carbs"))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Spacer(minLength: 0)
                    Button(Tr.t("Got it")) { legendSeen = true }
                        .font(.pulse(size: 13, weight: .semibold)).frame(minHeight: 44)
                }
            }

            VStack(spacing: 6) {
                ForEach(timeGroups, id: \.name) { group in
                    Text(verbatim: groupSummary(group)).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                    ForEach(group.meals) { meal in
                    Button { selectedMeal = meal } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(meal.food)
                                    .font(.pulse(size: 16, weight: .semibold))
                                    .foregroundColor(Pulse.textPrimary)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(verbatim: "\(Tr.t(meal.name)) · \(meal.loggedAt.clock24)")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                MealMacroLine(meal: meal)
                            }
                            Spacer()
                            Menu {
                                Button {
                                    vm.saveMealAsTemplate(meal, context: modelContext)
                                } label: {
                                    Label("Save as template", systemImage: "star")
                                }
                                Button(role: .destructive) {
                                    vm.deleteMeal(meal, context: modelContext)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .foregroundColor(Pulse.textTertiary)
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Meal options")
                        }
                        .padding(10)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(PulsePress())
                    }
                }
                if !supplementMeals.isEmpty {
                    Divider().overlay(Color.white.opacity(0.06)).padding(.top, 4)
                    HStack(spacing: 8) {
                        Image(systemName: "pills.fill").foregroundColor(Pulse.nutrition)
                        Text(verbatim: Tr.f("Supplements · %lld", supplementMeals.count))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer()
                    }
                    .frame(minHeight: 44)
                }
            }
        }
        .payaCard(padding: 14)
        .sheet(item: $selectedMeal) { meal in
            MealNutrientDetailView(meal: meal)
        }
    }
}

// MARK: - Meal Nutrient Detail

struct MealNutrientDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let meal: MealLog

    private var nutrients: [(label: String, value: Double, unit: String)] {
        var list: [(String, Double, String)] = [
            ("Protein", meal.protein, "g"),
            ("Calories", meal.calories, "kcal"),
        ]
        if meal.fatG > 0 { list.append(("Fat", meal.fatG, "g")) }
        if meal.carbsG > 0 { list.append(("Carbs", meal.carbsG, "g")) }
        if meal.fiberG > 0 { list.append(("Fiber", meal.fiberG, "g")) }
        if meal.sugarG > 0 { list.append(("Sugar", meal.sugarG, "g")) }
        if meal.ironMg > 0 { list.append(("Iron", meal.ironMg, "mg")) }
        if meal.calciumMg > 0 { list.append(("Calcium", meal.calciumMg, "mg")) }
        if meal.magnesiumMg > 0 { list.append(("Magnesium", meal.magnesiumMg, "mg")) }
        if meal.zincMg > 0 { list.append(("Zinc", meal.zincMg, "mg")) }
        if meal.vitaminDMcg > 0 { list.append(("Vitamin D", meal.vitaminDMcg, "mcg")) }
        if meal.potassiumMg > 0 { list.append(("Potassium", meal.potassiumMg, "mg")) }
        if meal.vitaminCMg > 0 { list.append(("Vitamin C", meal.vitaminCMg, "mg")) }
        if meal.sodiumMg > 0 { list.append(("Sodium", meal.sodiumMg, "mg")) }
        return list
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(meal.food)
                            .font(.title3.weight(.bold))
                        HStack(spacing: 8) {
                            Text(verbatim: Tr.t(meal.name))
                                .font(.pulse(.caption))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Pulse.positive.opacity(0.12))
                                .foregroundColor(Pulse.positive)
                                .clipShape(Capsule())
                            Text(meal.loggedAt.formatted(.dateTime.hour().minute()))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(nutrients, id: \.label) { item in
                            HStack {
                                Text(item.label)
                                    .font(.pulse(.bodySm))
                                    .foregroundColor(Pulse.textTertiary)
                                Spacer()
                                Text("\(formatted(item.value)) \(item.unit)")
                                    .font(.pulse(size: 15, weight: .semibold))
                            }
                            .padding(10)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }

                    if nutrients.count <= 2 {
                        VStack(spacing: 8) {
                            Image(systemName: "info.circle")
                                .font(.title3)
                                .foregroundColor(Pulse.textTertiary)
                            Text("Detailed nutrients are available when food is logged via \"Describe a Food\" or photo scan. Manual entries only have protein and calories.")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Meal Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func formatted(_ value: Double) -> String {
        value < 10 ? String(format: "%.1f", value) : String(format: "%.0f", value)
    }
}

/// "35 g protein · 190 kcal" — kcal is hidden when it is 0 (protein-only logs).
func nutritionMacroText(protein: Double, calories: Double) -> String {
    if calories > 0 { return Tr.f("%lld g protein · %lld kcal", Int(protein), Int(calories)) }
    return Tr.f("%lld g protein", Int(protein))
}

// MARK: - Meal Suggestions (instant, no AI)

struct MealSuggestionCard: View {
    var vm: NutritionViewModel
    var dietPreference: DietPreference
    var modelContext: ModelContext

    private var remainingProtein: Double {
        max(0, (vm.todaysLog?.proteinTarget ?? 170) - (vm.todaysLog?.totalProtein ?? 0))
    }
    private var remainingCalories: Double {
        max(0, (vm.todaysLog?.calorieTarget ?? 2200) - (vm.todaysLog?.totalCalories ?? 0))
    }
    private var suggestions: [FoodOption] {
        MealSuggestionEngine.suggest(
            remainingProteinG: remainingProtein,
            remainingCalories: remainingCalories,
            dietPreference: dietPreference
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "fork.knife.circle.fill")
                    .foregroundColor(Pulse.positive)
                Text(Tr.t("What to Eat Next"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text(Tr.f("%lld g protein left", Int(remainingProtein)))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            if remainingProtein <= 0 {
                Text(Tr.t("Protein target hit for today — nice work."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            } else if suggestions.isEmpty {
                Text(Tr.t("No matching options for your diet preference right now."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            } else {
                VStack(spacing: 6) {
                    ForEach(suggestions) { option in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(Tr.t(option.name))
                                    .font(.pulse(.caption))
                                Text(Tr.f("%@ · %lld g protein · %lld kcal", Tr.t(option.servingNote), Int(option.proteinG), Int(option.calories)))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                            Spacer()
                            Button {
                                vm.addMeal(name: "Snack", food: option.name, protein: option.proteinG, calories: option.calories, context: modelContext)
                                Haptics.success()
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundColor(Pulse.positive)
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(PulsePress())
                        }
                        .padding(8)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - AI Suggestion

struct AISuggestionCard: View {
    var vm: NutritionViewModel
    var apiKey: String
    var profile: UserProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: AIService.shared.providerIcon)
                    .foregroundColor(Pulse.ai)
                Text("AI Suggestion")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text(AIService.shared.providerName)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(Capsule())
            }

            if let suggestion = vm.aiSuggestion {
                Text(suggestion)
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Ask AI what to eat next based on your remaining protein and calorie goals.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            Button {
                Task {
                    await vm.fetchAISuggestion(apiKey: apiKey, profile: profile)
                }
            } label: {
                HStack {
                    if vm.isFetchingAI {
                        ProgressView().tint(Pulse.onFill)
                        Text("Thinking…")
                    } else {
                        Image(systemName: "sparkles")
                        Text(vm.aiSuggestion == nil ? Tr.t("Get suggestion") : Tr.t("Get new suggestion"))
                    }
                }
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Pulse.ai)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(vm.isFetchingAI)
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Food Search Sheet

struct FoodSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var vm: NutritionViewModel
    @State private var db = FoodDatabaseService.shared
    @State private var showAzeQuickAdd = false
    @State private var favorites: [FavFood] = FoodFavorites.all()
    @Environment(AppState.self) private var appState

    private var azeShortcuts: [AzeFood] {
        let favorites = appState.profile.favoriteAzeFoodIds
        if !favorites.isEmpty {
            return AzeFoodsData.all.filter { favorites.contains($0.id) }
        }
        return AzeFood.Category.allCases.compactMap { AzeFoodsData.byCategory($0).first }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Pulse.textTertiary)
                    TextField("Search food (e.g. Greek yogurt)", text: $vm.searchQuery)
                        .onSubmit {
                            Task {
                                await db.search(query: vm.searchQuery, usdaAPIKey: appState.usdaAPIKey)
                            }
                        }
                        // Search as you type: wait for a short pause so we don't fire a request per letter.
                        .task(id: vm.searchQuery) {
                            let q = vm.searchQuery.trimmingCharacters(in: .whitespaces)
                            guard q.count >= 3 else { return }
                            try? await Task.sleep(for: .milliseconds(450))
                            guard !Task.isCancelled else { return }
                            await db.search(query: q, usdaAPIKey: appState.usdaAPIKey)
                        }
                    if !vm.searchQuery.isEmpty {
                        Button {
                            vm.searchQuery = ""
                            db.clearResults()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(Pulse.textTertiary)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(10)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if db.isSearching {
                    ProgressView().padding()
                }

                if vm.searchQuery.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if !favorites.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Favorites ★")
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                    ForEach(favorites) { fav in
                                        Button {
                                            vm.selectedProduct = fav.product
                                            vm.servingSizeGrams = fav.servingSize ?? 100
                                            vm.showServingSizeSheet = true
                                            dismiss()
                                        } label: {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(fav.brand.isEmpty ? fav.name : "\(fav.brand) — \(fav.name)")
                                                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                                Text(Tr.f("%lld g protein · %lld kcal per 100 g", Int(fav.proteinPer100g), Int(fav.caloriesPer100g)))
                                                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .payaCard(padding: 10)
                                        }
                                    }
                                }
                            }
                            if !vm.recentMeals.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(Tr.t("Recent"))
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                    VStack(spacing: 8) {
                                        ForEach(vm.recentMeals.prefix(5)) { meal in
                                            Button {
                                                vm.logMealFromRecent(meal, context: modelContext)
                                                dismiss()
                                            } label: {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text(verbatim: Tr.t(meal.name))
                                                        .font(.pulse(size: 15, weight: .semibold))
                                                        .foregroundColor(Pulse.textPrimary)
                                                    Text(nutritionMacroText(protein: meal.protein, calories: meal.calories))
                                                        .font(.pulse(.caption))
                                                        .foregroundColor(Pulse.textTertiary)
                                                }
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .payaCard(padding: 10)
                                            }
                                        }
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("AZE Shortcuts")
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                    Spacer()
                                    Button("Browse all") { showAzeQuickAdd = true }
                                        .font(.pulse(.caption))
                                }
                                VStack(spacing: 8) {
                                    ForEach(azeShortcuts) { food in
                                        Button {
                                            let n = food.nutrition(grams: food.typicalPortionG)
                                            vm.addMeal(
                                                name: food.name,
                                                food: food.portionLabel,
                                                protein: n.protein,
                                                calories: n.calories,
                                                context: modelContext
                                            )
                                            dismiss()
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: food.category.icon)
                                                    .foregroundColor(Pulse.positive)
                                                    .frame(width: 20)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(food.name)
                                                        .font(.pulse(size: 15, weight: .semibold))
                                                        .foregroundColor(Pulse.textPrimary)
                                                    Text(Tr.f("%@ · %lld g protein", Tr.t(food.portionLabel), Int(food.nutrition(grams: food.typicalPortionG).protein)))
                                                        .font(.pulse(.caption))
                                                        .foregroundColor(Pulse.textTertiary)
                                                }
                                                Spacer()
                                                Image(systemName: "plus.circle.fill")
                                                    .foregroundColor(Pulse.positive)
                                            }
                                            .payaCard(padding: 10)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    }
                } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(db.searchResults) { product in
                            Button {
                                vm.selectedProduct = product
                                vm.servingSizeGrams = product.servingSize ?? 100
                                vm.showServingSizeSheet = true
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(product.displayName)
                                            .font(.pulse(size: 15, weight: .semibold))
                                            .foregroundColor(Pulse.textPrimary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        if product.source == "USDA" {
                                            Text("USDA")
                                                .font(.pulse(size: 13, weight: .bold))
                                                .foregroundColor(Pulse.positive)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Pulse.positive.opacity(0.12))
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text(Tr.f("%lld g protein · %lld kcal per 100 g", Int(product.proteinPer100g), Int(product.caloriesPer100g)))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                    // Sodium/sugar data existed in Open Food
                                    // Facts' response all along, just never
                                    // extracted — flags against the same
                                    // anti-inflammatory guidance
                                    // SymptomDietEngine already gives, at
                                    // the point of logging instead of after.
                                    if product.isHighSodium || product.isHighSugar {
                                        HStack(spacing: 6) {
                                            if product.isHighSodium {
                                                Text("High sodium")
                                                    .font(.pulse(size: 13, weight: .bold))
                                                    .foregroundColor(Pulse.warning)
                                            }
                                            if product.isHighSugar {
                                                Text("High sugar")
                                                    .font(.pulse(size: 13, weight: .bold))
                                                    .foregroundColor(Pulse.warning)
                                            }
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .payaCard(padding: 10)
                            }
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    FoodFavorites.toggle(product)
                                    favorites = FoodFavorites.all()
                                    Haptics.select()
                                } label: {
                                    Image(systemName: favorites.contains { $0.id == product.id } ? "star.fill" : "star")
                                        .foregroundColor(Pulse.warning)
                                        .frame(width: 44, height: 44)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }
                }
            }
            .navigationTitle("Search food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showAzeQuickAdd) {
                AzeQuickAddView { name, protein, calories in
                    vm.addMeal(name: name, food: name, protein: protein, calories: calories, context: modelContext)
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Serving Size Sheet

struct ServingSizeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var vm: NutritionViewModel
    var product: FoodDatabaseService.FoodProduct

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text(product.displayName)
                        .font(.pulse(.headline))
                        .multilineTextAlignment(.center)
                    Text("Serving size (grams)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    TextField("Grams", value: $vm.servingSizeGrams, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.title2.bold())
                        .padding()
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    let (protein, calories) = product.nutritionFor(grams: vm.servingSizeGrams)
                    HStack(spacing: 20) {
                        VStack {
                            Text("\(Int(protein))g")
                                .font(.title3.bold())
                                .foregroundColor(Pulse.hydrationText)
                            Text("Protein").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                        VStack {
                            Text("\(Int(calories))")
                                .font(.title3.bold())
                                .foregroundColor(Pulse.positive)
                            Text("kcal").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                    }

                    Button {
                        vm.logMealFromProduct(product, grams: vm.servingSizeGrams, context: modelContext)
                        dismiss()
                    } label: {
                        Text("Log meal")
                            .font(.pulse(size: 20, weight: .bold))
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Pulse.positive)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(16)
            }
            .navigationTitle("Portion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Manual Log Sheet

struct ManualLogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var vm: NutritionViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    LabeledField(label: Tr.t("Meal name"), text: $vm.mealName)
                    LabeledField(label: Tr.t("What you ate"), text: $vm.mealFood)
                    LabeledField(label: Tr.t("Protein (g)"), text: $vm.mealProtein, keyboard: .decimalPad)
                    LabeledField(label: Tr.t("Calories"), text: $vm.mealCalories, keyboard: .numberPad)

                    Button {
                        vm.addManualMeal(context: modelContext)
                        dismiss()
                    } label: {
                        Text("Log meal")
                            .font(.pulse(size: 20, weight: .bold))
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(vm.mealFood.isEmpty
                                ? Color.secondary.opacity(0.5)
                                : Pulse.positive)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(vm.mealFood.isEmpty)
                }
                .padding(16)
            }
            .navigationTitle("Add manually")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct LabeledField: View {
    var label: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            TextField(label, text: $text)
                .keyboardType(keyboard)
                .padding(10)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
// MARK: - Recent Meals

struct RecentMealsCard: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundColor(Pulse.textTertiary)
                Text(Tr.t("Log again"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(vm.recentMeals) { meal in
                        Button {
                            vm.logMealFromRecent(meal, context: modelContext)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(meal.food)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textPrimary)
                                    .lineLimit(2)
                                Text(nutritionMacroText(protein: meal.protein, calories: meal.calories))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                            .frame(width: 130, alignment: .leading)
                            .padding(10)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Custom Templates

struct CustomTemplatesCard: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext
    @State private var templatePendingDelete: CustomMealTemplate? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "star.fill")
                    .foregroundColor(Pulse.warning)
                Text(Tr.t("Your saved meals"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }

            VStack(spacing: 6) {
                ForEach(vm.customTemplates) { template in
                    HStack {
                        Button {
                            vm.logMealFromCustomTemplate(template, context: modelContext)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundColor(Pulse.warning)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(template.name)
                                        .font(.pulse(size: 15, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                    Text(nutritionMacroText(protein: template.protein, calories: template.calories))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(PulsePress())

                        Button {
                            templatePendingDelete = template
                        } label: {
                            Image(systemName: "trash")
                                .font(.pulse(.caption))
                                .foregroundColor(.red)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Delete \(template.name)")
                    }
                    .padding(8)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .payaCard(padding: 14)
        .confirmationDialog(
            Tr.t("Delete this saved meal?"),
            isPresented: Binding(
                get: { templatePendingDelete != nil },
                set: { if !$0 { templatePendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let template = templatePendingDelete {
                    vm.deleteCustomTemplate(template, context: modelContext)
                }
                templatePendingDelete = nil
            }
            Button("Cancel", role: .cancel) { templatePendingDelete = nil }
        }
    }
}

// MARK: - Preset Templates

struct MealTemplatesCard: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "square.grid.2x2")
                    .foregroundColor(Pulse.textTertiary)
                Text(Tr.t("Quick add"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(ProgramData.mealTemplates) { template in
                    Button {
                        vm.logMealFromTemplate(template, context: modelContext)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(Tr.t(template.name))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textPrimary)
                            Text(nutritionMacroText(protein: template.protein, calories: template.calories))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Drink Quick Card (Nutrition Tab)

struct DrinkQuickCard: View {
    var modelContext: ModelContext
    var onOpenFull: () -> Void

    @State private var waterMl: Int = 0
    @State private var selectedDrink: DrinkType = .water

    private var progress: Double {
        min(1.0, Double(waterMl) / Double(WaterStore.dailyTargetMl))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(Pulse.recovery.opacity(0.12), lineWidth: 5)
                        .frame(width: 40, height: 40)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Pulse.recovery, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 40, height: 40)
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "drop.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.recovery)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(Tr.t("Drinks"))
                        .font(.pulse(size: 15, weight: .semibold))
                    Text(String(format: "%.1fL / %.1fL", Double(waterMl) / 1000.0, Double(WaterStore.dailyTargetMl) / 1000.0))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
                Button { onOpenFull() } label: {
                    Text(Tr.t("Details"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.recovery)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .background(Pulse.recovery.opacity(0.1))
                        .clipShape(Capsule())
                }
                .buttonStyle(PulsePress())
            }

            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(DrinkType.allCases) { type in
                            Button { selectedDrink = type } label: {
                                Image(systemName: type.icon)
                                    .font(.pulse(.caption))
                                    .foregroundColor(selectedDrink == type ? Pulse.recovery : .secondary)
                                    .frame(width: 28, height: 28)
                                    .background(selectedDrink == type ? Pulse.recovery.opacity(0.12) : Pulse.surfaceElevatedFallback)
                                    .clipShape(Circle())
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PulsePress())
                        }
                    }
                }
                ForEach([250, 500], id: \.self) { amount in
                    Button { add(amount) } label: {
                        Text(Tr.f("+%lld ml", amount))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.recovery)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(minHeight: 44)
                            .background(Pulse.recovery.opacity(0.08))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(PulsePress())
                }
            }
        }
        .payaCard(padding: 12)
        .onAppear {
            waterMl = WaterStore.todayTotal(context: modelContext)
        }
    }

    private func add(_ ml: Int) {
        waterMl = WaterStore.addWater(ml, drinkType: selectedDrink, context: modelContext)
        WatchSessionManager.shared.pushWaterTotal(waterMl)
        Haptics.light()
    }
}


/// One calm line of numbers under a logged meal: calories first, then protein / carbs / fat.
/// Same layout for every row, so the eye can scan the list. No coloured pills.
struct MealMacroLine: View {
    let meal: MealLog
    var body: some View {
        // Compact "P 31 · F 21 · C 48" with a coloured dot each; calories sit on the right.
        // May use two lines: nothing is cut or scaled down.
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            HStack(spacing: 10) {
                macro(Tr.t("P"), Int(meal.protein), Pulse.nutrition)
                if meal.carbsG > 0 || meal.fatG > 0 {
                    macro(Tr.t("F"), Int(meal.fatG), Pulse.energy)
                    macro(Tr.t("C"), Int(meal.carbsG), Pulse.hydration)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            if meal.calories > 0 {
                Text(Tr.f("%lld kcal", Int(meal.calories)))
                    .font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(Tr.t("protein")) \(Int(meal.protein)) g, \(Tr.t("fat")) \(Int(meal.fatG)) g, \(Tr.t("carbs")) \(Int(meal.carbsG)) g, \(Int(meal.calories)) kcal"))
    }
    private func macro(_ letter: String, _ g: Int, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text(verbatim: "\(letter) \(g)").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                .lineLimit(1)
        }
    }
}
