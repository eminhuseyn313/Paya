import SwiftUI
import SwiftData

// MARK: - Pulse Nutrition View
//
// Design personality: FLUID · VISUAL · APPROACHABLE
//
// Food is emotional, daily, repetitive. This screen must make logging feel
// effortless and satisfying — not like data entry.
//
// Benchmark: MyFitnessPal (efficiency), Cal AI (visual logging),
// modern wellness apps (organic shapes, daily flow)
//
// Key transformation:
// 1. Hero macro rings become large, animated, atmospheric
// 2. Food input becomes a prominent "magic bar" — voice/photo/scan
// 3. Segmented sections replaced with organic flowing sections
// 4. Calorie balance becomes a visual wave, not a table
// 5. Meals logged today become a visual timeline, not a card list
// 6. Dark atmospheric canvas with nutrition-warm amber glow

private enum PulseNutritionSection: String, CaseIterable, Identifiable {
    case today = "Today"
    case templates = "Templates"
    case insights = "Insights"
    var id: String { rawValue }
}

struct PulseNutritionView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var vm = NutritionViewModel()
    @State private var showManualLogSheet = false
    @State private var showAIImport = false
    @State private var showAzeQuickAdd = false
    @State private var showLabelScanner = false
    @State private var scannedLabel: ParsedNutritionLabel? = nil
    @State private var showLifestylePlan = false
    @State private var showSymptomDiet = false
    @State private var lifestyleProfile: PersonProfile? = nil
    @State private var showDescribeFood = false
    @State private var showPhotoEstimate = false
    @State private var showDrinkManagement = false
    @State private var section: PulseNutritionSection = .today
    @State private var hasAppeared = false
    @State private var yesterdayMeals: [NutritionYesterdayMeal] = []
    @State private var repeatedYesterday = false

    private var proteinProgress: CGFloat {
        guard let log = vm.todaysLog else { return 0 }
        let target = log.proteinTarget > 0 ? log.proteinTarget : appState.profile.proteinTargetG
        return target > 0 ? CGFloat(log.totalProtein / target) : 0
    }

    private var calorieProgress: CGFloat {
        guard let log = vm.todaysLog else { return 0 }
        return log.calorieTarget > 0 ? CGFloat(log.totalCalories / log.calorieTarget) : 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                nutritionBackground

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {

                        // ━━━ Hero: protein ring + calories ━━━
                        heroMacros

                        // ━━━ The one primary action: log food ━━━
                        magicInputBar

                        // ━━━ First meal guidance, or Repeat yesterday + recents ━━━
                        quickLogSection

                        // ━━━ Energy balance + macro donut ━━━
                        MacroBalanceCard(log: vm.todaysLog)

                        // ━━━ Section Picker ━━━
                        pulseSectionPicker

                        // ━━━ Section Content ━━━
                        switch section {
                        case .today:
                            todaySection
                        case .templates:
                            templatesSection
                        case .insights:
                            insightsSection
                        }

                        Spacer().frame(height: 120) // clear the floating tab bar
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Nutrition")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
            }
        }
        .onAppear {
            vm.appStateRef = appState
            vm.load(context: modelContext, profile: appState.profile)
            vm.checkAdaptiveCalories(appState: appState, context: modelContext)
            Task { await vm.loadTDEE(context: modelContext, profile: appState.profile) }
            Task { await vm.checkRecoveryNudge() }
            lifestyleProfile = ProfileStore.current(context: modelContext)
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
            applyPendingNutritionAction()
            loadYesterday()
        }
        .onChange(of: appState.pendingNutritionAction) { _, action in
            if action != nil { applyPendingNutritionAction() }
        }
        .sheet(isPresented: $showLifestylePlan) {
            if let profile = lifestyleProfile { LifestylePlanView(profile: profile) }
        }
        .sheet(isPresented: $showSymptomDiet) {
            if let profile = lifestyleProfile { SymptomDietPlanView(profile: profile) }
        }
        .sheet(isPresented: $showDescribeFood) { DescribeFoodView(vm: vm) }
        .sheet(isPresented: $showDrinkManagement) { DrinkManagementView() }
        .fullScreenCover(isPresented: $showPhotoEstimate) { FoodPhotoEstimateView(vm: vm) }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            vm.load(context: modelContext, profile: appState.profile)
            Task { await vm.loadTDEE(context: modelContext, profile: appState.profile) }
            loadYesterday()
        }
        .onChange(of: vm.mealVersion) { _, _ in appState.dataRefreshTrigger = UUID() }
        .sheet(isPresented: $vm.showBarcodeScanner) {
            BarcodeScannerView(
                onCodeScanned: { code in Task { await vm.handleScannedCode(code, context: modelContext) } },
                onCancel: { vm.showBarcodeScanner = false }
            )
        }
        .sheet(isPresented: $vm.showScannedProductSheet) {
            if let product = vm.scannedProduct {
                ProductDetailSheet(product: product) { name, protein, calories in
                    vm.addMeal(name: name, food: name, protein: protein, calories: calories, context: modelContext)
                }
            }
        }
        .sheet(isPresented: $vm.showSearchSheet) { FoodSearchSheet(vm: vm) }
        .sheet(isPresented: $vm.showServingSizeSheet) {
            if let product = vm.selectedProduct { ServingSizeSheet(vm: vm, product: product) }
        }
        .sheet(isPresented: $showManualLogSheet) { ManualLogSheet(vm: vm) }
        .sheet(isPresented: $showAIImport) { AIFoodImportView(vm: vm) }
        .sheet(isPresented: $showAzeQuickAdd) {
            AzeQuickAddView { name, protein, calories in
                vm.addMeal(name: name, food: name, protein: protein, calories: calories, context: modelContext)
            }
        }
        .fullScreenCover(isPresented: $showLabelScanner) {
            NutritionLabelScannerView { parsed in
                scannedLabel = parsed
            }
        }
        .sheet(item: $scannedLabel) { label in
            LabelScanConfirmSheet(label: label) { name, protein, calories in
                vm.addMeal(name: name, food: name, protein: protein, calories: calories, context: modelContext)
            }
        }
    }

    // MARK: - Background

    private var nutritionBackground: some View {
        ZStack {
            PulseTabGlow(tint: Pulse.nutrition)
            Circle()
                .fill(Pulse.nutrition.opacity(0.04))
                .frame(width: 350, height: 350)
                .blur(radius: 80)
                .offset(x: 80, y: -150)
            Circle()
                .fill(Pulse.hydration.opacity(0.03))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
                .offset(x: -120, y: 250)
        }
    }

    // MARK: - Deep-link action (shortcuts, widgets, Siri)

    private func applyPendingNutritionAction() {
        guard let action = appState.pendingNutritionAction else { return }
        appState.pendingNutritionAction = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            switch action {
            case .search:   vm.showSearchSheet = true
            case .scan:     vm.showBarcodeScanner = true
            case .manual:   showManualLogSheet = true
            case .describe: if FeatureFlags.externalAI { showDescribeFood = true } else { vm.showSearchSheet = true }
            case .label:    showLabelScanner = true
            case .photo:    if FeatureFlags.externalAI { showPhotoEstimate = true } else { vm.showSearchSheet = true }
            }
        }
    }

    // MARK: - Hero Macros

    private var heroMacros: some View {
        let protein = vm.todaysLog?.totalProtein ?? 0
        let proteinTarget = vm.todaysLog?.proteinTarget ?? appState.profile.proteinTargetG
        let calories = vm.todaysLog?.totalCalories ?? 0
        // Fall back to the user's own configured target, never a literal 2200.
        let calorieTarget = vm.todaysLog?.calorieTarget
            ?? (appState.isTrainingDay ? appState.profile.trainingDayCalories : appState.profile.restDayCalories)

        let proteinLeft = max(0, Int(proteinTarget - protein))
        let caloriesLeft = Int(calorieTarget - calories)
        // Never lead with a negative number: protein first, calories only while there is room.
        let leftLine: String = {
            if proteinLeft == 0 { return caloriesLeft >= 0 ? Tr.f("Protein goal reached · %lld kcal left", caloriesLeft) : Tr.t("Protein goal reached") }
            return caloriesLeft >= 0
                ? Tr.f("%lld g to go · %lld kcal left", proteinLeft, caloriesLeft)
                : Tr.f("%lld g protein to go", proteinLeft)
        }()

        return VStack(spacing: 10) {
        HStack(alignment: .top, spacing: 24) {
            // Protein ring
            VStack(spacing: 8) {
                ZStack {
                    PulseRing(
                        progress: proteinTarget > 0 ? CGFloat(protein / proteinTarget) : 0,
                        size: 120,
                        lineWidth: 11,
                        color: Pulse.nutrition,
                        showGlow: true
                    )
                    VStack(spacing: 2) {
                        Text("\(Int(protein))")
                            .font(.pulse(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(Pulse.Motion.standard, value: Int(protein))
                        Text(verbatim: "/ \(Int(proteinTarget))g")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Text(Tr.t("Protein"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.nutrition)
            }

            // Calories ring
            VStack(spacing: 8) {
                ZStack {
                    PulseRing(
                        progress: calorieTarget > 0 ? CGFloat(calories / calorieTarget) : 0,
                        size: 120,
                        lineWidth: 11,
                        color: Pulse.energy,
                        showGlow: true
                    )
                    VStack(spacing: 2) {
                        Text("\(Int(calories))")
                            .font(.pulse(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(Pulse.Motion.standard, value: Int(calories))
                        Text(verbatim: "/ \(Int(calorieTarget))")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Text(Tr.t("Calories"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.energyText)
            }
        }
        .frame(maxWidth: .infinity)
        Text(verbatim: leftLine)
            .font(.pulse(size: 20, weight: .bold, design: .rounded))
            .foregroundColor(Pulse.textPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .opacity(hasAppeared ? 1 : 0)
        .scaleEffect(hasAppeared ? 1 : 0.92)

    }

    // MARK: - Magic Input Bar

    private var magicInputBar: some View {
        HStack(spacing: 10) {
            Button {
                if FeatureFlags.externalAI {
                    showDescribeFood = true
                } else {
                    vm.showSearchSheet = true
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: FeatureFlags.externalAI ? "mic.fill" : "magnifyingglass")
                        .font(.pulse(size: 17, weight: .semibold))
                        .foregroundColor(Pulse.ai)
                        .frame(width: 40, height: 40)
                        .background(Pulse.ai.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(FeatureFlags.externalAI ? Tr.t("Describe your meal") : Tr.t("Log food"))
                            .font(.pulse(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Text(FeatureFlags.externalAI ? Tr.t("Speak or type what you ate") : Tr.t("Search the food library"))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .pulseSurfaceGlow(color: Pulse.ai, padding: 12)
            }
            .buttonStyle(PulsePress())

            Menu {
                if FeatureFlags.externalAI {
                    Button {
                        showPhotoEstimate = true
                    } label: {
                        Label("Estimate from photo", systemImage: "camera")
                    }
                }
                Button {
                    vm.showBarcodeScanner = true
                } label: {
                    Label("Scan barcode", systemImage: "barcode.viewfinder")
                }
                Button {
                    showLabelScanner = true
                } label: {
                    Label("Scan nutrition label", systemImage: "doc.text.viewfinder")
                }
                Button {
                    vm.showSearchSheet = true
                } label: {
                    Label("Search foods", systemImage: "magnifyingglass")
                }
                Button {
                    showAzeQuickAdd = true
                } label: {
                    Label("Quick add local food", systemImage: "plus.circle")
                }
                Button {
                    showManualLogSheet = true
                } label: {
                    Label("Enter manually", systemImage: "square.and.pencil")
                }
                if FeatureFlags.externalAI {   // S-04
                    Button {
                        showAIImport = true
                    } label: {
                        Label("Recipe or restaurant dish (AI)", systemImage: "sparkles")
                    }
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.pulse(size: 17, weight: .bold))
                    Text(Tr.t("More"))
                        .font(.pulse(.caption))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundColor(Pulse.nutrition)
                .padding(.horizontal, 6)
                .frame(width: 72, height: 64)
                .background(Pulse.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            }
            .accessibilityLabel("More ways to log food")
        }
    }

    // MARK: - Quick log (first meal guidance / Repeat yesterday / recents)

    private func firstMealHint() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 11 { return Tr.t("Start with breakfast. Eggs, yoghurt or oats are an easy protein start.") }
        if hour < 16 { return Tr.t("Log lunch. Add a protein you like and Paya will count it.") }
        return Tr.t("Log what you ate today. Even one meal helps Paya guide you.")
    }

    private func startLogging() {
        if FeatureFlags.externalAI {
            showDescribeFood = true
        } else {
            vm.showSearchSheet = true
        }
    }

    @ViewBuilder
    private var quickLogSection: some View {
        if vm.meals.isEmpty {
            VStack(spacing: 12) {
                PulseEmptyState(
                    icon: "fork.knife",
                    title: Tr.t("Add your first meal"),
                    message: firstMealHint(),
                    ctaLabel: Tr.t("Log food"),
                    ctaIcon: "plus.circle.fill",
                    accentColor: Pulse.nutrition,
                    action: { startLogging() }
                )
                if !yesterdayMeals.isEmpty && !repeatedYesterday {
                    repeatYesterdayButton
                }
                if !vm.recentMeals.isEmpty {
                    recentChips
                }
            }
            .pulseCard(tint: Pulse.nutrition, radius: 24, padding: 16)
        } else if !vm.recentMeals.isEmpty || (!yesterdayMeals.isEmpty && !repeatedYesterday) {
            VStack(alignment: .leading, spacing: 12) {
                if !yesterdayMeals.isEmpty && !repeatedYesterday {
                    repeatYesterdayButton
                }
                if !vm.recentMeals.isEmpty {
                    recentChips
                }
            }
            .pulseCard(tint: Pulse.nutrition, radius: 24, padding: 16)
        }
    }

    private var repeatYesterdayButton: some View {
        Button {
            repeatYesterday()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.pulse(size: 15, weight: .bold))
                Text(verbatim: Tr.f("Repeat yesterday (%lld meals)", yesterdayMeals.count))
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                Spacer(minLength: 0)
            }
            .foregroundColor(Pulse.nutrition)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(Pulse.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    private var recentChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            PulseCapsLabel(title: Tr.t("Log again"), icon: "clock.arrow.circlepath", tint: Pulse.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(vm.recentMeals) { meal in
                        Button {
                            vm.logMealFromRecent(meal, context: modelContext)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: meal.food)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textPrimary)
                                    .lineLimit(1)
                                Text(verbatim: nutritionMacroText(protein: meal.protein, calories: meal.calories))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 170, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 52)
                            .background(Pulse.nutrition.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PulsePress())
                    }
                }
            }
        }
    }

    /// Copies yesterday's meals into a plain value list so we never hold SwiftData
    /// objects while logging (logging reloads and replaces them).
    private func loadYesterday() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: today) else { return }
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let logs = (try? modelContext.fetch(descriptor)) ?? []
        guard let log = logs.first(where: { cal.isDate($0.date, inSameDayAs: yesterday) }) else {
            yesterdayMeals = []
            return
        }
        let sorted = log.meals.sorted { $0.loggedAt < $1.loggedAt }
        var result: [NutritionYesterdayMeal] = []
        for meal in sorted {
            result.append(NutritionYesterdayMeal(id: meal.id, meal: meal))
        }
        yesterdayMeals = result
    }

    private func repeatYesterday() {
        loadYesterday()
        let items = yesterdayMeals
        guard !items.isEmpty else { return }
        for item in items {
            vm.addMeal(name: item.name, food: item.food, protein: item.protein,
                       calories: item.calories, context: modelContext,
                       copyingMacrosFrom: item.meal)
        }
        repeatedYesterday = true
        Haptics.success()
    }

    // MARK: - Section Picker

    private var pulseSectionPicker: some View {
        HStack(spacing: 0) {
            ForEach(PulseNutritionSection.allCases) { s in
                Button {
                    withAnimation(Pulse.Motion.standard) { section = s }
                    Haptics.select()
                } label: {
                    Text(Tr.t(s.rawValue))
                        .font(.pulse(size: 13, weight: section == s ? .bold : .medium))
                        .foregroundColor(section == s ? Pulse.nutrition : Pulse.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.vertical, 10)
                        .background(section == s ? Pulse.nutrition.opacity(0.1) : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(PulsePress())
                .accessibilityAddTraits(section == s ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Pulse.surfaceFallback)
        .clipShape(Capsule())
    }

    // MARK: - Today Section

    @ViewBuilder
    private var todaySection: some View {
        // Loading indicator
        if vm.isLookingUpBarcode {
            HStack(spacing: 12) {
                ProgressView()
                    .tint(Pulse.nutrition)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Looking up product…")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Scanning database")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
            }
            .pulseSurfaceGlow(color: Pulse.nutrition, padding: 14)
        }

        if let error = vm.lookupError {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.warning)
                Text(error)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.warning)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.warning.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
        }

        // Saved meals
        QuickSavedMealTemplatesCard(onMealLogged: { vm.load(context: modelContext) })

        // Grouped so this builder stays within ViewBuilder's 10-child limit.
        Group {
            DrinkQuickCard(modelContext: modelContext, onOpenFull: { showDrinkManagement = true })

            CloseTheGapCard(vm: vm, modelContext: modelContext)

            NutritionWeekCard(vm: vm, modelContext: modelContext)

            // Training and food together: fuel suggestion after today's session.
            TodayPostWorkoutFuel()
        }

        // Logged meals
        if !vm.meals.isEmpty {
            LoggedMealsCard(vm: vm, modelContext: modelContext)
        }

        PulseCollapsible(title: "Calories and nutrients", icon: "chart.pie.fill", color: Pulse.nutrition) {
            CalorieDeficitCard()
            NutrientDashboardCard()
        }

        PulseCollapsible(title: "Supplements", icon: "pills.fill", color: Pulse.nutrition) {
            NutritionSupplementsCard()
        }

    }

    // MARK: - Templates Section

    @ViewBuilder
    private var templatesSection: some View {
        if !vm.customTemplates.isEmpty {
            CustomTemplatesCard(vm: vm, modelContext: modelContext)
        }
        MealTemplatesCard(vm: vm, modelContext: modelContext)
        NutritionSupplementsCard()
    }

    // MARK: - Insights Section

    @ViewBuilder
    private var insightsSection: some View {
        NutritionStreakCard()
        NutritionTrendCard()
        EnergyFoodCard(modelContext: modelContext)
        BestValueProteinCard(modelContext: modelContext)
        WeightTrendCard(modelContext: modelContext)
        MicronutrientWeekCard(modelContext: modelContext)
        if let profile = lifestyleProfile {
            LifestylePlanCard(profile: profile, onOpen: { showLifestylePlan = true })
                .requiresPro()
            SymptomDietCard(profile: profile, onOpen: { showSymptomDiet = true })
        }
        MealSuggestionCard(vm: vm, dietPreference: lifestyleProfile?.dietPreference ?? .omnivore, modelContext: modelContext)
        if FeatureFlags.externalAI {
            AISuggestionCard(vm: vm, apiKey: appState.anthropicAPIKey, profile: appState.profile)
                .requiresPro()
        }
    }
}

/// Plain holder for a meal logged yesterday (used by "Repeat yesterday").
struct NutritionYesterdayMeal: Identifiable {
    let id: UUID
    let meal: MealLog
    let name: String
    let food: String
    let protein: Double
    let calories: Double

    init(id: UUID, meal: MealLog) {
        self.id = id
        self.meal = meal
        self.name = meal.name
        self.food = meal.food
        self.protein = meal.protein
        self.calories = meal.calories
    }
}
