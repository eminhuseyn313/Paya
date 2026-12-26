import SwiftUI
import SwiftData
import UserNotifications
import UIKit

// MARK: - Morning Brief: Home hero, the full screen, and the Settings rows
//
// Spec and expert review: docs/design/22_morning_brief_spec.md.
// Order on the screen: how you slept, how today is likely to feel (+ one "do this today" line),
// what is coming up today, food focus, the expert panel (existing consultant card, AI only through the
// existing consent / allowance / send sheet), a one-tap check-in, the footer.
// No 0-100 number. No red. 13 pt text or bigger. 44 pt targets. Built on the phone: it works offline.

// MARK: - Data for the screen

@MainActor @Observable
final class MorningBriefData {

    var loaded = false
    var stages: [(stage: SleepStage, seconds: TimeInterval)] = []
    var usualSleepHours: Double?
    var feel: FeelBand = .unknown
    var rules: DailyCoachMessage?
    var focusLine = ""
    var foodLine = ""
    var plan: DaySnapshot?
    var deload = false
    var hasCheckIn = false
    var checkInEnergy: Int?
    var sourceName: String?
    private var base = FeelInput()

    func load(context: ModelContext, appState: AppState, wake: WakeResult) async {
        await SleepStagesStore.shared.load(daysBack: 30)
        let nights = SleepStagesStore.shared.nights
        let end = wake.main?.end
        let night = nights.first { n in end.map { abs(n.bedEnd.timeIntervalSince($0)) < 3 * 3600 } ?? false }
        if let night, night.hasStages {
            stages = [SleepStage.deep, .rem, .core, .awake].compactMap { st in
                let s = night.seconds(st)
                return s > 0 ? (stage: st, seconds: s) : nil
            }
        } else {
            stages = []
        }
        // The person's own usual: other nights of the last 30 (at least 5 needed).
        let others = nights.filter { $0.id != night?.id }
        usualSleepHours = others.count >= 5 ? others.map { $0.asleepSeconds }.reduce(0, +) / Double(others.count) / 3600 : nil

        sourceName = wake.main?.sources
            .map { BiometricSource.from(bundleId: $0) }
            .first { $0 != .unknown }?.displayName

        let summary = await DailyCoachService.buildSummary(context: context, appState: appState)
        let r = DailyCoachTemplates.daily(summary, tr: Tr.t)
        rules = r
        let useAI = DailyConsultant.shared.aiActive(consent: appState.hasConsentedToExternalAI)
        let shown = (useAI ? DailyCoachStore.load("daily") : nil) ?? r
        focusLine = shown.focus
        foodLine = DailyCoachTemplates.nutritionTip(summary, Tr.t)

        // Today's check-in (one per day).
        let pid = ActiveProfile.id
        let todayStart = Calendar.current.startOfDay(for: .now)
        let found = (try? context.fetch(FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate { $0.date >= todayStart && $0.profileId == pid }))) ?? []
        hasCheckIn = !found.isEmpty
        checkInEnergy = found.last?.energy

        base = FeelInput(
            sleepHours: wake.main.map { $0.asleepSeconds / 3600 },
            usualSleepHours: usualSleepHours,
            restingHRState: summary.wearable.state("restingHR"),
            hrvState: summary.wearable.state("hrv"),
            recoveryBand: summary.recoveryBand,
            checkInEnergy: checkInEnergy,
            flareDay: appState.isFlareDay)
        recomputeFeel()

        plan = TrainingDayStore.today(context: context)
        deload = DeloadEngine.isDeloadActive
        loaded = true
    }

    func recomputeFeel() {
        var i = base
        i.checkInEnergy = checkInEnergy
        feel = FeelEngine.band(i)
    }

    /// One tap. Energy 1...3 (the same scale the full check-in uses). Soreness 2 = the full check-in's default.
    func saveCheckIn(energy: Int, context: ModelContext, appState: AppState) {
        let c = DailyCheckIn(soreness: 2, energy: energy, symptomTags: [])
        c.profileId = ActiveProfile.id
        context.insert(c)
        try? context.save()
        checkInEnergy = energy
        recomputeFeel()
        appState.dataRefreshTrigger = UUID()
    }

    /// The AI answer was saved by the expert panel: show its "do this today" line.
    func refreshFocus(appState: AppState) {
        guard DailyConsultant.shared.aiActive(consent: appState.hasConsentedToExternalAI),
              let m = DailyCoachStore.load("daily") else { return }
        focusLine = m.focus
    }
}

// MARK: - Home hero (only for a fresh brief that was not opened yet)

struct MorningBriefHeroCard: View {
    var onOpen: () -> Void
    @State private var brief = MorningBrief.shared

    private var title: String {
        BriefCopy.greeting(hour: Calendar.current.component(.hour, from: .now), Tr.t)
    }

    private var sleepLine: String {
        guard let s = brief.wake?.main else { return Tr.t("Your morning brief is ready.") }
        return Tr.f("You slept %@.", BriefCopy.duration(s.asleepSeconds, Tr.t))
    }

    private var sourceLine: String? {
        brief.wake?.main?.sources
            .map { BiometricSource.from(bundleId: $0) }
            .first { $0 != .unknown }
            .map { Tr.f("From %@", $0.displayName) }
    }

    var body: some View {
        Button { Haptics.select(); onOpen() } label: {
            VStack(alignment: .leading, spacing: 10) {
                PulseCapsLabel(title: Tr.t("Morning brief"), icon: "sun.horizon", tint: Pulse.ai)
                Text(verbatim: title)
                    .font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: sleepLine)
                    .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").font(.pulse(size: 15, weight: .semibold))
                    Text("Open your brief").font(.pulse(size: 17, weight: .semibold))
                }
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Pulse.ai, in: Capsule())
                if let sourceLine {
                    Text(verbatim: sourceLine)
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
            }
            .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: title + ". " + sleepLine))
        .accessibilityHint(Text("Opens your morning brief"))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - The Morning Brief screen

struct MorningBriefView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var brief = MorningBrief.shared
    @State private var data = MorningBriefData()
    @State private var checking = false
    @State private var savedCheckIn = false
    @State private var showFullCheckIn = false

    private var wake: WakeResult? { brief.wake }

    private var isNap: Bool {
        if case .waiting(.napOnly) = brief.status { return true }
        return false
    }

    private var showsContent: Bool { brief.status.canOpen || isNap }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if showsContent {
                        sleepCard
                        feelCard
                        planCard
                        foodCard
                        expertsSection
                        checkInCard
                        footer
                    } else {
                        waitingCard
                    }
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.frame(minHeight: 44) }
            }
            .sheet(isPresented: $showFullCheckIn) { DailyCheckInView(onDone: { data.hasCheckIn = true }) }
        }
        .presentationDetents([.large])
        .task { await open() }
        .onReceive(NotificationCenter.default.publisher(for: .payaDailyCoachUpdated)) { _ in
            data.refreshFocus(appState: appState)
        }
    }

    private func open() async {
        await brief.refresh(.manual)
        if brief.status.canOpen { brief.markSeen() }
        if let w = brief.wake, brief.status.canOpen || isNap {
            await data.load(context: modelContext, appState: appState, wake: w)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            PulseCapsLabel(title: Tr.t("Morning brief"), icon: "sun.horizon", tint: Pulse.ai)
            Text(verbatim: BriefCopy.greeting(hour: Calendar.current.component(.hour, from: .now), Tr.t))
                .font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
        }
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: 1. How you slept

    private func clock(_ d: Date) -> String { d.clock24 }

    private var sleepCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: isNap ? Tr.t("A short rest") : Tr.t("How you slept"), icon: "bed.double", tint: Pulse.recovery)
            if let s = wake?.main {
                Text(verbatim: BriefCopy.duration(s.asleepSeconds, Tr.t))
                    .font(.pulse(.value)).foregroundColor(Pulse.textPrimary)
                if isNap {
                    Text(verbatim: Tr.f("Your night's sleep has not arrived. This was a short rest of %@.", BriefCopy.duration(s.asleepSeconds, Tr.t)))
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(verbatim: Tr.f("In bed %@ to %@", clock(s.start), clock(s.end)))
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: BriefCopy.compareLine(SleepCompare.make(sleepHours: s.asleepSeconds / 3600, usualHours: data.usualSleepHours), Tr.t))
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !isNap { stagesBlock }
                if s.inBedOnly {
                    Text("From your iPhone. A wristband adds sleep stages.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            WristbandStatusRow()
        }
        .pulseCard(tint: Pulse.recovery, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
    }

    private func stageColor(_ s: SleepStage) -> Color {
        switch s {
        case .deep: return Pulse.hydration
        case .core: return Pulse.recovery
        case .rem: return Pulse.ai
        case .awake: return Pulse.textTertiary
        }
    }

    @ViewBuilder private var stagesBlock: some View {
        if data.stages.isEmpty {
            if data.loaded {
                Text("No stage detail from this device.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
        } else {
            let total = max(1, data.stages.reduce(0) { $0 + $1.seconds })
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(Array(data.stages.enumerated()), id: \.offset) { _, item in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(stageColor(item.stage))
                            .frame(width: max(4, geo.size.width * CGFloat(item.seconds / total)))
                    }
                }
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            ForEach(Array(data.stages.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 8) {
                    Circle().fill(stageColor(item.stage)).frame(width: 10, height: 10).accessibilityHidden(true)
                    Text(verbatim: item.stage.label).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: BriefCopy.duration(item.seconds, Tr.t)).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: 2. How today is likely to feel

    private var feelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: Tr.t("How today is likely to feel"), icon: "heart.text.square", tint: Pulse.ai)
            HStack(spacing: 10) {
                Image(systemName: BriefCopy.feelIcon(data.feel))
                    .font(.pulse(size: 20, weight: .semibold)).foregroundColor(Pulse.aiText).accessibilityHidden(true)
                Text(verbatim: BriefCopy.feelTitle(data.feel, Tr.t))
                    .font(.pulse(size: 20, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
            }
            Text(verbatim: BriefCopy.feelSentence(data.feel, Tr.t))
                .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !data.focusLine.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Do this today").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                    Text(verbatim: data.focusLine)
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.ai.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
    }

    // MARK: 3. Coming up today

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: Tr.t("Coming up today"), icon: "calendar", tint: Pulse.energy)
            if let p = data.plan {
                Text(verbatim: Tr.f("Today: %@", BriefCopy.sessionLabel(name: p.name, focus: p.focus)))
                    .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: BriefCopy.planLine(hasSession: data.plan != nil, deloadActive: data.deload, band: data.feel, Tr.t))
                .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if data.plan != nil {
                Button {
                    Haptics.select()
                    MorningBrief.openTrainTab()
                    dismiss()
                } label: {
                    Text("Open today's plan")
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Pulse.energy, in: Capsule())
                }
            }
        }
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
    }

    // MARK: 4. Food focus

    private var foodCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            PulseCapsLabel(title: Tr.t("Food focus"), icon: "fork.knife", tint: Pulse.nutrition)
            Text(verbatim: data.foodLine.isEmpty ? Tr.t("Eat regular meals with protein at each one, and drink water through the day.") : data.foodLine)
                .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pulseCard(tint: Pulse.nutrition, radius: 24, padding: 16)
        .accessibilityElement(children: .combine)
    }

    // MARK: 5. The expert panel (the existing consultant card: AI only through consent, allowance and the send sheet)

    private var expertsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PulseCapsLabel(title: Tr.t("Your experts"), icon: "person.3", tint: Pulse.ai)
            if DailyConsultant.shared.healthOn {
                DailyCoachCard(embedded: true)
            } else {
                Text("Health feedback is off. Turn it on in Settings, Daily health consultant.")
                    .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 6. One-tap check-in

    @ViewBuilder private var checkInCard: some View {
        if savedCheckIn {
            Text("Saved. Thank you.")
                .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.positive)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityAddTraits(.updatesFrequently)
        } else if !data.hasCheckIn && data.loaded {
            VStack(alignment: .leading, spacing: 10) {
                Text("How do you feel?").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                HStack(spacing: 8) {
                    feelButton(Tr.t("Great"), icon: "sun.max", energy: 3)
                    feelButton(Tr.t("Okay"), icon: "cloud.sun", energy: 2)
                    feelButton(Tr.t("Tired"), icon: "moon.zzz", energy: 1)
                }
                Button { showFullCheckIn = true } label: {
                    Text("More detail").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                        .frame(minHeight: 44)
                }
            }
            .pulseCard(tint: Pulse.recovery, radius: 24, padding: 16)
            .accessibilityElement(children: .contain)
        }
    }

    private func feelButton(_ title: String, icon: String, energy: Int) -> some View {
        Button {
            Haptics.success()
            data.saveCheckIn(energy: energy, context: modelContext, appState: appState)
            savedCheckIn = true
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.pulse(size: 20, weight: .semibold)).accessibilityHidden(true)
                Text(verbatim: title).font(.pulse(size: 15, weight: .semibold))
            }
            .foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Pulse.recovery.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: title))
    }

    // MARK: Footer

    private var footer: some View {
        Text(verbatim: Tr.t("Estimate, not medical.") + " " + Tr.t("Your own doctor has the final say."))
            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Waiting (no data yet / still arriving / switch off)

    private var waitingTitle: String {
        switch brief.status {
        case .off: return Tr.t("Morning brief is off")
        case .waiting(.settling), .waiting(.incomplete): return Tr.t("Your sleep is still arriving")
        default: return Tr.t("Your sleep has not arrived yet")
        }
    }

    private var waitingBody: String {
        switch brief.status {
        case .off: return NCopy.t("A short note each morning, once your sleep reaches Apple Health.",
                                  "Hər səhər yuxun Apple Health-ə çatanda qısa qeyd.")
        case .waiting(.settling), .waiting(.incomplete): return Tr.t("Give it a few minutes. Your band may still be sending the night.")
        default: return Tr.t("Open your band's app so it can sync to Apple Health. Then check again.")
        }
    }

    private var waitingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            PulseCapsLabel(title: Tr.t("How you slept"), icon: "bed.double", tint: Pulse.recovery)
            Text(verbatim: waitingTitle).font(.pulse(size: 20, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: waitingBody).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if brief.status == .off {
                // Dec 26: one tap here instead of a path through Settings.
                Button {
                    MorningBriefPrefs.shared.setOn(true)
                    Task { checking = true; try? await Task.sleep(nanoseconds: 300_000_000); await open(); checking = false }
                } label: {
                    HStack(spacing: 8) {
                        if checking { ProgressView().tint(Pulse.onFill) }
                        Text(verbatim: NCopy.t("Turn on morning brief", "Səhər xülasəsini aç")).font(.pulse(size: 17, weight: .semibold))
                    }
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Pulse.ai, in: Capsule())
                }
                .disabled(checking)
            }
            if brief.status != .off {
                Button {
                    Task { checking = true; await open(); checking = false }
                } label: {
                    HStack(spacing: 8) {
                        if checking { ProgressView().tint(Pulse.onFill) }
                        Text("Check again").font(.pulse(size: 17, weight: .semibold))
                    }
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Pulse.ai, in: Capsule())
                }
                .disabled(checking)
                WristbandStatusRow()
            }
            Text("Estimate, not medical.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
        .pulseCard(tint: Pulse.recovery, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
    }
}

extension Notification.Name {
    /// Posted when the expert panel saves a fresh daily message, so the brief can show its "do this today" line.
    static let payaDailyCoachUpdated = Notification.Name("payaDailyCoachUpdated")
}

// MARK: - Settings rows (inside Settings > Daily health consultant)

struct MorningBriefSettingsRows: View {
    @State private var prefs = MorningBriefPrefs.shared
    @State private var notificationsBlocked = false

    private func time(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }
    private func minutes(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    private func binding(_ get: @escaping () -> Int, _ set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding(get: { time(get()) }, set: { set(minutes($0)) })
    }

    var body: some View {
        Toggle(isOn: Binding(get: { prefs.isOn }, set: { prefs.setOn($0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Morning brief", systemImage: "sun.horizon")
                Text("A short note when your sleep reaches Apple Health. Off by default.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Pulse.positive)
        .frame(minHeight: 44)
        .task(id: prefs.isOn) { await checkPermission() }

        if prefs.isOn {
            Toggle("Any time I wake up (shift work)", isOn: Binding(get: { prefs.anyTime }, set: { prefs.anyTime = $0 }))
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            if !prefs.anyTime {
                DatePicker("Earliest time to notify me",
                           selection: binding({ prefs.earliestMinutes }, { prefs.earliestMinutes = $0 }),
                           displayedComponents: .hourAndMinute)
                    .frame(minHeight: 44)
            }
            Toggle("Quiet hours", isOn: Binding(get: { prefs.quietOn }, set: { prefs.quietOn = $0 }))
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            if prefs.quietOn {
                DatePicker("From", selection: binding({ prefs.quietStartMinutes }, { prefs.quietStartMinutes = $0 }),
                           displayedComponents: .hourAndMinute)
                    .frame(minHeight: 44)
                DatePicker("Until", selection: binding({ prefs.quietEndMinutes }, { prefs.quietEndMinutes = $0 }),
                           displayedComponents: .hourAndMinute)
                    .frame(minHeight: 44)
            }
            Text("Paya only reads your sleep to find out when you woke up. Your band's app must sync to Apple Health first, so the brief can come a little after you wake.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if notificationsBlocked {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Notifications are off for Paya. The brief still shows on Home.")
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.warning)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .frame(minHeight: 44)
                }
            }
        }
    }

    private func checkPermission() async {
        guard prefs.isOn else { notificationsBlocked = false; return }
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        notificationsBlocked = (s == .denied)
    }
}
