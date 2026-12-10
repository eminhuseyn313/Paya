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

                        // ━━━ Primary food logging action ━━━
                        magicInputBar

                        // ━━━ Hero: Macro Rings ━━━
                        heroMacros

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

                        Spacer().frame(height: 40)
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
            Pulse.canvasFallback.ignoresSafeArea()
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
        let leftLine = caloriesLeft >= 0
            ? Tr.f("Left today: %lld g protein · %lld kcal", proteinLeft, caloriesLeft)
            : Tr.f("Protein left: %lld g · %lld kcal over target", proteinLeft, -caloriesLeft)

        return VStack(spacing: 10) {
        HStack(spacing: 24) {
            // Protein ring
            VStack(spacing: 8) {
                ZStack {
                    PulseRing(
                        progress: proteinTarget > 0 ? CGFloat(protein / proteinTarget) : 0,
                        size: 110,
                        lineWidth: 10,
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
                        Text("/ \(Int(proteinTarget))g")
                            .font(.pulse(size: 10, weight: .medium))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Text("Protein")
                    .font(.pulse(size: 12, weight: .semibold))
                    .foregroundColor(Pulse.nutrition)
            }

            // Calories ring
            VStack(spacing: 8) {
                ZStack {
                    PulseRing(
                        progress: calorieTarget > 0 ? CGFloat(calories / calorieTarget) : 0,
                        size: 110,
                        lineWidth: 10,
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
                        Text("/ \(Int(calorieTarget))")
                            .font(.pulse(size: 10, weight: .medium))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Text("Calories")
                    .font(.pulse(size: 12, weight: .semibold))
                    .foregroundColor(Pulse.energy)
            }
        }
        .frame(maxWidth: .infinity)
        Text(verbatim: leftLine)
            .font(.pulse(size: 15, weight: .semibold, design: .rounded))
            .foregroundColor(Pulse.textPrimary)
            .multilineTextAlignment(.center)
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
                        Text(FeatureFlags.externalAI ? "Describe your meal" : "Log food")
                            .font(.pulse(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Text(FeatureFlags.externalAI ? "Speak or type what you ate" : "Search the food library")
                            .font(.pulse(size: 11, weight: .medium))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 11, weight: .bold))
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
                Button {
                    showAIImport = true
                } label: {
                    Label("Recipe or restaurant dish (AI)", systemImage: "sparkles")
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.pulse(size: 17, weight: .bold))
                    Text("More")
                        .font(.pulse(size: 10, weight: .semibold))
                }
                .foregroundColor(Pulse.nutrition)
                .frame(width: 56, height: 56)
                .background(Pulse.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            }
            .accessibilityLabel("More ways to log food")
        }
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
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Scanning database")
                        .font(.pulse(size: 11, weight: .medium))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
            }
            .pulseSurfaceGlow(color: Pulse.nutrition, padding: 14)
        }

        if let error = vm.lookupError {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.pulse(size: 14))
                    .foregroundColor(Pulse.warning)
                Text(error)
                    .font(.pulse(size: 12, weight: .medium))
                    .foregroundColor(Pulse.warning)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.warning.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
        }

        // Quick saved meals
        QuickSavedMealTemplatesCard(onMealLogged: { vm.load(context: modelContext) })

        // Fastest path first: one tap to log again, one tap for water.
        if !vm.recentMeals.isEmpty {
            RecentMealsCard(vm: vm, modelContext: modelContext)
        }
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

        PulseCollapsible(title: "Calories & nutrients", icon: "chart.pie.fill", color: Pulse.energy) {
            CalorieDeficitCard()
            NutrientDashboardCard()
        }

        PulseCollapsible(title: "Supplements", icon: "pills.fill", color: Pulse.ai) {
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
