import SwiftUI
import UserNotifications

// MARK: - Daily health consultant: the opt-in switch and its settings
//
// One master switch, OFF by default, stored per profile. ON shows the daily card on
// Health and Home, and allows the extras (morning reminder, Sunday summary, follow-up
// questions). OFF hides everything and stops all AI calls for it.
//
// First time ON: a short explainer. "Allow" also records the shared AI consent
// (AppState.hasConsentedToExternalAI, same switch as Settings > Allow External AI).
// "Not now" still turns the feature on, in rule-based mode: nothing leaves the phone.

@MainActor @Observable
final class DailyConsultant {

    static let shared = DailyConsultant()

    static let morningID = "paya.dailyConsultant.morning"
    static let weeklyID = "paya.dailyConsultant.weekly"

    private var loading = false
    private var pid = "none"

    var isOn = false { didSet { if !loading { save("on", isOn); syncNotifications(); MorningBrief.shared.settingsChanged() } } }
    /// The person said "Allow" in the explainer (AI feedback wanted). False = rule-based.
    var aiChoice = false { didSet { if !loading { save("ai", aiChoice) } } }
    var explainerSeen = false { didSet { if !loading { save("seen", explainerSeen) } } }
    var shareCondition = false { didSet { if !loading { save("cond", shareCondition) } } }
    var shareCycle = false { didSet { if !loading { save("cycle", shareCycle) } } }
    var reminderOn = false { didSet { if !loading { save("remind", reminderOn); syncNotifications() } } }
    var reminderMinutes = 8 * 60 { didSet { if !loading { UserDefaults.standard.set(reminderMinutes, forKey: key("remindAt")); syncNotifications() } } }
    var weeklyOn = false { didSet { if !loading { save("weekly", weeklyOn); syncNotifications() } } }
    /// Health feedback (daily card + weekly) and Gym roadmap can be switched separately.
    /// Both default to ON once the consultant is on (stored as "off" flags so the default is on).
    var healthOn = true { didSet { if !loading { save("healthOff", !healthOn) } } }
    /// "Get AI feedback automatically each day": off by default. Only Pro people get the automatic call
    /// (free people have 5 AI messages a month, so they use the button).
    var autoDaily = false { didSet { if !loading { save("autoAI", autoDaily) } } }
    /// Show the "Share a summary?" sheet before each manual send. On by default.
    var askBeforeSend = true { didSet { if !loading { save("noAsk", !askBeforeSend) } } }
    var roadmapOn = true { didSet { if !loading { save("roadmapOff", !roadmapOn) } } }

    private init() {
        reload()
        // A profile switch changes "current_profile_id": load that profile's own switches.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if (ActiveProfile.id?.uuidString ?? "none") != self.pid { self.reload() }
            }
        }
    }

    private func key(_ name: String) -> String { "dailyConsultant_\(name)_\(pid)" }
    private func save(_ name: String, _ v: Bool) { UserDefaults.standard.set(v, forKey: key(name)) }
    private func read(_ name: String) -> Bool { UserDefaults.standard.bool(forKey: key(name)) }

    /// Load the switches of the active profile. Call on appear and when the profile changes.
    func reload() {
        let newPid = ActiveProfile.id?.uuidString ?? "none"
        loading = true
        pid = newPid
        isOn = read("on"); aiChoice = read("ai"); explainerSeen = read("seen")
        shareCondition = read("cond"); shareCycle = read("cycle")
        reminderOn = read("remind"); weeklyOn = read("weekly")
        healthOn = !read("healthOff"); roadmapOn = !read("roadmapOff")
        autoDaily = read("autoAI"); askBeforeSend = !read("noAsk")
        reminderMinutes = (UserDefaults.standard.object(forKey: key("remindAt")) as? Int) ?? 8 * 60
        loading = false
        syncNotifications()
    }

    // MARK: Mode

    /// AI is used only when: the feature is on, the person chose AI, the app ships AI,
    /// and the shared consent is still on (turning off "Allow External AI" switches this to rules).
    func aiActive(consent: Bool) -> Bool {
        isOn && aiChoice && OnDeviceCoach.isAvailable   // Apple Intelligence on this iPhone only: no cloud, no consent needed
    }

    func modeText(consent: Bool) -> String {
        aiActive(consent: consent) ? Tr.t("AI feedback") : Tr.t("Rule-based (private, offline)")
    }

    // MARK: Explainer answers

    func chooseAllow(appState: AppState) {
        appState.hasConsentedToExternalAI = true
        aiChoice = true
        explainerSeen = true
        isOn = true
    }

    func chooseRulesOnly() {
        aiChoice = false
        explainerSeen = true
        isOn = true
    }

    // MARK: Reminders (no health data inside a notification)

    func setReminder(_ on: Bool) {
        if on {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        reminderOn = on
    }

    func setWeekly(_ on: Bool) {
        if on {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        weeklyOn = on
    }

    func syncNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.morningID, Self.weeklyID])
        // Backlog NC 12 A (Emin, Dec 26): the daily feedback is inside the one morning notification
        // ("Sabahın xeyir"), which comes after you wake. The reminder switch and time still decide it.
        Task { await MorningBundle.schedule(at: nil) }
        guard isOn else { return }
        // Backlog NC 13 A: one week notification. When "Weekly review" is on, that one carries the
        // consultant's week too; otherwise this one is the week notification.
        let weeklyReviewOn = NotificationEvents.storedProfile().map {
            NotificationManager.shared.isCategoryEnabled(.weeklyDigest, profile: $0)
        } ?? false
        if weeklyOn, !weeklyReviewOn {
            var c = DateComponents(); c.weekday = 1; c.hour = 18; c.minute = 0   // Sunday evening
            schedule(id: Self.weeklyID, comps: c, body: Tr.t("Your week in short is ready."))
        }
    }

    private func schedule(id: String, comps: DateComponents, body: String) {
        let content = UNMutableNotificationContent()
        content.title = "Paya"
        content.body = body
        content.sound = .default
        content.threadIdentifier = "daily_consultant"
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

// MARK: - The switch (Settings and the Health header card both use this)

struct DailyConsultantSwitch: View {
    @State private var model = DailyConsultant.shared
    @State private var showExplainer = false

    var body: some View {
        Toggle(isOn: Binding(
            get: { model.isOn },
            set: { new in
                if new && !model.explainerSeen { showExplainer = true } else { model.isOn = new }
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Daily health consultant", systemImage: "heart.text.square")
                Text("One short, friendly note a day from your own numbers. Estimate, not medical.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Pulse.positive)
        .frame(minHeight: 44)
        .sheet(isPresented: $showExplainer) { DailyConsultantExplainerSheet() }
        .onAppear { model.reload() }
    }
}

// MARK: - First time: what it does, what is shared

struct DailyConsultantExplainerSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    private let model = DailyConsultant.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your daily health consultant")
                        .font(.pulse(.title))
                        .foregroundColor(Pulse.textPrimary)
                    point("sun.max", "Each day a small team of experts gives you short notes: a nutritionist, a strength coach, a sleep and recovery coach, a wellness note and a habit coach. You also get one thing to do today, a weekly summary and a gym roadmap.")
                    point("lock.shield", "Paya looks at rounded totals only: sleep, steps, water, food, training, your wristband or watch signals compared with your own normal, and training totals with standard exercise names for the roadmap. No name, no dates, no raw logs, no custom names.")
                    if FeatureFlags.externalAI {
                        point("sparkles", "AI feedback is written by Google Gemini through Paya's secure server. If you choose Not now, Paya writes the note on your phone and nothing leaves it.")
                    } else {
                        point("iphone", "Paya writes the note on your phone. Nothing leaves it.")
                    }
                    point("stethoscope", "Estimate, not medical. It never replaces your doctor.")
                    if FeatureFlags.externalAI && !appState.hasConsentedToExternalAI {
                        Text(verbatim: AIConsentText.message(detail: Tr.t("Only rounded totals are sent: sleep, steps, water, protein, calories, training minutes, energy, recovery band, wristband signals versus your own normal, and for the roadmap training totals with standard exercise names. No names, dates or raw logs.")))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if FeatureFlags.externalAI {
                        Button {
                            model.chooseAllow(appState: appState); dismiss()
                        } label: {
                            Text("Allow AI feedback")
                                .font(.pulse(size: 17, weight: .semibold))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Pulse.ai, in: Capsule())
                        }
                        Button {
                            model.chooseRulesOnly(); dismiss()
                        } label: {
                            Text("Not now, keep it private")
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.aiText)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                    } else {
                        Button {
                            model.chooseRulesOnly(); dismiss()
                        } label: {
                            Text("Turn on")
                                .font(.pulse(size: 17, weight: .semibold))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Pulse.ai, in: Capsule())
                        }
                    }
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }.frame(minHeight: 44)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func point(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 28)
            Text(text)
                .font(.pulse(.body))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Settings rows (inside the Coaching section)

struct DailyConsultantSettingsRows: View {
    @Environment(AppState.self) private var appState
    @State private var model = DailyConsultant.shared
    @State private var showExplainer = false
    @State private var showShares = false
    @State private var showTest = false

    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: model.reminderMinutes / 60, minute: model.reminderMinutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                model.reminderMinutes = (c.hour ?? 8) * 60 + (c.minute ?? 0)
            }
        )
    }

    var body: some View {
        DailyConsultantSwitch()
        // Dec 26 (Emin: "səhər xülasəsi tapa bilmirəm"): the Morning brief switch was hidden until the
        // consultant switch above was on. It now always shows here.
        MorningBriefSettingsRows()
        if model.isOn {
            HStack {
                Text("Mode")
                Spacer()
                Text(verbatim: model.modeText(consent: appState.hasConsentedToExternalAI))
                    .foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.trailing)
            }
            .font(.pulse(.bodySm))
            .frame(minHeight: 44)
            if FeatureFlags.externalAI && !model.aiActive(consent: appState.hasConsentedToExternalAI) {
                Button("Turn on AI feedback") { showExplainer = true }
                    .frame(minHeight: 44)
                    .sheet(isPresented: $showExplainer) { DailyConsultantExplainerSheet() }
            }
            Toggle("Morning reminder", isOn: Binding(get: { model.reminderOn }, set: { model.setReminder($0) }))
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            if model.reminderOn {
                DatePicker("Reminder time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    .frame(minHeight: 44)
            }
            Toggle("Sunday week summary", isOn: Binding(get: { model.weeklyOn }, set: { model.setWeekly($0) }))
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            Group {
                Toggle("Health feedback", isOn: Binding(get: { model.healthOn }, set: { model.healthOn = $0 }))
                    .tint(Pulse.positive)
                    .frame(minHeight: 44)
                Toggle("Gym roadmap", isOn: Binding(get: { model.roadmapOn }, set: { model.roadmapOn = $0 }))
                    .tint(Pulse.positive)
                    .frame(minHeight: 44)
                if PurchaseManager.shared.isPro {
                    Toggle(isOn: Binding(get: { model.autoDaily }, set: { model.autoDaily = $0 })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Get AI feedback automatically each day")
                            Text("Uses one AI message a day. Off by default.")
                                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .tint(Pulse.positive)
                    .frame(minHeight: 44)
                } else {
                    Text("Free plan: 5 AI messages a month. Use the Get AI feedback now button when you want one.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle("Ask me before each send", isOn: Binding(get: { model.askBeforeSend }, set: { model.askBeforeSend = $0 }))
                    .tint(Pulse.positive)
                    .frame(minHeight: 44)
                Button("Test AI connection") { showTest = true }
                    .frame(minHeight: 44)
                    .sheet(isPresented: $showTest) { AIConnectionTestSheet() }
            }
            if appState.flareEngineEnabled {
                Toggle(isOn: Binding(get: { model.shareCondition }, set: { model.shareCondition = $0 })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tell the consultant I live with a long-term condition")
                        Text("Only a yes, never the name. It makes the advice gentler on hard days.")
                            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            }
            if appState.profile.sexRaw == "female" {
                Toggle(isOn: Binding(get: { model.shareCycle }, set: { model.shareCycle = $0 })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use my cycle phase")
                        Text("Reads Apple Health. Only the phase name is used.")
                            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            }
            Button { showShares = true } label: {
                HStack { Text("What Paya shares"); Spacer(); Image(systemName: "chevron.right").font(.pulse(.caption)) }
                    .frame(minHeight: 44)
            }
            .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        }
    }
}
