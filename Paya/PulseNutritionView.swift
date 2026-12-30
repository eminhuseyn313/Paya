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
    @State private var showQuickAdd = false
    @State private var showAddSheet = false   // Dec 30 · 5A: the + button's "Əlavə et" sheet
    @State private var showPlate = false      // backlog V1 A: log by dropping foods on a plate
    @State private var showGrocery = false    // backlog W6 A: shopping list from your most-logged foods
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
    @State private var lastExtraLoad = Date.distantPast
    @State private var yesterdayMeals: [NutritionYesterdayMeal] = []
    @State private var repeatedYesterday = false
    // E2 sheets
    @State private var showMacroSheet = false
    @State private var showKcalSheet = false
    @State private var showNutrientSheet = false
    @State private var showWeekSheet = false
    @State private var showSupplementsSheet = false
    @State private var showShareCards = false
    @State private var nutrientLow: Int? = nil
    @State private var weekProtein: Int? = nil
    @State private var supplementsLine = ""

    private var proteinProgress: CGFloat {
        guard let log = vm.todaysLog else { return 0 }
        let target = log.proteinTarget > 0 ? log.proteinTarget : appState.profile.proteinTargetG
        return target > 0 ? CGFloat(log.totalProtein / target) : 0
    }

    private var calorieProgress: CGFloat {
        guard let log = vm.todaysLog else { return 0 }
        return log.calorieTarget > 0 ? CGFloat(log.totalCalories / log.calorieTarget) : 0
    }

    // Dec 25: split in parts so the compiler type-checks smaller expressions (0.61 s as one).
    var body: some View {
        nutritionSheets(nutritionStack)
        .onAppear {
            vm.appStateRef = appState
            vm.load(context: modelContext, profile: appState.profile)
            vm.checkAdaptiveCalories(appState: appState, context: modelContext)
            Task { await vm.loadTDEE(context: modelContext, profile: appState.profile) }
            Task { await vm.checkRecoveryNudge() }
            lifestyleProfile = ProfileStore.current(context: modelContext)
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
            applyPendingNutritionAction()
            if Date().timeIntervalSince(lastExtraLoad) > 20 {
                lastExtraLoad = .now
                loadYesterday()
                loadE2Stats()
            }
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
            guard appState.activeTab == 2 else { return }   // hidden: reloads when it appears
            vm.load(context: modelContext, profile: appState.profile)
            Task { await vm.loadTDEE(context: modelContext, profile: appState.profile) }
            loadYesterday()
            loadE2Stats()
        }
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
        .sheet(isPresented: $showQuickAdd) { QuickAddView(vm: vm) }
        .sheet(isPresented: $showPlate, onDismiss: { vm.load(context: modelContext) }) { PlateLogView(vm: vm) }
        .sheet(isPresented: $showGrocery) { GroceryListView() }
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

    private var nutritionStack: some View {
        NavigationStack {
            ZStack {
                nutritionBackground

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                        Group {

                        // ━━━ E2 header: Qidalanma · date · ••• ━━━
                        e2Header

                        // Dec 30 (Emin 5A ①): the big "Şəkil çək", its ••• and the 5 method tiles moved into the orange
                        // + button (bottom right). Its "Əlavə et" sheet has all 8: the 6 ways, Boşqab and Daha çox.

                        // ━━━ Section Picker: Bu gün · Şablonlar · Təhlillər ━━━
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

                        }
                        .homeSlot()
                        Spacer().frame(height: Pulse.tabBarClearance - 24) // clear the floating tab bar
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 28) }
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .bottomTrailing) { addFAB }
                // Sticky strip: protein left + kcal left, always in view (tap → Zülal sheet with both rings).
                // Dec 30 (4B ①): the strip has a solid background and a soft shadow, and content starts 16 below it
                // (8 here + 8 top padding), so nothing shows through or rides under it.
                .safeAreaInset(edge: .top, spacing: 0) {
                    stickyStrip
                        .padding(.horizontal, 16).padding(.bottom, 8)
                        .background(Pulse.canvasFallback.ignoresSafeArea(edges: .top).shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func nutritionSheets<Content: View>(_ content: Content) -> some View {
        content
        .sheet(isPresented: $showMacroSheet) {
            NutritionCardSheet(title: Tr.t("Protein")) {
                heroMacros
                MacroBalanceCard(log: vm.todaysLog)
                TargetPlateCard()   // backlog wave 6 · 4B: how the target is made, goal switch
            }
            .presentationDetents([.medium, .large])
        }
        // Rows 14–15 sheets, rebuilt to the approved mock (NutritionE2Sheets.swift).
        .sheet(isPresented: $showKcalSheet, onDismiss: loadE2Stats) {
            NutritionCardSheet(title: Tr.t("Calorie balance")) { KcalBalanceSheet() }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showNutrientSheet, onDismiss: loadE2Stats) {
            NutritionCardSheet(title: Tr.t("Nutrient balance")) { NutrientBalanceSheet(log: vm.todaysLog) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showWeekSheet, onDismiss: loadE2Stats) {
            NutritionCardSheet(title: FoodSheetsL10n.t("This week protein")) { WeekProteinSheet(vm: vm, modelContext: modelContext) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSupplementsSheet, onDismiss: loadE2Stats) {
            NutritionCardSheet(title: Tr.t("Supplements")) { SupplementsSheet() }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showShareCards) {
            NutritionCardSheet(title: Tr.t("Share cards")) { ShareCardGallery() }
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
            case .search:   showQuickAdd = true
            case .scan:     vm.showBarcodeScanner = true
            case .manual:   showManualLogSheet = true
            case .describe: showQuickAdd = true
            case .label:    showLabelScanner = true
            case .photo:    if FeatureFlags.externalAI { showPhotoEstimate = true } else { showQuickAdd = true }
            }
        }
    }

    // MARK: - Hero Macros

    private var heroMacros: some View {
        let protein = vm.todaysLog?.totalProtein ?? 0
        let proteinTarget = vm.todaysLog?.proteinTarget ?? appState.profile.proteinTargetG
        let calories = vm.todaysLog?.totalCalories ?? 0
        // Fall back to the user's own configured target, never a literal 2200.
        // One calorie target everywhere: the diet plan (profile training / rest day number).
        let calorieTarget = appState.todayCalorieTarget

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
                showQuickAdd = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.pulse(size: 17, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .frame(width: 40, height: 40)
                        .background(Pulse.nutrition, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Tr.t("Add food"))
                            .font(.pulse(size: 17, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Text(Tr.t("Type, say it, or tap a picture"))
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
                .pulseSurfaceGlow(color: Pulse.nutrition, padding: 12)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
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
                    showQuickAdd = true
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
        showQuickAdd = true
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
                                Text(verbatim: FoodLabel.display(meal.food))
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
        let dayEnd = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let descriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= yesterday && $0.date < dayEnd },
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
        // Brought back on Emin's "Do all" (24 Dec): the "next food" suggestion, as before 22 Dec.
        NextFoodCard(vm: vm, onOpenSearch: { showQuickAdd = true }, onOpenPlate: { showPlate = true })
        // Gym Guide 4B (Emin: "Sevdiyin qidalardan yemək: B Bu gün nə yeyim?"): a meal from the foods you log most.
        WhatToEatCard(vm: vm)
        GroceryListRow { showGrocery = true }   // backlog W6 A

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

        MealDuplicateCard(vm: vm)

        // E2: the day as a clock line (meals at their time, now line, next food, empty windows ≈ q).
        NutritionClockLine(vm: vm, proteinLeft: proteinLeft, onAdd: { showQuickAdd = true })

        // İçkilər: glasses, +250 / +500 (same water as Əsas). Title → drinks sheet (Su, Çay, Qəhvə).
        NutritionGlassesCard(onOpenDrinks: { showDrinkManagement = true })

        // Yenidən qeyd et: Dünənki kimi + recent foods.
        logAgainSection

        // Grouped so this builder stays within ViewBuilder's 10-child limit.
        Group {
            // Sürətli: saved meals (+ logs, Yeməyi saxla saves).
            QuickSavedMealTemplatesCard(onMealLogged: { vm.load(context: modelContext) })

            CloseTheGapCard(vm: vm, modelContext: modelContext)

            // Training and food together: fuel suggestion after today's session.
            TodayPostWorkoutFuel(vm: vm)
        }

        // Three tiles: Kalori balansı · Qida balansı · Həftə zülal (each opens its existing card).
        // Dec 30 (4B ④): gap 12, a bar under each value, titles never hidden.
        HStack(spacing: HomeSpace.gridGap) {
            let eatenKcal = vm.todaysLog?.totalCalories ?? 0
            let kcalLeft = Int(appState.todayCalorieTarget - eatenKcal)
            NutritionStatTile(title: Tr.t("Calorie balance"), value: kcalLeft >= 0 ? FoodNum.int(kcalLeft) : Tr.t("Over"),
                              tint: kcalLeft >= 0 ? Color(hex: "60A5FA") : Pulse.warning,
                              progress: appState.todayCalorieTarget > 0 ? eatenKcal / appState.todayCalorieTarget : nil) { showKcalSheet = true }
            NutritionStatTile(title: Tr.t("Nutrient balance"),
                              value: nutrientLow.map { $0 == 0 ? Tr.t("Good") : Tr.f("%lld low", $0) } ?? "—",
                              tint: (nutrientLow ?? 0) == 0 ? Pulse.positive : Color(hex: "FBBF24"),
                              segments: nutrientLow.map { (max(0, 5 - min(5, $0)), 5) }) { showNutrientSheet = true }
            NutritionStatTile(title: Tr.t("Week protein"), value: weekProtein.map { "\($0) \(FoodNum.g)" } ?? "—",
                              tint: Pulse.textPrimary,
                              progress: weekProtein.map { proteinTargetNow > 0 ? Double($0) / proteinTargetNow : 0 },
                              barTint: Pulse.positive) { showWeekSheet = true }
        }

        // Rows: Əlavə qidalar N / M · Pəhriz planı · Paylaşım kartları (one card, as the mock)
        NutritionE2RowsCard(supplementsLine: supplementsLine,
                            showDietPlan: lifestyleProfile != nil,
                            onSupplements: { showSupplementsSheet = true },
                            onDietPlan: { showLifestylePlan = true },
                            onShareCards: { showShareCards = true })

        PulseCollapsible(title: "Calories and nutrients", icon: "chart.pie.fill", color: Pulse.nutrition) {
            DeepTileGrid(refresh: appState.dataRefreshTrigger) {
                DeepTile(title: Tr.t("Calorie Balance"), color: Pulse.nutrition, summary: { await DeepSummary.calorieDeficit([], modelContext) }) {
                    CalorieDeficitCard()
                }
                DeepTile(title: Tr.t("Nutrient Balance"), color: Pulse.nutrition, summary: { await DeepSummary.nutrientDashboard([], modelContext) }) {
                    NutrientDashboardCard()
                }
            }
        }
    }

    // MARK: - E2 pieces

    private var proteinTargetNow: Double {
        let t = vm.todaysLog?.proteinTarget ?? 0
        return t > 0 ? t : appState.profile.proteinTargetG
    }

    private var proteinLeft: Int { max(0, Int(proteinTargetNow - (vm.todaysLog?.totalProtein ?? 0))) }

    private var stickyStrip: some View {
        let eaten = vm.todaysLog?.totalProtein ?? 0
        let target = proteinTargetNow
        return NutritionStrip(proteinLeft: proteinLeft,
                              progress: target > 0 ? eaten / target : 0,
                              kcalLeft: Int(appState.todayCalorieTarget - (vm.todaysLog?.totalCalories ?? 0)),
                              action: { showMacroSheet = true })
    }

    private var e2Header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Tr.t("Nutrition"))
                .font(.pulse(size: 30, weight: .heavy, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            Text(verbatim: e2Date)
                .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Menu {
                Button { showSupplementsSheet = true } label: { Label(Tr.t("Supplements"), systemImage: "pills.fill") }
                if lifestyleProfile != nil {
                    Button { showLifestylePlan = true } label: { Label(Tr.t("Diet plan"), systemImage: "list.bullet") }
                }
                Button { showShareCards = true } label: { Label(Tr.t("Share cards"), systemImage: "square.and.arrow.up") }
                Button { showDrinkManagement = true } label: { Label(Tr.t("Drinks"), systemImage: "cup.and.saucer.fill") }
                Button { showNutrientSheet = true } label: { Label(Tr.t("Nutrient balance"), systemImage: "leaf.fill") }
                if lifestyleProfile != nil {
                    Button { showSymptomDiet = true } label: { Label(Tr.t("Symptom diet"), systemImage: "heart.text.square") }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.pulse(size: 18, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Pulse.ink.opacity(0.08)))
            }
            .accessibilityLabel(Text(Tr.t("More")))
        }
        .padding(.top, 4)
    }

    private var e2Date: String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let loc = lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
        return Date().formatted(Date.FormatStyle(locale: loc).day().month(.abbreviated))
    }

    /// Dec 30 (5A ①): 60 pt orange + button, 20 from the right edge, 16 above the tab bar. Tap opens "Əlavə et";
    /// a long press goes straight to the camera (Şəkil çək).
    private var addFAB: some View {
        Image(systemName: "plus")
            .font(.pulse(size: 28, weight: .bold))
            .foregroundColor(Color(hex: "1A0E08"))
            .frame(width: 60, height: 60)
            .background(Circle().fill(Pulse.energy))
            .shadow(color: .black.opacity(0.65), radius: 11, x: 0, y: 8)
            .contentShape(Circle())
            .onTapGesture { Haptics.light(); showAddSheet = true }
            .onLongPressGesture(minimumDuration: 0.4) { Haptics.medium(); logPhoto() }
            .padding(.trailing, 20).padding(.bottom, 16)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: NCopy.t("Add", "Əlavə et")))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showAddSheet = true }
            .sheet(isPresented: $showAddSheet) {
                NutritionAddSheet(
                    onPhoto: { afterAddClose { logPhoto() } },
                    onText: { afterAddClose { showDescribeFood = true } },
                    onRecent: { afterAddClose { showQuickAdd = true } },
                    onBarcode: { afterAddClose { vm.showBarcodeScanner = true } },
                    onLabel: { afterAddClose { showLabelScanner = true } },
                    onKcal: { afterAddClose { showManualLogSheet = true } },
                    onPlate: { afterAddClose { showPlate = true } },
                    moreMenu: { logMenuItemsAfterClose })
                .presentationDetents([.height(300)])
            }
    }

    private func logPhoto() { if FeatureFlags.externalAI { showPhotoEstimate = true } else { showQuickAdd = true } }

    private func afterAddClose(_ open: @escaping () -> Void) {
        showAddSheet = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { open() }
    }

    /// The old ••• menu, every item, closing the sheet first ("Daha çox").
    @ViewBuilder
    private var logMenuItemsAfterClose: some View {
        if FeatureFlags.externalAI {
            Button { afterAddClose { showPhotoEstimate = true } } label: { Label("Estimate from photo", systemImage: "camera") }
        }
        Button { afterAddClose { vm.showBarcodeScanner = true } } label: { Label("Scan barcode", systemImage: "barcode.viewfinder") }
        Button { afterAddClose { showLabelScanner = true } } label: { Label("Scan nutrition label", systemImage: "doc.text.viewfinder") }
        Button { afterAddClose { showQuickAdd = true } } label: { Label("Search foods", systemImage: "magnifyingglass") }
        Button { afterAddClose { showDescribeFood = true } } label: { Label(Tr.t("Type / say"), systemImage: "pencil") }
        Button { afterAddClose { showAzeQuickAdd = true } } label: { Label("Quick add local food", systemImage: "plus.circle") }
        Button { afterAddClose { showManualLogSheet = true } } label: { Label("Enter manually", systemImage: "square.and.pencil") }
        if FeatureFlags.externalAI {   // S-04
            Button { afterAddClose { showAIImport = true } } label: { Label("Recipe or restaurant dish (AI)", systemImage: "sparkles") }
        }
    }

    private var logMethods: some View {
        NutritionLogMethods(
            onPhoto: { if FeatureFlags.externalAI { showPhotoEstimate = true } else { showQuickAdd = true } },
            onText: { showDescribeFood = true },
            onRecent: { showQuickAdd = true },
            onBarcode: { vm.showBarcodeScanner = true },
            onLabel: { showLabelScanner = true },
            onKcal: { showManualLogSheet = true },
            moreMenu: { logMenuItems })
    }

    /// Every way to log food, in one menu (unchanged list).
    @ViewBuilder
    private var logMenuItems: some View {
        if FeatureFlags.externalAI {
            Button { showPhotoEstimate = true } label: { Label("Estimate from photo", systemImage: "camera") }
        }
        Button { vm.showBarcodeScanner = true } label: { Label("Scan barcode", systemImage: "barcode.viewfinder") }
        Button { showLabelScanner = true } label: { Label("Scan nutrition label", systemImage: "doc.text.viewfinder") }
        Button { showQuickAdd = true } label: { Label("Search foods", systemImage: "magnifyingglass") }
        Button { showDescribeFood = true } label: { Label(Tr.t("Type / say"), systemImage: "pencil") }
        Button { showAzeQuickAdd = true } label: { Label("Quick add local food", systemImage: "plus.circle") }
        Button { showManualLogSheet = true } label: { Label("Enter manually", systemImage: "square.and.pencil") }
        if FeatureFlags.externalAI {   // S-04
            Button { showAIImport = true } label: { Label("Recipe or restaurant dish (AI)", systemImage: "sparkles") }
        }
    }

    /// Yenidən qeyd et: "Dünənki kimi" chip + recent foods as tiles (+ logs).
    @ViewBuilder
    private var logAgainSection: some View {
        if !vm.recentMeals.isEmpty || (!yesterdayMeals.isEmpty && !repeatedYesterday) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Tr.t("Log again")).font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if !yesterdayMeals.isEmpty && !repeatedYesterday {
                            Button { repeatYesterday() } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Image(systemName: "arrow.counterclockwise").foregroundColor(Color(hex: "A594F9"))
                                    Text(Tr.t("Like yesterday")).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    Text(verbatim: Tr.f("%lld meals", yesterdayMeals.count)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                                }
                                .padding(12).frame(width: 132, height: 84, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: "A594F9").opacity(0.12)))
                            }
                            .buttonStyle(PulsePress())
                        }
                        ForEach(vm.recentMeals) { meal in
                            Button { vm.logMealFromRecent(meal, context: modelContext) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: NutritionE2.shortName(meal.food))
                                        .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                    Text(verbatim: "\(Int(meal.protein)) \(Tr.t("g")) · \(Int(meal.calories)) \(Tr.t("kcal"))")
                                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                                    Spacer(minLength: 0)
                                    Image(systemName: "plus").font(.pulse(size: 14, weight: .bold)).foregroundColor(NutritionE2.accent)
                                }
                                .padding(12).frame(width: 140, height: 84, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
                            }
                            .buttonStyle(PulsePress())
                        }
                    }
                }
            }
        }
    }

    /// Values for the three tiles and the supplements row.
    private func loadE2Stats() {
        let r = NutrientDeficitEngine.analyze(context: modelContext, age: appState.profile.age, sex: appState.profile.sexRaw)
        let hasIntake = !r.todaysMeals.isEmpty || r.nutrients.contains { $0.todayIntake > 0 || $0.weekAvgIntake > 0 }
        nutrientLow = hasIntake ? r.deficits.count : nil

        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now)) ?? .now
        let pid = ActiveProfile.id
        let d = FetchDescriptor<NutritionLog>(predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= from })
        let logs = ((try? modelContext.fetch(d)) ?? []).filter { !$0.meals.isEmpty }
        weekProtein = logs.isEmpty ? nil : Int(logs.reduce(0) { $0 + $1.totalProtein } / Double(logs.count))

        let active = UserSupplementStore.active(context: modelContext)
        let hd = FetchDescriptor<HealthLog>(predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.date >= from })
        let healthToday = ((try? modelContext.fetch(hd)) ?? []).first { cal.isDateInToday($0.date) }
        let taken = Set(healthToday?.supplementsTaken ?? [])
        supplementsLine = active.isEmpty ? "" : "\(active.filter { taken.contains($0.name) }.count) / \(active.count)"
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
        GlucoseInsightsCard()
        ChronoNutritionCard()
        DigestivePatternCard()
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
