import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Settings > Data row

/// One row for Settings > Data. Owns its own sheet so Settings needs a single line.
struct NutritionImportRow: View {
    @State private var showImport = false

    var body: some View {
        Button {
            showImport = true
        } label: {
            HStack {
                SettingsIcon(icon: "tray.and.arrow.down.fill", color: Color(hex: "F59E0B"))
                Text(Tr.t("Import food log from CSV"))
                    .foregroundColor(.primary)
            }
        }
        .sheet(isPresented: $showImport) {
            NutritionImportView()
        }
    }
}

// MARK: - Saving (SwiftData)

@MainActor
enum NutritionImportCommitter {

    private static func logs(context: ModelContext) -> [NutritionLog] {
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// How many meals already exist per duplicate key (day + food + calories).
    static func existingKeyCounts(context: ModelContext) -> [String: Int] {
        var counts: [String: Int] = [:]
        for log in logs(context: context) {
            for meal in log.meals {
                let key = NutritionCSVParser.duplicateKey(
                    day: Calendar.current.startOfDay(for: meal.loggedAt),
                    food: meal.food, calories: meal.calories)
                counts[key, default: 0] += 1
            }
        }
        return counts
    }

    /// Creates MealLog rows exactly like NutritionViewModel.addMeal: insert, link to the
    /// day's NutritionLog (scoped by profileId), append, recalculate totals.
    @discardableResult
    static func commit(_ meals: [ImportedMeal], context: ModelContext) -> Int {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let existing = logs(context: context)
        var byDay: [Date: NutritionLog] = [:]
        for log in existing { byDay[calendar.startOfDay(for: log.date)] = byDay[calendar.startOfDay(for: log.date)] ?? log }
        let template = existing.first
        var touched: [NutritionLog] = []
        var added = 0

        for item in meals where !item.isDuplicate {
            let log: NutritionLog
            if let found = byDay[item.day] {
                log = found
            } else {
                log = NutritionLog(date: item.day, isTrainingDay: false,
                                   proteinTarget: template?.proteinTarget ?? 170,
                                   calorieTarget: template?.calorieTarget)
                log.profileId = pid
                context.insert(log)
                byDay[item.day] = log
            }
            let meal = MealLog(
                name: item.slot, food: item.food, protein: item.protein, calories: item.calories,
                loggedAt: item.loggedAt, fatG: item.fat, carbsG: item.carbs, fiberG: item.fiber,
                sugarG: item.sugar, sodiumMg: item.sodiumMg, ironMg: item.ironMg,
                calciumMg: item.calciumMg, magnesiumMg: item.magnesiumMg, zincMg: item.zincMg,
                vitaminDMcg: item.vitaminDMcg, potassiumMg: item.potassiumMg, vitaminCMg: item.vitaminCMg)
            context.insert(meal)
            meal.nutritionLog = log
            log.meals.append(meal)
            if !touched.contains(where: { $0 === log }) { touched.append(log) }
            added += 1
        }
        for log in touched { log.recalculateTotals() }
        try? context.save()
        return added
    }
}

// MARK: - Import screen

struct NutritionImportView: View {

    private enum Stage { case pick, preview, done }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var stage: Stage = .pick
    @State private var showPicker = false
    @State private var result = NutritionCSVParseResult()
    @State private var message: String?
    @State private var importedCount = 0

    private var newCount: Int { result.newCount }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                switch stage {
                case .pick: pickView
                case .preview: previewView
                case .done: doneView
                }
            }
            .navigationTitle(Tr.t("Import food log"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText, UTType("org.openxmlformats.spreadsheetml.sheet") ?? .data]) { picked in
                handlePicked(picked)
            }
        }
    }

    // MARK: Stage 1: pick

    private var pickView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 48))
                .foregroundColor(Pulse.nutrition)
            Text(Tr.t("Bring your food log to Paya"))
                .font(.pulse(.headline))
                .foregroundColor(Pulse.textPrimary)
                .multilineTextAlignment(.center)
            Text(Tr.t("Works with Cronometer, MacroFactor and most CSV food logs. You will see everything before anything is saved."))
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textSecondary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.criticalText)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            heroButton(title: Tr.t("Choose CSV file"), enabled: true) { showPicker = true }
        }
        .padding(20)
    }

    // MARK: Stage 2: preview

    private var previewView: some View {
        VStack(spacing: 0) {
            summaryCard
                .padding([.horizontal, .top], 16)
            List {
                ForEach(groupedDays, id: \.day) { group in
                    Section {
                        ForEach(group.meals) { meal in
                            mealRow(meal)
                        }
                    } header: {
                        Text(group.day.formatted(date: .abbreviated, time: .omitted))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    .listRowBackground(Pulse.surfaceFallback)
                }
            }
            .scrollContentBackground(.hidden)
            heroButton(
                title: newCount > 0 ? Tr.f("Import %lld meals", newCount) : Tr.t("Nothing new to import"),
                enabled: newCount > 0
            ) { runImport() }
            .padding(16)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Tr.f("%lld meals on %lld days", result.meals.count, groupedDays.count))
                .font(.pulse(.headline))
                .foregroundColor(Pulse.textPrimary)
            if result.duplicateCount > 0 {
                Text(Tr.f("%lld already in Paya will be skipped", result.duplicateCount))
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
            }
            if result.skippedRows > 0 {
                Text(Tr.f("%lld empty or unreadable rows ignored", result.skippedRows))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .pulseCard(tint: Pulse.nutrition)
    }

    private func mealRow(_ meal: ImportedMeal) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.food)
                    .font(.pulse(.bodySm))
                    .foregroundColor(meal.isDuplicate ? Pulse.textTertiary : Pulse.textPrimary)
                    .lineLimit(2)
                Text(meal.isDuplicate ? Tr.t("Already in Paya") : Tr.t(meal.slot))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            Spacer()
            Text(Tr.f("%lld kcal", Int(meal.calories.rounded())))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
        }
        .frame(minHeight: 44)
    }

    private var groupedDays: [(day: Date, meals: [ImportedMeal])] {
        let grouped = Dictionary(grouping: result.meals, by: { $0.day })
        return grouped.keys.sorted(by: >).map { (day: $0, meals: grouped[$0] ?? []) }
    }

    // MARK: Stage 3: done

    private var doneView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundColor(Pulse.positive)
            Text(Tr.f("Imported %lld meals", importedCount))
                .font(.pulse(.headline))
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            heroButton(title: Tr.t("Done"), enabled: true) { dismiss() }
        }
        .padding(20)
    }

    // MARK: Shared

    private func heroButton(title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.pulse(.body))
                .fontWeight(.semibold)
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(enabled ? Pulse.nutrition : Pulse.textDisabled)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PulsePrimaryPress())
        .disabled(!enabled)
    }

    // MARK: Actions

    private func handlePicked(_ picked: Result<URL, Error>) {
        guard case .success(let url) = picked else {
            message = Tr.t("Couldn't open that file.")
            return
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        // S-19b: check the size first, so a huge file is never loaded.
        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard fileSize < 25_000_000, let data = try? Data(contentsOf: url), data.count < 25_000_000 else {
            message = Tr.t("Couldn't read that file.")
            return
        }
        var parsed = NutritionCSVParser.parse(data: data)
        if let problem = parsed.problem {
            switch problem {
            case .emptyFile: message = Tr.t("That file is empty.")
            case .noDateColumn: message = Tr.t("No date column found. Paya needs a Date or Day column.")
            case .noNutritionColumns: message = Tr.t("No calories, protein, carbs or fat columns found.")
            case .noUsableRows: message = Tr.t("No rows with food data were found.")
            }
            return
        }
        parsed.meals = NutritionCSVParser.markDuplicates(parsed.meals, existing: NutritionImportCommitter.existingKeyCounts(context: modelContext))
        result = parsed
        message = nil
        stage = .preview
    }

    private func runImport() {
        importedCount = NutritionImportCommitter.commit(result.meals, context: modelContext)
        appState.dataRefreshTrigger = UUID()
        Haptics.success()
        stage = .done
    }
}
