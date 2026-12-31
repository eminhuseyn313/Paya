import SwiftUI
import SwiftData
import StoreKit
import UniformTypeIdentifiers
import CoreLocation

// The Settings screen itself (hub and inner pages) lives in SettingsPages.swift, built to the
// "Mən B · Bento" mock. This file keeps the data actions and the rows those pages reuse.

/// CSV export and "Clear All Data" for the active profile (used by Ayarlar › Məlumat).
@MainActor
enum SettingsData {

    // MARK: - Export CSV

    /// QA Dec 31: dates as yyyy-MM-dd. "Dec 31, 2026" has a comma and moved every column after it.
    private static let csvDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func csvDay(_ d: Date) -> String { csvDayFormatter.string(from: d) }

    static func exportCSV(context: ModelContext) -> String {
        var lines: [String] = []
        let pid = ActiveProfile.id

        // Sessions
        lines.append("--- TRAINING SESSIONS ---")
        lines.append("Date,Session,Duration(min),FlareDay,Volume(kg)")
        let sessionDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.isCompleted == true && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]
        )
        if let sessions = try? context.fetch(sessionDesc) {
            for s in sessions {
                let volume = s.exercises.reduce(0.0) { total, ex in
                    total + ex.sets.filter { $0.isCompleted }
                        .reduce(0.0) { $0 + $1.volumeKg }
                }
                let date = csvDay(s.date)   // QA Dec 31: ISO day, no comma
                lines.append("\(date),\(s.sessionType.replacingOccurrences(of: ",", with: " ")),\(s.durationMinutes),\(s.isFlareDay),\(Int(volume))")
            }
        }

        // Every set. Weight is the number you typed (kg). Reps R is the second side of one-sided work.
        lines.append("")
        lines.append("--- SETS ---")
        lines.append("Date,Exercise,Set,Warm-up,Weight entered(kg),Reps (left or both),Reps right,Body weight(kg),Volume(kg)")
        if let sessions = try? context.fetch(sessionDesc) {
            for s in sessions {
                let date = csvDay(s.date)   // QA Dec 31: ISO day, no comma
                for ex in s.exercises.sorted(by: { $0.orderIndex < $1.orderIndex }) {
                    let name = ex.exerciseName.replacingOccurrences(of: ",", with: " ")
                    for set in ex.sets.filter({ $0.isCompleted }).sorted(by: { $0.setNumber < $1.setNumber }) {
                        lines.append("\(date),\(name),\(set.setNumber),\(set.isWarmUp),\(set.weightKg),\(set.reps),\(set.repsRight),\(set.bodyKg),\(Int(set.volumeKg))")
                    }
                }
            }
        }

        // Nutrition
        lines.append("")
        lines.append("--- NUTRITION LOGS ---")
        lines.append("Date,Protein(g),Calories,Target Protein,Target Calories")
        let nutritionDesc = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]
        )
        if let logs = try? context.fetch(nutritionDesc) {
            for log in logs {
                let date = csvDay(log.date)   // QA Dec 31: ISO day, no comma
                lines.append("\(date),\(Int(log.totalProtein)),\(Int(log.totalCalories)),\(Int(log.proteinTarget)),\(Int(log.calorieTarget))")
            }
        }

        // Weight
        lines.append("")
        lines.append("--- BODY WEIGHT ---")
        lines.append("Date,Weight(kg)")
        let weightDesc = FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]
        )
        if let logs = try? context.fetch(weightDesc) {
            for log in logs {
                let date = csvDay(log.date)   // QA Dec 31: ISO day, no comma
                lines.append("\(date),\(log.weightKg)")
            }
        }

        // Health
        lines.append("")
        lines.append("--- HEALTH LOGS ---")
        lines.append("Date,Pain(0-10),Sleep(h),Energy,FlareDay")
        let healthDesc = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]
        )
        if let logs = try? context.fetch(healthDesc) {
            for log in logs {
                let date = csvDay(log.date)   // QA Dec 31: ISO day, no comma
                let energy = log.energyLevel == 1 ? "Low" : log.energyLevel == 2 ? "OK" : "High"
                lines.append("\(date),\(log.jointPainLevel),\(log.sleepHours),\(energy),\(log.isFlareDay)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Clear All Data

    // Scoped to the active profile only — `context.delete(model:)` with no
    // predicate deletes that model's rows for EVERY profile on the device,
    // which meant "Clear All Data" for one profile silently wiped every
    // other profile's training/nutrition/health/weight history too.
    // ExerciseLog/SetLog cascade-delete from TrainingSession (see Models.swift
    // relationship rules) and MealLog cascades from NutritionLog, so only the
    // parent models need explicit, profile-scoped deletion here.
    static func clearAllData(context: ModelContext) {
        let pid = ActiveProfile.id

        // Deletes this profile's data stored ON THIS DEVICE only. This is NOT
        // a full erasure: it does not touch the cloud backup (Supabase), Apple
        // Health, or other profiles. Full deletion of cloud data happens in
        // "Delete Account" (SupabaseClient.deleteAccount -> delete-account
        // Edge Function). Do not describe this button as GDPR erasure.
        // Uses fetch + delete pattern because #Predicate on optional UUID
        // comparison is fragile across SwiftData versions.
        func deleteAll<T: PersistentModel>(_ type: T.Type, matching: (T) -> Bool) {
            let desc = FetchDescriptor<T>()
            if let items = try? context.fetch(desc) {
                for item in items where matching(item) {
                    context.delete(item)
                }
            }
        }

        try? context.delete(model: TrainingSession.self, where: #Predicate { $0.profileId == pid })
        try? context.delete(model: NutritionLog.self, where: #Predicate { $0.profileId == pid })
        try? context.delete(model: HealthLog.self, where: #Predicate { $0.profileId == pid })
        try? context.delete(model: BodyWeightLog.self, where: #Predicate { $0.profileId == pid })
        // Additional models — use fetch+filter for optional UUID safety
        func deleteProfileData<T: PersistentModel>(_ type: T.Type, idPath: KeyPath<T, UUID?>) {
            let desc = FetchDescriptor<T>()
            if let items = try? context.fetch(desc) {
                for item in items where item[keyPath: idPath] == pid {
                    context.delete(item)
                }
            }
        }
        deleteProfileData(DailyCheckIn.self, idPath: \.profileId)
        deleteProfileData(WaterEventLog.self, idPath: \.profileId)
        // NotificationRecord has non-optional profileId
        if let pid = pid {
            try? context.delete(model: NotificationRecord.self, where: #Predicate<NotificationRecord> { $0.profileId == pid })
        }
        deleteProfileData(ProgressPhoto.self, idPath: \.profileId)
        deleteProfileData(BloodPressureLog.self, idPath: \.profileId)
        deleteProfileData(SorenessRegionLog.self, idPath: \.profileId)
        deleteProfileData(OutdoorTimeLog.self, idPath: \.profileId)
        deleteProfileData(SymptomLog.self, idPath: \.profileId)
        deleteProfileData(BehaviorLog.self, idPath: \.profileId)
        deleteProfileData(BodyMeasurementLog.self, idPath: \.profileId)
        // Health-related and personal lists that were previously left behind
        deleteProfileData(Medication.self, idPath: \.profileId)
        deleteProfileData(MedicationDoseLog.self, idPath: \.profileId)
        deleteProfileData(BathroomLog.self, idPath: \.profileId)
        deleteProfileData(UserSupplement.self, idPath: \.profileId)
        deleteProfileData(CustomSession.self, idPath: \.profileId)   // exercises cascade
        deleteProfileData(TrainingDayConfig.self, idPath: \.profileId)
        deleteProfileData(CustomMealTemplate.self, idPath: \.profileId)
        deleteProfileData(SavedMealTemplate.self, idPath: \.profileId)
        deleteProfileData(WellnessInsightRecord.self, idPath: \.profileId)
        deleteProfileData(EnvironmentalReading.self, idPath: \.profileId)
        deleteProfileData(Experiment.self, idPath: \.profileId)
        deleteProfileData(NarrativeHistoryEntry.self, idPath: \.profileId)

        // Models without profileId — delete all
        try? context.delete(model: MobilityCheckIn.self)
        try? context.delete(model: Achievement.self)

        // Clear UserDefaults data
        let keysToRemove = [
            "glp1_enabled", "glp1_medication", "glp1_last_injection",
            "glp1_side_effects_today", "glp1_injection_day",
            "personal_health_narrative_cache", "personal_health_narrative_date",
        ]
        keysToRemove.forEach { UserDefaults.standard.removeObject(forKey: $0) }

        try? context.save()
        Haptics.warning()
    }
}

// MARK: - Profile Rows

/// Every row below used to write only to `appState.profile` (an in-memory
/// mirror) — invisible on ProfileSwitcherView, fed stale values into the AI
/// lifestyle plan, and got silently reverted on next launch when
/// `syncFromPersonProfile` re-copied the untouched persisted profile back
/// over it. This writes through to the real, persisted `PersonProfile` too.
@MainActor
private func persistToProfile(context: ModelContext, _ mutate: (PersonProfile) -> Void) {
    guard let profile = ProfileStore.current(context: context) else { return }
    mutate(profile)
    try? context.save()
}

struct ProfileNameRow: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var name = ""

    var body: some View {
        HStack {
            SettingsIcon(icon: "person.fill", color: Color(hex: "2563EB"))
            TextField("Your name", text: Binding(
                get: { appState.profile.name },
                set: { newValue in
                    appState.profile.name = newValue
                    persistToProfile(context: modelContext) { $0.name = newValue }
                }
            ))
        }
    }
}

struct ProfileWeightRow: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            SettingsIcon(icon: "scalemass.fill", color: Color(hex: "059669"))
            Text("Weight Goal")
            Spacer()
            TextField("kg", value: Binding(
                get: { appState.profile.bodyWeightGoalKg },
                set: { newValue in
                    appState.profile.bodyWeightGoalKg = newValue
                    persistToProfile(context: modelContext) { $0.bodyWeightGoalKg = newValue }
                }
            ), format: .number)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 60)
            .foregroundColor(Pulse.textSecondary)
            Text("kg")
                .foregroundColor(Pulse.textSecondary)
                .font(.pulse(.bodySm))
        }
    }
}

struct ProfileProteinRow: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            SettingsIcon(icon: "fork.knife", color: Color(hex: "B45309"))
            Text("Protein Target")
            Spacer()
            TextField("g", value: Binding(
                get: { appState.profile.proteinTargetG },
                set: { newValue in
                    appState.profile.proteinTargetG = newValue
                    persistToProfile(context: modelContext) { $0.proteinTargetG = newValue }
                    ManualTargets.mark(true, profileId: ActiveProfile.id)   // QA Dec 31: set by hand; a weigh-in keeps it
                }
            ), format: .number)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 60)
            .foregroundColor(Pulse.textSecondary)
            Text("g")
                .foregroundColor(Pulse.textSecondary)
                .font(.pulse(.bodySm))
        }
    }
}

struct ProfileCalorieRows: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            SettingsIcon(icon: "flame.fill", color: Color(hex: "2563EB"))
            Text("Training Day kcal")
            Spacer()
            TextField("kcal", value: Binding(
                get: { appState.profile.trainingDayCalories },
                set: { newValue in
                    appState.profile.trainingDayCalories = newValue
                    persistToProfile(context: modelContext) { $0.trainingDayCalories = newValue }
                    ManualTargets.mark(true, profileId: ActiveProfile.id)   // QA Dec 31: set by hand; a weigh-in keeps it
                }
            ), format: .number)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 70)
            .foregroundColor(Pulse.textSecondary)
        }

        HStack {
            SettingsIcon(icon: "moon.fill", color: .purple)
            Text("Rest Day kcal")
            Spacer()
            TextField("kcal", value: Binding(
                get: { appState.profile.restDayCalories },
                set: { newValue in
                    appState.profile.restDayCalories = newValue
                    persistToProfile(context: modelContext) { $0.restDayCalories = newValue }
                    ManualTargets.mark(true, profileId: ActiveProfile.id)   // QA Dec 31: set by hand; a weigh-in keeps it
                }
            ), format: .number)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 70)
            .foregroundColor(Pulse.textSecondary)
        }
    }
}

// MARK: - Training Days Row

struct TrainingDaysRow: View {
    @Environment(AppState.self) private var appState

    let days: [(Int, String, String)] = [
        (2, "Mon", "Rest"),
        (3, "Tue", "A"),
        (4, "Wed", "Rest"),
        (5, "Thu", "B"),
        (6, "Fri", "Rest"),
        (7, "Sat", "C"),
        (1, "Sun", "Rest")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SettingsIcon(icon: "calendar", color: Color(hex: "2563EB"))
                Text("Training Days")
            }
            HStack(spacing: 6) {
                ForEach(days, id: \.0) { weekday, label, session in
                    let isTraining = appState.profile.trainingDays.contains(weekday)
                    VStack(spacing: 3) {
                        Text(label)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Text(session)
                            .font(.pulse(size: 13, weight: .bold))
                            .frame(width: 32, height: 32)
                            .background(isTraining
                                ? Color(hex: "2563EB")
                                : Pulse.surfaceElevatedFallback)
                            .foregroundColor(isTraining ? .white : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .padding(.leading, 40)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - API Key Row

struct APIKeyRow: View {
    @Environment(AppState.self) private var appState
    var title: String = "Claude API Key"
    var placeholder: String = "sk-ant-..."
    var maskPrefix: String = "sk-"
    var iconColor: Color = Color(hex: "B45309")
    var currentValue: (() -> String)? = nil
    var save: ((String) -> Void)? = nil
    /// Where the user creates this key (opened in Safari; they copy it and
    /// come back, then tap Paste — PasteButton avoids the iOS paste prompt).
    var getKeyURL: URL? = URL(string: "https://console.anthropic.com/settings/keys")
    @Environment(\.openURL) private var openURL
    @Binding var showAPIKeyField: Bool
    @Binding var apiKeyInput: String
    @State private var saved = false

    private func readKey() -> String {
        currentValue?() ?? appState.anthropicAPIKey
    }
    private func writeKey(_ value: String) {
        if let save { save(value) } else { appState.anthropicAPIKey = value }
    }

    var maskedKey: String {
        let key = readKey()
        guard key.count > 8 else { return key.isEmpty ? Tr.t("Not set") : "••••••••" }
        return maskPrefix + "••••••••" + String(key.suffix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation { showAPIKeyField.toggle() }
                if !showAPIKeyField { apiKeyInput = readKey() }
            } label: {
                HStack {
                    SettingsIcon(icon: "key.fill", color: iconColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Tr.t(title))
                            .foregroundColor(.primary)
                        Text(maskedKey)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    Spacer()
                    Image(systemName: showAPIKeyField ? "chevron.up" : "chevron.down")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
            }

            if showAPIKeyField {
                let trimmedInput = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        if let getKeyURL {
                            Button {
                                openURL(getKeyURL)
                            } label: {
                                Label("Get a key", systemImage: "arrow.up.right.square")
                                    .font(.pulse(.caption))
                            }
                            .buttonStyle(.bordered)
                        }
                        PasteButton(payloadType: String.self) { strings in
                            if let first = strings.first {
                                apiKeyInput = first.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        }
                        .buttonBorderShape(.capsule)
                        .labelStyle(.titleAndIcon)
                        Spacer(minLength: 0)
                    }
                    TextField(Tr.t(placeholder), text: $apiKeyInput)
                        .font(.pulse(size: 13, weight: .semibold, design: .monospaced))
                        .padding(10)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    // Previously this had no validation at all — tapping
                    // Save with an empty field (paste didn't register, or
                    // tapped before pasting) still showed "Saved ✓" and
                    // silently stored an empty string, which looks exactly
                    // like "I clicked save and nothing happened."
                    Button {
                        guard !trimmedInput.isEmpty else { return }
                        writeKey(trimmedInput)
                        saved = true
                        Haptics.success()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            saved = false
                            showAPIKeyField = false
                        }
                    } label: {
                        Text(saved ? Tr.t("Saved ✓") : Tr.t("Save API Key"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(saved
                                ? Color(hex: "059669")
                                : (trimmedInput.isEmpty ? Pulse.surfaceFallback : Color(hex: "2563EB")))
                            .foregroundColor((!saved && trimmedInput.isEmpty) ? Pulse.textSecondary : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(trimmedInput.isEmpty)

                    if trimmedInput.isEmpty {
                        Text("Paste your key into the field above first.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Notification Row

struct NotificationRow: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var showPreferences = false

    private static let weekdayAbbreviations = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private var scheduledDaysLabel: String {
        let names = TrainingDayStore.allSnapshots(context: modelContext)
            .filter { (1...7).contains($0.weekday) }
            .sorted { $0.weekday < $1.weekday }
            .map { Tr.t(Self.weekdayAbbreviations[$0.weekday]) }
        return names.isEmpty ? Tr.t("No days configured yet") : names.joined(separator: ", ")
    }

    var body: some View {
        @Bindable var state = appState
        VStack(spacing: 14) {

            // Training reminders row
            HStack {
                SettingsIcon(icon: "bell.fill", color: Color(hex: "2563EB"))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Training Reminders")
                    Text(scheduledDaysLabel)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { appState.profile.reminderEnabled },
                    set: { newVal in handleTrainingToggle(newVal, appState: appState) }
                ))
                .labelsHidden()
                .tint(Color(hex: "2563EB"))
            }

            if appState.profile.reminderEnabled {
                HStack {
                    SettingsIcon(icon: "clock.fill", color: .secondary)
                    Text("Remind me at")
                        .foregroundColor(Pulse.textSecondary)
                        .font(.pulse(.bodySm))
                    Spacer()
                    DatePicker(
                        "",
                        selection: Binding(
                            get: { appState.profile.reminderTime },
                            set: { newTime in
                                appState.profile.reminderTime = newTime
                                Task {
                                    await NotificationManager.shared
                                        .scheduleTrainingReminders(at: newTime, profile: appState.profile, context: modelContext)
                                }
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                }
            }

            Divider()

            // Pre-flare alerts row
            HStack {
                SettingsIcon(icon: "flame.fill", color: Color(hex: "DC2626"))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pre-flare Alerts")
                    Text("Notified at 9 AM when a flare may be more likely")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { appState.profile.preFlareAlertsEnabled },
                    set: { newVal in handlePreFlareToggle(newVal, appState: appState) }
                ))
                .labelsHidden()
                .tint(Color(hex: "DC2626"))
            }

            Divider()

            // Notification preferences row
            Button {
                showPreferences = true
            } label: {
                HStack {
                    SettingsIcon(icon: "slider.horizontal.3", color: .secondary)
                    Text("Notification preferences")
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            .sheet(isPresented: $showPreferences) {
                NotificationPreferencesView()
            }
        }
        .padding(.vertical, 4)
    }

    private func handleTrainingToggle(_ newVal: Bool, appState: AppState) {
        Task {
            if newVal {
                let granted = await NotificationManager.shared.requestAuthorization()
                if granted {
                    appState.profile.reminderEnabled = true
                    await NotificationManager.shared
                        .scheduleTrainingReminders(at: appState.profile.reminderTime, profile: appState.profile, context: modelContext)
                } else {
                    appState.profile.reminderEnabled = false
                }
            } else {
                appState.profile.reminderEnabled = false
                NotificationManager.shared.cancelAllTrainingReminders()
            }
        }
    }

    private func handlePreFlareToggle(_ newVal: Bool, appState: AppState) {
        Task {
            if newVal {
                let granted = await NotificationManager.shared.requestAuthorization()
                appState.profile.preFlareAlertsEnabled = granted
            } else {
                appState.profile.preFlareAlertsEnabled = false
                NotificationManager.shared.cancelPreFlareAlertForToday()
            }
        }
    }
}

// MARK: - Notification Preferences

struct NotificationPreferencesView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @AppStorage(SmartRestCoach.enabledKey) private var smartRestNudges = true

    private static let groups: [(String, [NotificationCategory])] = [
        ("Activity", [.training, .restTimer]),
        ("Nutrition", [.meal, .supplement, .hydration, .postWorkoutNutrition]),
        ("Recovery", [.recovery, .weighIn, .flareRisk, .medication, .eyeCare, .circadian]),
        ("Progress", [.milestone, .weeklyDigest]),
    ]

    var body: some View {
        @Bindable var state = appState
        NavigationStack {
            List {
                ForEach(Self.groups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1) { category in
                            Toggle(isOn: Binding(
                                get: { appState.profile.notificationCategoryEnabled[category.rawValue] ?? false },
                                set: { appState.profile.notificationCategoryEnabled[category.rawValue] = $0 }
                            )) {
                                Text(category.displayName)
                            }
                        }
                    }
                }

                Section {
                    Toggle("Smart rest nudges", isOn: $smartRestNudges)
                } footer: {
                    Text("Suggests starting your next set sooner when your heart rate has recovered, and gently reminds you if you rest much longer than planned. Never forces anything; needs heart rate data from your Apple Watch or chest strap.")
                }

                Section("Quiet hours") {
                    Toggle("Enable quiet hours", isOn: $state.profile.notificationsQuietHoursEnabled)
                    if appState.profile.notificationsQuietHoursEnabled {
                        DatePicker(
                            "Start",
                            selection: $state.profile.quietHoursStart,
                            displayedComponents: .hourAndMinute
                        )
                        DatePicker(
                            "End",
                            selection: $state.profile.quietHoursEnd,
                            displayedComponents: .hourAndMinute
                        )
                    }
                }
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Backup File Document

struct BackupJSONFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - CSV Export Sheet

struct CSVExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    var csv: String

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(csv)
                    .font(.pulse(size: 13, weight: .semibold, design: .monospaced))
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Export Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: csv, subject: Text("Paya Data Export")) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share CSV")
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Section Header

struct SectionHeader: View {
    var title: String
    var icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.pulse(.caption))
            Text(title)
        }
    }
}

// MARK: - Settings Icon

struct SettingsIcon: View {
    var icon: String
    var color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(color)
                .frame(width: 28, height: 28)
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(Color.white)
        }
    }
}


// MARK: - Live set cues toggle

struct LiveSetCueSettingToggle: View {
    @State private var isOn = LiveSetCueSettings.isEnabled

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Live set cues")
                Text("During a set, your watch taps and your phone shows a short note when you reach your target reps, your reps slow down, or they get too fast. These are rough suggestions from wrist motion, not a form check.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .onChange(of: isOn) { _, v in
            LiveSetCueSettings.isEnabled = v
            WatchSessionManager.shared.pushPreferences(prefersLbs: WatchSessionManager.shared.prefersLbs)
        }
    }
}

// MARK: - Set effort check toggle

struct SetEffortSettingToggle: View {
    @State private var isOn = SetEffortSettings.isEnabled

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Set effort check")
                Text("Checks rep count, rhythm and effort from your Apple Watch. It does not check form.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .onChange(of: isOn) { _, v in SetEffortSettings.isEnabled = v }
    }
}
