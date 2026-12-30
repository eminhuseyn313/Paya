import SwiftUI
import SwiftData

// MARK: - Məşq › Proqram tab (Məşq C · Siyahı, FIXES-23DEC §6 row 14)
//
// Mock (docs/mocks/mesq.html, pane "prog"):
//   1. Hazırlıq və qızınma: Sürətli mobillik yoxlaması · 10 san, Məşq icmalın · bax, yenidən yarat,
//      Qızınma · N dəq, Ağıllı qızınma · N set · ~N dəq (each row opens its sheet)
//   2. Zal yol xəritəsi: two tiles (2,5 gün / həftə · 3/8 əsas hərəkət artır) + "Harada olduğun"
//   3. Növbəti 2 həftə: up to 3 items, each with "＋ Tətbiq et" → "✓ Tətbiq olundu · Geri al"
//   4. AI yol xəritəsini al (violet button)
//   5. Yol xəritən · Paya nəyi paylaşır
//
// Nothing from the old Program tab is dropped. Kept and fitted in: Məşq bloku (row, week n),
// Güc büdcəsi (live only, under the prep rows), Program gap card, Tidy days banner, priority
// details (tap a priority), "Advice only" note, rule-based / Apple Intelligence line, AI errors,
// Mənim yolum and Hərəkət kitabxanası (count). The full roadmap card (wins, "Today in the gym",
// phases) opens from "Harada olduğun" and "Yol xəritən". The Proqram tools that live in the •••
// menu (brief "Mən from code": Proqram yoxlaması, Proqram seç, Məşq günlərini idarə et,
// Hərəkətləri fərdiləşdir, Günlərimi səliqəyə sal, Səliqəni geri qaytar, Keçmiş məşqi qeyd et)
// also get one card here; the ••• menu keeps them too.

// MARK: Shared building blocks (Proqram + Tarixçə)

/// Mock `.card`: surface, radius 22, padding 16.
struct MesqPHCard<Content: View>: View {
    var rows = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: rows ? 0 : 12) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, rows ? 4 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Mock `.k`: 12 pt, semibold, uppercase, secondary.
struct MesqPHLabel: View {
    let text: String
    var body: some View {
        Text(verbatim: text.uppercased(with: MesqPHFormat.locale))
            .font(.pulse(size: 12, weight: .semibold))
            .tracking(0.7)
            .foregroundColor(Pulse.textSecondary)
            .padding(.top, 8).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Mock `.row`: title, optional value line, chevron, 56 pt.
/// Dec 27 (Emin: "Ui very bad"): the two Proqram rows opened a confirmation dialog, which iOS 26 draws as a
/// big popover of pill buttons over the screen and tab bar. A native menu (small list with icons, next to
/// the row) replaces it; the same actions, nothing removed.
struct MesqPHMenuRow<Items: View>: View {
    let title: String
    @ViewBuilder let items: () -> Items

    var body: some View {
        Menu { items() } label: {
            HStack(spacing: 12) {
                Text(verbatim: title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .simultaneousGesture(TapGesture().onEnded { Haptics.select() })
    }
}

struct MesqPHRow: View {
    let title: String
    var sub: String? = nil
    var dot: Color? = nil
    var trailing: String? = nil
    let action: () -> Void

    var body: some View {
        Button { Haptics.select(); action() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    if let sub {
                        Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            .monospacedDigit().lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let trailing {
                    Text(verbatim: trailing).font(.pulse(size: 14)).foregroundColor(Pulse.textTertiary).monospacedDigit()
                }
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }
}

struct MesqPHDivider: View {
    var body: some View { Rectangle().fill(Pulse.ink.opacity(0.06)).frame(height: 1) }
}

/// Numbers in the app language ("2,5" in Azerbaijani).
enum MesqPHFormat {
    static var locale: Locale {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        return lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
    }
    static func decimal(_ v: Double, digits: Int = 1) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? num1(v)
    }
    static func whole(_ v: Double) -> String { decimal(v.rounded(), digits: 0) }
    /// "19 dek"
    static func dayMonth(_ d: Date) -> String {
        var s = Date.FormatStyle().day().month(.abbreviated)
        s.locale = locale
        return d.formatted(s).replacingOccurrences(of: ".", with: "")
    }
}

// MARK: - Proqram pane

struct TrainProgramPaneC: View {
    let vm: TrainViewModel
    let hasMobilityCheckIn: Bool
    let coachProfile: PersonProfile?
    var onMobilityOpen: () -> Void
    var onCoachOpen: () -> Void
    var onRebuilt: () -> Void
    var onTidyOpen: () -> Void
    var onJourney: () -> Void
    var onLibrary: () -> Void
    var onRoadmapOpen: () -> Void
    var onTool: (TrainToolsSheet.Tool) -> Void
    /// Dec 30 design A: a tap on a day card opens that day on the Məşq tab.
    var onOpenDay: (DaySnapshot) -> Void = { _ in }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var model = DailyConsultant.shared
    @State private var summary: RoadmapSummary?
    @State private var message: GymRoadmapMessage?
    @State private var rules: GymRoadmapMessage?
    @State private var loading = false
    @State private var failure: AIFailure?
    @State private var openPriority: Int?
    // Dec 30: each suggestion has its own applied state (RoadmapApply.isApplied) and note, keyed by suggestion.
    @State private var appliedNotes: [String: String] = [:]
    @State private var blockStatus: PeriodizationEngine.BlockStatus?
    @State private var prepSheet: PrepSheet?
    @State private var showShares = false
    @State private var showExplainer = false
    @State private var showProgramMenu = false
    @State private var showDaysMenu = false

    private enum PrepSheet: String, Identifiable { case warmup, smart, block; var id: String { rawValue } }

    private var roadmapOn: Bool { DailyConsultant.shared.isOn && DailyConsultant.shared.roadmapOn }
    private var aiOn: Bool { model.roadmapOn && model.aiActive(consent: appState.hasConsentedToExternalAI) }

    var body: some View {
        // Dec 25 · Məşq A (Emin's pick): one orange main button on top, short suggestions under it,
        // then the Program card. Nothing removed: every row that was here is still one tap away.
        // Dec 30 · design A (Emin: "Proqram dizaynı: A", "Yüngül həftə: Başla düyməsi", "Planı yoxla: Kiçik keçid",
        // "Alətlər: Kafel"): program on top, days as cards, suggestions with a small "Yoxla", prep, roadmap, tool tiles.
        // Everything that was here is still here (programCard's menus became the header's Dəyiş and the tiles).
        VStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
            Group {
            ProgramHeaderCard(dayCount: vm.availableDays.count, blockWeek: blockStatus?.weeksInBlock, onTool: onTool)
            ProgramDayCards(days: vm.availableDays, onOpen: onOpenDay, onEdit: { onTool(.manageDays) })
            if roadmapOn {
                if let m = message, !visiblePriorities(m).isEmpty {
                    nextTwoWeeks(m)
                } else {
                    aiButton
                }
            }
            prepCard
            if roadmapOn { roadmapCard }
            ProgramToolTiles(onTool: onTool)
            // Shown only when they have something to say (same as before).
            ProgramGapCard(dayCode: vm.selectedDay.code, onAdded: { vm.buildExerciseStates(context: modelContext) })
            TidyDaysBanner(vm: vm, onOpen: onTidyOpen)
            MesqPHCard(rows: true) {
                MesqPHRow(title: Tr.t("My journey"), action: onJourney)
                MesqPHDivider()
                MesqPHRow(title: Tr.t("Exercise library"),
                          trailing: libraryCount > 0 ? libraryCount.formatted() : nil, action: onLibrary)
            }
                    }
            .homeSlot()
        }
        .sheet(item: $prepSheet) { which in prepSheetView(which) }
        .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        .sheet(isPresented: $showExplainer) { DailyConsultantExplainerSheet() }
        .aiQuotaPaywall()
        .task(id: vm.selectedDay.code) { await load() }
    }

    private var libraryCount: Int { ExerciseDatabase.shared.exercises.count }

    // MARK: 1. Hazırlıq və qızınma

    private var warmupRoutine: WarmupRoutine {
        DynamicWarmup.routine(dayName: vm.selectedDay.name, exercises: vm.orderedExercises)
    }

    private var prepCard: some View {
        MesqPHCard(rows: true) {
            MesqPHLabel(text: Tr.t("Prep & warmup"))
            MesqPHRow(title: Tr.t("Quick mobility check"),
                      sub: hasMobilityCheckIn ? Tr.t("Done today") : Tr.f("%lld sec", 10),
                      dot: hasMobilityCheckIn ? nil : Pulse.warning, action: onMobilityOpen)
            if let p = coachProfile {
                MesqPHDivider()
                MesqPHRow(title: p.cachedCoachRecommendation == nil ? Tr.t("Get an AI training review") : Tr.t("Your training review"),
                          sub: p.cachedCoachRecommendation == nil ? nil : Tr.t("View, regenerate"),
                          action: onCoachOpen)
                if let b = blockStatus {
                    MesqPHDivider()
                    MesqPHRow(title: Tr.t("Training Block"), sub: Tr.f("Week %lld", b.weeksInBlock),
                              dot: b.isPhaseChangeDue ? Pulse.warning : nil) { prepSheet = .block }
                }
            }
            MesqPHDivider()
            // Dec 30 (Emin: "Qızınma: Birləşdir"): Qızınma + Ağıllı qızınma are one row; the sheet has both.
            let n = Self.smartWarmupCount(vm.orderedExercises, previous: vm.previousSessionData)
            MesqPHRow(title: NCopy.t("Warm-up", "Qızınma"),
                      sub: NCopy.f("%lld min · %lld sets", "%lld dəq · %lld set", warmupRoutine.totalMinutes, n)) { prepSheet = .warmup }
            // Live effort budget: draws only mid-session with heart rate (kept from the old tab).
            EffortBudgetBar(vm: vm)
        }
    }

    /// Same count as SmartWarmUpCard.generateWarmUp(), so the row and the sheet agree.
    static func smartWarmupCount(_ exercises: [ExerciseDefinition],
                                 previous: [String: TrainViewModel.PreviousExerciseData]) -> Int {
        let compounds = exercises.filter { $0.type == .compound && $0.measurement.showsWeightField }
        guard !compounds.isEmpty else { return 1 }
        var count = 1
        for ex in compounds.prefix(2) {
            let w = previous[ex.id]?.weightKg ?? ex.startWeightKg
            guard w > 0 else { continue }
            count += 1
            func r(_ x: Double) -> Double { (x / 2.5).rounded() * 2.5 }
            let p50 = r(w * 0.5), p70 = r(w * 0.7), p90 = r(w * 0.9)
            if p50 > 25 { count += 1 }
            if p70 > p50 + 5 { count += 1 }
            if p90 > p70 + 5 { count += 1 }
        }
        return count
    }

    @ViewBuilder
    private func prepSheetView(_ which: PrepSheet) -> some View {
        switch which {
        case .warmup, .smart:
            TrainWarmupSheet(vm: vm)   // Dec 30: one Qızınma sheet (dynamic + general + smart sets)
        case .block:
            NutritionCardSheet(title: Tr.t("Training Block")) {
                if let p = coachProfile {
                    TrainingBlockCard(profile: p, onRebuilt: {
                        onRebuilt()
                        blockStatus = PeriodizationEngine.evaluate(profile: p, context: modelContext)
                    })
                }
            }
        }
    }

    // MARK: 2. Zal yol xəritəsi

    private var roadmapCard: some View {
        MesqPHCard {
            MesqPHLabel(text: Tr.t("Gym roadmap")).padding(.vertical, -8)
            if let s = summary, !s.isEmpty {
                HStack(spacing: 10) {
                    tile(MesqPHFormat.decimal(s.avgGymDays4 ?? Double(s.gymDaysLast7)), Tr.t("days / week"))
                    let up = s.lifts.filter { ($0.changePct ?? 0) > 0 }.count
                    tile("\(up)/\(s.lifts.count)", Tr.t("main lifts going up"))
                }
            } else if summary != nil {
                Text(verbatim: Tr.t("Log a few sessions and I will build your roadmap."))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(verbatim: Tr.t("Reading your training…")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
                .frame(minHeight: 44)
            }
            MesqPHRow(title: Tr.t("Where you are"), action: onRoadmapOpen)
                .frame(minHeight: 44)
            // Dec 30 (Emin: "Yol xəritəsi: Birləşdir"): the "Yol xəritən" rows from the Program card live here now.
            // "Yol xəritən" opened the same full roadmap as "Harada olduğun", so that one row covers both.
            MesqPHDivider()
            MesqPHRow(title: NCopy.t("What the AI sees", "AI nə görür"), sub: statusText) { showShares = true }
                .frame(minHeight: 44)
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: value).font(.pulse(size: 26, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: 3. Növbəti 2 həftə

    /// Same filter as GymRoadmapCard: a "lighter week" item never sits next to "train as planned".
    private func visiblePriorities(_ m: GymRoadmapMessage) -> [GymRoadmapPriority] {
        let t = appState.todayState
        let upbeat = t.call == .push || t.call == .asPlanned
        return m.priorities.filter { !($0.kind == "rest" && upbeat && !t.deloadDue && !t.deloadActive) }
    }

    @ViewBuilder
    private func nextTwoWeeks(_ m: GymRoadmapMessage) -> some View {
        let items = visiblePriorities(m)
        if !items.isEmpty {
            MesqPHCard(rows: true) {
                HStack(alignment: .center) {
                    MesqPHLabel(text: NCopy.t("\(items.count) suggestions · next 2 weeks", "\(items.count) təklif · növbəti 2 həftə"))
                    Spacer(minLength: 6)
                    // Dec 30 (Emin: "Planı yoxla: Kiçik keçid"): the big orange button became this link.
                    Button { heroTapped() } label: {
                        HStack(spacing: 4) {
                            if loading { ProgressView().controlSize(.small) }
                            else { Image(systemName: "sparkles").font(.pulse(size: 13, weight: .semibold)) }
                            Text(verbatim: NCopy.t("Check", "Yoxla")).font(.pulse(size: 14, weight: .bold))
                        }
                        .foregroundColor(Pulse.energyText)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(loading)
                    .accessibilityLabel(Text(verbatim: heroTitle))
                }
                if let failure { AIFailureBox(failure: failure) }
                ForEach(Array(items.enumerated()), id: \.offset) { i, p in
                    if i > 0 { MesqPHDivider() }
                    priorityRow(i, p)
                }
                Text(verbatim: NCopy.t("Advice only, you decide. Not medical.", "Sadəcə məsləhətdir, qərar sənindir. Tibbi deyil."))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
            }
        }
    }

    private func priorityRow(_ i: Int, _ p: GymRoadmapPriority) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(Pulse.Motion.standard) { openPriority = openPriority == i ? nil : i }
                    Haptics.select()
                } label: {
                    Text(verbatim: p.title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(openPriority == i ? Tr.t("Expanded") : Tr.t("Collapsed"))
                applyChip(i, p)
            }
            if openPriority == i {
                Text(verbatim: p.detail).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let n = appliedNotes[RoadmapApply.key(p)] {
                    Text(verbatim: n).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func applyChip(_ i: Int, _ p: GymRoadmapPriority) -> some View {
        let k = RoadmapApply.key(p)
        if RoadmapApply.isApplied(p) {
            HStack(spacing: 6) {
                Label(Tr.t("Applied"), systemImage: "checkmark")
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                Button(Tr.t("Undo")) {
                    RoadmapApply.undo(p, context: modelContext)
                    appliedNotes[k] = Tr.t("Undone"); Haptics.light()
                    Task { try? await Task.sleep(nanoseconds: 16_000_000); vm.buildExerciseStates(context: modelContext) }   // Dec 26: let the tap finish drawing first (one frame)
                }
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                .frame(minHeight: 44)
            }
        } else if RoadmapApply.canApply(p) {
            Button {
                if let r = RoadmapApply.apply(p, context: modelContext) {
                    appliedNotes[k] = Tr.f("Applied to: %@", r.summary); Haptics.light()
                    Task { try? await Task.sleep(nanoseconds: 16_000_000); vm.buildExerciseStates(context: modelContext) }   // Dec 26: let the tap finish drawing first (one frame)
                } else {
                    openPriority = i; appliedNotes[k] = nil
                    failureNote = Tr.t("Nothing to change in your plan")
                }
            } label: {
                Label(Tr.t("Apply"), systemImage: "plus")
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.energyText)
                    .padding(.horizontal, 12).frame(minHeight: 32)
                    .background(Pulse.surfaceElevatedFallback, in: Capsule())
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
        } else if p.kind == "rest" {
            // Dec 30 (Emin: "Yüngül həftə: Başla düyməsi"): starts the same 7-day light week as the Yüngül həftə card.
            if DeloadEngine.isDeloadActive {
                HStack(spacing: 6) {
                    Label(NCopy.t("On", "Gedir"), systemImage: "checkmark")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                    Button(NCopy.t("End", "Bitir")) {
                        DeloadEngine.endDeloadEarly(); deloadTick += 1; Haptics.light()
                        Task { await vm.loadRecoveryContext(context: modelContext, appState: appState) }
                    }
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    .frame(minHeight: 44)
                }
                .id(deloadTick)
            } else {
                Button {
                    DeloadEngine.startDeload(); deloadTick += 1; Haptics.success()
                    appliedNotes[RoadmapApply.key(p)] = NCopy.t("7 days: a third fewer sets, about 10% lighter. Then your usual plan comes back.",
                                                               "7 gün: setlər 1/3 az, çəki ~10% az. Sonra adi plan qayıdır.")
                    openPriority = i
                    Task { await vm.loadRecoveryContext(context: modelContext, appState: appState) }
                } label: {
                    Text(verbatim: NCopy.t("Start", "Başla"))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.energyText)
                        .padding(.horizontal, 12).frame(minHeight: 32)
                        .background(Pulse.surfaceElevatedFallback, in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
                .id(deloadTick)
            }
        } else {
            // Dec 30 (Emin: "no action, no logic"): a suggestion Paya can't apply by itself (e.g. Yüngül həftə)
            // now shows that it opens, and the opened text says what it means.
            Image(systemName: openPriority == i ? "chevron.up" : "chevron.down")
                .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }

    @State private var failureNote: String?
    @State private var deloadTick = 0

    // MARK: 4. AI yol xəritəsini al

    private var aiButton: some View {
        VStack(spacing: 8) {
            Button { heroTapped() } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(Pulse.ink) }
                    else { Image(systemName: "sparkles").font(.pulse(size: 16, weight: .semibold)) }
                    Text(verbatim: heroTitle).font(.pulse(size: 17, weight: .bold))
                }
                .foregroundColor(Color.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(PulsePress())
            .disabled(loading)
            if let failure { AIFailureBox(failure: failure) }
            if let failureNote {
                Text(verbatim: failureNote).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
        }
    }

    private var heroTitle: String {
        if loading { return Tr.t("Asking your experts…") }
        if !aiOn { return Tr.t("Turn on AI feedback") }
        return NCopy.t("Check this week's plan", "Bu həftənin planını yoxla")
    }

    private var statusText: String {
        aiOn ? Tr.t("Apple Intelligence · on this iPhone") : Tr.t("Rule-based (private, offline)")
    }

    private func heroTapped() {
        Haptics.select()
        failure = nil; failureNote = nil
        guard aiOn else { showExplainer = true; return }
        Task { await fetchAI() }
    }

    // MARK: 5. Proqram tools (same actions as the ••• menu)

    /// Mock A "PROQRAM": Seç · gətir · yoxla, days and exercises, roadmap, what Paya shares.
    /// Each grouped row opens a small menu with the same tools as before (also in the ••• menu).
    private var programCard: some View {
        MesqPHCard(rows: true) {
            MesqPHLabel(text: Tr.t("Program"))
            MesqPHMenuRow(title: NCopy.t("Choose · import · check", "Seç · gətir · yoxla")) {
                Button { onTool(.chooseProgram) } label: { Label(Tr.t("Choose a Program"), systemImage: "list.bullet.rectangle") }
                Button { onTool(.importProgram) } label: { Label(NoopL10n.t("Import a program"), systemImage: "square.and.arrow.down") }
                Button { onTool(.checkup) } label: { Label(Tr.t("Program Check-up"), systemImage: "stethoscope") }
            }
            MesqPHDivider()
            MesqPHMenuRow(title: NCopy.t("Days · exercises · past workout", "Günlər · hərəkətlər · keçmiş məşq")) {
                Button { onTool(.manageDays) } label: { Label(Tr.t("Manage Training Days"), systemImage: "calendar") }
                Button { onTool(.customize) } label: { Label(Tr.t("Customize Exercises"), systemImage: "slider.horizontal.3") }
                Button { onTool(.tidyDays) } label: { Label(Tr.t("Tidy my days"), systemImage: "wand.and.stars") }
                if TidyDaysStore.hasBackup {
                    Button { onTool(.undoTidy) } label: { Label(Tr.t("Undo tidy"), systemImage: "arrow.uturn.backward") }
                }
                Button { onTool(.logPast) } label: { Label(Tr.t("Log Past Workout"), systemImage: "clock.arrow.circlepath") }
            }
        }
    }

    // MARK: Loading (same sources as GymRoadmapCard)

    private func load() async {
        if let p = coachProfile { blockStatus = PeriodizationEngine.evaluate(profile: p, context: modelContext) }
        guard roadmapOn else { return }
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        summary = s
        let r = GymRoadmapTemplates.build(s, tr: Tr.t)
        rules = r
        // Dec 27: in a language Apple's model can't write (Azerbaijani), the built-in text, never English AI text.
        let aiLang = OnDeviceCoach.canWrite(OnDeviceCoach.currentLanguage)
        if aiOn, aiLang, let cached = GymRoadmapStore.load() { message = cached } else { message = r }
        // Same weekly automatic AI run the full roadmap card does (switch on, Pro, signed in).
        if message?.source != "ai", aiOn, aiLang, model.autoDaily, !s.isEmpty, !GymRoadmapStore.autoTriedThisWeek {
            GymRoadmapStore.markAutoTried()
            await fetchAI()
        }
    }

    private func fetchAI() async {
        guard aiOn else { return }
        guard OnDeviceCoach.canWrite(OnDeviceCoach.currentLanguage) else { message = rules; return }   // Dec 27: no English in az
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        summary = s
        guard !s.isEmpty else { failure = AIFailureMapper.map(status: 400, detail: "", tr: Tr.t); return }
        loading = true; failure = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload())
            if let m = GymRoadmapMessage.fromServerJSON(text, fill: rules) {
                message = m
                GymRoadmapStore.save(m)
                appliedNotes = [:]
            } else { failure = AIFailureMapper.unreadable(tr: Tr.t) }
        } catch is AIQuota.QuotaError {
            failure = AIFailure(kind: .quota, text: AIQuota.shared.calmMessage, code: "quota")
        } catch {
            failure = AICoachFailure.describe(error)
        }
    }
}
