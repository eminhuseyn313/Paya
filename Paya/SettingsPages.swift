import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import CoreLocation
import UserNotifications

// Ayarlar and its inner pages, rebuilt to "Mən B · Bento" (docs/mocks/men.html:
// settings, profile, tprof, auth, devices, s_rem, s_notif, s_lang, s_data, s_ai, s_about).
// Every control the old Settings list had is still here; see docs/FIXES-23DEC.md §6.

// MARK: - Ayarlar (hub)

struct SettingsView: View {
    /// True when the caller already wraps this in a NavigationStack.
    var embedded: Bool = false
    @Environment(\.dismiss) private var dismiss
    @State private var showTrainingProfile = false

    var body: some View {
        Group {
            if embedded { hub } else { NavigationStack { hub } }
        }
    }

    private var hub: some View {
        SPage {
            SGroup {
                SLinkTile(icon: "person.crop.circle.fill", tint: Pulse.ai, title: Tr.t("Profile"),
                          sub: Tr.t("Goal, body, how Paya knows you, account")) { ProfileSettingsPage() }
                STile(icon: "figure.strengthtraining.traditional", tint: Pulse.energy, title: Tr.t("Training Profile"),
                      sub: Tr.t("Level, equipment, goal")) { showTrainingProfile = true }
                SLinkTile(icon: "person.badge.key.fill", tint: Pulse.recovery, title: Tr.t("Sign-in and account"),
                          sub: Tr.t("With Apple or by email")) { AccountSettingsPage() }
                SLinkTile(icon: "applewatch", tint: Pulse.recovery, title: Tr.t("Devices"),
                          sub: Tr.t("Apple Watch, Fitbit, heart-rate monitor")) { DevicesSettingsPage() }
                SLinkTile(icon: "alarm.fill", tint: Pulse.energy, title: Tr.t("Reminders"),
                          sub: Tr.t("Morning check-in, focus, training")) { RemindersSettingsPage() }
                SLinkTile(icon: "bell.badge.fill", tint: Pulse.warning, title: Tr.t("Notifications"),
                          sub: Tr.t("What Paya may send")) { NotificationSettingsPage() }
                SLinkTile(icon: "globe", tint: Pulse.hydration, title: Tr.t("Language"),
                          sub: Tr.t("Language and haptics")) { LanguageSettingsPage() }
                SLinkTile(icon: "lock.fill", tint: Pulse.positive, title: Tr.t("Data"),
                          sub: Tr.t("Export, backup, delete, AI, account")) { DataSettingsPage() }
                SLinkTile(icon: "info.circle.fill", tint: Pulse.textSecondary, title: Tr.t("About"),
                          sub: Tr.t("Privacy, terms, version")) { AboutSettingsPage() }
            }
        }
        .navigationTitle(Tr.t("Settings"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
        }
        .sheet(isPresented: $showTrainingProfile) { TrainingProfileView() }
    }
}

// MARK: - Profil

// Profil is "B · Bento, günlər həftə zolağı" (docs/mocks/next6.html, tab Profil, #v-p).
// Four summary tiles open small pages with exactly the controls the old list had;
// the week strip shows the real plan (TrainingDayConfig weekdays and their letters).

struct ProfileSettingsPage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var profiles: [PersonProfile] = []
    @State private var current: PersonProfile?
    @State private var showAdd = false
    @State private var newName = ""
    @State private var profileToEdit: PersonProfile?
    @State private var showKnowsYou = false
    @State private var showSetupAgain = false
    @State private var showHealthJourney = false
    @State private var showDaysManager = false
    @State private var showBodyWizard = false
    @State private var showBodyPicture = false
    /// Active rules only: the same number "What Paya learned" shows big on its Rules tile.
    @State private var rulesCount = LearnedRules.all().filter { !$0.undone }.count
    /// Monday-first. nil = rest day, "" = training day with no letter, else the day's letter.
    @State private var week: [String?] = Array(repeating: nil, count: 7)

    var body: some View {
        SPage {
            // Dec 27 (Emin's pick 3 A): one number on top (weight now → goal), the list stays below.
            if let current, current.currentWeightKg > 0 {
                SCard {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: SFormat.dec(current.currentWeightKg))
                            .font(.pulse(size: 40, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                        Text(verbatim: Tr.t("kg")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        Spacer()
                        if current.bodyWeightGoalKg > 0 {
                            Text(verbatim: NCopy.t("goal ", "hədəf ") + SFormat.dec(current.bodyWeightGoalKg))
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    Text(verbatim: current.goal.displayName)
                        .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                }
            }

            // Second profile back (Emin, Dec 24 "All three"): two people on one phone, beside separate accounts.
            SGroup(label: Tr.t("Profiles")) {
                ForEach(profiles, id: \.id) { p in
                    let active = appState.currentProfileId == p.id
                    STile(icon: "person.crop.circle.fill", tint: p.color, title: p.name.isEmpty ? Tr.t("New Profile") : p.name,
                          sub: p.goal.displayName, value: active ? Tr.t("Active") : nil, valueTint: Pulse.positive) {
                        if active { profileToEdit = p } else { select(p) }
                    }
                    .contextMenu { Button(Tr.t("Edit profile")) { profileToEdit = p } }
                }
                STile(icon: "plus", tint: Pulse.energy, title: Tr.t("Add profile")) { showAdd = true }
            }

            SGroup {
                if let current {
                    SLinkTile(icon: "person.fill", tint: Pulse.ai, title: Tr.t("Basics"),
                              sub: basicsLine(current)) {
                        ProfileBasicsPage(profile: current, commit: { commit(current) })
                    }
                    SLinkTile(icon: "figure.stand", tint: Pulse.recovery, title: Tr.t("Body"),
                              sub: bodyLine(current)) {
                        ProfileBodyPage(profile: current, commit: { commit(current) })
                    }
                    SLinkTile(icon: "fork.knife", tint: Pulse.energy, title: Tr.t("Targets"),
                              sub: targetsLine(current)) {
                        ProfileTargetsPage(profile: current, commit: { commit(current) })
                    }
                    SLinkTile(icon: "target", tint: Pulse.positive, title: Tr.t("Goal"),
                              sub: current.goal.displayName) {
                        ProfileGoalPage(profile: current, commit: { commit(current) })
                    }
                } else {
                    // No saved profile yet: the old rows still edit the in-memory profile.
                    SCard { ProfileNameRow() }
                    SCard { ProfileWeightRow() }
                    SCard { ProfileProteinRow() }
                    SCard { ProfileCalorieRows() }
                }

                bodyPictureCard

                daysCard

                if let current {
                    SLinkTile(icon: "heart.text.clipboard", tint: Pulse.vitals, title: Tr.t("Chronic condition"),
                              sub: current.hasInflammatoryCondition ? current.chronicCondition.displayName : nil,
                              value: current.hasInflammatoryCondition ? Tr.t("On") : Tr.t("Off"),
                              valueTint: current.hasInflammatoryCondition ? Pulse.vitals : Pulse.textSecondary) {
                        ProfileConditionPage(profile: current, commit: { commit(current) })
                    }
                }
                STile(icon: "brain.head.profile", tint: Pulse.ai, title: Tr.t("What Paya learned"),
                      value: "\(rulesCount)") { showKnowsYou = true }
                STile(icon: "heart.text.clipboard.fill", tint: Pulse.ai, title: Tr.t("Health Journey"),
                      sub: (current?.healthJourneyCompleted ?? false)
                        ? DeepL10n.t("Done", az: "Tamam", tr: "Tamam", ru: "Готово")
                        : DeepL10n.t("Not set up", az: "Qurulmayıb", tr: "Kurulmadı", ru: "Не настроено")) {
                    showHealthJourney = true
                }
                STile(icon: "slider.horizontal.3", tint: Pulse.hydration, title: Tr.t("Redo setup")) { showSetupAgain = true }
            }
        }
        .profileHeader(Tr.t("Profile"))
        .onAppear(perform: reload)
        .sheet(item: $profileToEdit) { p in
            ProfileEditorView(profile: p, onSaved: {
                reload()
                if appState.currentProfileId == p.id { appState.syncFromPersonProfile(p) }
            })
        }
        .alert(Tr.t("New profile"), isPresented: $showAdd) {
            TextField(Tr.t("Name"), text: $newName)
            Button(Tr.t("Cancel"), role: .cancel) { newName = "" }
            Button(Tr.t("Create")) {
                let trimmed = newName.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return }
                let p = ProfileStore.add(name: trimmed, context: modelContext)
                newName = ""
                reload()
                profileToEdit = p
            }
        }
        .sheet(isPresented: $showKnowsYou, onDismiss: { rulesCount = LearnedRules.all().filter { !$0.undone }.count }) { KnowsYouView() }
        .sheet(isPresented: $showDaysManager, onDismiss: loadWeek) {
            SessionDaysManagerView(onSave: loadWeek)
        }
        .sheet(isPresented: $showBodyWizard) { BodyPictureWizard() }
        .sheet(isPresented: $showBodyPicture) { BodyPictureSheet() }
        .fullScreenCover(isPresented: $showSetupAgain, onDismiss: reload) {
            AdaptiveSetupView { showSetupAgain = false }.environment(appState)
        }
        .fullScreenCover(isPresented: $showHealthJourney) {
            if let p = ProfileStore.current(context: modelContext) { HealthJourneyView(profile: p) }
        }
    }

    // MARK: Bədən şəklim (own body picture)

    /// Wide row: icon, title, and the two small pictures once they exist. Opens the wizard, or the picture sheet.
    private var bodyPictureCard: some View {
        let store = BodyPictureStore.shared
        return Button {
            if store.hasOwn { showBodyPicture = true } else { showBodyWizard = true }
        } label: {
            HStack(spacing: 12) {
                SIcon(symbol: "person.crop.square", tint: Pulse.energy)
                Text(verbatim: BodyPictureText.myPicture)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer(minLength: 4)
                if store.hasOwn {
                    ForEach([true, false], id: \.self) { front in
                        if let img = store.image(front: front) {
                            Image(uiImage: img).resizable().scaledToFit()
                                .frame(width: 26, height: 46)
                                .accessibilityHidden(true)
                        }
                    }
                } else {
                    Image(systemName: "plus")
                        .font(.pulse(size: 14, weight: .bold))
                        .foregroundColor(Pulse.energy)
                }
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 12, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .sTileChrome(minHeight: 56)
        }
        .buttonStyle(PulsePress())
        .bentoWide()
    }

    // MARK: Training days card

    private var trainingCount: Int { week.compactMap { $0 }.count }

    private var daysCard: some View {
        Button { showDaysManager = true } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(verbatim: Tr.t("Training days"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer(minLength: 4)
                    Text(verbatim: Tr.f("%lld days", trainingCount))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 12, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                }
                ProfileWeekStrip(week: week)
            }
            .sTileChrome(minHeight: 56)
        }
        .buttonStyle(PulsePress())
        .bentoWide()
    }

    /// Real plan: each training day card's weekday and letter (Manage Training Days).
    /// If no card has a weekday yet, the weekdays from setup show as dots.
    private func loadWeek() {
        var byWeekday: [Int: String] = [:]
        for day in TrainingDayStore.all(context: modelContext) where (1...7).contains(day.weekday) {
            if byWeekday[day.weekday] == nil { byWeekday[day.weekday] = day.code }
        }
        if byWeekday.isEmpty {
            for w in appState.profile.trainingDays where (1...7).contains(w) { byWeekday[w] = "" }
        }
        week = ProfileWeekStrip.order.map { byWeekday[$0] }
    }

    // MARK: Summary lines

    private func basicsLine(_ p: PersonProfile) -> String {
        let name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let sex = p.sexRaw == "female" ? Tr.t("Female") : Tr.t("Male")
        let parts = [name, "\(p.currentAge) \(Tr.t("years"))", sex].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    private func bodyLine(_ p: PersonProfile) -> String {
        "\(Int(p.heightCm)) \(Tr.t("cm")) · \(SFormat.dec(p.currentWeightKg)) → \(SFormat.dec(p.bodyWeightGoalKg)) \(Tr.t("kg"))"
    }

    private func targetsLine(_ p: PersonProfile) -> String {
        "\(Int(p.proteinTargetG)) \(Tr.t("g")) · \(SFormat.thousands(Int(p.trainingDayCalories))) / \(SFormat.thousands(Int(p.restDayCalories))) \(Tr.t("kcal"))"
    }

    private func reload() {
        profiles = ProfileStore.all(context: modelContext)
        current = ProfileStore.current(context: modelContext)
        rulesCount = LearnedRules.all().filter { !$0.undone }.count
        loadWeek()
    }

    private func select(_ p: PersonProfile) {
        ProfileStore.setCurrent(p)
        appState.syncFromPersonProfile(p)
        Haptics.success()
        reload()
    }

    private func commit(_ p: PersonProfile) {
        try? modelContext.save()
        appState.syncFromPersonProfile(p)
    }
}

/// Seven days, Monday first: short day name over a box. Lit box = training day with its letter.
private struct ProfileWeekStrip: View {
    static let order = [2, 3, 4, 5, 6, 7, 1]
    let week: [String?]

    var body: some View {
        let labels = ProgressC3L10n.weekdayShort
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { i in
                let code: String? = i < week.count ? week[i] : nil
                VStack(spacing: 4) {
                    Text(verbatim: i < labels.count ? labels[i] : "")
                        .font(.pulse(size: 11, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(code != nil ? Pulse.energy : Pulse.surfaceElevatedFallback)
                        if let code {
                            if code.isEmpty {
                                Circle().fill(Pulse.onFill).frame(width: 7, height: 7)
                            } else {
                                Text(verbatim: code)
                                    .font(.pulse(size: 14, weight: .heavy))
                                    .foregroundColor(Pulse.onFill)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .padding(.horizontal, 2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One title, solid bar: nothing scrolls under the header.
fileprivate extension View {
    func profileHeader(_ title: String) -> some View {
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Pulse.canvasFallback, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Rounding the old steppers used.
private enum ProfileSteps {
    static func half(_ v: Double) -> Double { (v * 2).rounded() / 2 }
    static func step5(_ v: Double) -> Double { (v / 5).rounded() * 5 }
    static func step50(_ v: Double) -> Double { (v / 50).rounded() * 50 }
}

/// Name, age, sex (writes the saved profile).
private struct ProfileBasicsPage: View {
    @Bindable var profile: PersonProfile
    let commit: () -> Void

    var body: some View {
        SPage {
            SGroup {
                SCard {
                    HStack {
                        Text(verbatim: Tr.t("Name")).font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        TextField(Tr.t("Your name"), text: $profile.name)
                            .multilineTextAlignment(.trailing)
                            .font(.pulse(size: 15, weight: .bold))
                            .submitLabel(.done)
                            .onSubmit(commit)
                    }
                    .frame(minHeight: 44)
                }
                SStepTile(title: Tr.t("Age"), value: "\(profile.currentAge) \(Tr.t("years"))",
                          canMinus: profile.currentAge > 12, canPlus: profile.currentAge < 90,
                          minus: { setAge(profile.currentAge - 1) }, plus: { setAge(profile.currentAge + 1) })
                SSegTile(title: Tr.t("Sex"), options: [("male", Tr.t("Male")), ("female", Tr.t("Female"))], selection: $profile.sexRaw)
                // Backlog S12: optional birth date, only for the star sign share card.
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: Binding(get: { profile.birthDate != nil }, set: { on in
                        profile.birthDate = on ? (Calendar.current.date(from: DateComponents(year: profile.birthYear ?? 1995, month: 6, day: 15))) : nil
                        commit()
                    })) {
                        Text(verbatim: NCopy.t("Birth date (optional)", "Doğum tarixi (istəyə bağlı)")).font(.pulse(size: 15, weight: .semibold))
                    }
                    .frame(minHeight: 44)
                    if let bd = profile.birthDate {
                        DatePicker(NCopy.t("Date", "Tarix"), selection: Binding(get: { bd }, set: { v in
                            profile.birthDate = v
                            profile.birthYear = Calendar.current.component(.year, from: v)
                            profile.age = profile.currentAge
                            commit()
                        }), in: ...Date(), displayedComponents: .date)
                        .font(.pulse(size: 15))
                        .frame(minHeight: 44)
                        Text(verbatim: NCopy.t("Used only for the star sign share card.", "Yalnız bürc paylaşım kartı üçün."))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
            }
        }
        .profileHeader(Tr.t("Basics"))
        .onChange(of: profile.sexRaw) { _, _ in commit() }
        .onDisappear(perform: commit)
    }

    private func setAge(_ a: Int) {
        let age = min(90, max(12, a))
        profile.age = age
        profile.birthYear = Calendar.current.component(.year, from: Date()) - age
        commit()
    }
}

/// Height, weight, goal weight.
private struct ProfileBodyPage: View {
    @Bindable var profile: PersonProfile
    let commit: () -> Void

    var body: some View {
        SPage {
            SGroup {
                SStepTile(title: Tr.t("Height"), value: "\(Int(profile.heightCm)) \(Tr.t("cm"))",
                          canMinus: profile.heightCm > 140, canPlus: profile.heightCm < 210,
                          minus: { profile.heightCm = max(140, profile.heightCm.rounded() - 1); commit() },
                          plus: { profile.heightCm = min(210, profile.heightCm.rounded() + 1); commit() })
                SStepTile(title: Tr.t("Weight"), value: "\(SFormat.dec(profile.currentWeightKg)) \(Tr.t("kg"))",
                          canMinus: profile.currentWeightKg > 40, canPlus: profile.currentWeightKg < 200,
                          minus: { profile.currentWeightKg = max(40, ProfileSteps.half(profile.currentWeightKg) - 0.5); commit() },
                          plus: { profile.currentWeightKg = min(200, ProfileSteps.half(profile.currentWeightKg) + 0.5); commit() })
                SStepTile(title: Tr.t("Goal weight"), value: "\(SFormat.dec(profile.bodyWeightGoalKg)) \(Tr.t("kg"))",
                          canMinus: profile.bodyWeightGoalKg > 40, canPlus: profile.bodyWeightGoalKg < 200,
                          minus: { profile.bodyWeightGoalKg = max(40, ProfileSteps.half(profile.bodyWeightGoalKg) - 0.5); commit() },
                          plus: { profile.bodyWeightGoalKg = min(200, ProfileSteps.half(profile.bodyWeightGoalKg) + 0.5); commit() })
            }
        }
        .profileHeader(Tr.t("Body"))
    }
}

/// Protein and the two calorie targets.
private struct ProfileTargetsPage: View {
    @Bindable var profile: PersonProfile
    let commit: () -> Void

    var body: some View {
        SPage {
            SGroup {
                SStepTile(title: Tr.t("Protein"), sub: Tr.t("per day"), value: "\(Int(profile.proteinTargetG)) \(Tr.t("g"))",
                          canMinus: profile.proteinTargetG > 60, canPlus: profile.proteinTargetG < 260,
                          minus: { profile.proteinTargetG = max(60, ProfileSteps.step5(profile.proteinTargetG) - 5); handSet() },
                          plus: { profile.proteinTargetG = min(260, ProfileSteps.step5(profile.proteinTargetG) + 5); handSet() })
                SStepTile(title: Tr.t("Training day"), sub: Tr.t("kcal"), value: SFormat.thousands(Int(profile.trainingDayCalories)),
                          canMinus: profile.trainingDayCalories > 1200, canPlus: profile.trainingDayCalories < 5000,
                          minus: { profile.trainingDayCalories = max(1200, ProfileSteps.step50(profile.trainingDayCalories) - 50); handSet() },
                          plus: { profile.trainingDayCalories = min(5000, ProfileSteps.step50(profile.trainingDayCalories) + 50); handSet() })
                SStepTile(title: Tr.t("Rest day"), sub: Tr.t("kcal"), value: SFormat.thousands(Int(profile.restDayCalories)),
                          canMinus: profile.restDayCalories > 1200, canPlus: profile.restDayCalories < 5000,
                          minus: { profile.restDayCalories = max(1200, ProfileSteps.step50(profile.restDayCalories) - 50); handSet() },
                          plus: { profile.restDayCalories = min(5000, ProfileSteps.step50(profile.restDayCalories) + 50); handSet() })
            }
        }
        .profileHeader(Tr.t("Targets"))
    }

    /// QA Dec 31: a target changed by hand is kept when a weight is logged (see ManualTargets).
    private func handSet() {
        ManualTargets.mark(true, profileId: profile.id)
        commit()
    }
}

/// Training goal chips, Recompute targets, Compare goals.
private struct ProfileGoalPage: View {
    @Bindable var profile: PersonProfile
    let commit: () -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var showGoalPicker = false

    var body: some View {
        SPage {
            TargetPlateCard(profile: profile, showGoals: false)   // backlog wave 6 · 4B
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: Tr.t("Training Goal"))
                    .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary).padding(.horizontal, 4)
                SChips(options: TrainingGoal.allCases.map { ($0, $0.displayName) },
                       isOn: { $0 == profile.goal },
                       tap: { setGoal($0) })
                BentoGrid {
                    SCTA(title: Tr.t("Recompute targets"), icon: "arrow.triangle.2.circlepath", primary: false) { recompute() }
                    SCTA(title: Tr.t("Compare goals"), icon: "target", primary: false) { showGoalPicker = true }
                }
            }
        }
        .profileHeader(Tr.t("Goal"))
        .sheet(isPresented: $showGoalPicker) { GoalPickerView() }
    }

    /// Same as the old goal picker: new goal, targets for it, supplements for it.
    private func setGoal(_ g: TrainingGoal) {
        let changed = profile.goal != g
        profile.goal = g
        recompute()
        if changed { UserSupplementStore.syncForGoal(g, context: modelContext) }
    }

    private func recompute() {
        let t = GoalEngine.targets(goal: profile.goal, bodyWeightKg: profile.currentWeightKg,
                                   age: profile.currentAge, heightCm: profile.heightCm, sexRaw: profile.sexRaw)
        profile.proteinTargetG = t.proteinG
        profile.trainingDayCalories = t.trainingDayCalories
        profile.restDayCalories = t.restDayCalories
        ManualTargets.mark(false, profileId: profile.id)   // QA Dec 31: automatic again, weigh-ins update them
        Haptics.medium()
        commit()
    }
}

/// Chronic condition switch and the condition menu.
private struct ProfileConditionPage: View {
    @Bindable var profile: PersonProfile
    let commit: () -> Void

    var body: some View {
        SPage {
            SGroup {
                SToggleTile(title: Tr.t("Chronic condition"), sub: Tr.t("Tracks flare risk and lowers load on flare days"),
                            isOn: $profile.hasInflammatoryCondition, tint: Pulse.vitals)
                if profile.hasInflammatoryCondition {
                    Menu {
                        ForEach(ChronicCondition.allCases) { c in
                            Button(c.displayName) { profile.chronicCondition = c; commit() }
                        }
                    } label: {
                        STileFace(icon: "heart.text.clipboard", tint: Pulse.vitals, title: Tr.t("Condition"),
                                  sub: profile.chronicCondition.displayName)
                    }
                }
            }
        }
        .profileHeader(Tr.t("Condition Tracking"))
        .onChange(of: profile.hasInflammatoryCondition) { _, _ in commit() }
    }
}

// MARK: - Giriş və hesab

struct AccountSettingsPage: View {
    var body: some View {
        SPage {
            SGroup(label: Tr.t("Account")) { AccountTiles() }
            SGroup(label: Tr.t("Cloud backup")) { SCard { CloudSyncSettingsRow() } }
        }
        .navigationTitle(Tr.t("Sign-in and account"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Local-only / signed-in account tiles with their confirmations (used on two pages).
struct AccountTiles: View {
    @State private var showSignOut = false
    @State private var showDelete = false
    @State private var showChangePassword = false
    @State private var newPassword = ""
    @State private var passwordChanged = false
    @State private var errorText: String?

    var body: some View {
        if SupabaseClient.shared.isGuestMode {
            STileFace(icon: "person.crop.circle.badge.questionmark", tint: Pulse.warning, title: Tr.t("Local-only mode"),
                      sub: Tr.t("Data is only on this device"))
            STile(icon: "person.crop.circle.badge.plus", tint: Pulse.hydration, title: Tr.t("Create Account"),
                  sub: Tr.t("Turns on cloud backup"), titleTint: Pulse.hydrationText) {
                SupabaseClient.shared.exitGuestMode()
            }
        } else {
            if let email = SupabaseClient.shared.userEmail {
                STileFace(icon: "person.crop.circle.fill", tint: Pulse.hydration, title: Tr.t("Signed in"), sub: email)
            }
            STile(icon: "key.fill", tint: Pulse.warning, title: Tr.t("Change Password")) { showChangePassword = true }
                .alert(Tr.t("Change Password"), isPresented: $showChangePassword) {
                    SecureField(Tr.t("New password (min 8 chars)"), text: $newPassword)
                    Button(Tr.t("Cancel"), role: .cancel) { newPassword = "" }
                    Button(Tr.t("Update")) {
                        let pw = newPassword
                        newPassword = ""
                        Task {
                            do { try await SupabaseClient.shared.updatePassword(newPassword: pw); passwordChanged = true }
                            catch { errorText = error.localizedDescription }
                        }
                    }
                    .disabled(newPassword.count < 8)
                } message: { Text(verbatim: Tr.t("Enter a new password for your account.")) }
                .alert(Tr.t("Password Updated"), isPresented: $passwordChanged) {
                    Button(Tr.t("OK"), role: .cancel) {}
                } message: { Text(verbatim: Tr.t("Your password has been changed successfully.")) }
            STile(icon: "rectangle.portrait.and.arrow.right", tint: Pulse.textSecondary, title: Tr.t("Sign Out")) { showSignOut = true }
                .alert(Tr.t("Sign Out"), isPresented: $showSignOut) {
                    Button(Tr.t("Cancel"), role: .cancel) {}
                    Button(Tr.t("Sign Out"), role: .destructive) { SupabaseClient.shared.signOut() }
                } message: { Text(verbatim: Tr.t("Your data stays on this device. Sign back in with the same account to keep syncing.")) }
            STile(icon: "person.crop.circle.badge.minus", tint: Pulse.critical, title: Tr.t("Delete Account"),
                  titleTint: Pulse.criticalText) { showDelete = true }
                .alert(Tr.t("Delete Account"), isPresented: $showDelete) {
                    Button(Tr.t("Cancel"), role: .cancel) {}
                    Button(Tr.t("Delete Forever"), role: .destructive) {
                        Task {
                            do { try await SupabaseClient.shared.deleteAccount() }
                            catch { errorText = error.localizedDescription }
                        }
                    }
                } message: { Text(verbatim: Tr.t("This permanently deletes your account and all data stored in the cloud. Data already on this device remains until you delete the app. This cannot be undone.")) }
                .alert(Tr.t("Account Error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                    Button(Tr.t("OK"), role: .cancel) {}
                } message: { Text(verbatim: errorText ?? Tr.t("Something went wrong.")) }
        }
    }
}

// MARK: - Cihazlar

struct DevicesSettingsPage: View {
    @State private var store = BiometricStore.shared
    @State private var syncing = false
    @State private var showConnect = false
    @State private var showHRM = false
    @State private var showWorkoutKit = false   // N13
    @State private var showGoogleHRV = false    // N24
    @AppStorage(PhoneWorkoutHR.enabledKey) private var airpodsHR = false   // N20

    private struct Device: Identifiable { let id: String; let source: BiometricSource; let signals: String; let last: Date }
    private struct Signal: Identifiable { let id: String; let name: String; let last: Date }

    /// Fresh = something arrived in the last 12 hours.
    private func fresh(_ d: Date) -> Bool { Date().timeIntervalSince(d) < 12 * 3600 }

    private static func name(_ t: BiometricType) -> String? {
        switch t {
        case .sleepHours, .sleepDeep, .sleepREM: return Tr.t("sleep")
        case .restingHR: return Tr.t("heart rate")
        case .hrv: return Tr.t("heart recovery")
        case .steps: return Tr.t("steps")
        case .activeEnergy: return Tr.t("active energy")
        case .respiratoryRate: return Tr.t("breathing")
        case .bloodOxygen: return Tr.t("oxygen")
        case .wristTemp: return Tr.t("wrist temperature")
        default: return nil
        }
    }

    private var devices: [Device] {
        var by: [BiometricSource: (names: [String], last: Date)] = [:]
        for (t, o) in store.signalOrigins {
            guard o.source != .manual, o.source != .unknown, let n = Self.name(t) else { continue }
            var cur = by[o.source] ?? ([], o.lastDate)
            if !cur.names.contains(n) { cur.names.append(n) }
            if o.lastDate > cur.last { cur.last = o.lastDate }
            by[o.source] = cur
        }
        return by.map { Device(id: $0.key.rawValue, source: $0.key, signals: $0.value.names.sorted().joined(separator: " · "), last: $0.value.last) }
            .sorted { $0.source.displayName < $1.source.displayName }
    }

    private var signals: [Signal] {
        var by: [String: Date] = [:]
        for (t, o) in store.signalOrigins {
            guard o.source != .manual, o.source != .unknown, let n = Self.name(t) else { continue }
            by[n] = max(by[n] ?? .distantPast, o.lastDate)
        }
        return by.map { Signal(id: $0.key, name: $0.key, last: $0.value) }.sorted { $0.name < $1.name }
    }

    /// Sources Apple Health shows but that have no recent signal above.
    private var otherSources: [BiometricSource] {
        let shown = Set(devices.map(\.source))
        return store.sourcesDetected.filter { !shown.contains($0) && $0 != .manual && $0 != .unknown }
            .sorted { $0.displayName < $1.displayName }
    }

    var body: some View {
        let watch = WatchSessionManager.shared
        let ble = BLEHeartRateManager.shared
        SPage {
            // S10 (Dec 24 sweep): when two devices send the same number, choose which one counts.
            if store.sourcesDetected.filter({ $0 != .manual && $0 != .unknown }).count >= 2 {
                SGroup(label: NCopy.t("Which device counts", "Hansı cihaz sayılır")) {
                    ForEach(SourcePrefs.pickable, id: \.self) { t in
                        SourcePickRow(type: t, title: Self.name(t) ?? t.rawValue,
                                      options: store.sourcesDetected.filter { $0 != .manual && $0 != .unknown }.sorted { $0.displayName < $1.displayName }) {
                            Task { await store.loadHistory(daysBack: 30) }
                        }
                    }
                }
            }
            SGroup(label: Tr.t("Wearables")) {
                ForEach(devices) { d in
                    STileFace(icon: d.source.icon, tint: fresh(d.last) ? Pulse.positive : Pulse.warning,
                              title: d.source.displayName, sub: d.signals + " · " + SFormat.ago(d.last),
                              value: fresh(d.last) ? Tr.t("Fresh") : Tr.t("Late"),
                              valueTint: fresh(d.last) ? Pulse.positive : Pulse.warning)
                }
                ForEach(otherSources, id: \.self) { s in
                    STileFace(icon: s.icon, tint: Pulse.hydration, title: s.displayName, sub: Tr.t("Detected in Apple Health"))
                }
                STile(icon: "applewatch.watchface", tint: Pulse.hydration, title: "Apple Watch", sub: watch.connectionLabel,
                      value: watch.isConnected ? Tr.t("Connected") : nil, valueTint: Pulse.positive) { showConnect = true }
                STile(icon: "plus", tint: Pulse.energy, title: Tr.t("Connect Wearable"), sub: "Apple Health") { showConnect = true }
            }

            SGroup(label: Tr.t("Your wristband")) {
                ForEach(signals) { s in
                    STileFace(title: s.name, value: SFormat.ago(s.last), valueTint: fresh(s.last) ? Pulse.positive : Pulse.warning)
                }
                if signals.isEmpty {
                    STileFace(icon: "info.circle", tint: Pulse.textSecondary, title: Tr.t("No wearable data yet"),
                              sub: Tr.t("Connect a device through Apple Health"))
                }
                SCTA(title: syncing ? Tr.t("Syncing…") : Tr.t("Sync now"), icon: "arrow.triangle.2.circlepath") {
                    guard !syncing else { return }
                    syncing = true
                    Task { await store.loadHistory(); syncing = false; Haptics.success() }
                }
            }

            SGroup {
                let connectedName: String? = { if case .connected = ble.connectionState { return ble.connectedDeviceName }; return nil }()
                STile(icon: "heart.fill", tint: Pulse.hydration, title: Tr.t("Heart Rate Monitor"),
                      sub: connectedName ?? Tr.t("Bluetooth · live heart rate in workouts"),
                      value: LiveHRManager.shared.currentBPM.map { "\($0) \(Tr.t("bpm"))" }, valueTint: Pulse.vitalsText) { showHRM = true }
            }

            SGroup(label: NCopy.t("More from your devices", "Cihazlardan daha çox")) {
                SToggleTile(title: NCopy.t("AirPods pulse in workouts", "Məşqdə AirPods nəbzi"),
                            sub: NCopy.t("AirPods Pro 3 or Powerbeats Pro 2, when no Watch is connected",
                                         "AirPods Pro 3 və ya Powerbeats Pro 2, saat qoşulu olmayanda"),
                            isOn: $airpodsHR)
                STile(icon: "figure.run", tint: Pulse.energy, title: NCopy.t("Cardio plan to Apple Watch", "Kardio planı Apple Watch-a"),
                      sub: NCopy.t("Intervals in the Workout app", "İntervallar Workout tətbiqində")) { showWorkoutKit = true }
                STile(icon: "waveform.path.ecg", tint: Pulse.recovery, title: NCopy.t("Fitbit HRV", "Fitbit nəbz dəyişkənliyi"),
                      sub: "Google Health",
                      value: GoogleHealthHRV.shared.lastHRV.map { "\(Int($0.rounded())) ms" }) { showGoogleHRV = true }
            }

            SFoot(text: Tr.t("Wearable data uses Apple Health. Heart Rate Monitor pairs directly via Bluetooth."))
        }
        .navigationTitle(Tr.t("Devices"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showConnect) { ConnectWearableView(biometrics: BiometricStore.shared) }
        .sheet(isPresented: $showHRM) { HeartRateMonitorView() }
        .sheet(isPresented: $showWorkoutKit) { WorkoutKitSendView() }
        .sheet(isPresented: $showGoogleHRV) { GoogleHealthHRVView() }
    }
}

// MARK: - Xatırlatmalar

struct RemindersSettingsPage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SmartRestCoach.enabledKey) private var smartRestNudges = true
    @State private var liveCues = LiveSetCueSettings.isEnabled
    @State private var effortCheck = SetEffortSettings.isEnabled
    @State private var showFocus = false
    private var air = AirQualityLocationMonitor.shared
    @AppStorage(NotificationManager.fuelEnabledKey) private var fuelNudge = true   // backlog U7

    private static let order = [2, 3, 4, 5, 6, 7, 1]
    private static let dayKeys = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private var reminderDays: [Bool] {
        let set = Set(TrainingDayStore.allSnapshots(context: modelContext).map(\.weekday))
        return Self.order.map { set.contains($0) }
    }

    var body: some View {
        @Bindable var state = appState
        SPage {
            SGroup(label: Tr.t("During a workout")) {
                // Jan 2 2027 (Emin's pick 12A): named for what works now until Apple approves app blocking.
                STile(icon: "moon.circle.fill", tint: Pulse.critical, title: PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved) ? Tr.t("Block Distractions") : NCopy.t("Workout Focus", "Məşq rejimi"),
                      sub: PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved)
                          ? Tr.t("Block apps during training sessions") : NCopy.t("Quiet notifications while you train", "Məşq vaxtı bildirişlər susur"),
                      value: (PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved) ? FocusModeManager.shared.isEnabled : UserDefaults.standard.bool(forKey: "paya_fitness_focus_set")) ? Tr.t("On") : Tr.t("Off"),
                      valueTint: (PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved) ? FocusModeManager.shared.isEnabled : UserDefaults.standard.bool(forKey: "paya_fitness_focus_set")) ? Pulse.positive : Pulse.textSecondary) { showFocus = true }
            }

            SGroup(label: Tr.t("Morning")) {
                SToggleTile(title: Tr.t("Morning Check-in"), sub: Tr.t("How you slept, how you feel"),
                            isOn: Binding(get: { appState.morningCheckInEnabled }, set: { appState.morningCheckInEnabled = $0 }))
            }

            SGroup(label: Tr.t("Training")) {
                SToggleTile(title: Tr.t("Training Reminders"),
                            isOn: Binding(get: { appState.profile.reminderEnabled }, set: { trainingToggle($0) }), tint: Pulse.hydration)
                SToggleTile(title: Tr.t("Smart rest nudges"), sub: Tr.t("Suggests the next set when your heart rate recovers"),
                            isOn: $smartRestNudges)
                // Backlog U6 A: one notification when you arrive at your gym on a training day.
                SToggleTile(title: NCopy.t("At the gym", "Zala gələndə"),
                            sub: GymArrival.shared.hasGym
                                ? NCopy.t("A Start button when you arrive", "Gələndə \"Başla\" düyməsi")
                                : NCopy.t("Learns your gym from 2 workouts", "Zalını 2 məşqdən öyrənir"),
                            isOn: Binding(get: { GymArrival.shared.isEnabled }, set: { GymArrival.shared.setEnabled($0) }))
                // Jan 2 2027 (Emin): "Log sets by voice" removed on his word; it crashed build 1016.
                // Backlog W3 B: the voice coach speaks only at the moments switched on here.
                NavigationLink { VoiceCoachSettingsView() } label: {
                    HStack {
                        Text(NCopy.t("Voice coach", "Səsli məşqçi")).font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(VoiceCoach.shared.anyOn ? NCopy.t("On", "Açıq") : NCopy.t("Off", "Bağlı"))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                    }
                    .frame(minHeight: 48)
                }
                .buttonStyle(.plain)
                if appState.profile.reminderEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(verbatim: Tr.t("Remind me at")).font(.pulse(size: 15, weight: .semibold))
                            Spacer()
                            DatePicker("", selection: Binding(
                                get: { appState.profile.reminderTime },
                                set: { t in
                                    appState.profile.reminderTime = t
                                    Task { await NotificationManager.shared.scheduleTrainingReminders(at: t, profile: appState.profile, context: modelContext) }
                                }), displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                        SDays(labels: Self.order.map { Tr.t(Self.dayKeys[$0]) }, on: reminderDays)
                        if !reminderDays.contains(true) {
                            Text(verbatim: Tr.t("No days configured yet")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .foregroundColor(Pulse.textPrimary)
                    .sTileChrome(minHeight: 64)
                    .bentoWide()
                }
                if appState.profile.reminderEnabled {
                    // Backlog U7 A: one food nudge 90 min before your usual workout time.
                    SToggleTile(title: NCopy.t("Food before workout", "Məşqdən əvvəl yemək"),
                                sub: NCopy.t("90 min before, once", "90 dəq əvvəl, bir dəfə"),
                                isOn: Binding(get: { fuelNudge },
                                              set: { v in
                                                  fuelNudge = v
                                                  Task { await NotificationManager.shared.scheduleTrainingReminders(at: appState.profile.reminderTime, profile: appState.profile, context: modelContext) }
                                              }))
                }
                SToggleTile(title: Tr.t("Live set cues"), sub: Tr.t("Your watch taps when you reach target reps"), isOn: $liveCues)
                SToggleTile(title: Tr.t("Set effort check"), sub: Tr.t("Apple Watch checks reps and rhythm"), isOn: $effortCheck)
            }
            .onChange(of: liveCues) { _, v in
                LiveSetCueSettings.isEnabled = v
                WatchSessionManager.shared.pushPreferences(prefersLbs: WatchSessionManager.shared.prefersLbs)
            }
            .onChange(of: effortCheck) { _, v in SetEffortSettings.isEnabled = v }

            SGroup(label: Tr.t("Focus")) {
                SToggleTile(title: Tr.t("Quiet hours"), sub: quietLabel, isOn: $state.profile.notificationsQuietHoursEnabled)
                if appState.profile.notificationsQuietHoursEnabled {
                    VStack(spacing: 4) {
                        DatePicker(Tr.t("Start"), selection: $state.profile.quietHoursStart, displayedComponents: .hourAndMinute)
                        DatePicker(Tr.t("End"), selection: $state.profile.quietHoursEnd, displayedComponents: .hourAndMinute)
                    }
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .sTileChrome(minHeight: 64)
                    .bentoWide()
                }
            }

            SGroup(label: Tr.t("Alerts")) {
                if appState.flareEngineEnabled {   // Jan 2 2027: condition-only (ConditionGate)
                    SToggleTile(title: Tr.t("Pre-flare Alerts"), sub: Tr.t("At 9:00 when a flare gets more likely"),
                                isOn: Binding(get: { appState.profile.preFlareAlertsEnabled }, set: { preFlareToggle($0) }), tint: Pulse.vitals)
                }
                SToggleTile(title: Tr.t("Air Quality Alerts"), sub: Tr.t("When you go somewhere with bad air"),
                            isOn: Binding(get: { air.isMonitoring }, set: { $0 ? air.enable() : air.disable() }))
                if air.isMonitoring && air.authorizationStatus != .authorizedAlways && air.authorizationStatus != .notDetermined {
                    SCard {
                        Text(verbatim: Tr.t("Location access is set to less than \"Always\" — open Settings app → Paya → Location to allow alerts while the app is closed."))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .navigationTitle(Tr.t("Reminders"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showFocus) { FocusModeSettingsView() }
    }

    private var quietLabel: String {
        "\(SFormat.clock(appState.profile.quietHoursStart))–\(SFormat.clock(appState.profile.quietHoursEnd))"
    }

    private func trainingToggle(_ on: Bool) {
        Task {
            if on {
                let granted = await NotificationManager.shared.requestAuthorization()
                appState.profile.reminderEnabled = granted
                if granted {
                    await NotificationManager.shared.scheduleTrainingReminders(at: appState.profile.reminderTime, profile: appState.profile, context: modelContext)
                }
            } else {
                appState.profile.reminderEnabled = false
                NotificationManager.shared.cancelAllTrainingReminders()
            }
        }
    }

    private func preFlareToggle(_ on: Bool) {
        Task {
            if on {
                appState.profile.preFlareAlertsEnabled = await NotificationManager.shared.requestAuthorization()
            } else {
                appState.profile.preFlareAlertsEnabled = false
                NotificationManager.shared.cancelPreFlareAlertForToday()
            }
        }
    }
}

// MARK: - Bildirişlər (settings)

/// The five groups in the mock; each switch turns every alert in its group on or off.
enum NotificationGroupSetting: String, CaseIterable, Identifiable {
    case workout, food, recovery, progress, brief
    var id: String { rawValue }
    var title: String {
        switch self {
        case .workout: return Tr.t("Training")
        case .food: return Tr.t("Nutrition")
        case .recovery: return Tr.t("Recovery")
        case .progress: return Tr.t("Progress")
        case .brief: return Tr.t("Morning summary")
        }
    }
    var categories: [NotificationCategory] {
        switch self {
        case .workout: return [.training, .restTimer]
        case .food: return [.meal, .supplement, .hydration, .postWorkoutNutrition]
        case .recovery: return ConditionGate.isOnNow   // Jan 2 2027: flare alerts only with condition tracking on
            ? [.recovery, .weighIn, .flareRisk, .medication, .eyeCare, .circadian]
            : [.recovery, .weighIn, .medication, .eyeCare, .circadian]
        case .progress: return [.milestone, .weeklyDigest]
        case .brief: return [.dailyBriefing]
        }
    }
}

struct NotificationSettingsPage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \NotificationRecord.createdAt, order: .reverse) private var records: [NotificationRecord]
    @State private var showCenter = false
    /// QA Dec 31: iOS has notifications switched off for Paya; the switches below would do nothing.
    @State private var systemDenied = false

    private func isOn(_ c: NotificationCategory) -> Bool { appState.profile.notificationCategoryEnabled[c.rawValue] ?? false }

    private var myRecords: Int {
        guard let pid = appState.currentProfileId else { return 0 }
        return records.filter { $0.profileId == pid }.count
    }

    var body: some View {
        let all = NotificationGroupSetting.allCases.flatMap(\.categories)
        SPage {
            // QA Dec 31: when iOS blocks Paya's notifications, say so first and offer the one way to fix it.
            if systemDenied {
                SGroup {
                    SCard {
                        Label { Text(verbatim: Tr.t("Notifications are off for Paya")) } icon: { Image(systemName: "bell.slash.fill") }
                            .font(.pulse(size: 15, weight: .semibold))
                        SCTA(title: Tr.t("Open iPhone Settings"), icon: "gearshape.fill") { openSystemNotificationSettings() }
                    }
                }
            }
            SGroup(label: Tr.t("Notification preferences")) {
                ForEach(NotificationGroupSetting.allCases) { g in
                    let on = g.categories.filter(isOn).count
                    SToggleTile(title: g.title, sub: g.categories.count > 1 ? "\(on) / \(g.categories.count)" : nil,
                                isOn: Binding(get: { on > 0 }, set: { v in
                                    for c in g.categories { appState.profile.notificationCategoryEnabled[c.rawValue] = v }
                                }))
                }
                SLinkTile(icon: "slider.horizontal.3", tint: Pulse.textSecondary, title: Tr.t("One by one"),
                          value: "\(all.filter(isOn).count) / \(all.count)") { NotificationCategoriesPage() }
            }
            .opacity(systemDenied ? 0.5 : 1)   // QA Dec 31: still editable, but plainly not in effect while iOS blocks them
            SGroup {
                STile(icon: "bell.fill", tint: Pulse.energy, title: Tr.t("Notification center"),
                      value: "\(myRecords)") { showCenter = true }
                    .disabled(appState.currentProfileId == nil)
            }
            SGroup(label: Tr.t("Move reminders")) { SCard { InactivityNudgeCard() } }
        }
        .navigationTitle(Tr.t("Notifications"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCenter) {
            if let pid = appState.currentProfileId {
                // Opened from Settings: tapping a card marks it read and closes the list.
                NotificationCenterView(profileId: pid) { _ in }
            }
        }
        // QA Dec 31: read iOS's own switch on open and again on return from iPhone Settings.
        .task { await readSystemStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await readSystemStatus() } }
        }
    }

    /// QA Dec 31: true only when the person (or iOS) said no; "not asked yet" keeps the normal page.
    private func readSystemStatus() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        systemDenied = status == .denied
    }

    private func openSystemNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
    }
}

/// Every alert type with its own switch (the old "Notification preferences" list).
struct NotificationCategoriesPage: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SPage {
            ForEach(NotificationGroupSetting.allCases) { g in
                SGroup(label: g.title) {
                    ForEach(g.categories) { c in
                        SToggleTile(title: c.displayName, isOn: Binding(
                            get: { appState.profile.notificationCategoryEnabled[c.rawValue] ?? false },
                            set: { appState.profile.notificationCategoryEnabled[c.rawValue] = $0 }))
                    }
                }
            }
        }
        .navigationTitle(Tr.t("One by one"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Dil

struct LanguageSettingsPage: View {
    @Environment(AppState.self) private var appState
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("paya_language") private var language = "system"

    private let options: [(String, String)] = [("system", "System default"), ("en", "English"), ("az", "Azərbaycanca")]   // Emin Dec 25: Turkish and Russian removed

    var body: some View {
        SPage {
            SGroup(label: Tr.t("Language")) {
                ForEach(options, id: \.0) { opt in
                    STile(icon: "globe", tint: Pulse.hydration, title: opt.0 == "system" ? Tr.t(opt.1) : opt.1,
                          trailing: language == opt.0 ? "checkmark" : nil) { setLanguage(opt.0) }
                        .accessibilityAddTraits(language == opt.0 ? .isSelected : [])
                }
            }
            SGroup {
                SToggleTile(title: Tr.t("Haptic feedback"), isOn: $hapticsEnabled)
            }
            SGroup(label: Tr.t("Weight Unit")) {
                SSegTile(options: [(false, Tr.t("kg")), (true, "lb")], selection: Binding(
                    get: { appState.profile.prefersLbs }, set: { appState.profile.prefersLbs = $0 }))
            }
        }
        .navigationTitle(Tr.t("Language"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func setLanguage(_ code: String) {
        language = code
        if code == "system" {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        }
        Haptics.select()
    }
}

// MARK: - Məlumat

struct DataSettingsPage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var pm = PurchaseManager.shared
    @State private var showDoctorReport = false
    @State private var exportedCSV = ""
    @State private var showCSV = false
    @State private var backupFile: BackupJSONFile?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var restoreMessage: String?
    @State private var showNutritionImport = false
    @State private var showDataImportHub = false   // Noop D14
    @State private var showClearConfirm = false
    @State private var showAPIKeyField = false
    @State private var apiKeyInput = ""
    @State private var showGeminiField = false
    @State private var geminiInput = ""
    @State private var showUSDAField = false
    @State private var usdaInput = ""

    var body: some View {
        SPage {
            SGroup(label: Tr.t("Export and backup")) {
                ProGate(featureName: Tr.t("Doctor Report (PDF)")) {
                    STile(icon: "doc.text.fill", tint: Pulse.critical, title: Tr.t("Doctor Report (PDF)")) { showDoctorReport = true }
                }
                // Paywall back (Dec 24): your own data export stays free (release_prep/03 item 11).
                STile(icon: "square.and.arrow.up", tint: Pulse.positive, title: Tr.t("Export Data as CSV")) {
                    exportedCSV = SettingsData.exportCSV(context: modelContext)
                    showCSV = true
                }
                STile(icon: "arrow.down.doc.fill", tint: Pulse.ai, title: Tr.t("Backup Data")) {
                    if let data = DataBackupManager.export(context: modelContext) {
                        backupFile = BackupJSONFile(data: data)
                        showExporter = true
                    }
                }
                STile(icon: "arrow.up.doc.fill", tint: Pulse.ai, title: Tr.t("Restore from Backup")) { showImporter = true }
                STile(icon: "tray.and.arrow.down.fill", tint: Pulse.nutrition, title: Tr.t("Import food log from CSV")) { showNutritionImport = true }
                STile(icon: "square.and.arrow.down.on.square", tint: Pulse.recovery, title: NoopL10n.t("Bring your data")) { showDataImportHub = true }   // Noop D14
                SCard { BaselineResetRow() }   // Noop D17
                SCard { CloudSyncSettingsRow() }
            }

            SGroup(label: Tr.t("Coach and daily advisor")) {
                SLinkTile(icon: "text.bubble.fill", tint: Pulse.ai, title: Tr.t("Daily health advisor"),
                          sub: Tr.t("Coaching comments, morning note, AI")) { ConsultantSettingsPage() }
            }

            if FeatureFlags.externalAI {
                SGroup(label: Tr.t("AI & Privacy")) {
                    SToggleTile(title: Tr.t("Allow External AI"), sub: Tr.t("Claude / Gemini. On-device AI works without this."),
                                isOn: Bindable(appState).hasConsentedToExternalAI)
                    // QA Dec 31 (App Review): pasting your own Claude / Gemini / USDA key is debug-only.
                    // Release users go through Paya's own server.
                    #if DEBUG
                    SCard { APIKeyRow(showAPIKeyField: $showAPIKeyField, apiKeyInput: $apiKeyInput) }
                    if GeminiSwitch.enabled {   // Emin Dec 25: Gemini off for now (cost)
                    SCard {
                        APIKeyRow(title: "Gemini API Key", placeholder: "AIza...", maskPrefix: "", iconColor: Color(hex: "8B5CF6"),
                                  currentValue: { appState.geminiAPIKey }, save: { appState.geminiAPIKey = $0 },
                                  getKeyURL: URL(string: "https://aistudio.google.com/apikey"),
                                  showAPIKeyField: $showGeminiField, apiKeyInput: $geminiInput)
                    }
                    }
                    SCard {
                        APIKeyRow(title: "USDA Food Database Key", placeholder: "DEMO_KEY or your own", maskPrefix: "", iconColor: Color(hex: "059669"),
                                  currentValue: { appState.usdaAPIKey }, save: { appState.usdaAPIKey = $0 },
                                  getKeyURL: URL(string: "https://api.data.gov/signup/"),
                                  showAPIKeyField: $showUSDAField, apiKeyInput: $usdaInput)
                    }
                    #endif
                }
                #if DEBUG
                SFoot(text: Tr.t("API keys stored in iOS Keychain. Claude: console.anthropic.com · Gemini (free): aistudio.google.com · USDA (free, adds government-verified whole-food data to search): api.data.gov/signup"))
                #endif
            }

            SGroup(label: Tr.t("Account")) { AccountTiles() }

            SGroup {
                if PurchaseManager.paidProEnabled {
                    SLinkTile(icon: "star.fill", tint: Pulse.ai, title: Tr.t("Paya Pro"),
                              value: pm.isPro ? "Pro" : Tr.t("Free plan"), valueTint: pm.isPro ? Pulse.positive : Pulse.textSecondary) { ProSettingsPage() }
                } else {
                    // Free launch: no plan to show, so the same page only shows the AI coach meter.
                    SLinkTile(icon: "sparkles", tint: Pulse.ai, title: Tr.t("AI coach messages")) { ProSettingsPage() }
                }
                STile(icon: "trash", tint: Pulse.critical, title: Tr.t("Clear All Data"), titleTint: Pulse.criticalText) { showClearConfirm = true }
            }
        }
        .navigationTitle(Tr.t("Data"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { apiKeyInput = appState.anthropicAPIKey }
        .alert(Tr.t("Clear All Data"), isPresented: $showClearConfirm) {
            Button(Tr.t("Cancel"), role: .cancel) {}
            Button(Tr.t("Clear"), role: .destructive) { SettingsData.clearAllData(context: modelContext) }
        } message: {
            Text(verbatim: Tr.t("This will permanently delete all sessions, nutrition logs, health logs and weight entries. This cannot be undone."))
        }
        .sheet(isPresented: $showCSV) { CSVExportSheet(csv: exportedCSV) }
        .sheet(isPresented: $showDoctorReport) { DoctorReportView() }
        .sheet(isPresented: $showNutritionImport) { NutritionImportView() }
        .sheet(isPresented: $showDataImportHub) {
            NavigationStack {
                DataImportHubView()
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { showDataImportHub = false } } }
            }
        }
        .fileExporter(isPresented: $showExporter, document: backupFile, contentType: .json,
                      defaultFilename: "Paya-Backup-\(Date().formatted(.iso8601.year().month().day()))") { _ in }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                // S-19: refuse huge files BEFORE reading them (50 MB cap).
                let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                guard fileSize <= 50_000_000, let data = try? Data(contentsOf: url) else {
                    restoreMessage = Tr.t("Couldn't read that file.")
                    return
                }
                do {
                    let count = try DataBackupManager.importBackup(data: data, context: modelContext)
                    restoreMessage = Tr.f("Restored %lld entries.", count)
                    appState.dataRefreshTrigger = UUID()
                } catch {
                    restoreMessage = Tr.t("That file doesn't look like a Paya backup — restore failed.")
                }
            case .failure:
                restoreMessage = Tr.t("Couldn't open that file.")
            }
        }
        .alert(Tr.t("Restore"), isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
            Button(Tr.t("OK"), role: .cancel) {}
        } message: { Text(verbatim: restoreMessage ?? "") }
    }
}

/// Coaching comments + the daily advisor, kept as the tested list rows.
struct ConsultantSettingsPage: View {
    var body: some View {
        List {
            Section { DailyConsultantSettingsRows() }
                .listRowBackground(Pulse.surfaceFallback)
            Section { CoachSettingsRows() }
                .listRowBackground(Pulse.surfaceFallback)
        }
        .scrollContentBackground(.hidden)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .navigationTitle(Tr.t("Daily health advisor"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Plan, AI use, restore and redeem (the old Paya Pro rows).
struct ProSettingsPage: View {
    @State private var showPaywall = false
    var body: some View {
        List {
            Section { SubscriptionSettingsRows(showPaywall: $showPaywall) }
                .listRowBackground(Pulse.surfaceFallback)
        }
        .scrollContentBackground(.hidden)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .navigationTitle(PurchaseManager.paidProEnabled ? Tr.t("Paya Pro") : Tr.t("AI coach messages"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

// MARK: - Haqqında

struct AboutSettingsPage: View {
    @State private var showWhatsNew = false
    @State private var showDiagnostics = false
    @State private var showPrivacy = false
    @State private var showTerms = false
    @State private var showCredits = false
    @State private var showLicenses = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        SPage {
            SGroup {
                STile(icon: "sparkles", tint: Pulse.energy, title: Tr.t("What's new")) { showWhatsNew = true }
                STile(icon: "stethoscope", tint: Pulse.hydration, title: Tr.t("Diagnostics")) { showDiagnostics = true }
                STileFace(icon: "number", tint: Pulse.textSecondary, title: Tr.t("App version"), value: version)
                // QA Dec 31 (App Review 2.1): the fixed "v1.0.0" tile is debug-only and shows the real version there;
                // Release users see only "App version" above (CFBundleShortVersionString + build number).
                #if DEBUG
                STileFace(icon: "app.fill", tint: Pulse.textSecondary, title: "Paya",
                          value: "v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"))
                #endif
                STile(icon: "hand.raised.fill", tint: Pulse.positive, title: Tr.t("Privacy Policy")) { showPrivacy = true }
                STile(icon: "doc.plaintext", tint: Pulse.textSecondary, title: Tr.t("Terms of Service")) { showTerms = true }
                STile(icon: "photo.on.rectangle", tint: Pulse.ai, title: Tr.t("Photo credits")) { showCredits = true }
                // Backlog H 5A: MIT notice for the 3D exercises.
                STile(icon: "doc.text.magnifyingglass", tint: Pulse.textSecondary,
                      title: DeepL10n.t("Licenses", az: "Lisenziyalar", tr: "Lisanslar", ru: "Лицензии")) { showLicenses = true }
            }
            // QA Dec 31 (App Review 2.1): "Test as Emin / Nigar / Murad" is a developer tool, not shipped in Release.
            #if DEBUG
            SGroup(label: Tr.t("Developer")) {
                SCard { PersonaSwitchSection() }
            }
            #endif
            SFoot(text: Tr.t("Paya is a fitness tracking tool, not a medical device. Recovery scores, sleep analysis, and recovery suggestions are for informational purposes only — not medical advice. Consult a healthcare professional before making changes to your routine."))
        }
        .navigationTitle(Tr.t("About"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showWhatsNew) { WhatsNewView() }
        .sheet(isPresented: $showDiagnostics) { DiagnosticsView() }
        .sheet(isPresented: $showPrivacy) { PrivacyPolicyView() }
        .sheet(isPresented: $showTerms) { TermsOfServiceView() }
        .sheet(isPresented: $showCredits) { PhotoCreditsView() }
        .sheet(isPresented: $showLicenses) { LicensesView() }
    }
}


/// S10: one number, one picker: Automatic or a device. Automatic is the old behaviour.
private struct SourcePickRow: View {
    let type: BiometricType
    let title: String
    let options: [BiometricSource]
    let changed: () -> Void
    @State private var pick: String = ""

    var body: some View {
        HStack {
            Text(verbatim: title.prefix(1).uppercased() + title.dropFirst()).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Spacer()
            Picker("", selection: $pick) {
                Text(verbatim: NCopy.t("Automatic", "Avtomatik")).tag("")
                ForEach(options, id: \.self) { o in Text(verbatim: o.displayName).tag(o.rawValue) }
            }
            .pickerStyle(.menu)
        }
        .frame(minHeight: 44)
        .onAppear { pick = SourcePrefs.preferred(type)?.rawValue ?? "" }
        .onChange(of: pick) { _, v in
            guard v != (SourcePrefs.preferred(type)?.rawValue ?? "") else { return }
            SourcePrefs.setPreferred(BiometricSource(rawValue: v), for: type)
            changed()
        }
    }
}
