import SwiftUI
import SwiftData

// MARK: - Quick Add (the home for logging food)
//
// ONE hero: a box where you type or say what you ate ("2 eggs and toast").
// It is understood on the phone, for free, in a blink. Below the box, fast paths:
//   Again (one tap, remembers your last portion) / Copy yesterday / My meals
//   a picture grid of common foods / barcode / label / just calories.
// Optional extras (AI photo, AI recipe) only appear when AI is switched on in this version.

private struct QuickToast: Identifiable {
    let id = UUID()
    let text: String
    let mealIDs: [UUID]
}

private enum QuickRoute: Identifiable {
    case portion(QuickFoodChoice)
    case calories(String)
    case scanner
    case recipeAI
    case describeAI

    var id: String {
        switch self {
        case .portion(let c): return "portion_" + c.id.uuidString
        case .calories: return "calories"
        case .scanner: return "scanner"
        case .recipeAI: return "recipeAI"
        case .describeAI: return "describeAI"
        }
    }
}

struct QuickAddView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    var vm: NutritionViewModel
    var initialText: String = ""

    @State private var text = ""
    @FocusState private var fieldFocused: Bool
    @State private var speech = SpeechDictationService()
    @State private var db = FoodDatabaseService.shared

    @State private var category = FoodPickerFilter.all   // Dec 30 (8B): "Hamısı" first
    @State private var route: QuickRoute? = nil
    @State private var showLabelScanner = false
    @State private var showPhotoAI = false
    @State private var scannedLabel: ParsedNutritionLabel? = nil

    @State private var memory: [FoodMemoryEntry] = []
    @State private var savedMeals: [SavedMealTemplate] = []
    @State private var yesterdayCount = 0
    @State private var toast: QuickToast? = nil
    @State private var notice: String? = nil
    @State private var aiItems: [ParsedFoodItem] = []
    @State private var rewriting = false
    @State private var barcodeBusy = false
    @State private var onlineAsked = ""
    // Yemək qeydi A
    @State private var slot: String = NutritionViewModel.mealSlot()
    @State private var showLegend = false
    @State private var showRecent = false
    @State private var detailMeal: MealLog? = nil

    // MARK: Derived

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var catalog: [CommonFood] { QuickFoodCatalog.all }

    private var parsed: ParseResult { FoodTextParser.parse(trimmed, foods: catalog) }
    private var allItems: [ParsedFoodItem] { Self.adjusted(parsed.items + aiItems, itemQty) }
    /// Dec 27 (backlog Yemək qeydi A "per-item stepper with bin"): amounts changed with −/+ on each row.
    @State private var itemQty: [String: Double] = [:]
    private static func itemKey(_ i: ParsedFoodItem) -> String { i.raw + "|" + i.food.id }
    private static func adjusted(_ items: [ParsedFoodItem], _ qty: [String: Double]) -> [ParsedFoodItem] {
        items.compactMap { i in
            guard let q = qty[itemKey(i)] else { return i }
            guard q > 0 else { return nil }
            let per = i.quantity > 0 ? i.grams / i.quantity : i.grams
            return ParsedFoodItem(raw: i.raw, food: i.food, quantity: q, unit: i.unit, grams: per * q, approximate: i.approximate)
        }
    }
    private static func step(_ i: ParsedFoodItem) -> Double {
        (i.unit == "g" || i.unit == "ml") ? (i.quantity >= 200 ? 50 : 25) : (i.quantity < 1 ? 0.25 : 1)
    }
    private func change(_ i: ParsedFoodItem, up: Bool) {
        let st = Self.step(i)
        let q = up ? i.quantity + st : i.quantity - st
        itemQty[Self.itemKey(i)] = q < st / 2 ? 0 : q
        Haptics.select()
    }
    private var total: FoodNutrients { allItems.reduce(.zero) { $0 + $1.nutrients } }

    /// What the person is typing right now (the last piece), used for the live list.
    private var liveQuery: String { FoodTextParser.segments(trimmed).last ?? trimmed }
    private var liveResults: [CommonFood] {
        FoodSearch.rank(liveQuery, in: catalog, livePrefix: true, limit: 8).map { $0.food }
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(spacing: 18) {
                        if let notice { noticeCard(notice) }
                        proteinHeader
                        heroField
                        slotPicker
                        if trimmed.isEmpty { emptyContent } else { typedContent }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 140)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .top, spacing: 0) { pinnedAIRow }

                bottomBar
            }
            .navigationTitle(Tr.t("Add food"))
            .navigationBarTitleDisplayMode(.inline)
            // G5: solid bar, so the AI buttons scroll cleanly under it instead of showing through.
            .toolbarBackground(Color(uiColor: .systemBackground), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .modifier(HardTopScrollEdge())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .frame(minHeight: 44)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { route = .scanner } label: {
                        Image(systemName: "barcode.viewfinder")
                            .font(.pulse(size: 18, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Tr.t("Scan barcode"))
                }
            }
        }
        .sheet(item: $route) { r in routeSheet(r) }
        .fullScreenCover(isPresented: $showLabelScanner) {
            NutritionLabelScannerView { parsedLabel in scannedLabel = parsedLabel }
        }
        .fullScreenCover(isPresented: $showPhotoAI) { FoodPhotoEstimateView(vm: vm) }
        .sheet(item: $scannedLabel) { label in
            LabelScanConfirmSheet(label: label) { name, protein, calories in
                let id = vm.logQuickFood(food: name, nutrients: FoodNutrients(kcal: calories, protein: protein), context: modelContext)
                showToast(Tr.f("Added %@ · %lld kcal", name, Int(calories.rounded())), ids: [id])
            }
        }
        .onAppear {
            speech.onTranscriptUpdate = { t in text = t }
            if !initialText.isEmpty && text.isEmpty { text = initialText }
            reloadShortcuts()
        }
        .onDisappear { speech.stop(); NutritionViewModel.slotOverride = nil }
        .onChange(of: slot) { _, v in NutritionViewModel.slotOverride = v }
        .sheet(isPresented: $showRecent) { recentSheet }
        .sheet(item: $detailMeal) { MealNutrientDetailView(meal: $0) }
        .onChange(of: text) { _, _ in
            aiItems = []
            onlineAsked = ""
            if trimmed.isEmpty { db.clearResults() }
        }
        .task(id: toast?.id) {
            guard let current = toast else { return }
            try? await Task.sleep(for: .seconds(7))
            if toast?.id == current.id { toast = nil }
        }
        // When nothing in the offline list fits, ask the online lists once, after a short pause.
        .task(id: trimmed) {
            guard trimmed.count >= 3, allItems.isEmpty, liveResults.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            await runOnlineSearch()
        }
    }

    // MARK: Hero

    private var heroField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "text.magnifyingglass")
                    .font(.pulse(size: 18, weight: .semibold))
                    .foregroundColor(Pulse.nutrition)
                    .frame(width: 28)
                TextField(Tr.t("Type what you ate"), text: $text)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .focused($fieldFocused)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .frame(minHeight: 48)
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Pulse.textTertiary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Tr.t("Clear"))
                }
                Button {
                    fieldFocused = false
                    speech.toggle()
                } label: {
                    Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                        .font(.pulse(size: 18, weight: .semibold))
                        .foregroundColor(speech.isRecording ? Pulse.onFill : Pulse.nutrition)
                        .frame(width: 44, height: 44)
                        .background(speech.isRecording ? Pulse.nutrition : Pulse.nutrition.opacity(0.15), in: Circle())
                }
                .accessibilityLabel(Tr.t("Say it"))
                if FeatureFlags.externalAI {
                    Button { fieldFocused = false; openAIPhoto() } label: {
                        Image(systemName: "camera")
                            .font(.pulse(size: 18, weight: .semibold))
                            .foregroundColor(Pulse.nutrition)
                            .frame(width: 44, height: 44)
                            .background(Pulse.nutrition.opacity(0.15), in: Circle())
                    }
                    .accessibilityLabel(Tr.t("Take a photo"))
                }
            }
            .padding(.horizontal, 12)
            .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Pulse.nutrition.opacity(fieldFocused ? 0.9 : 0.35), lineWidth: 1.5))

            if trimmed.isEmpty {
                Text(Tr.t("Try: 2 eggs and 2 slices of toast, or 200 g chicken with rice"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            if let err = speech.errorText {
                Text(verbatim: err).font(.pulse(.caption)).foregroundColor(Pulse.warning)
            }
        }
    }

    // MARK: Empty state: fast paths

    private var emptyContent: some View {
        VStack(spacing: 18) {
            if !memory.isEmpty { againSection }
            if yesterdayCount > 0 || !savedMeals.isEmpty { shortcutsSection }
            moreWaysSection
            gridSection
            todayMealsSection
        }
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.pulse(size: 13, weight: .bold))
            Text(title).font(.pulse(size: 13, weight: .bold))
        }
        .foregroundColor(Pulse.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var againSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(Tr.t("Again"), icon: "clock.arrow.circlepath")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(memory) { entry in
                        Button { logRemembered(entry) } label: {
                            HStack(spacing: 8) {
                                Text(verbatim: QuickFoodCatalog.emoji(forMemoryKey: entry.key, stored: entry.emoji)).font(.pulse(size: 24))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: entry.name)
                                        .font(.pulse(size: 14, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                        .lineLimit(1)
                                    Text(verbatim: "\(entry.amountText) · " + Tr.f("%lld kcal", Int(entry.nutrients.kcal.rounded())))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 12)
                            .frame(minWidth: 150, minHeight: 56, alignment: .leading)
                            .background(Pulse.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(PulsePress())
                        .accessibilityLabel(Tr.f("Add %@ again, %@", entry.name, entry.amountText))
                    }
                }
            }
        }
    }

    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if yesterdayCount > 0 {
                Button { copyYesterday() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.counterclockwise").font(.pulse(size: 15, weight: .bold))
                        Text(Tr.f("Copy yesterday (%lld meals)", yesterdayCount))
                            .font(.pulse(size: 15, weight: .bold, design: .rounded))
                        Spacer(minLength: 0)
                    }
                    .foregroundColor(Pulse.nutrition)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .background(Pulse.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(PulsePress())
            }
            if !savedMeals.isEmpty {
                sectionTitle(Tr.t("My meals"), icon: "star.fill")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(savedMeals) { meal in
                            Button { logSaved(meal) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: meal.name)
                                        .font(.pulse(size: 14, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                        .lineLimit(1)
                                    Text(verbatim: Tr.f("%lld kcal", Int(meal.calories.rounded())) + " · " + Tr.f("P %lld g", Int(meal.protein.rounded())))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                }
                                .padding(.horizontal, 12)
                                .frame(minWidth: 130, minHeight: 52, alignment: .leading)
                                .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(PulsePress())
                        }
                    }
                }
            }
        }
    }

    /// Dec 30 (Emin, "Qida siyahısı: B · Böyük siyahı, öz ikonlar", Yazio): chips Hamısı · Yerli · Səhər · Ət · Süd ·
    /// Şirin first, then the old categories; 4 columns of picture tiles (the food's own emoji), name under it;
    /// foods added in the last 14 days carry a small green "Yeni".
    private var gridSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(Tr.t("Common foods"), icon: "square.grid.2x2.fill")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FoodPickerFilter.chips, id: \.self) { cat in
                        Button {
                            withAnimation(Pulse.Motion.standard) { category = cat }
                            Haptics.select()
                        } label: {
                            Text(verbatim: FoodPickerFilter.title(cat))
                                .font(.pulse(size: 14, weight: .semibold))
                                .foregroundColor(category == cat ? Pulse.canvasFallback : Pulse.textPrimary)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(category == cat ? Pulse.textPrimary : Pulse.surfaceElevatedFallback, in: Capsule())
                        }
                        .buttonStyle(PulsePress())
                        .accessibilityAddTraits(category == cat ? .isSelected : [])
                    }
                }
            }
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.9),
                                         .init(color: .black.opacity(0), location: 1)], startPoint: .leading, endPoint: .trailing))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(FoodPickerFilter.foods(category)) { food in
                    Button { openPortion(for: food) } label: {
                        let tile = QuickFoodCatalog.tileName(food)
                        VStack(spacing: 6) {
                            Text(verbatim: food.emoji).font(.system(size: 30))
                                .frame(width: 56, height: 56)
                                .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    if FoodPickerFilter.isNew(food.id) {
                                        Text(verbatim: NCopy.t("New", "Yeni"))
                                            .font(.pulse(size: 10, weight: .bold)).foregroundColor(Color(hex: "0B0E14"))
                                            .padding(.horizontal, 5).frame(height: 16)
                                            .background(Capsule().fill(Pulse.positive))
                                            .offset(x: 6, y: -6)
                                    }
                                }
                            Text(verbatim: tile.title)
                                .font(.pulse(size: 13, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 88)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PulsePress())
                    .accessibilityLabel(Text(verbatim: Tr.t(food.name)))
                }
            }
        }
    }

    private var moreWaysSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(Tr.t("More ways"), icon: "plus.circle")
            // Yemək qeydi A: 4 equal tiles Son · Barkod · Etiket · Kalori.
            HStack(spacing: 8) {
                wayButton(Tr.t("Recent"), icon: "clock.arrow.circlepath") { showRecent = true }
                wayButton(Tr.t("Scan barcode"), icon: "barcode.viewfinder") { route = .scanner }
                wayButton(Tr.t("Scan label"), icon: "doc.text.viewfinder") { showLabelScanner = true }
                wayButton(Tr.t("Just calories"), icon: "flame") { route = .calories("") }
            }
            // The three AI buttons moved to a bar pinned under the title (wave 7 · 4A): pinnedAIRow.
        }
    }

    /// Wave 7 · 4A: Describe / Photo / Recipe (AI) stay on top while the list scrolls, so nothing slides over them.
    @ViewBuilder private var pinnedAIRow: some View {
        if FeatureFlags.externalAI {
            HStack(spacing: 8) {
                aiChip(Tr.t("Describe (AI)"), icon: "sparkles") { openAIDescribe() }
                aiChip(Tr.t("Photo (AI)"), icon: "camera") { openAIPhoto() }
                aiChip(Tr.t("Recipe (AI)"), icon: "text.book.closed") { openAIRecipe() }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(uiColor: .systemBackground))
        }
    }

    private func aiChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.pulse(size: 14, weight: .semibold))
                Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Pulse.surfaceElevatedFallback, in: Capsule())
        }
        .buttonStyle(PulsePress())
    }

    private func wayButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.pulse(size: 18, weight: .semibold))
                Text(verbatim: title)
                    .font(.pulse(size: 13, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
            }
            .foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(PulsePress())
    }

    // MARK: Yemək qeydi A pieces

    /// "Zülal 39 / 160 q" + protein ring (%). Tap shows the Z · Y · K legend.
    private var proteinHeader: some View {
        let eaten = vm.todaysLog?.totalProtein ?? 0
        let goalRaw = vm.todaysLog?.proteinTarget ?? 0
        let goal = goalRaw > 0 ? goalRaw : appState.profile.proteinTargetG
        let pct = goal > 0 ? min(1, eaten / goal) : 0
        return Button { withAnimation(.easeInOut(duration: 0.2)) { showLegend.toggle() } } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: Tr.f("Protein %lld / %lld g", Int(eaten.rounded()), Int(goal.rounded())))
                        .font(.pulse(size: 15, weight: .semibold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                    Spacer()
                    ZStack {
                        Circle().stroke(Pulse.ink.opacity(0.08), lineWidth: 5)
                        Circle().trim(from: 0, to: pct).stroke(Pulse.nutrition, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(verbatim: "\(Int((pct * 100).rounded()))%").font(.pulse(size: 13, weight: .bold)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                    }
                    .frame(width: 44, height: 44)
                }
                if showLegend {
                    Text(Tr.t("P = Protein · F = Fat · C = Carbs")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Səhər · Günorta · Axşam · Gecə: which meal the food goes to.
    private var slotPicker: some View {
        Picker("", selection: $slot) {
            Text(Tr.t("Morning")).tag("Breakfast")
            Text(Tr.t("Midday")).tag("Lunch")
            Text(Tr.t("Evening")).tag("Dinner")
            Text(Tr.t("Night")).tag("Snack")
        }
        .pickerStyle(.segmented)
        .onAppear { NutritionViewModel.slotOverride = slot }
    }

    /// Z · Y · K with colour bars for the foods in the field.
    private func macroBars(_ n: FoodNutrients) -> some View {
        let p = n.protein * 4, c = n.carbs * 4, f = n.fat * 9
        let sum = max(1, p + c + f)
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Rectangle().fill(Pulse.nutrition).frame(width: geo.size.width * p / sum)
                    Rectangle().fill(Color(hex: "FBBF24")).frame(width: geo.size.width * f / sum)
                    Rectangle().fill(Color(hex: "60A5FA")).frame(width: geo.size.width * c / sum)
                }
                .clipShape(Capsule())
            }
            .frame(height: 8)
            Text(verbatim: "\(Tr.t("P")) \(Int(n.protein.rounded())) · \(Tr.t("F")) \(Int(n.fat.rounded())) · \(Tr.t("C")) \(Int(n.carbs.rounded())) \(Tr.t("g"))")
                .font(.pulse(size: 13)).monospacedDigit().foregroundColor(Pulse.textSecondary)
        }
    }

    /// Bu gün: "N yemək · kkal", rows with name · slot · time · Z, kkal and ••• (Bax / Yenidən qeyd et / Sil).
    @ViewBuilder
    private var todayMealsSection: some View {
        let meals = vm.meals.sorted { $0.loggedAt > $1.loggedAt }
        if !meals.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(Tr.t("Today")).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: Tr.f("%lld meals", meals.count) + " · " + Tr.f("%lld kcal", Int(meals.reduce(0) { $0 + $1.calories }.rounded())))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                ForEach(meals) { m in
                    HStack(spacing: 8) {
                        Button { detailMeal = m } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: m.food).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Text(verbatim: "\(Tr.t(m.name)) · \(m.loggedAt.clock24) · \(Tr.t("P")) \(Int(m.protein)) \(Tr.t("g"))")
                                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Text(verbatim: "\(Int(m.calories))").font(.pulse(size: 15, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                        Menu {
                            Button { detailMeal = m } label: { Label(Tr.t("View"), systemImage: "eye") }
                            Button { vm.logMealFromRecent(m, context: modelContext) } label: { Label(Tr.t("Log again"), systemImage: "arrow.counterclockwise") }
                            Button(role: .destructive) { vm.deleteMeal(m, context: modelContext) } label: { Label(Tr.t("Delete"), systemImage: "trash") }
                        } label: {
                            Image(systemName: "ellipsis").foregroundColor(Pulse.textTertiary).frame(width: 44, height: 44)
                        }
                    }
                    .frame(minHeight: 52)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    /// "Son": every remembered food, one tap logs it.
    private var recentSheet: some View {
        NavigationStack {
            List(FoodMemoryStore.ranked(limit: 40)) { entry in
                Button { logRemembered(entry); showRecent = false } label: {
                    HStack(spacing: 10) {
                        Text(verbatim: QuickFoodCatalog.emoji(forMemoryKey: entry.key, stored: entry.emoji)).font(.pulse(size: 24))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: Tr.t(entry.name)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            Text(verbatim: "\(entry.amountText) · " + Tr.f("%lld kcal", Int(entry.nutrients.kcal.rounded())))
                                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").foregroundColor(Pulse.nutrition)
                    }
                    .frame(minHeight: 48)
                }
            }
            .navigationTitle(Tr.t("Recent"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { showRecent = false } } }
        }
    }

    // MARK: Typed state

    private var typedContent: some View {
        VStack(spacing: 14) {
            if !allItems.isEmpty { understoodCard }
            if !parsed.unmatched.isEmpty { unmatchedCard }
            if !liveResults.isEmpty { resultsList }
            onlineSection
        }
    }

    private var understoodCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(Tr.t("Paya understood"), icon: "checkmark.seal.fill")
            ForEach(Array(allItems.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 10) {
                    Text(verbatim: item.food.emoji).font(.pulse(size: 26))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Tr.t(item.food.name))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        // Dec 27 expert pass: amount and kcal on one line, so the name keeps the width next to − / +.
                        Text(verbatim: (item.approximate ? "≈ " : "") + item.amountText + " · " + Tr.f("%lld kcal", Int(item.nutrients.kcal.rounded())))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    // −/+ per item; at the lowest amount the minus becomes a bin that removes it.
                    let atLowest = item.quantity - Self.step(item) < Self.step(item) / 2
                    Button { change(item, up: false) } label: {
                        Image(systemName: atLowest ? "trash" : "minus")
                            .font(.pulse(size: 15, weight: .bold))
                            .foregroundColor(atLowest ? Pulse.critical : Pulse.textPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: atLowest ? NCopy.t("Remove", "Sil") : NCopy.t("Less", "Az")))
                    Button { change(item, up: true) } label: {
                        Image(systemName: "plus").font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: NCopy.t("More", "Çox")))
                }
                .frame(minHeight: 44)
            }
            if allItems.count > 1 {
                Divider().overlay(Pulse.textTertiary.opacity(0.3))
                HStack {
                    Text(Tr.t("Total")).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textSecondary)
                    Spacer()
                    Text(verbatim: Tr.f("%lld kcal · %lld g protein", Int(total.kcal.rounded()), Int(total.protein.rounded())))
                        .font(.pulse(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                macroBars(total)
                Button { saveAsMyMeal() } label: {
                    Label(Tr.t("Save as my meal"), systemImage: "star")
                        .font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(Pulse.nutrition)
                        .frame(minHeight: 44)
                }
            }
            Text(Tr.t("Not right? Pick the food from the list below."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(14)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 18))
    }

    private var unmatchedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Tr.f("Could not read: %@", parsed.unmatched.joined(separator: ", ")))
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(Pulse.textPrimary)
            HStack(spacing: 8) {
                if OnDeviceFoodRewriter.isAvailable && aiItems.isEmpty {
                    Button { Task { await rewriteUnmatched() } } label: {
                        HStack(spacing: 6) {
                            if rewriting { ProgressView().tint(Pulse.ai) } else { Image(systemName: "apple.intelligence") }
                            Text(Tr.t("Understand on this phone"))
                        }
                        .font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(Pulse.ai)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Pulse.ai.opacity(0.14), in: Capsule())
                    }
                    .disabled(rewriting)
                }
                Button { route = .calories(parsed.unmatched.joined(separator: ", ")) } label: {
                    Text(Tr.t("Type the calories"))
                        .font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(Pulse.nutrition)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Pulse.nutrition.opacity(0.14), in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 18))
    }

    private var resultsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(Tr.t("From the food list"), icon: "list.bullet")
            ForEach(liveResults) { food in
                Button { openPortion(for: food) } label: {
                    HStack(spacing: 10) {
                        Text(verbatim: food.emoji).font(.pulse(size: 26))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: Tr.t(food.name))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                                .multilineTextAlignment(.leading)
                            let p = food.defaultPortion
                            Text(verbatim: "1 \(PortionUnitAz.label(p.unit)) · " + Tr.f("%lld kcal", Int(food.nutrients(grams: p.grams).kcal.rounded())))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "plus.circle.fill").foregroundColor(Pulse.positive).font(.pulse(size: 22))
                    }
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(PulsePress())
            }
        }
    }

    @ViewBuilder
    private var onlineSection: some View {
        if trimmed.count >= 3 {
            VStack(alignment: .leading, spacing: 8) {
                if db.isSearching {
                    HStack(spacing: 8) { ProgressView(); Text(Tr.t("Searching online…")).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary) }
                        .frame(minHeight: 44)
                } else if onlineAsked != trimmed {
                    Button { Task { await runOnlineSearch() } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "globe")
                            Text(Tr.t("Search packaged foods online"))
                        }
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.hydration)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Pulse.hydration.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(PulsePress())
                } else if db.searchResults.isEmpty {
                    Text(db.lastError ?? Tr.t("Nothing found online. Try fewer words, or type the calories."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                } else {
                    sectionTitle(Tr.t("Online (Open Food Facts, USDA)"), icon: "globe")
                    ForEach(db.searchResults.prefix(12)) { product in
                        Button { openPortion(for: product) } label: { onlineRow(product) }
                            .buttonStyle(PulsePress())
                    }
                }
            }
        }
    }

    private func onlineRow(_ product: FoodDatabaseService.FoodProduct) -> some View {
        HStack(spacing: 10) {
            if let url = product.imageURL.flatMap({ URL(string: $0) }) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFit() } else { Text(verbatim: "🛒").font(.pulse(size: 22)) }
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Text(verbatim: product.source == "USDA" ? "🥗" : "🛒").font(.pulse(size: 26)).frame(width: 44, height: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: product.displayName)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(verbatim: Tr.f("%lld kcal per 100 g · %lld g protein", Int(product.caloriesPer100g.rounded()), Int(product.proteinPer100g.rounded())))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundColor(Pulse.textTertiary)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Bottom bar (Add all + undo toast)

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let toast {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                    Text(verbatim: toast.text)
                        .font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if !toast.mealIDs.isEmpty {
                        Button(Tr.t("Undo")) {
                            vm.undoQuickFoods(ids: toast.mealIDs, context: modelContext)
                            self.toast = nil
                            Haptics.select()
                        }
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.nutrition)
                        .frame(minWidth: 44, minHeight: 44)
                    }
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 16))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !allItems.isEmpty {
                Button { logAllItems() } label: {
                    Text(allItems.count == 1
                         ? Tr.f("Add · %lld kcal", Int(total.kcal.rounded()))
                         : Tr.f("Add %lld foods · %lld kcal", allItems.count, Int(total.kcal.rounded())))
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Pulse.positive, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(PulsePrimaryPress())
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .padding(.top, 8)
        .background(
            LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .animation(Pulse.Motion.standard, value: toast?.id)
    }

    private func noticeCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundColor(Pulse.warning)
            Text(verbatim: message)
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(Pulse.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { notice = nil } label: {
                Image(systemName: "xmark").foregroundColor(Pulse.textTertiary).frame(width: 44, height: 44)
            }
            .accessibilityLabel(Tr.t("Close"))
        }
        .padding(.leading, 14)
        .background(Pulse.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Sheets

    @ViewBuilder
    private func routeSheet(_ r: QuickRoute) -> some View {
        switch r {
        case .portion(let choice):
            QuickPortionSheet(choice: choice) { food, grams, amount in
                let id = logFood(food, grams: grams, amountText: amount)
                showToast(Tr.f("Added %@ · %lld kcal", food.name, Int(food.nutrients(grams: grams).kcal.rounded())) + Self.proteinTail(food.nutrients(grams: grams).protein), ids: [id])
                text = ""
            }
        case .calories(let prefill):
            QuickCaloriesSheet(prefill: prefill) { name, kcal, protein in
                let id = vm.logQuickFood(food: name, nutrients: FoodNutrients(kcal: kcal, protein: protein), context: modelContext)
                showToast(Tr.f("Added %@ · %lld kcal", name, Int(kcal.rounded())), ids: [id])
                text = ""
            }
        case .scanner:
            BarcodeScannerView(
                onCodeScanned: { code in
                    route = nil
                    Task { await handleBarcode(code) }
                },
                onCancel: { route = nil }
            )
        case .recipeAI:
            AIFoodImportView(vm: vm)
        case .describeAI:
            DescribeFoodView(vm: vm)
        }
    }

    // MARK: Actions

    /// Dec 27 (backlog Yemək qeydi A "+N q zülal" toast): protein next to the calories.
    static func proteinTail(_ g: Double) -> String {
        let n = Int(g.rounded())
        return n > 0 ? NCopy.f(" · +%lld g protein", " · +%lld q zülal", n) : ""
    }

    private func showToast(_ message: String, ids: [UUID?]) {
        toast = QuickToast(text: message, mealIDs: ids.compactMap { $0 })
        memory = FoodMemoryStore.ranked()
    }

    @discardableResult
    private func logFood(_ food: CommonFood, grams: Double, amountText: String) -> UUID? {
        let extra = PackagedExtras.amounts(id: food.id, grams: grams)
        let id = vm.logQuickFood(food: "\(food.name) · \(amountText)", nutrients: food.nutrients(grams: grams),
                                 micros: FoodMicros.forFood(id: food.id, grams: grams),
                                 sugarG: extra.sugarG, sodiumMg: extra.sodiumMg, context: modelContext)
        FoodMemoryStore.remember(food: food, grams: grams, amountText: amountText)
        return id
    }

    private func openPortion(for food: CommonFood) {
        fieldFocused = false
        route = .portion(QuickFoodChoice(food: food))
    }

    private func openPortion(for product: FoodDatabaseService.FoodProduct) {
        fieldFocused = false
        route = .portion(QuickFoodChoice(food: product.asCommonFood,
                                         imageURL: product.imageURL.flatMap { URL(string: $0) },
                                         detail: product.servingLabel))
    }

    private func logRemembered(_ entry: FoodMemoryEntry) {
        let n = entry.nutrients
        let id = vm.logQuickFood(food: "\(entry.name) · \(entry.amountText)", nutrients: n,
                                 micros: FoodMicros.forFood(id: entry.key, grams: entry.grams), context: modelContext)
        // count it again so favourites float up
        if let food = QuickFoodCatalog.food(id: entry.key) {
            FoodMemoryStore.remember(food: food, grams: entry.grams, amountText: entry.amountText)
        }
        showToast(Tr.f("Added %@ · %lld kcal", entry.name, Int(n.kcal.rounded())) + Self.proteinTail(n.protein), ids: [id])
    }

    private func logAllItems() {
        var ids: [UUID?] = []
        for item in allItems {
            ids.append(logFood(item.food, grams: item.grams, amountText: item.amountText))
        }
        let kcal = Int(total.kcal.rounded())
        let count = allItems.count
        text = ""
        showToast(count == 1 ? Tr.f("Added %@ · %lld kcal", allItems[0].food.name, kcal) : Tr.f("Added %lld foods · %lld kcal", count, kcal), ids: ids)
        Haptics.success()
    }

    private func saveAsMyMeal() {
        let items = allItems
        guard items.count > 1 else { return }
        let n = total
        let name = trimmed.count > 40 ? String(trimmed.prefix(40)) : trimmed
        let foodText = items.map { "\($0.food.name) \($0.amountText)" }.joined(separator: ", ")
        let template = SavedMealTemplate(name: String(name.prefix(1)).uppercased() + String(name.dropFirst()), food: foodText,
                                         protein: n.protein.rounded(), calories: n.kcal.rounded(),
                                         fatG: n.fat.rounded(), carbsG: n.carbs.rounded(), fiberG: n.fiber.rounded(),
                                         mealSlot: NutritionViewModel.mealSlot())
        template.profileId = ActiveProfile.id
        template.setMicros(FoodMicros.sum(items.map { (id: $0.food.id, grams: $0.grams) }))   // backlog S2
        modelContext.insert(template)
        try? modelContext.save()
        reloadShortcuts()
        Haptics.success()
        notice = Tr.t("Saved. Find it under My meals.")
    }

    private func logSaved(_ meal: SavedMealTemplate) {
        let n = FoodNutrients(kcal: meal.calories, protein: meal.protein, carbs: meal.carbsG, fat: meal.fatG, fiber: meal.fiberG)
        let id = vm.logQuickFood(name: meal.mealSlot, food: meal.food.isEmpty ? meal.name : meal.food, nutrients: n,
                                 micros: meal.microsValue, context: modelContext)
        meal.useCount += 1
        meal.lastUsed = Date()
        try? modelContext.save()
        showToast(Tr.f("Added %@ · %lld kcal", meal.name, Int(meal.calories.rounded())) + Self.proteinTail(meal.protein), ids: [id])
    }

    private func reloadShortcuts() {
        memory = FoodMemoryStore.ranked()
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<SavedMealTemplate>(
            predicate: #Predicate<SavedMealTemplate> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.useCount, order: .reverse)]
        )
        savedMeals = Array(((try? modelContext.fetch(descriptor)) ?? []).prefix(10))
        yesterdayCount = yesterdayLog()?.meals.count ?? 0
    }

    private func yesterdayLog() -> NutritionLog? {
        let cal = Calendar.current
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())) else { return nil }
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let logs = (try? modelContext.fetch(descriptor)) ?? []
        return logs.first(where: { cal.isDate($0.date, inSameDayAs: yesterday) })
    }

    private func copyYesterday() {
        guard let log = yesterdayLog() else { return }
        let before = Set(vm.meals.map { $0.id })
        let sorted = log.meals.sorted { $0.loggedAt < $1.loggedAt }
        for meal in sorted {
            vm.addMeal(name: meal.name, food: meal.food, protein: meal.protein, calories: meal.calories,
                       context: modelContext, copyingMacrosFrom: meal)
        }
        let added = vm.meals.filter { !before.contains($0.id) }.map { $0.id }
        showToast(Tr.f("Copied %lld meals from yesterday", sorted.count), ids: added)
        Haptics.success()
    }

    private func runOnlineSearch() async {
        guard trimmed.count >= 2 else { return }
        onlineAsked = trimmed
        await db.search(query: liveQuery, usdaAPIKey: appState.usdaAPIKey)
    }

    private func handleBarcode(_ code: String) async {
        barcodeBusy = true
        defer { barcodeBusy = false }
        // let the scanner sheet finish closing before the next one opens
        try? await Task.sleep(for: .milliseconds(450))
        if let product = await db.lookupBarcode(code) {
            openPortion(for: product)
        } else if db.lastError != nil {
            notice = Tr.t("No internet right now. Try again, or type the calories.")
        } else {
            notice = Tr.t("This barcode is not in the free product list. Scan the label or type the calories.")
        }
    }

    private func rewriteUnmatched() async {
        rewriting = true
        defer { rewriting = false }
        guard let lines = await OnDeviceFoodRewriter.rewrite(parsed.unmatched.joined(separator: ", ")) else {
            notice = Tr.t("Apple Intelligence is not available on this phone. Type the calories instead.")
            return
        }
        let result = FoodTextParser.parse(lines.replacingOccurrences(of: "\n", with: ", "), foods: catalog)
        if result.items.isEmpty {
            notice = Tr.t("Still could not read it. Type the calories instead.")
        } else {
            aiItems = result.items
        }
    }

    private func openAIPhoto() {
        if GeminiSwitch.enabled, appState.geminiAPIKey.isEmpty == false, GeminiFoodService.dailyLimitReached {
            notice = GeminiFoodService.ServiceError.dailyLimit.localizedDescription
            return
        }
        showPhotoAI = true
    }

    private func openAIDescribe() {
        if GeminiSwitch.enabled, GeminiFoodService.dailyLimitReached {
            notice = GeminiFoodService.ServiceError.dailyLimit.localizedDescription
            return
        }
        route = .describeAI
    }

    private func openAIRecipe() {
        if AIQuota.shared.isFull {
            notice = AIQuota.shared.calmMessage + " " + Tr.t("You can still type foods above. That is free.")
            return
        }
        route = .recipeAI
    }
}

// MARK: - Just calories

struct QuickCaloriesSheet: View {
    @Environment(\.dismiss) private var dismiss

    let prefill: String
    /// (name, kcal, protein grams)
    let onAdd: (String, Double, Double) -> Void

    @State private var name = ""
    @State private var kcalText = ""
    @State private var proteinText = ""
    @FocusState private var kcalFocused: Bool

    private var kcal: Double? { Double(kcalText.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TextField(Tr.t("kcal"), text: $kcalText)
                    .keyboardType(.decimalPad)
                    .focused($kcalFocused)
                    .multilineTextAlignment(.center)
                    .font(.pulse(size: 44, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                    .frame(minHeight: 72)
                    .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 18))
                TextField(Tr.t("What was it? (optional)"), text: $name)
                    .font(.pulse(size: 17, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 14))
                TextField(Tr.t("Protein in g (optional)"), text: $proteinText)
                    .keyboardType(.decimalPad)
                    .font(.pulse(size: 17, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 14))
                Spacer(minLength: 0)
                Button {
                    guard let k = kcal, k > 0 else { return }
                    let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let p = Double(proteinText.replacingOccurrences(of: ",", with: ".")) ?? 0
                    onAdd(n.isEmpty ? Tr.t("Quick calories") : n, k, p)
                    dismiss()
                } label: {
                    Text(Tr.t("Add"))
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background((kcal ?? 0) > 0 ? Pulse.positive : Pulse.textTertiary, in: RoundedRectangle(cornerRadius: 16))
                }
                .disabled((kcal ?? 0) <= 0)
            }
            .padding(16)
            .navigationTitle(Tr.t("Just calories"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(Tr.t("Cancel")) { dismiss() }.frame(minHeight: 44)
                }
            }
            .onAppear {
                if name.isEmpty { name = prefill }
                kcalFocused = true
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// G5: on iOS 26 the bar is see-through glass and content shows under it; a hard edge hides it.
/// Built only with the iOS 26 SDK (Swift 6.2); older SDKs fall back to the solid bar above.
private struct HardTopScrollEdge: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content
        }
        #else
        content
        #endif
    }
}
