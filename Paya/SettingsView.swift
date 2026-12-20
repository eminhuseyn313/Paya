import SwiftUI
import SwiftData
import StoreKit
import UniformTypeIdentifiers
import CoreLocation

enum SettingsGroup: String, CaseIterable, Identifiable {
    case profile, devices, reminders, notifications, language, data, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .profile: return Tr.t("Profile")
        case .devices: return Tr.t("Devices")
        case .reminders: return Tr.t("Reminders")
        case .notifications: return Tr.t("Notifications")
        case .language: return Tr.t("Language")
        case .data: return Tr.t("Data")
        case .about: return Tr.t("About")
        }
    }
    var subtitle: String {
        switch self {
        case .profile: return Tr.t("Goal, body, health, how Paya knows you, account")
        case .devices: return Tr.t("Apple Watch, Fitbit, heart-rate monitor")
        case .reminders: return Tr.t("Morning check-in, focus, training reminders")
        case .notifications: return Tr.t("Which alerts Paya may send")
        case .language: return Tr.t("Language and haptics")
        case .data: return Tr.t("Export, backup, delete, AI and privacy")
        case .about: return Tr.t("Privacy, terms, version")
        }
    }
    var icon: String {
        switch self {
        case .profile: return "person.crop.circle.fill"
        case .devices: return "applewatch"
        case .reminders: return "alarm.fill"
        case .notifications: return "bell.badge.fill"
        case .language: return "globe"
        case .data: return "externaldrive.fill"
        case .about: return "info.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .profile: return Color(hex: "2563EB")
        case .devices: return Color(hex: "7C3AED")
        case .reminders: return Color(hex: "D97706")
        case .notifications: return Color(hex: "DC2626")
        case .language: return Color(hex: "059669")
        case .data: return Color(hex: "0891B2")
        case .about: return Color(hex: "6B7280")
        }
    }
}

struct SettingsView: View {

    /// nil = the hub (list of categories). A group shows only that category's sections.
    var onlyGroup: SettingsGroup? = nil
    /// True when pushed from the hub (it already lives inside a NavigationStack).
    var embedded: Bool = false

    private func inGroup(_ g: SettingsGroup) -> Bool { onlyGroup == g }

    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("paya_language") private var language = "system"
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    private var airQualityMonitor = AirQualityLocationMonitor.shared

    @State private var showAPIKeyField = false
    @State private var apiKeyInput = ""
    @State private var showGeminiAPIKeyField = false
    @State private var geminiAPIKeyInput = ""
    @State private var showUSDAAPIKeyField = false
    @State private var usdaAPIKeyInput = ""
    @State private var showExportConfirm = false
    @State private var exportedCSV = ""
    @State private var showCSVSheet = false
    @State private var showDoctorReport = false
    @State private var showFocusModeSettings = false
    @State private var showSaved = false
    @State private var showConnectWearable = false
        @State private var showHeartRateMonitor = false
        @State private var showGoalPicker = false
        @State private var showTrainingProfile = false
        @State private var backupFile: BackupJSONFile? = nil
        @State private var showFileExporter = false
        @State private var showFileImporter = false
        @State private var restoreResultMessage: String? = nil
        @State private var showRestoreResult = false
    @State private var showPaywall = false
    @State private var showPrivacyPolicy = false
    @State private var showTermsOfService = false
    @State private var showWhatsNewPreview = false
    @State private var showDiagnostics = false
    @State private var showKnowsYou = false
    @State private var showSetupAgain = false
    @State private var showPhotoCredits = false
    @State private var showDeleteAccountConfirm = false
    @State private var showSignOutConfirm = false
    @State private var accountActionError: String? = nil
    @State private var showAccountError = false
    @State private var showChangePassword = false
    @State private var newPassword = ""
    @State private var passwordChanged = false
    @State private var showHealthJourney = false

    var body: some View {
        Group {
            if embedded { settingsContent } else { NavigationStack { settingsContent } }
        }
        .onAppear {
            apiKeyInput = appState.anthropicAPIKey
        }
    }

    /// Category list shown on the Settings root — each row opens that group's settings.
    @ViewBuilder
    private var settingsHub: some View {
        Section {
            ForEach(SettingsGroup.allCases) { g in
                NavigationLink {
                    SettingsView(onlyGroup: g, embedded: true)
                } label: {
                    HStack(spacing: 14) {
                        SettingsIcon(icon: g.icon, color: g.color)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: g.title).font(.body.weight(.semibold))
                            Text(verbatim: g.subtitle).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listRowBackground(Pulse.surfaceFallback)
    }

    @ViewBuilder
    private var settingsContent: some View {
            List {

                if onlyGroup == nil { settingsHub }

                // MARK: - Training Goal
                                if inGroup(.profile) {
                                Section {
                                    Button {
                                        showGoalPicker = true
                                    } label: {
                                        HStack {
                                            SettingsIcon(
                                                icon: appState.profile.goal.icon,
                                                color: appState.profile.goal.color
                                            )
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Training Goal")
                                                    .foregroundColor(.primary)
                                                Text(appState.profile.goal.displayName)
                                                    .font(.pulse(.caption))
                                                    .foregroundColor(appState.profile.goal.color)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.textSecondary)
                                        }
                                    }
                                } header: {
                                    SectionHeader(title: "Goal", icon: "target")
                                }
                                .listRowBackground(Pulse.surfaceFallback)
                                }
                if inGroup(.profile) {
                Section {
                    ProfileNameRow()
                    ProfileWeightRow()
                    ProfileProteinRow()
                    ProfileCalorieRows()
                    HStack {
                        SettingsIcon(icon: "scalemass", color: Color(hex: "0891B2"))
                        Text("Weight Unit")
                        Spacer()
                        Picker("", selection: Binding(
                            get: { appState.profile.prefersLbs },
                            set: { appState.profile.prefersLbs = $0 }
                        )) {
                            Text("kg").tag(false)
                            Text("lbs").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 120)
                    }
                } header: {
                    SectionHeader(title: "Profile", icon: "person.fill")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - Health Journey
                if inGroup(.profile) {
                Section {
                    Button {
                        showHealthJourney = true
                    } label: {
                        HStack {
                            SettingsIcon(icon: "heart.text.clipboard.fill", color: Pulse.ai)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Health Journey")
                                    .foregroundColor(.primary)
                                if let profile = ProfileStore.current(context: modelContext),
                                   profile.healthJourneyCompleted {
                                    Text("Completed — tap to update")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.positive)
                                } else {
                                    Text("Set up your health profile")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.aiText)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                } header: {
                    SectionHeader(title: "Health Profile", icon: "stethoscope")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - Training
                if inGroup(.profile) {
                Section {
                    TrainingDaysRow()
                    Button {
                        showTrainingProfile = true
                    } label: {
                        HStack {
                            SettingsIcon(icon: "figure.strengthtraining.traditional", color: Color(hex: "8B5CF6"))
                            Text("Training Profile")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .sheet(isPresented: $showTrainingProfile) {
                        TrainingProfileView()
                    }
                } header: {
                    SectionHeader(title: "Training", icon: "dumbbell.fill")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - Wearables
                                if inGroup(.devices) {
                                Section {
                                    Button {
                                        showConnectWearable = true
                                    } label: {
                                        HStack {
                                            SettingsIcon(icon: "applewatch.watchface", color: Color(hex: "2563EB"))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Connect Wearable")
                                                    .foregroundColor(.primary)
                                                Text(WatchSessionManager.shared.connectionLabel)
                                                    .font(.pulse(.caption))
                                                    .foregroundColor(WatchSessionManager.shared.isConnected ? Color(hex: "059669") : .secondary)
                                            }
                                            Spacer()
                                            if WatchSessionManager.shared.isConnected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.pulse(.caption))
                                                    .foregroundColor(Color(hex: "059669"))
                                            }
                                            Image(systemName: "chevron.right")
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.textSecondary)
                                        }
                                    }

                                    Button {
                                        showHeartRateMonitor = true
                                    } label: {
                                        HStack {
                                            SettingsIcon(icon: "heart.fill", color: Color(hex: "DC2626"))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Heart Rate Monitor")
                                                    .foregroundColor(.primary)
                                                if case .connected = BLEHeartRateManager.shared.connectionState,
                                                   let name = BLEHeartRateManager.shared.connectedDeviceName {
                                                    Text(name)
                                                        .font(.pulse(.caption))
                                                        .foregroundColor(Color(hex: "059669"))
                                                }
                                            }
                                            Spacer()
                                            if let bpm = LiveHRManager.shared.currentBPM {
                                                Text("\(bpm) BPM")
                                                    .font(.pulse(.caption))
                                                    .foregroundColor(.red)
                                            }
                                            Image(systemName: "chevron.right")
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.textSecondary)
                                        }
                                    }
                                    SetEffortSettingToggle()
                                    LiveSetCueSettingToggle()
                                } header: {
                                    SectionHeader(title: "Wearables", icon: "applewatch")
                                } footer: {
                                    Text("Wearable data uses Apple Health. Heart Rate Monitor pairs directly via Bluetooth.")
                                        .font(.pulse(.caption))
                                }
                                .listRowBackground(Pulse.surfaceFallback)
                                }

                // MARK: - Feel
                if inGroup(.profile) {
                Section {
                    CoachSettingsRows()
                    DailyConsultantSettingsRows()
                } header: {
                    SectionHeader(title: "Coaching", icon: "text.bubble")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                if inGroup(.language) {
                Section {
                    Picker(selection: $language) {
                        Text("System default").tag("system")
                        Text("English").tag("en")
                        Text("Azərbaycanca").tag("az")
                        Text("Türkçe").tag("tr")
                        Text("Русский").tag("ru")
                    } label: {
                        Label("Language", systemImage: "globe")
                    }
                    .onChange(of: language) { _, new in
                        if new == "system" {
                            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
                        } else {
                            UserDefaults.standard.set([new], forKey: "AppleLanguages")
                        }
                    }
                    Toggle(isOn: $hapticsEnabled) {
                        Label("Haptic feedback", systemImage: "hand.tap")
                    }
                    .tint(Color(hex: "059669"))
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                if FeatureFlags.externalAI {
                // MARK: - AI & Privacy
                if inGroup(.data) {
                Section {
                    Toggle(isOn: Bindable(appState).hasConsentedToExternalAI) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Allow External AI", systemImage: "arrow.up.right.square")
                            Text("Send data to Claude/Gemini APIs for coaching. On-device AI works without this.")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .tint(Color(hex: "059669"))

                    APIKeyRow(
                        showAPIKeyField: $showAPIKeyField,
                        apiKeyInput: $apiKeyInput
                    )

                    APIKeyRow(
                        title: "Gemini API Key",
                        placeholder: "AIza...",
                        maskPrefix: "",
                        iconColor: Color(hex: "8B5CF6"),
                        currentValue: { appState.geminiAPIKey },
                        save: { appState.geminiAPIKey = $0 },
                        getKeyURL: URL(string: "https://aistudio.google.com/apikey"),
                        showAPIKeyField: $showGeminiAPIKeyField,
                        apiKeyInput: $geminiAPIKeyInput
                    )

                    APIKeyRow(
                        title: "USDA Food Database Key",
                        placeholder: "DEMO_KEY or your own",
                        maskPrefix: "",
                        iconColor: Color(hex: "059669"),
                        currentValue: { appState.usdaAPIKey },
                        save: { appState.usdaAPIKey = $0 },
                        getKeyURL: URL(string: "https://api.data.gov/signup/"),
                        showAPIKeyField: $showUSDAAPIKeyField,
                        apiKeyInput: $usdaAPIKeyInput
                    )
                } header: {
                    SectionHeader(title: "AI & Privacy", icon: "sparkles")
                } footer: {
                    Text("API keys stored in iOS Keychain. Claude: console.anthropic.com · Gemini (free): aistudio.google.com · USDA (free, adds government-verified whole-food data to search): api.data.gov/signup")
                        .font(.pulse(.caption))
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                }

                // MARK: - Notifications & Focus
                                if inGroup(.notifications) {
                                Section {
                                    NotificationRow()
                                    InactivityNudgeCard()
                                }
                                .listRowBackground(Pulse.surfaceFallback)
                                }
                                if inGroup(.reminders) {
                                Section {
                                    HStack {
                                        SettingsIcon(icon: "sun.horizon.fill", color: Color(hex: "F59E0B"))
                                        Text("Morning Check-in")
                                        Spacer()
                                        Toggle("", isOn: Binding(
                                            get: { appState.morningCheckInEnabled },
                                            set: { appState.morningCheckInEnabled = $0 }
                                        ))
                                        .labelsHidden()
                                    }

                    Button {
                        showFocusModeSettings = true
                    } label: {
                        HStack {
                            SettingsIcon(icon: "hand.raised.slash.fill", color: Color(hex: "DC2626"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Block Distractions")
                                    .foregroundColor(.primary)
                                Text("Block apps during training sessions")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }
                    }

                    HStack {
                        SettingsIcon(icon: "aqi.medium", color: Color(hex: "059669"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Air Quality Alerts")
                            Text("Notify when you move somewhere with bad air — works even with the app closed")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { airQualityMonitor.isMonitoring },
                            set: { newValue in
                                if newValue {
                                    airQualityMonitor.enable()
                                } else {
                                    airQualityMonitor.disable()
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                    if airQualityMonitor.isMonitoring && airQualityMonitor.authorizationStatus != .authorizedAlways && airQualityMonitor.authorizationStatus != .notDetermined {
                        Text("Location access is set to less than \"Always\" — open Settings app → Paya → Location to allow alerts while the app is closed.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                    }
                                } header: {
                                    SectionHeader(title: "Notifications", icon: "bell.fill")
                                }
                                .listRowBackground(Pulse.surfaceFallback)
                                }

                // MARK: - Data & Backup
                if inGroup(.data) {
                Section {
                    CloudSyncSettingsRow()

                    ProGate(featureName: Tr.t("Doctor Report (PDF)")) {
                        Button {
                            showDoctorReport = true
                        } label: {
                            HStack {
                                SettingsIcon(icon: "doc.text.fill", color: Color(hex: "DC2626"))
                                Text("Doctor Report (PDF)")
                                    .foregroundColor(.primary)
                            }
                        }
                    }

                    ProGate(featureName: Tr.t("Export Data as CSV")) {
                        Button {
                            exportedCSV = exportCSV(context: modelContext)
                            showCSVSheet = true
                        } label: {
                            HStack {
                                SettingsIcon(icon: "square.and.arrow.up", color: Color(hex: "059669"))
                                Text("Export Data as CSV")
                                    .foregroundColor(.primary)
                            }
                        }
                    }

                    Button {
                        if let data = DataBackupManager.export(context: modelContext) {
                            backupFile = BackupJSONFile(data: data)
                            showFileExporter = true
                        }
                    } label: {
                        HStack {
                            SettingsIcon(icon: "arrow.down.doc.fill", color: Color(hex: "8B5CF6"))
                            Text("Backup Data")
                                .foregroundColor(.primary)
                        }
                    }

                    Button {
                        showFileImporter = true
                    } label: {
                        HStack {
                            SettingsIcon(icon: "arrow.up.doc.fill", color: Color(hex: "8B5CF6"))
                            Text("Restore from Backup")
                                .foregroundColor(.primary)
                        }
                    }

                    NutritionImportRow()

                    Button(role: .destructive) {
                        showExportConfirm = true
                    } label: {
                        HStack {
                            SettingsIcon(icon: "trash", color: .red)
                            Text("Clear All Data")
                                .foregroundColor(.red)
                        }
                    }
                } header: {
                    SectionHeader(title: "Data & Backup", icon: "externaldrive.fill")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - Paya Pro
                if inGroup(.profile) {
                Section {
                    SubscriptionSettingsRows(showPaywall: $showPaywall)
                } header: {
                    SectionHeader(title: "Paya Pro", icon: "star.fill")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - Account
                if inGroup(.profile) {
                Section {
                    if SupabaseClient.shared.isGuestMode {
                        // Guest mode — prompt to create an account
                        HStack {
                            SettingsIcon(icon: "person.crop.circle.badge.questionmark", color: Color(hex: "F59E0B"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Local-only mode")
                                    .font(.pulse(size: 15, weight: .medium))
                                Text("Your data is only on this device. Create an account to enable cloud backup.")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }

                        Button {
                            SupabaseClient.shared.exitGuestMode()
                        } label: {
                            HStack {
                                SettingsIcon(icon: "person.crop.circle.badge.plus", color: Pulse.hydration)
                                Text("Create Account")
                                    .foregroundColor(Pulse.hydrationText)
                                    .fontWeight(.semibold)
                            }
                        }
                    } else {
                        // Signed-in email
                        if let email = SupabaseClient.shared.userEmail {
                            HStack {
                                SettingsIcon(icon: "person.crop.circle.fill", color: Color(hex: "2563EB"))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Signed in as")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                    Text(email)
                                        .font(.pulse(.bodySm))
                                }
                            }
                        }

                        // Change password
                        Button {
                            showChangePassword = true
                        } label: {
                            HStack {
                                SettingsIcon(icon: "key.fill", color: Color(hex: "F59E0B"))
                                Text("Change Password")
                                    .foregroundColor(.primary)
                            }
                        }

                        // Sign out
                        Button {
                            showSignOutConfirm = true
                        } label: {
                            HStack {
                                SettingsIcon(icon: "rectangle.portrait.and.arrow.right", color: .secondary)
                                Text("Sign Out")
                                    .foregroundColor(.primary)
                            }
                        }

                        // Delete account — Apple requires this for apps with account creation
                        Button(role: .destructive) {
                            showDeleteAccountConfirm = true
                        } label: {
                            HStack {
                                SettingsIcon(icon: "person.crop.circle.badge.minus", color: .red)
                                Text("Delete Account")
                                    .foregroundColor(.red)
                            }
                        }
                    }
                } header: {
                    SectionHeader(title: "Account", icon: "person.crop.circle")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - Personalization (Profile)
                if inGroup(.profile) {
                Section {
                    Button { showKnowsYou = true } label: {
                        HStack {
                            SettingsIcon(icon: "brain.head.profile", color: Color(hex: "7C3AED"))
                            Text(verbatim: Tr.t("How Paya knows you")).foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                        .frame(minHeight: 44)
                    }
                    Button { showSetupAgain = true } label: {
                        HStack {
                            SettingsIcon(icon: "slider.horizontal.3", color: Color(hex: "2563EB"))
                            Text(verbatim: Tr.t("Redo setup")).foregroundColor(.primary)
                            Spacer()
                        }
                        .frame(minHeight: 44)
                    }
                } header: {
                    SectionHeader(title: "Personalization", icon: "sparkles")
                }
                .listRowBackground(Pulse.surfaceFallback)
                }

                // MARK: - About & Legal
                if inGroup(.about) {
                PersonaSwitchSection()
                    .listRowBackground(Pulse.surfaceFallback)

                Section {
                    HStack {
                        Text("Paya")
                            .foregroundColor(.primary)
                        Spacer()
                        Text("v1.0.0")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }

                    Button {
                        showDiagnostics = true
                    } label: {
                        HStack {
                            Text("Diagnostics")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }

                    Button {
                        showWhatsNewPreview = true
                    } label: {
                        HStack {
                            Text("What's new")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }

                    HStack {
                        Text("App version")
                        Spacer()
                        Text(verbatim: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))")
                            .foregroundColor(Pulse.textSecondary)
                    }

                    Button {
                        showPrivacyPolicy = true
                    } label: {
                        HStack {
                            Text("Privacy Policy")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }

                    Button {
                        showTermsOfService = true
                    } label: {
                        HStack {
                            Text("Terms of Service")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }

                    Button {
                        showPhotoCredits = true
                    } label: {
                        HStack {
                            Text("Photo credits")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                } header: {
                    SectionHeader(title: "About", icon: "info.circle.fill")
                } footer: {
                    // Health disclaimer — Apple Review Guideline 5.3.3
                    Text("Paya is a fitness tracking tool, not a medical device. Recovery scores, sleep analysis, and recovery suggestions are for informational purposes only — not medical advice. Consult a healthcare professional before making changes to your routine.")
                        .font(.pulse(.caption))
                }
                .listRowBackground(Pulse.surfaceFallback)
                }
            }
            .sheet(isPresented: $showKnowsYou) { KnowsYouView() }
            .fullScreenCover(isPresented: $showSetupAgain) { AdaptiveSetupView { showSetupAgain = false }.environment(appState) }
            .navigationTitle(onlyGroup?.title ?? Tr.t("Settings"))
            .navigationBarTitleDisplayMode(onlyGroup == nil ? .large : .inline)
            .scrollContentBackground(.hidden)
            .background(Pulse.canvasFallback)
            .preferredColorScheme(.dark)
            .alert("Clear All Data", isPresented: $showExportConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Clear", role: .destructive) {
                    clearAllData(context: modelContext)
                }
            } message: {
                Text("This will permanently delete all sessions, nutrition logs, health logs and weight entries. This cannot be undone.")
            }
            .sheet(isPresented: $showCSVSheet) {
                CSVExportSheet(csv: exportedCSV)
            }
            .sheet(isPresented: $showDoctorReport) {
                DoctorReportView()
            }
            .sheet(isPresented: $showFocusModeSettings) {
                FocusModeSettingsView()
            }
            .fileExporter(
                isPresented: $showFileExporter,
                document: backupFile,
                contentType: .json,
                defaultFilename: "Paya-Backup-\(Date().formatted(.iso8601.year().month().day()))"
            ) { _ in }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    // S-19: refuse huge files BEFORE reading them (50 MB cap).
                    let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                    guard fileSize <= 50_000_000, let data = try? Data(contentsOf: url) else {
                        restoreResultMessage = Tr.t("Couldn't read that file.")
                        showRestoreResult = true
                        return
                    }
                    do {
                        let count = try DataBackupManager.importBackup(data: data, context: modelContext)
                        restoreResultMessage = Tr.f("Restored %lld entries.", count)
                        appState.dataRefreshTrigger = UUID()
                    } catch {
                        restoreResultMessage = Tr.t("That file doesn't look like a Paya backup — restore failed.")
                    }
                    showRestoreResult = true
                case .failure:
                    restoreResultMessage = Tr.t("Couldn't open that file.")
                    showRestoreResult = true
                }
            }
            .alert("Restore", isPresented: $showRestoreResult) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreResultMessage ?? "")
            }
            .sheet(isPresented: $showConnectWearable) {
                            ConnectWearableView(biometrics: BiometricStore.shared)
                        }
                        .sheet(isPresented: $showHeartRateMonitor) {
                            HeartRateMonitorView()
                        }
                        .sheet(isPresented: $showGoalPicker) {
                                        GoalPickerView()
                                    }
                        .sheet(isPresented: $showPaywall) {
                            PaywallView()
                        }
                        .sheet(isPresented: $showPrivacyPolicy) {
                            PrivacyPolicyView()
                        }
                        .sheet(isPresented: $showWhatsNewPreview) { WhatsNewView() }
                        .sheet(isPresented: $showDiagnostics) { DiagnosticsView() }
                        .sheet(isPresented: $showTermsOfService) {
                            TermsOfServiceView()
                        }
                        .sheet(isPresented: $showPhotoCredits) {
                            PhotoCreditsView()
                        }
                        .fullScreenCover(isPresented: $showHealthJourney) {
                            if let profile = ProfileStore.current(context: modelContext) {
                                HealthJourneyView(profile: profile)
                            }
                        }
                        .alert("Sign Out", isPresented: $showSignOutConfirm) {
                            Button("Cancel", role: .cancel) {}
                            Button("Sign Out", role: .destructive) {
                                SupabaseClient.shared.signOut()
                            }
                        } message: {
                            Text("Your data stays on this device. Sign back in with the same account to keep syncing.")
                        }
                        .alert("Delete Account", isPresented: $showDeleteAccountConfirm) {
                            Button("Cancel", role: .cancel) {}
                            Button("Delete Forever", role: .destructive) {
                                Task {
                                    do {
                                        try await SupabaseClient.shared.deleteAccount()
                                    } catch {
                                        accountActionError = error.localizedDescription
                                        showAccountError = true
                                    }
                                }
                            }
                        } message: {
                            Text("This permanently deletes your account and all data stored in the cloud. Data already on this device remains until you delete the app. This cannot be undone.")
                        }
                        .alert("Account Error", isPresented: $showAccountError) {
                            Button("OK", role: .cancel) {}
                        } message: {
                            Text(accountActionError ?? Tr.t("Something went wrong."))
                        }
                        .alert("Change Password", isPresented: $showChangePassword) {
                            SecureField("New password (min 8 chars)", text: $newPassword)
                            Button("Cancel", role: .cancel) {
                                newPassword = ""
                            }
                            Button("Update") {
                                let pw = newPassword
                                newPassword = ""
                                Task {
                                    do {
                                        try await SupabaseClient.shared.updatePassword(newPassword: pw)
                                        passwordChanged = true
                                    } catch {
                                        accountActionError = error.localizedDescription
                                        showAccountError = true
                                    }
                                }
                            }
                            .disabled(newPassword.count < 8)
                        } message: {
                            Text("Enter a new password for your account.")
                        }
                        .alert("Password Updated", isPresented: $passwordChanged) {
                            Button("OK", role: .cancel) {}
                        } message: {
                            Text("Your password has been changed successfully.")
                        }
                    
    }

    // MARK: - Export CSV

    func exportCSV(context: ModelContext) -> String {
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
                let date = s.date.formatted(.dateTime.day().month().year())
                lines.append("\(date),\(s.sessionType),\(s.durationMinutes),\(s.isFlareDay),\(Int(volume))")
            }
        }

        // Every set. Weight is the number you typed (kg). Reps R is the second side of one-sided work.
        lines.append("")
        lines.append("--- SETS ---")
        lines.append("Date,Exercise,Set,Warm-up,Weight entered(kg),Reps (left or both),Reps right,Body weight(kg),Volume(kg)")
        if let sessions = try? context.fetch(sessionDesc) {
            for s in sessions {
                let date = s.date.formatted(.dateTime.day().month().year())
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
                let date = log.date.formatted(.dateTime.day().month().year())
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
                let date = log.date.formatted(.dateTime.day().month().year())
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
                let date = log.date.formatted(.dateTime.day().month().year())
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
    func clearAllData(context: ModelContext) {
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
                            .foregroundColor(.white)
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
                .foregroundColor(.white)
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
