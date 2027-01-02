import SwiftUI
import SwiftData

// Adaptive layer UI: first-run setup, "Paya səni necə tanıyır", Home slot cards, developer persona switch.
// Logic lives in AdaptiveCore.swift (pure, self-checked).

// MARK: - Shared state helpers

/// Text for an English source string: remote copy if the config has one, else the catalog.
@MainActor func rt(_ key: String) -> String { RemoteConfig.override(key) ?? Tr.t(key) }


enum AdaptiveState {
    static let inviteDismissKey = "adaptive_invite_dismissals_v1"
    static let inviteShownKey = "adaptive_invite_shown_v1"
    static let lessonDayKey = "adaptive_lesson_day_v1"

    static var inviteDismissals: Int { UserDefaults.standard.integer(forKey: inviteDismissKey) }
    static func dismissInvite() {
        UserDefaults.standard.set(inviteDismissals + 1, forKey: inviteDismissKey)
        BehaviourLog.record("dismissed", "dataInvite")
    }
    static func markInviteShown() { UserDefaults.standard.set(Date(), forKey: inviteShownKey) }
    static var inviteShownLast7Days: Bool {
        guard let d = UserDefaults.standard.object(forKey: inviteShownKey) as? Date else { return false }
        return Date().timeIntervalSince(d) < 7 * 86_400
    }
    static func lessonShownToday() -> Bool {
        (UserDefaults.standard.string(forKey: lessonDayKey) ?? "") == dayKey(Date()) + ":done"
    }
    static func markLessonDone() { UserDefaults.standard.set(dayKey(Date()) + ":done", forKey: lessonDayKey) }
    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    static func resetAll() {
        LearnedRules.resetAll()
        UserDefaults.standard.removeObject(forKey: inviteDismissKey)
        UserDefaults.standard.removeObject(forKey: inviteShownKey)
    }
}

// MARK: - First-run setup (6 screens, each skippable)

struct AdaptiveSetupView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    var onFinish: () -> Void

    @State private var step = 0
    @State private var draft = AdaptiveProfile()
    @State private var loaded = false
    private let total = 6

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step + 1), total: Double(total))
                    .tint(Pulse.ai)
                    .padding(.horizontal, 20).padding(.top, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch step {
                        case 0: goalStep
                        case 1: levelStep
                        case 2: daysStep
                        case 3: whereStep
                        case 4: dataStep
                        default: summaryStep
                        }
                    }
                    .padding(20)
                }
                bottomBar
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if step < total - 1 {
                        Button(Tr.t("Skip")) { advance() }
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .onAppear { prefill() }
    }

    // Pre-fill from what Paya already knows, so nobody starts from a blank form.
    private func prefill() {
        guard !loaded else { return }
        loaded = true
        if let existing = AdaptiveStore.loadReal() { draft = existing }
        draft.days = appState.profile.trainingDays
        if AdaptiveStore.loadReal() == nil, BiometricStore.shared.sourcesDetected.contains(.fitbit) {
            draft.fitbit = true      // never switch off a source that is already delivering data
        }
        if let p = ProfileStore.current(context: modelContext) {
            switch p.goal {
            case .strength: draft.goal = .strength
            case .hypertrophy: draft.goal = .muscle
            case .fatLoss: draft.goal = .cut
            default: draft.goal = .healthy
            }
            draft.level = AdaptiveLevel(rawValue: p.experienceLevel.rawValue) ?? .beginner
            switch p.equipmentAccess {
            case .fullGym: draft.location = .gym
            case .homeDumbbells: draft.location = .dumbbells
            case .bodyweightOnly: draft.location = .bodyweight
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button(Tr.t("Back")) { withAnimation { step -= 1 } }
                    .frame(minWidth: 80, minHeight: 50)
            }
            Button {
                if step == total - 1 { finish() } else { advance() }
            } label: {
                Text(verbatim: step == total - 1 ? Tr.t("Start") : Tr.t("Next"))
                    .font(.pulse(size: 17, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Pulse.ai)
                    .foregroundColor(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
    }

    private func advance() { withAnimation { step = min(step + 1, total - 1) } }

    private func finish() {
        var p = draft
        p.setupDone = true
        if AdaptiveStore.loadReal() == nil { p.createdAt = Date() }
        AdaptiveStore.saveReal(p)
        Task { await BiometricStore.shared.loadHistory() }
        // Write back to the training plan so the program follows what was chosen.
        appState.profile.trainingDays = p.days
        if let prof = ProfileStore.current(context: modelContext) {
            switch p.goal {
            case .strength: prof.goal = .strength
            case .muscle: prof.goal = .hypertrophy
            case .cut: prof.goal = .fatLoss
            case .healthy: prof.goal = .stayFit
            }
            prof.experienceLevel = ExperienceLevel(rawValue: p.level.rawValue) ?? prof.experienceLevel
            switch p.location {
            case .gym: prof.equipmentAccess = .fullGym
            case .dumbbells: prof.equipmentAccess = .homeDumbbells
            case .bodyweight: prof.equipmentAccess = .bodyweightOnly
            }
            try? modelContext.save()
        }
        appState.dataRefreshTrigger = UUID()
        onFinish()
    }

    // MARK: Steps

    private func title(_ t: String, _ sub: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: Tr.t(t)).font(.pulse(size: 26, weight: .bold)).foregroundColor(Pulse.textPrimary)
            if let sub { Text(verbatim: Tr.t(sub)).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary) }
        }
    }

    private func choice(_ label: String, selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            HStack {
                Text(verbatim: Tr.t(label)).font(.pulse(size: 17, weight: .semibold))
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.ai) }
            }
            .foregroundColor(Pulse.textPrimary)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(selected ? Pulse.ai.opacity(0.14) : Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? Pulse.ai : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("What is your goal?", "Paya adapts targets and the daily call to it.")
            choice("Get stronger", selected: draft.goal == .strength) { draft.goal = .strength }
            choice("Build muscle", selected: draft.goal == .muscle) { draft.goal = .muscle }
            choice("Lose weight", selected: draft.goal == .cut) { draft.goal = .cut }
            choice("Stay healthy and active", selected: draft.goal == .healthy) { draft.goal = .healthy }
        }
    }
    private var levelStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("How long have you trained?", "This sets workout size and how much Paya explains.")
            choice("I am just starting", selected: draft.level == .beginner) { draft.level = .beginner }
            choice("1–3 years", selected: draft.level == .intermediate) { draft.level = .intermediate }
            choice("More than 3 years", selected: draft.level == .advanced) { draft.level = .advanced }
        }
    }
    private let weekdayOrder: [(Int, String)] = [(2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat"), (1, "Sun")]
    private var daysStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title("Which days can you train?", "Pick the days and how long you have.")
            HStack(spacing: 6) {
                ForEach(weekdayOrder, id: \.0) { d, label in
                    let on = draft.days.contains(d)
                    Button {
                        Haptics.select()
                        if on { draft.days.removeAll { $0 == d } } else { draft.days.append(d) }
                    } label: {
                        Text(verbatim: Tr.t(label)).font(.pulse(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(on ? Pulse.ai : Pulse.surfaceFallback)
                            .foregroundColor(on ? .white : Pulse.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                ForEach([30, 45, 60, 90], id: \.self) { m in
                    Button { Haptics.select(); draft.minutes = m } label: {
                        Text(verbatim: "\(m) " + Tr.t("min")).font(.pulse(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(draft.minutes == m ? Pulse.ai : Pulse.surfaceFallback)
                            .foregroundColor(draft.minutes == m ? .white : Pulse.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.plain)
                }
            }
            Text(verbatim: splitLine).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
        }
    }
    private var splitLine: String {
        let n = draft.days.count
        switch n {
        case 0: return Tr.t("Pick at least two days.")
        case 1, 2: return Tr.t("Full body each session.")
        case 3: return Tr.t("Three sessions: full body or push / pull / legs.")
        case 4: return Tr.t("Four sessions: upper / lower twice a week.")
        default: return Tr.t("Five or more sessions: a split with one body area each day.")
        }
    }
    private var whereStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Where do you train?")
            choice("At the gym", selected: draft.location == .gym) { draft.location = .gym }
            choice("At home with dumbbells", selected: draft.location == .dumbbells) { draft.location = .dumbbells }
            choice("At home, no equipment", selected: draft.location == .bodyweight) { draft.location = .bodyweight }
            Text(verbatim: Tr.t("Pain or a condition to watch?")).font(.pulse(size: 17, weight: .bold)).padding(.top, 8)
            choice("No", selected: !draft.trackFlare) { draft.trackFlare = false }
            choice("Yes, I want to track it", selected: draft.trackFlare) { draft.trackFlare = true }
        }
    }
    private var dataStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Your data", "Connected data makes the daily call sharper.")
            Toggle(Tr.t("Apple Health"), isOn: $draft.appleHealth).frame(minHeight: 48)
                .onChange(of: draft.appleHealth) { _, _ in SourcePrefs.markExplicitChoice() }
            Toggle(Tr.t("Fitbit"), isOn: $draft.fitbit).frame(minHeight: 48)
                .onChange(of: draft.fitbit) { _, _ in SourcePrefs.markExplicitChoice() }
            Text(verbatim: Tr.t("Do you log food?")).font(.pulse(size: 17, weight: .bold)).padding(.top, 8)
            choice("Every day", selected: draft.food == .daily) { draft.food = .daily }
            choice("Sometimes", selected: draft.food == .sometimes) { draft.food = .sometimes }
            choice("No", selected: draft.food == .never) { draft.food = .never }
            Text(verbatim: Tr.t("Your data stays on this phone. AI sees only what the preview shows, and only if you turn it on."))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
        }
    }
    private var summaryStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title("Your plan")
            VStack(alignment: .leading, spacing: 10) {
                summaryRow("target", Tr.t(goalName(draft.goal)))
                summaryRow("calendar", Tr.f("%lld sessions a week, %lld min", draft.days.count, draft.minutes))
                summaryRow("mappin.and.ellipse", Tr.t(locName(draft.location)))
                summaryRow("sparkles", Tr.t("Each morning Paya makes one call for the day from your sleep, recovery and training. You can always override it."))
            }
            .padding(16).background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: 16))
            HStack(spacing: 8) {
                Image(systemName: "brain.head.profile").foregroundColor(Pulse.ai)
                Text(verbatim: Tr.t("Paya is learning. In the first week it uses only what you told it.")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }
        }
    }
    private func summaryRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundColor(Pulse.ai).frame(width: 24)
            Text(verbatim: text).font(.pulse(size: 16)).foregroundColor(Pulse.textPrimary)
        }
    }
}

func goalName(_ g: AdaptiveGoal) -> String {
    switch g { case .strength: return "Get stronger"; case .muscle: return "Build muscle"
    case .cut: return "Lose weight"; case .healthy: return "Stay healthy and active" }
}
func levelName(_ l: AdaptiveLevel) -> String {
    switch l { case .beginner: return "I am just starting"; case .intermediate: return "1–3 years"; case .advanced: return "More than 3 years" }
}
func locName(_ l: TrainLocation) -> String {
    switch l { case .gym: return "At the gym"; case .dumbbells: return "At home with dumbbells"; case .bodyweight: return "At home, no equipment" }
}

// MARK: - "What Paya learned" (tile grid, option B "Plitələr", Dec 23)

struct KnowsYouView: View {
    @State private var rules = LearnedRules.all()
    @State private var profile = AdaptiveStore.loadReal() ?? AdaptiveProfile()
    @State private var confirmReset = false
    @State private var showRules = false
    @State private var learnDays = 0
    @State private var origins: [BiometricType: BiometricStore.SignalOrigin] = [:]
    var onChanged: () -> Void = {}

    private static let allTypes: [BiometricType] = [.restingHR, .hrv, .sleepHours, .sleepDeep, .sleepREM, .respiratoryRate,
                                                    .bloodOxygen, .steps, .activeEnergy, .weight, .wristTemp, .walkingSteadiness]
    private var activeCount: Int { rules.filter { !$0.undone }.count }
    private var undoneCount: Int { rules.filter { $0.undone }.count }
    private var learnProgress: Double { Double(learnDays) / Double(LearningProgress.fullDays) }
    private var learnColor: Color { learnDays >= LearningProgress.fullDays ? HS.good : HS.warn }
    private let cols = [GridItem(.flexible(), spacing: HomeSpace.gridGap), GridItem(.flexible(), spacing: HomeSpace.gridGap)]

    var body: some View {
        HSSheet(title: Tr.t("What Paya learned")) {
            LazyVGrid(columns: cols, spacing: HomeSpace.gridGap) {
                // Learning: days of data out of 14 (same count as the learning ring on scores).
                KnowsTile(label: DeepL10n.t("Learning", az: "Öyrənir", tr: "Öğreniyor", ru: "Учится"),
                          value: "\(learnDays)/\(LearningProgress.fullDays)",
                          caption: DeepL10n.t("days of data", az: "gün məlumat", tr: "gün veri", ru: "дней данных"),
                          bar: learnProgress, barColor: learnColor)

                // Rules: active and undone; tap shows the rule cards.
                Button { Haptics.select(); withAnimation(Pulse.Motion.micro) { showRules.toggle() } } label: {
                    KnowsTile(label: DeepL10n.t("Rules", az: "Qaydalar", tr: "Kurallar", ru: "Правила"),
                              value: "\(activeCount)",
                              caption: DeepL10n.t("active", az: "aktiv", tr: "aktif", ru: "активно") + " · \(undoneCount) "
                                + DeepL10n.t("undone", az: "geri alınıb", tr: "geri alındı", ru: "отменено"),
                              chevron: showRules ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(PulsePress())

                // Sources: On/Off and the signals each one gives; tap toggles.
                Button { Haptics.select(); SourcePrefs.markExplicitChoice(); profile.appleHealth.toggle() } label: {
                    KnowsTile(label: Tr.t("Apple Health"), value: onOff(profile.appleHealth),
                              valueColor: profile.appleHealth ? HS.good : HS.tx3,
                              caption: signals(for: nil), icon: "heart.fill", iconTint: HS.bad)
                }
                .buttonStyle(PulsePress())
                Button { Haptics.select(); SourcePrefs.markExplicitChoice(); profile.fitbit.toggle() } label: {
                    KnowsTile(label: Tr.t("Fitbit"), value: onOff(profile.fitbit),
                              valueColor: profile.fitbit ? HS.good : HS.tx3,
                              caption: signals(for: .fitbit), icon: "figure.walk", iconTint: HS.teal)
                }
                .buttonStyle(PulsePress())

                // About you: same pickers and toggle as before.
                Menu {
                    Picker(Tr.t("Goal"), selection: $profile.goal) {
                        ForEach(AdaptiveGoal.allCases, id: \.self) { Text(verbatim: Tr.t(goalName($0))).tag($0) }
                    }
                } label: {
                    KnowsTile(label: Tr.t("Goal"), value: Tr.t(goalName(profile.goal)), small: true, chevron: "chevron.up.chevron.down")
                }
                Menu {
                    Picker(Tr.t("Experience"), selection: $profile.level) {
                        ForEach(AdaptiveLevel.allCases, id: \.self) { Text(verbatim: Tr.t(levelName($0))).tag($0) }
                    }
                } label: {
                    KnowsTile(label: Tr.t("Experience"), value: Tr.t(levelName(profile.level)), small: true, chevron: "chevron.up.chevron.down")
                }
                Button { Haptics.select(); profile.trackFlare.toggle() } label: {
                    KnowsTile(label: Tr.t("Track pain or a condition"), value: onOff(profile.trackFlare),
                              valueColor: profile.trackFlare ? HS.good : HS.tx3, small: true)
                }
                .buttonStyle(PulsePress())
                Menu {
                    Picker(Tr.t("Food logging"), selection: $profile.food) {
                        Text(verbatim: Tr.t("Every day")).tag(FoodLogging.daily)
                        Text(verbatim: Tr.t("Sometimes")).tag(FoodLogging.sometimes)
                        Text(verbatim: Tr.t("No")).tag(FoodLogging.never)
                    }
                } label: {
                    KnowsTile(label: Tr.t("Food logging"), value: foodName(profile.food), small: true, chevron: "chevron.up.chevron.down")
                }
            }

            if showRules { rulesList.transition(.opacity) }

            // Reset (red, with confirm) and the safety line.
            Button { Haptics.select(); confirmReset = true } label: {
                Text(verbatim: Tr.t("Reset everything Paya learned"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(HS.bad)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(HS.card))
            }
            .buttonStyle(PulsePress())
            .padding(.top, 6)
            Text(verbatim: DeepL10n.t("Safety checks never change", az: "Təhlükəsizlik yoxlamaları dəyişmir",
                                      tr: "Güvenlik kontrolleri değişmez", ru: "Проверки безопасности не меняются"))
                .font(.pulse(size: 12)).foregroundColor(HS.tx3)
                .frame(maxWidth: .infinity)
                .accessibilityHint(Tr.t("Safety checks (flare, pain, stale data, odd weights) never change."))
        }
        .onChange(of: profile) { _, new in
            var p = new; p.setupDone = true
            if AdaptiveStore.personaName.isEmpty { AdaptiveStore.saveReal(p) }
            Task { await BiometricStore.shared.loadHistory(); await loadLearning() }
            onChanged()
        }
        .confirmationDialog(Tr.t("Reset everything Paya learned"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(Tr.t("Reset"), role: .destructive) {
                AdaptiveState.resetAll(); BehaviourLog.clear(); rules = []; onChanged()
            }
        }
        .task { await loadLearning() }
    }

    // MARK: Rule cards (observation, evidence, change / Undone, Undo)

    @ViewBuilder private var rulesList: some View {
        if rules.isEmpty {
            // Empty state: one short line with the learning bar.
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: DeepL10n.t("Nothing yet · max 1 change a week", az: "Hələ yoxdur · həftədə ən çox 1 dəyişiklik",
                                          tr: "Henüz yok · haftada en fazla 1 değişiklik", ru: "Пока нет · не больше 1 изменения в неделю"))
                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(HS.tx2)
                KnowsBar(progress: learnProgress, color: learnColor)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HS.card))
        } else {
            HSList {
                ForEach(Array(rules.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { HSDivider() }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: Tr.t(r.observation))
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: r.evidenceN.map { Tr.f(r.evidence, $0) } ?? Tr.t(r.evidence))
                            .font(.pulse(size: 13)).foregroundColor(HS.tx2)
                        HStack(spacing: 8) {
                            Text(verbatim: r.undone ? Tr.t("Undone") : Tr.t(r.change))
                                .font(.pulse(size: 14, weight: .semibold))
                                .foregroundColor(r.undone ? HS.tx3 : HS.warn)
                            Spacer(minLength: 4)
                            if !r.undone {
                                HSChip(label: Tr.t("Undo"), color: HS.accent) {
                                    LearnedRules.undo(r.id); rules = LearnedRules.all(); onChanged()
                                }
                            }
                        }
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: Helpers

    private func onOff(_ on: Bool) -> String {
        on ? DeepL10n.t("On", az: "Açıq", tr: "Açık", ru: "Вкл")
           : DeepL10n.t("Off", az: "Bağlı", tr: "Kapalı", ru: "Выкл")
    }

    private func foodName(_ f: FoodLogging) -> String {
        switch f {
        case .daily: return Tr.t("Every day")
        case .sometimes: return Tr.t("Sometimes")
        case .never: return Tr.t("No")
        }
    }

    /// Signals a source gives: read from the newest sample of each signal (`signalOrigins`).
    /// `nil` = Apple Health (everything arrives through it). Falls back to what Paya reads from it.
    private func signals(for source: BiometricSource?) -> String {
        let sleep = DeepL10n.t("sleep", az: "yuxu", tr: "uyku", ru: "сон")
        let pulse = DeepL10n.t("pulse", az: "nəbz", tr: "nabız", ru: "пульс")
        let steps = DeepL10n.t("steps", az: "addım", tr: "adım", ru: "шаги")
        let weight = DeepL10n.t("weight", az: "çəki", tr: "kilo", ru: "вес")
        let groups: [(String, [BiometricType])] = [
            (sleep, [.sleepHours]), (pulse, [.restingHR, .hrv]), (steps, [.steps]), (weight, [.weight])
        ]
        let found = groups.filter { g in
            g.1.contains { (t: BiometricType) -> Bool in
                guard let o = origins[t] else { return false }
                return source == nil || o.source == source
            }
        }.map { $0.0 }
        if !found.isEmpty { return found.prefix(3).joined(separator: " · ") }
        // Nothing read yet: what Paya asks each source for (Fitbit shares steps, sleep, heart rate; no HRV).
        return source == .fitbit ? [steps, sleep, pulse].joined(separator: " · ")
                                 : [sleep, pulse, steps].joined(separator: " · ")
    }

    @MainActor private func loadLearning() async {
        let store = BiometricStore.shared
        if store.history.count < 20 { await store.loadHistory(daysBack: 35) }
        learnDays = LearningProgress.days(Self.allTypes, history: WhoopHistoryStore.fill(store.history))
        origins = store.signalOrigins
    }
}

/// One tile of "What Paya learned": label, value, one short line, optional bar.
private struct KnowsTile: View {
    let label: String
    let value: String
    var valueColor: Color = Pulse.textPrimary
    var caption: String? = nil
    var bar: Double? = nil
    var barColor: Color = HS.warn
    var small: Bool = false
    var chevron: String? = nil
    var icon: String? = nil
    var iconTint: Color = HS.tx2

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.pulse(size: 12, weight: .semibold)).foregroundColor(iconTint) }
                Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if let chevron { Image(systemName: chevron).font(.pulse(size: 11, weight: .bold)).foregroundColor(HS.tx3) }
            }
            Text(verbatim: value)
                .font(.pulse(size: small ? 18 : 26, weight: small ? .bold : .heavy, design: .rounded))
                .foregroundColor(valueColor)
                .monospacedDigit().lineLimit(2).minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
            if let bar { KnowsBar(progress: bar, color: barColor) }
            if let caption {
                Text(verbatim: caption).font(.pulse(size: 12)).foregroundColor(HS.tx2)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HS.card))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct KnowsBar: View {
    let progress: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Pulse.ink.opacity(0.08))
                Capsule().fill(color).frame(width: g.size.width * max(0, min(1, progress)))
            }
        }
        .frame(height: 6)
    }
}

// MARK: - Home slot cards

struct AdaptiveWhyLine: View {
    let text: String
    // Dec 27 (Emin's pick 1 B): a small "Niyə?" chip under the card; the reason opens on tap
    // (it was a 2-line paragraph that was always shown). Nothing is removed: the same text, one tap away.
    @State private var open = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
                Haptics.select()
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: NCopy.t("Why?", "Niyə?"))
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.pulse(size: 11, weight: .bold))
                }
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
                .padding(.horizontal, 12).frame(minHeight: 30)
                .background(Capsule().fill(Pulse.ink.opacity(0.07)))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: Tr.t("Why am I seeing this?")))
            if open {
                Text(verbatim: rt(text))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 4)
    }
}

struct AdaptiveLessons {
    static let all: [(String, String)] = [
        ("Start lighter than you think", "Pick a weight you could lift 12 times. The last 2 reps of each set should feel hard, not impossible."),
        ("Rest between sets", "Rest 1–2 minutes between sets. Short rests make the next set weaker."),
        ("Slow down on the way down", "Lower the weight for about 2 seconds. It builds more strength than dropping it."),
        ("Breathe out on effort", "Breathe out when you push or pull, in when you return."),
        ("Sleep is training too", "Muscle grows while you sleep. Seven hours beats an extra set."),
        ("Protein with every meal", "A palm-sized serving of protein per meal makes it easy to reach your daily goal."),
        ("Soreness is normal, pain is not", "Dull soreness 1–2 days later is normal. Sharp or joint pain means stop and log it."),
        ("Add weight slowly", "When all sets feel easy two sessions in a row, add the smallest plate."),
        ("Warm up first", "Do one light set before the first heavy exercise."),
        ("One rest day is part of the plan", "Rest days are when your body adapts. Skipping them slows progress."),
        ("Write it down", "Logging each set is how Paya can tell you that you are getting stronger."),
        ("A missed day is fine", "Do the next session as planned. Do not double up."),
    ]
    static func today(_ now: Date) -> (String, String) {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: now) ?? 0
        return all[day % all.count]
    }
}

struct AdaptiveLessonCard: View {
    var onDone: () -> Void
    var body: some View {
        let l = AdaptiveLessons.today(Date())
        let remote = RemoteConfig.current.lessons.flatMap { list -> (String, String)? in
            guard !list.isEmpty else { return nil }
            let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
            let r = list[day % list.count]
            guard let t = RemoteConfig.localized(r.title), let x = RemoteConfig.localized(r.text) else { return nil }
            return (t, x)
        }
        VStack(alignment: .leading, spacing: 8) {
            Label(Tr.t("Learn today · 1 min"), systemImage: "lightbulb.fill")
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.ai)
            Text(verbatim: remote?.0 ?? Tr.t(l.0)).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
            Text(verbatim: remote?.1 ?? Tr.t(l.1)).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            Button(Tr.t("Got it")) { Haptics.light(); onDone() }
                .font(.pulse(size: 15, weight: .semibold)).frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }
}

struct AdaptiveDataInviteCard: View {
    let kind: InviteKind
    var onOpen: () -> Void
    var onDismiss: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kind == .watch ? "applewatch" : "heart.text.square.fill")
                .font(.pulse(size: 20)).foregroundColor(Pulse.recovery).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: kind == .watch ? Tr.t("Connect a watch") : Tr.t("Connect Apple Health"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: Tr.t("Your daily call gets sharper with sleep and recovery data."))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 0)
            Button(Tr.t("Connect"), action: onOpen).font(.pulse(size: 14, weight: .bold)).frame(minHeight: 44)
            Button { onDismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .foregroundColor(Pulse.textTertiary).accessibilityLabel(Tr.t("Not now"))
        }
        .pulseSurface(padding: 12)
    }
}

struct AdaptiveWindDownCard: View {
    let tomorrowTrains: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(Tr.t("Wind down"), systemImage: "moon.zzz.fill").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.recovery)
            Text(verbatim: Tr.t("Nothing more to do today. Sleep is the best recovery tool."))
                .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Text(verbatim: tomorrowTrains ? Tr.t("Tomorrow: a workout is planned.") : Tr.t("Tomorrow: rest day."))
                .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }
}

struct AdaptiveWeeklyCheckInCard: View {
    @Environment(AppState.self) private var appState
    let goal: AdaptiveGoal
    @State private var applied = false

    private var weightChange: Double? {
        let h = BiometricStore.shared.history.filter { ($0.weight ?? 0) > 0 }.sorted { $0.date > $1.date }
        let now = Date()
        let a = h.filter { now.timeIntervalSince($0.date) <= 7 * 86_400 }.compactMap(\.weight)
        let b = h.filter { now.timeIntervalSince($0.date) > 7 * 86_400 && now.timeIntervalSince($0.date) <= 14 * 86_400 }.compactMap(\.weight)
        guard a.count >= 2, b.count >= 2 else { return nil }
        return a.reduce(0, +) / Double(a.count) - b.reduce(0, +) / Double(b.count)
    }
    private var step: Int? {
        guard let c = weightChange else { return nil }
        if goal == .cut && c > -0.1 { return -100 }
        if goal == .muscle && c < 0.1 { return 100 }
        return nil
    }
    var body: some View {
        let cal = Int(appState.profile.restDayCalories)
        VStack(alignment: .leading, spacing: 8) {
            Label(Tr.t("Weekly check-in"), systemImage: "checkmark.seal.fill")
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.nutrition)
            if let s = step {
                Text(verbatim: Tr.f("Target %@ → %@ kcal", "\(cal)", "\(cal + s)"))
                    .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: goal == .cut ? Tr.t("Your weight did not drop this week.") : Tr.t("Your weight did not rise this week."))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                if applied {
                    Text(verbatim: Tr.t("Updated.")).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.positive)
                } else {
                    HStack {
                        Button(Tr.t("Change target")) {
                            appState.profile.restDayCalories += Double(s)
                            appState.profile.trainingDayCalories += Double(s)
                            applied = true; Haptics.light()
                        }.font(.pulse(size: 15, weight: .bold)).frame(minHeight: 44)
                        Button(Tr.t("Keep it")) { applied = true }.frame(minHeight: 44)
                    }
                }
            } else {
                Text(verbatim: Tr.t("Target stays the same. Your weight is moving the right way.")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }
}

struct AdaptiveFirstWeeksCard: View {
    let startedAt: Date
    var body: some View {
        let week = min(4, max(1, Int(Date().timeIntervalSince(startedAt) / (7 * 86_400)) + 1))
        VStack(alignment: .leading, spacing: 8) {
            Label(Tr.t("Your first 4 weeks"), systemImage: "flag.checkered").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
            Text(verbatim: Tr.f("Week %lld of 4", week)).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
            ProgressView(value: Double(week), total: 4).tint(Pulse.positive)
            Text(verbatim: Tr.t("Show up for your sessions. Weight and numbers come after the habit.")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }
}

// MARK: - Settings > Developer: persona switch

struct PersonaSwitchSection: View {
    @State private var persona = AdaptiveStore.personaName
    var body: some View {
        Section {
            Picker(Tr.t("Test as"), selection: $persona) {
                Text(verbatim: Tr.t("Me (real data)")).tag("")
                ForEach(Persona.allCases, id: \.rawValue) { Text(verbatim: $0.title).tag($0.rawValue) }
            }
            .onChange(of: persona) { _, v in
                AdaptiveStore.personaName = v
                NotificationCenter.default.post(name: .adaptiveChanged, object: nil)
            }
        } header: { Text(verbatim: Tr.t("Developer")) } footer: {
            Text(verbatim: Tr.t("Switches only the Today layout. Your real data is not changed."))
        }
    }
}

extension Notification.Name { static let adaptiveChanged = Notification.Name("adaptiveChanged") }

/// Workout tab: one short note that depends on who is training (beginner or cutting).
struct AdaptiveWorkoutNote: View {
    var body: some View {
        if let p = AdaptiveStore.current() {
            if p.level == .beginner {
                note("scalemass", "How to choose your weight",
                     "Start with a weight you could lift 12 times. The last 2 reps of each set should feel hard.")
            } else if p.goal == .cut {
                note("flame", "Cutting phase",
                     "Keep your heavy sets the same. Do one set fewer on small exercises.")
            }
            note("target", "Set target", AdaptiveCopy.setTarget(level: p.level))
        }
    }
    private func note(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundColor(Pulse.ai).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Tr.t(title)).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: Tr.t(text)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Progress, missed day, level-up (copy by experience)

enum AdaptiveProgress {
    struct Line { var text: String }

    /// One line about progress, worded for the person's level. nil when there is nothing true to say.
    @MainActor
    static func line(context: ModelContext, level: AdaptiveLevel) -> String? {
        let cal = Calendar.current
        let now = Date()
        guard let monthStart = cal.dateInterval(of: .month, for: now)?.start,
              let prevStart = cal.date(byAdding: .month, value: -1, to: monthStart) else { return nil }
        let pid = ActiveProfile.id
        let d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= prevStart && $0.isCompleted })
        let sessions = (try? context.fetch(d)) ?? []
        let thisMonth = sessions.filter { $0.date >= monthStart }
        if level == .beginner {
            guard !thisMonth.isEmpty else { return nil }
            return Tr.f("You did %lld workouts this month.", thisMonth.count)
        }
        // Best lift change: top working weight (or estimated max for advanced) this month vs last month.
        func best(_ list: [TrainingSession], reference: [String: Double] = [:]) -> [String: Double] {
            var out: [String: Double] = [:]
            for s in list {
                for e in s.exercises {
                    for st in e.sets where st.isCompleted && !st.isWarmUp && st.weightKg > 0 && st.reps > 0 {
                        // Typos (353 kg instead of 35.3) never count as progress.
                        if SetOutlierGuard.check(weightKg: st.weightKg, exerciseName: e.exerciseName,
                                                 previousBestKg: reference[e.exerciseName]) != nil { continue }
                        let v = level == .advanced ? st.weightKg * (1 + Double(min(st.reps, 12)) / 30) : st.weightKg
                        out[e.exerciseName] = max(out[e.exerciseName] ?? 0, v)
                    }
                }
            }
            return out
        }
        let prev = best(sessions.filter { $0.date < monthStart })
        let cur = best(thisMonth, reference: prev)
        var top: (String, Double, Double)? = nil
        for (name, v) in cur {
            guard let p = prev[name], v - p >= 1 else { continue }
            if top == nil || v - p > top!.1 - top!.2 { top = (name, v, p) }
        }
        guard let t = top else { return nil }
        if level == .advanced {
            return Tr.f("%@ estimated max: %lld → %lld kg", Tr.exercise(t.0), Int(t.2.rounded()), Int(t.1.rounded()))
        }
        return Tr.f("%@ this month: +%lld kg", Tr.exercise(t.0), Int((t.1 - t.2).rounded()))
    }

    /// Planned days that already passed this week without a workout.
    static func missedPlanned(days: [Int], done: Int, now: Date = Date()) -> Int {
        let cal = Calendar.current
        let today = cal.component(.weekday, from: now)
        // Monday-first order index
        func idx(_ wd: Int) -> Int { (wd + 5) % 7 }
        let passed = days.filter { idx($0) < idx(today) }.count
        return max(0, passed - done)
    }

    /// 8 steady weeks = at least 80% of planned sessions in each of the last 8 weeks.
    @MainActor
    static func steadyEightWeeks(context: ModelContext, planned: Int) -> Bool {
        guard planned > 0 else { return false }
        let cal = Calendar.current
        guard let start = cal.date(byAdding: .day, value: -56, to: cal.startOfDay(for: Date())) else { return false }
        let pid = ActiveProfile.id
        let d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= start && $0.isCompleted })
        let sessions = (try? context.fetch(d)) ?? []
        guard sessions.count >= 8 else { return false }
        let need = Int((Double(planned) * 0.8).rounded(.up))
        for w in 0..<8 {
            let a = cal.date(byAdding: .day, value: w * 7, to: start)!, b = cal.date(byAdding: .day, value: (w + 1) * 7, to: start)!
            if sessions.filter({ $0.date >= a && $0.date < b }).count < need { return false }
        }
        return true
    }
}

/// Under the week strip: one quiet line (grey, never red) about progress or a slid plan.
struct AdaptiveWeekNote: View {
    @Environment(\.modelContext) private var modelContext
    let profile: AdaptiveProfile
    let doneThisWeek: Int
    @State private var progress: String?

    var body: some View {
        let missed = AdaptiveProgress.missedPlanned(days: profile.days, done: doneThisWeek)
        VStack(alignment: .leading, spacing: 4) {
            if missed > 0 {
                Text(verbatim: Tr.t(AdaptiveCopy.missedDay(level: profile.level)))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            if let progress {
                Text(verbatim: progress).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
        .task { progress = AdaptiveProgress.line(context: modelContext, level: profile.level) }
    }
}

/// After 8 steady weeks Paya asks, never assumes.
struct AdaptiveLevelUpCard: View {
    @Environment(\.modelContext) private var modelContext
    let profile: AdaptiveProfile
    var onChanged: () -> Void
    @State private var show = false
    static let askedKey = "adaptive_levelup_asked_v1"

    private var next: AdaptiveLevel? {
        switch profile.level { case .beginner: return .intermediate; case .intermediate: return .advanced; case .advanced: return nil }
    }
    var body: some View {
        Group {
            if show, let n = next {
                VStack(alignment: .leading, spacing: 8) {
                    Label(Tr.t("8 steady weeks"), systemImage: "arrow.up.forward.circle.fill")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                    Text(verbatim: Tr.f("Ready to move to: %@?", Tr.t(levelName(n))))
                        .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: Tr.t("You trained steadily for 8 weeks. Bigger sessions and fewer explanations may fit you now."))
                        .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    HStack {
                        Button(Tr.t("Yes, level up")) {
                            var p = profile; p.level = n; AdaptiveStore.saveReal(p)
                            UserDefaults.standard.set(Date(), forKey: Self.askedKey); show = false; onChanged()
                        }.font(.pulse(size: 15, weight: .bold)).frame(minHeight: 44)
                        Button(Tr.t("Not now")) {
                            UserDefaults.standard.set(Date(), forKey: Self.askedKey); show = false
                        }.frame(minHeight: 44)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .pulseSurface(padding: 16)
            } else {
                // A 1 pt placeholder so the loading below runs: an empty Group never appears.
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .task {
            guard AdaptiveStore.personaName.isEmpty, next != nil else { return }
            if let last = UserDefaults.standard.object(forKey: Self.askedKey) as? Date,
               Date().timeIntervalSince(last) < 56 * 86_400 { return }
            show = AdaptiveProgress.steadyEightWeeks(context: modelContext, planned: profile.weeklyPlanned)
        }
    }
}

/// A tip chosen by the remote config for this goal and level. One tap to dismiss for good.
struct AdaptiveTipCard: View {
    let tip: RemoteTip
    var onDismiss: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles").foregroundColor(Pulse.ai).frame(width: 28)
            Text(verbatim: RemoteConfig.localized(tip.text) ?? "")
                .font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { RemoteConfig.dismissTip(tip.id); onDismiss() } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }
            .foregroundColor(Pulse.textTertiary).accessibilityLabel(Tr.t("Not now"))
        }
        .padding(.leading, 14).padding(.trailing, 2).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 0)
    }
}
