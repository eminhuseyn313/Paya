import SwiftUI
import SwiftData
import Charts

// MARK: - Pulse Progress View
//
// Design personality: REFLECTIVE · MOTIVATING · JOURNEY
//
// This is the mirror. When you look here, you should feel a sense of
// accomplishment and direction — not drown in spreadsheets.
//
// Benchmark: Strava (year in review, celebrations), Oura (trend insights),
// fitness coaching products (visual progress journeys)
//
// Key transformation:
// 1. Hero: Journey summary — total sessions, streak, volume milestone
// 2. Section picker becomes visual tabs with accent icons
// 3. Collapsible groups get Pulse dark styling
// 4. Stats row becomes animated metric orbs
// 5. Dark canvas with positive/green ambient glow (achievement energy)
// 6. Each section leads with its most impressive metric

private enum PulseProgressSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case strength = "Strength"
    case body = "Body"
    case records = "Records"
    case load = "Load"
    case history = "History"
    case insights = "Insights"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return Tr.t("Overview")
        case .strength: return Tr.t("Strength")
        case .body: return Tr.t("Body")
        case .records: return Tr.t("Records")
        case .load: return Tr.t("Load")
        case .history: return Tr.t("History")
        case .insights: return Tr.t("Discoveries")
        }
    }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .strength: return "trophy.fill"
        case .body: return "figure.stand"
        case .records: return "trophy.fill"
        case .load: return "chart.bar.fill"
        case .history: return "calendar"
        case .insights: return "lightbulb.fill"
        }
    }

    var color: Color {
        switch self {
        case .overview: return Pulse.positive
        case .strength: return Pulse.nutrition
        case .body: return Pulse.ai
        case .records: return Pulse.warning
        case .load: return Pulse.energy
        case .history: return Pulse.hydration
        case .insights: return Pulse.recovery
        }
    }

    /// One-line "what is inside", used by the Overview's explore list.
    var blurb: String {
        switch self {
        case .overview: return ""
        case .strength: return Tr.t("Standards, lift trends, personal records")
        case .body: return Tr.t("Weight, composition, measurements, photos")
        case .records: return Tr.t("Every personal best in one list")
        case .load: return Tr.t("How hard you train and how well you recover")
        case .history: return Tr.t("Calendar, session log, milestones, patterns")
        case .insights: return Tr.t("Gym brain and what your data connects")
        }
    }
}

/// Shared time window for the hero comparison and the Load pane.
private enum ProgressRange: String, CaseIterable, Identifiable {
    case w4 = "4W", w12 = "12W", m6 = "6M", all = "All"
    var id: String { rawValue }
    var label: String { Tr.t(rawValue) }
    /// nil = whole history (hero then compares the recent half with the earlier half).
    var days: Int? {
        switch self {
        case .w4: return 28
        case .w12: return 84
        case .m6: return 182
        case .all: return nil
        }
    }
    var phrase: String {
        switch self {
        case .w4: return Tr.t("the last 4 weeks")
        case .w12: return Tr.t("the last 12 weeks")
        case .m6: return Tr.t("the last 6 months")
        case .all: return Tr.t("your recent history")
        }
    }
}

private struct ProgressHeadline {
    var text: String
    var tone: Color
    var icon: String
    var sessionsNow = 0
    var sessionsBefore = 0
    var volumeNow = 0.0
    var volumeBefore = 0.0
    var hasTrend = false
    var strengthPct: Int? = nil
    var topLift: String? = nil
}

struct PulseProgressView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var viewModel = ProgressViewModel()
    @State private var bodySignals: [WellnessCorrelationEngine.Insight] = []
    @State private var showBodyTracking = false
    @State private var showTrainingAge = false   // Dec 30: Məşq yaşı screen
    @State private var showShareReport = false
    @State private var section: PulseProgressSection = .overview
    @State private var range: ProgressRange = .w12
    @State private var headline: ProgressHeadline?
    @State private var hasAppeared = false
    @State private var lastLoad = Date.distantPast
    @State private var dirty = false
    // C3 sheets
    @State private var c3Sheet: ProgressC3Sheet? = nil
    /// "Necə məşq edirsən" workout-type filter (nil = all). Changes the İcmal charts
    /// (tiles, weekly volume, Sənin ayın calendar, Nə vaxt məşq edirsən).
    @State private var typeFilter: String? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                progressBackground

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                        Group {

                        if viewModel.totalSessionCount == 0 {
                            // Empty state for brand-new users
                            PulseEmptyState(
                                icon: "chart.line.uptrend.xyaxis",
                                title: Tr.t("Your journey starts here"),
                                message: Tr.t("Complete your first session to unlock strength tracking, personal records, and progress analytics."),
                                accentColor: Pulse.positive
                            )
                        } else {
                            // Keep section navigation available from every Progress pane,
                            // especially Overview where the explore links sit much lower.
                            c3Header
                            progressSectionPicker

                            Group {
                                switch section {
                                case .overview: overviewPane
                                case .strength, .records: strengthPane; recordsPane
                                case .load: loadPane
                                case .history: overviewPane; historyPane
                                case .body: strengthPane
                                case .insights:
                                    insightsPane
                                    LifestyleInsightsCard()
                                    SensorTrendsCard()   // N9 walking pulse, N10 night breathing, N22 music volume, N23 fat and muscle
                                    PulseCollapsible(title: "More discoveries", icon: "sparkles", color: Pulse.recovery) {
            DeepTileGrid(refresh: DeepTileKey.of(viewModel.allSessions, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Gym extras"), color: Pulse.recovery, summary: { await DeepSummary.gymExtras(viewModel.allSessions, modelContext) }) {
                    GymExtrasCard(sessionCount: viewModel.allSessions.count)
                }
            }
                                    }
                                }
                            }
                            .transition(.opacity)
                        }
                                            }
                        .homeSlot()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 28) }
                // Dec 30 (Emin: empty area at the bottom of Sağlamlıq): the tab bar already reserves its space, so this
                // extra 124 pt left a big hole under the last card. Same 28 pt as Əsas, Məşq and Qidalanma now.
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showTrainingAge) {   // Dec 30 (Emin's pick 9 A)
                TrainingAgePassportView(sessions: viewModel.allSessions)
                    .toolbar(.visible, for: .navigationBar)
            }
        }
        .sheet(item: $c3Sheet) { which in c3SheetView(which) }
        .onAppear {
            // Reading the whole history on every tab switch made the tab stutter: only when something changed.
            if dirty || Date().timeIntervalSince(lastLoad) > 20 { reload() }
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in if appState.activeTab == 4 { reload() } else { dirty = true } }
        .onChange(of: range) { _, _ in headline = computeHeadline() }
        .sheet(isPresented: $showBodyTracking) { BodyTrackingView() }
        .sheet(isPresented: $showShareReport) { ProgressReportView() }
    }

    private func reload() {
        lastLoad = .now; dirty = false
        viewModel.loadAll(context: modelContext)
        headline = computeHeadline()
        Task { bodySignals = await WellnessCorrelationEngine.analyzeToday(context: modelContext) }
    }

    // MARK: - Background

    private var progressBackground: some View {
        ZStack {
            PulseTabGlow(tint: Pulse.positive)
            Circle()
                .fill(Pulse.positive.opacity(0.04))
                .frame(width: 350, height: 350)
                .blur(radius: 80)
                .offset(x: -60, y: -180)
            Circle()
                .fill(Pulse.nutrition.opacity(0.03))
                .frame(width: 280, height: 280)
                .blur(radius: 70)
                .offset(x: 140, y: 250)
        }
    }

    // MARK: - Pane picker (segmented chips, 44pt targets)

    private var progressSectionPicker: some View {
        let core: [PulseProgressSection] = [.overview, .strength, .load, .insights]
        return HStack(spacing: 8) {
            ForEach(core) { s in
                Button {
                    withAnimation(Pulse.Motion.standard) { section = s }
                    Haptics.select()
                } label: {
                    chipLabel(s.icon, s.title, selected: section == s, color: s.color)
                }
                .buttonStyle(PulsePress())
                .accessibilityAddTraits(section == s ? .isSelected : [])
            }
        }
    }

    private func chipLabel(_ icon: String, _ title: String, selected: Bool, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.pulse(size: 13, weight: .bold))
            Text(title)
                .font(.pulse(size: 13, weight: selected ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundColor(selected ? color : Pulse.textTertiary)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(selected ? color.opacity(0.12) : Pulse.surfaceFallback)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(selected ? color.opacity(0.25) : Pulse.ink.opacity(0.06), lineWidth: 0.5)
        )
        .contentShape(Capsule())
    }

    // MARK: - Shared pieces

    /// Pane title + one-line takeaway (consistent card anatomy).
    private func paneHeader(_ title: String, _ takeaway: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Tr.t(title))
                .font(.pulse(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Text(Tr.t(takeaway))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    private var rangePicker: some View {
        HStack(spacing: 6) {
            ForEach(ProgressRange.allCases) { r in
                Button {
                    withAnimation(Pulse.Motion.standard) { range = r }
                    Haptics.select()
                } label: {
                    Text(r.label)
                        .font(.pulse(size: 13, weight: range == r ? .bold : .medium))
                        .foregroundColor(range == r ? Pulse.textPrimary : Pulse.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(range == r ? Pulse.ink.opacity(0.10) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
                .accessibilityAddTraits(range == r ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Pulse.ink.opacity(0.06), lineWidth: 0.5))
    }

    /// Sessions inside the shared time range (whole history for "All").
    private var rangeSessions: [TrainingSession] {
        guard let d = range.days,
              let from = Calendar.current.date(byAdding: .day, value: -d, to: Date()) else {
            return viewModel.allSessions
        }
        return viewModel.allSessions.filter { $0.date >= from }
    }

    // MARK: - Overview

    /// İrəliləyiş C3 · Tarixçə, top to bottom.
    @ViewBuilder
    private var overviewPane: some View {
        latestRecordHero
        RecordHistoryCard(sessions: viewModel.allSessions)
        Group {
            strengthCard
            rangePicker
            if typeFilter != nil { typeFilterChip }
            c3Tiles
            weekGoalCard
        }
        HabitGridCard(sessions: viewModel.allSessions)
        TrainingAgeCard(sessions: viewModel.allSessions, onOpen: { showTrainingAge = true })   // backlog wave 3 · 3B; Dec 30 9A opens Məşq yaşı
        WeeklyVolumeBarsCard(sessions: typedSessions) { c3Sheet = .volume }
        HStack(spacing: 8) {
            ProgressC3Tile(title: Tr.t("Weight"),
                           value: viewModel.weightLogs.count >= 2 ? String(format: "%.1f kq", abs(viewModel.totalWeightChange)).replacingOccurrences(of: ".", with: ",") : "—",
                           icon: viewModel.totalWeightChange < 0 ? "arrow.down" : (viewModel.totalWeightChange > 0 ? "arrow.up" : nil),
                           tint: Color(hex: "60A5FA")) { c3Sheet = .body }
            ProgressC3Tile(title: Tr.t("Overall"), value: "\(viewModel.totalSessionCount)", icon: nil,
                           tint: Pulse.textPrimary) { c3Sheet = .totals }
        }
        GoalPathCard(logs: viewModel.weightLogs) { c3Sheet = .body }   // backlog W2 B
        Group {
            MonthWrappedCard(sessions: viewModel.allSessions, filterCode: $typeFilter)
            TrainingWhenCard(sessions: typedSessions) { c3Sheet = .when }
            if viewModel.totalSessionCount < 6 { unlockCard }
            c3Rows
        }
        ProgressReturnedCards()   // Dec 24 "everything": correlation builder (+ fold-out)
    }

    // MARK: C3 pieces

    private var c3Header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Tr.t("Progress")).font(.pulse(size: 30, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
            Spacer()
            Text(verbatim: {
                let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
                let loc = lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
                return Date().formatted(Date.FormatStyle(locale: loc).day().month(.abbreviated))
            }()).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Menu {
                Button { c3Sheet = .share } label: { Label(Tr.t("Share cards"), systemImage: "square.and.arrow.up") }
                Button { c3Sheet = .howYouTrain } label: { Label(Tr.t("How you train"), systemImage: "line.3.horizontal.decrease") }
                Button { c3Sheet = .consistency } label: { Label(Tr.t("Consistency & trophies"), systemImage: "trophy.fill") }
                Button { c3Sheet = .totals } label: { Label(Tr.t("Overall"), systemImage: "square.stack.3d.up") }
                Button { showShareReport = true } label: { Label(Tr.t("Share report"), systemImage: "doc.richtext") }
                Divider()
                ForEach([PulseProgressSection.records, .history, .body]) { sec in
                    Button { withAnimation(Pulse.Motion.standard) { section = sec } } label: { Label(sec.title, systemImage: sec.icon) }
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

    /// "Güc · 12H ↑27% · Ən çox: <lift>" with a small line. Tap → Qüvvə.
    private var strengthCard: some View {
        Button {
            withAnimation(Pulse.Motion.standard) { section = .strength }
            Haptics.select()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: Tr.f("Strength · %@", range.label).uppercased())
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                }
                if let pct = headline?.strengthPct, pct >= 1 {
                    Text(verbatim: "↑\(pct)%").font(.pulse(size: 30, weight: .heavy, design: .rounded)).foregroundColor(Pulse.positive)
                } else if let pct = headline?.strengthPct, pct > -1 {
                    Text(Tr.t("Holding steady")).font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.nutrition)
                } else {
                    Text(verbatim: "\(headline?.sessionsNow ?? 0) \(Tr.t("workouts"))")
                        .font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.positive)
                }
                if let top = headline?.topLift {
                    Text(verbatim: Tr.f("Most: %@", top)).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .pulseSurface(padding: 16)
        }
        .buttonStyle(PulsePress())
    }

    /// Three tiles for the range: workouts · week streak · kg volume. Tap → Ümumi.
    private var c3Tiles: some View {
        HStack(spacing: 8) {
            // Workouts and kg follow the type filter; the week streak is always all workouts (same as Home).
            let typed = ofType(rangeSessions)
            ProgressC3Tile(title: Tr.t("workouts"), value: "\(typed.filter { GymWeek.isGym($0) }.count)", icon: nil,
                           tint: Pulse.textPrimary, center: true) { c3Sheet = .totals }
            ProgressC3Tile(title: Tr.t("week streak"), value: "\(weekStreak)", icon: nil,
                           tint: Pulse.textPrimary, center: true) { c3Sheet = .totals }
            ProgressC3Tile(title: Tr.t("kg volume"), value: compactVolume(volume(of: typed)), icon: nil,
                           tint: Pulse.textPrimary, center: true) { c3Sheet = .totals }
        }
    }

    /// Row 14 (mock `list()`): Davamlılıq və kuboklar · Necə məşq edirsən (chosen type) · Paylaşım kartları.
    private var c3Rows: some View {
        C3List {
            C3ListRow(icon: "trophy.fill", tint: Color(hex: "F5B544"), title: Tr.t("Consistency & trophies"),
                      value: ProgressC3L10n.f("%lld wk", weekStreak)) { c3Sheet = .consistency }
            C3Divider()
            C3ListRow(icon: "line.3.horizontal.decrease", tint: Color(hex: "2DD4BF"), title: Tr.t("How you train"),
                      value: ProgressTypeFilter.name(typeFilter, days: programDays)) { c3Sheet = .howYouTrain }
            C3Divider()
            C3ListRow(icon: "square.and.arrow.up", tint: Color(hex: "9AA1AE"), title: Tr.t("Share cards")) { c3Sheet = .share }
        }
    }

    // MARK: Workout-type filter (Necə məşq edirsən)

    private var programDays: [DaySnapshot] { TrainingDayStore.allSnapshots(context: modelContext) }

    /// Sessions of the chosen type (all of them when no type is chosen). Program days are read once.
    private func ofType(_ sessions: [TrainingSession]) -> [TrainingSession] {
        guard let f = typeFilter else { return sessions }
        let codes = Set(programDays.map(\.code))
        return sessions.filter { ProgressTypeFilter.matches($0, filter: f, programCodes: codes) }
    }

    private var typedSessions: [TrainingSession] { ofType(viewModel.allSessions) }

    private var typeFilterChip: some View {
        let days = programDays
        let color: Color = {
            guard let f = typeFilter else { return Pulse.textSecondary }
            if f == ProgressTypeFilter.otherCode { return Color(hex: "94A3B8") }
            return days.first { $0.code == f }?.color ?? Pulse.textSecondary
        }()
        return ProgressTypeFilterChip(name: ProgressTypeFilter.name(typeFilter, days: days), color: color) {
            withAnimation(Pulse.Motion.standard) { typeFilter = nil }
        }
    }

    @ViewBuilder
    private func c3SheetView(_ which: ProgressC3Sheet) -> some View {
        switch which {
        case .totals:
            NutritionCardSheet(title: Tr.t("Overall")) {
                HStack(spacing: 8) {
                    ProgressC3Tile(title: Tr.t("workouts"), value: "\(viewModel.totalSessionCount)", icon: nil, tint: Pulse.textPrimary, center: true) {}
                    ProgressC3Tile(title: Tr.t("weeks trained"), value: "\(trainedWeeks)", icon: nil, tint: Pulse.textPrimary, center: true) {}
                }
                HStack(spacing: 8) {
                    ProgressC3Tile(title: Tr.t("per week"), value: num1(Double(viewModel.totalSessionCount) / Double(max(1, trainedWeeks))).replacingOccurrences(of: ".", with: ","), icon: nil, tint: Pulse.textPrimary, center: true) {}
                    ProgressC3Tile(title: Tr.t("kg volume"), value: compactVolume(lifetimeVolume), icon: nil, tint: Pulse.textPrimary, center: true) {}
                }
                ConsistencyScoreCard(sessions: viewModel.allSessions, plannedPerWeek: TrainingDayStore.all(context: modelContext).count)
            }
        case .week:
            NutritionCardSheet(title: Tr.t("This week")) {
                weekGoalCard
                WeeklySummaryShareCard()
            }
        case .volume:
            NutritionCardSheet(title: Tr.t("Weekly trends")) {
                WeeklyVolumeTrendCard(sessions: typedSessions)
                WeeklyVolumeChart(vm: viewModel)
            }
        case .body:
            NutritionCardSheet(title: Tr.t("Body")) { bodyPane }
        case .consistency:
            // Mock: three trophy tiles (seriya · ən uzun ardıcıl · bu ay rekord); every old card kept below.
            NutritionCardSheet(title: Tr.t("Consistency & trophies")) {
                let monthStart = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
                let gold = Color(hex: "F5B544")
                HStack(spacing: 10) {
                    C3IconTile(icon: "trophy.fill", tint: gold,
                               value: ProgressC3L10n.f("%lld wk", weekStreak), label: ProgressC3L10n.t("streak"))
                    C3IconTile(icon: "trophy.fill", tint: gold,
                               value: ProgressC3L10n.f("%lld days", ProgressConsistency.longestDayRun(viewModel.allSessions)),
                               label: ProgressC3L10n.t("longest in a row"))
                    C3IconTile(icon: "trophy.fill", tint: gold,
                               value: "\(MonthWrappedCard.prCount(sessions: viewModel.allSessions, monthStart: monthStart))",
                               label: ProgressC3L10n.t("records this month"))
                }
                ConsistencyScoreCard(sessions: viewModel.allSessions, plannedPerWeek: TrainingDayStore.all(context: modelContext).count)
                TrophyCaseCard()
                WorkoutMilestonesCard(sessions: viewModel.allSessions)
            }
        case .howYouTrain:
            // Mock: the workout-type list with a check on the chosen one (filters the İcmal charts);
            // every old card kept below.
            NutritionCardSheet(title: Tr.t("How you train")) {
                // G1 B: the type list as a chip row; Nə vaxt məşq edirsən follows the chosen type.
                ProgressTypePickerList(filter: $typeFilter, days: programDays, sessions: viewModel.allSessions, chips: true)
                TrainingTimeAnalysisCard()
                ExercisePreferenceCard()
                TrainingSplitCard(sessions: viewModel.allSessions)
                TrainingFrequencyCard(sessions: typedSessions)
            }
        case .when:
            // Mock: the same card, then Ən çox gün and Pik vaxt; the old "best training time" card kept below.
            NutritionCardSheet(title: ProgressC3L10n.t("When you train")) {
                let st = TrainingWhenStats(sessions: typedSessions)
                if typeFilter != nil { typeFilterChip }
                TrainingWhenCard(sessions: typedSessions)
                if st.total > 0 {
                    C3List {
                        C3KVRow(label: ProgressC3L10n.t("Busiest day"),
                                value: st.topDay.map { ProgressC3L10n.weekdayFull[$0] } ?? "—")
                        C3Divider()
                        C3KVRow(label: ProgressC3L10n.t("Peak time"),
                                value: st.topHour.map { TrainingWhenStats.hourText($0, long: true) } ?? "—")
                    }
                }
                TrainingTimeAnalysisCard()
            }
        case .share:
            NutritionCardSheet(title: Tr.t("Share cards")) {
                ShareCardGallery()
                WeeklySummaryShareCard()
            }
        }
    }

    /// Weeks (Monday start) with at least one finished gym workout.
    private var trainedWeeks: Int {
        Set(viewModel.allSessions.filter { GymWeek.isGym($0) }.map { GymWeek.start(of: $0.date) }).count
    }

    /// Longest run of weeks that reached the plan (same rule as the week streak).
    private var longestWeekStreak: Int {
        let planned = max(1, TrainingDayStore.allSnapshots(context: modelContext).count)
        let cal = GymWeek.calendar
        var days: [Date: Set<Date>] = [:]
        for s in viewModel.allSessions where GymWeek.isGym(s) {
            days[GymWeek.start(of: s.date), default: []].insert(cal.startOfDay(for: s.date))
        }
        guard let first = days.keys.min() else { return 0 }
        var best = 0, run = 0
        var w = first
        let end = GymWeek.start()
        while w <= end {
            if (days[w]?.count ?? 0) >= planned { run += 1; best = max(best, run) } else if w != end { run = 0 }
            guard let next = cal.date(byAdding: .weekOfYear, value: 1, to: w) else { break }
            w = next
        }
        return max(best, weekStreak)
    }

    // MARK: Latest record (the win)

    @ViewBuilder
    private var latestRecordHero: some View {
        if let pr = ProgressAnalytics.headlinePR(sessions: viewModel.allSessions, daysBack: 14) {
            Button {
                withAnimation(Pulse.Motion.standard) { section = .records }
                Haptics.select()
            } label: {
            HStack(spacing: 14) {
                Image(systemName: "trophy.fill")
                    .font(.pulse(size: 26, weight: .bold))
                    .foregroundColor(Pulse.warning)
                    .frame(width: 52, height: 52)
                    .background(Pulse.warning.opacity(0.14))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(Tr.t("New personal record"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                    Text(pr.exerciseName)
                        .font(.pulse(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(2)
                    Text((pr.kind == .e1rm ? "≈ " : "") + String(format: "%.1f \(Tr.t("kg"))", pr.value) + (pr.reps.map { " × \($0)" } ?? ""))
                        .font(.pulse(size: 15, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .pulseSurface(padding: 16)
            }
            .buttonStyle(PulsePress())
        }
    }

    // MARK: This week (one clear goal + next step)

    private var weekGoalCard: some View {
        let days = TrainingDayStore.allSnapshots(context: modelContext)
        let goal = max(days.count, 1)
        let weekStart = GymWeek.start()
        let thisWeek = viewModel.allSessions.filter { GymWeek.isGym($0) && $0.date >= weekStart }
        // Same count as Home and Məşq: workout days this week (GymWeek).
        let done = min(GymWeek.dayCount(viewModel.allSessions), goal)
        let doneCodes = Set(thisWeek.map { $0.sessionType })
        let next = days.first { !doneCodes.contains($0.code) }
        let progress = Double(done) / Double(goal)
        return Button { c3Sheet = .week } label: { HStack(spacing: 16) {
            ZStack {
                Circle().stroke(Pulse.positive.opacity(0.15), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Pulse.positive, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(done)/\(goal)")
                    .font(.pulse(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
            }
            .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(done >= goal ? Tr.t("Week complete. Great work!") : Tr.t("This week"))
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                if let next, done < goal {
                    Text(Tr.f("Next up: %@", DayText.name(next.name)))
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textSecondary)
                } else {
                    Text(Tr.f("%lld sessions done", done))
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            Spacer(minLength: 0)
            // Week streak and the longest one (C3: "🔥 1 həftə · ən uzun 9").
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").foregroundColor(Pulse.energy)
                    Text(verbatim: Tr.f("%lld wk", weekStreak)).monospacedDigit()
                }
                .font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: Tr.f("longest %lld", longestWeekStreak))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
        .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    // MARK: Hero

    private var journeyHero: some View {
        let h = headline
        return VStack(alignment: .leading, spacing: 16) {
            // Plain-language interpretation first, numbers second.
            if let h {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: h.icon)
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(h.tone)
                        .frame(width: 32, height: 32)
                        .background(h.tone.opacity(0.14))
                        .clipShape(Circle())
                    Text(verbatim: h.text.prefix(1).uppercased() + h.text.dropFirst())
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 0) {
                journeyStat(
                    value: "\(h?.sessionsNow ?? 0)",
                    label: Tr.t("Sessions"),
                    delta: h.map { deltaCount($0.sessionsNow, $0.sessionsBefore) },
                    color: Pulse.energy
                )
                // One streak everywhere (GymWeek.streak), same number as Home's "N həftəlik seriya".
                journeyStat(
                    value: "\(weekStreak)",
                    label: Tr.t("Week streak"),
                    delta: nil,
                    color: weekStreak > 0 ? Pulse.positive : Pulse.textTertiary
                )
                journeyStat(
                    value: compactVolume(h?.volumeNow ?? 0),
                    label: Tr.t("Volume (kg)"),
                    delta: h.map { deltaPercent($0.volumeNow, $0.volumeBefore) },
                    color: Pulse.nutrition
                )
            }

            if viewModel.weightLogs.count >= 2 && viewModel.totalWeightChange != 0 {
                HStack(spacing: 8) {
                    Image(systemName: "scalemass")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.recovery)
                    Text(Tr.f("%+.1f kg total", viewModel.totalWeightChange))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    if viewModel.weeklyWeightChange != 0 {
                        Text("·").foregroundColor(Pulse.textTertiary)
                        Text(Tr.f("%+.1f kg/week", viewModel.weeklyWeightChange))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Pulse.recovery.opacity(0.08))
                .clipShape(Capsule())
                .frame(maxWidth: .infinity)
            }

            // Lifetime totals kept (previously the hero numbers).
            Text(Tr.f("Lifetime: %d sessions · %@ kg", viewModel.totalSessionCount, compactVolume(lifetimeVolume)))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 18)
        .opacity(hasAppeared ? 1 : 0)
        .offset(y: hasAppeared ? 0 : 15)
    }

    private func journeyStat(value: String, label: String, delta: String?, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.pulse(size: 26, weight: .bold, design: .rounded))
                .foregroundColor(color)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let delta {
                Text(delta)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func deltaCount(_ now: Int, _ before: Int) -> String {
        (before == 0 && now == 0) || now < before ? "" : Tr.f("%+d vs before", now - before)
    }

    private func deltaPercent(_ now: Double, _ before: Double) -> String {
        guard before > 0 else { return now > 0 ? Tr.t("new") : "" }
        guard now >= before else { return "" }
        return Tr.f("%+d%% vs before", Int(((now - before) / before * 100).rounded()))
    }

    private func compactVolume(_ total: Double) -> String {
        if total >= 1_000_000 { return String(format: "%.1fM", total / 1_000_000) }
        if total >= 1000 { return String(format: "%.0fk", total / 1000) }
        return String(format: "%.0f", total)
    }

    private func volume(of sessions: [TrainingSession]) -> Double {
        sessions.reduce(0.0) { t, s in
            t + s.exercises.reduce(0.0) { et, ex in
                et + ex.sets.filter { $0.isCompleted }.reduce(0.0) { $0 + $1.volumeKg }
            }
        }
    }

    private var lifetimeVolume: Double { volume(of: viewModel.allSessions) }

    // MARK: Headline engine
    //
    // Strength change = mean % change of each lift's best estimated 1RM
    // (Epley: w x (1 + reps/30), Epley 1985; only sets of 1-12 reps, where
    // rep-based estimates are least noisy - Mayhew et al. 1992, unverified)
    // between the current window and the equal-length window before it. For
    // "All" the recent half of history is compared with the earlier half.
    // It is an association with logged numbers, not proof of adaptation:
    // load, rep ranges and rest all change what you log.

    private func computeHeadline() -> ProgressHeadline? {
        let all = viewModel.allSessions
        guard let first = all.first else { return nil }
        let cal = Calendar.current
        let now = Date()
        let days: Int
        if let d = range.days { days = d } else {
            let span = cal.dateComponents([.day], from: first.date, to: now).day ?? 56
            days = max(28, span / 2)
        }
        guard let curStart = cal.date(byAdding: .day, value: -days, to: now),
              let prevStart = cal.date(byAdding: .day, value: -2 * days, to: now) else { return nil }
        let cur = all.filter { $0.date >= curStart && GymWeek.isGym($0) }
        let prev = all.filter { $0.date >= prevStart && $0.date < curStart && GymWeek.isGym($0) }

        func bestE1RM(_ sessions: [TrainingSession]) -> [String: Double] {
            var best: [String: Double] = [:]
            for s in sessions {
                for ex in s.exercises {
                    for set in ex.sets where set.isCompleted && set.weightKg > 0 && (1...12).contains(set.reps) {
                        let e = set.e1RMKg
                        if e > (best[ex.exerciseName] ?? 0) { best[ex.exerciseName] = e }
                    }
                }
            }
            return best
        }
        let a = bestE1RM(cur), b = bestE1RM(prev)
        var changes: [(String, Double)] = []
        for (name, now1) in a { if let was = b[name], was > 0 { changes.append((name, (now1 - was) / was * 100)) } }

        var h = ProgressHeadline(text: "", tone: Pulse.textSecondary, icon: "chart.line.uptrend.xyaxis")
        h.sessionsNow = cur.count; h.sessionsBefore = prev.count
        h.volumeNow = volume(of: cur); h.volumeBefore = volume(of: prev)
        let phrase = range.phrase

        if changes.isEmpty {
            h.text = cur.isEmpty
                ? Tr.f("No sessions in %@ - one workout restarts your trend", phrase)
                : Tr.f("%d sessions in %@. Repeat the same lifts to see your strength trend", cur.count, phrase)
            h.icon = "figure.strengthtraining.traditional"
            return h
        }
        h.hasTrend = true
        let mean = changes.map(\.1).reduce(0, +) / Double(changes.count)
        let top = changes.max { $0.1 < $1.1 }!
        let pct = Int(mean.rounded())
        h.strengthPct = pct; h.topLift = top.0
        if mean >= 1 {
            h.text = Tr.f("Strength is up %d%% over %@. %@ is your biggest gain", pct, phrase, top.0)
            h.tone = Pulse.positive; h.icon = "arrow.up.right"
        } else if mean <= -1 {
            // Never lead with a drop: show consistency instead (a dip is usually fatigue or a lighter block).
            h.text = Tr.f("%d sessions in %@. Showing up is what builds strength", cur.count, phrase)
            h.tone = Pulse.positive; h.icon = "flame.fill"
        } else {
            h.text = Tr.f("Strength is holding steady over %@. Best lift: %@", phrase, top.0)
            h.tone = Pulse.nutrition; h.icon = "equal"
        }
        return h
    }

    // MARK: Unlock hints (thin-data state)

    private var unlockCard: some View {
        let hasRepeat = headline?.hasTrend ?? false
        return VStack(alignment: .leading, spacing: 10) {
            Text(Tr.t("Unlock more insights"))
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            unlockRow(done: hasRepeat, text: Tr.t("Log the same lift in two periods to see your strength trend"))
            unlockRow(done: viewModel.weightLogs.count >= 2, text: Tr.t("Log your body weight twice to see your body trend"))
            unlockRow(done: viewModel.totalSessionCount >= 6, text: Tr.t("Finish 6 sessions to unlock training load analysis"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }

    private func unlockRow(done: Bool, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.pulse(.bodySm))
                .foregroundColor(done ? Pulse.positive : Pulse.textTertiary)
            Text(text)
                .font(.pulse(.caption))
                .foregroundColor(done ? Pulse.textTertiary : Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Explore list (tap-through to each pane)

    private var exploreList: some View {
        VStack(spacing: 0) {
            let panes = PulseProgressSection.allCases.filter { $0 != .overview }
            ForEach(Array(panes.enumerated()), id: \.element.id) { idx, s in
                Button {
                    withAnimation(Pulse.Motion.standard) { section = s }
                    Haptics.select()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: s.icon)
                            .font(.pulse(.caption))
                            .foregroundColor(s.color)
                            .frame(width: 30, height: 30)
                            .background(s.color.opacity(0.12))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title)
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                            Text(s.blurb)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                .buttonStyle(PulsePress(scale: 0.99))
                if idx < panes.count - 1 {
                    Divider().background(Pulse.ink.opacity(0.06)).padding(.leading, 58)
                }
            }
        }
        .pulseCard(tint: Pulse.positive, radius: 24, padding: 0)
    }

    // MARK: - Strength

    @ViewBuilder
    private var strengthPane: some View {
        OutlierFixCard()
        paneHeader("Am I getting stronger?", "Your lifts against standards and over time")
        HiddenProgressCard()   // Z2: same weight, faster reps (Apple Watch)
        VelocityMaxCard()      // N3: estimated max from rep speed
        RecordHistoryCard(sessions: viewModel.allSessions)
        StrengthStandardsCard(sessions: viewModel.allSessions)
        ExerciseProgressionCard(sessions: viewModel.allSessions)

        recordsLinkRow

        PulseCollapsible(title: "Strength details", icon: "chart.line.uptrend.xyaxis", color: Pulse.hydration) {
            DeepTileGrid(refresh: DeepTileKey.of(viewModel.allSessions, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Strength Radar"), color: Pulse.hydration, summary: { await DeepSummary.strengthRadar(viewModel.allSessions, modelContext) }) {
                    StrengthRadarCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Strength : Bodyweight"), color: Pulse.hydration, summary: { await DeepSummary.strengthToWeight(viewModel.allSessions, modelContext, appState) }) {
                    StrengthToWeightCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Estimated 1RM Tracker"), color: Pulse.hydration, summary: { await DeepSummary.estimatedOneRM(viewModel.allSessions, modelContext, appState) }) {
                    EstimatedOneRMCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Exercise Trends"), color: Pulse.hydration, summary: { await DeepSummary.exerciseSparkline(viewModel.allSessions, modelContext) }) {
                    ExerciseSparklineCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Progressive Overload"), color: Pulse.hydration, summary: { await DeepSummary.progressiveOverload(viewModel.allSessions, modelContext) }) {
                    ProgressiveOverloadCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Exercise Alternatives"), color: Pulse.hydration, summary: { await DeepSummary.exerciseAlternatives(viewModel.allSessions, modelContext) }) {
                    ExerciseAlternativesCard(sessions: viewModel.allSessions)
                }
            }
        }

        PulseCollapsible(title: "Muscles", icon: "figure.strengthtraining.traditional", color: Pulse.positive) {
            DeepTileGrid(refresh: DeepTileKey.of(viewModel.allSessions, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Weekly Body Map"), color: Pulse.positive, summary: { await DeepSummary.weeklyBodyMap(viewModel.allSessions, modelContext) }) {
                    WeeklyBodyMapCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Recovery Focus"), color: Pulse.positive, summary: { await DeepSummary.muscleRecoveryInsight(viewModel.allSessions, modelContext) }) {
                    MuscleRecoveryInsightCard(sessions: viewModel.allSessions)
                }
                if !PlateauEngine.detect(sessions: viewModel.allSessions).isEmpty {
                    DeepTile(title: Tr.t("Stalled Lifts"), color: Pulse.positive, summary: { await DeepSummary.plateau(viewModel.allSessions, modelContext) }) {
                        PlateauCard(sessions: viewModel.allSessions)
                    }
                }
            }
        }
    }

    // MARK: - Records (one list: latest, then every record view inside one fold)

    private var recordsLinkRow: some View {
        Button {
            withAnimation(Pulse.Motion.standard) { section = .records }
            Haptics.select()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "trophy.fill")
                    .font(.pulse(size: 15))
                    .foregroundColor(Pulse.warning)
                Text(Tr.t("See all my records"))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .pulseSurface(padding: 14)
        }
        .buttonStyle(PulsePress())
    }

    @ViewBuilder
    private var recordsPane: some View {
        paneHeader("My records", "Your personal bests, newest first")
        RecentPRsCard(sessions: viewModel.allSessions)
        PRWallCard(sessions: viewModel.allSessions)
        PulseCollapsible(title: "More record views", icon: "trophy.fill", color: Pulse.nutrition) {
            DeepTileGrid(refresh: DeepTileKey.of(viewModel.allSessions, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("PR Timeline"), color: Pulse.nutrition, summary: { await DeepSummary.prTimeline(viewModel.allSessions, modelContext) }) {
                    PRTimelineCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: DeepL10n.t("Personal bests", az: "Şəxsi rekordlar", tr: "Kişisel rekorlar", ru: "Личные рекорды"), color: Pulse.nutrition, summary: { await DeepSummary.personalBestTimeline(viewModel.allSessions, modelContext) }) {
                    PersonalBestTimelineCard()
                }
                DeepTile(title: Tr.t("Volume PRs"), color: Pulse.nutrition, summary: { await DeepSummary.volumePR(viewModel.allSessions, modelContext, appState) }) {
                    VolumePRCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Muscle work this week"), color: Pulse.nutrition, summary: { await DeepSummary.volumeLandmark(viewModel.allSessions, modelContext) }) {
                    VolumeLandmarkCard(sessions: viewModel.allSessions)
                }
            }
        }
    }

    // MARK: - Body

    @ViewBuilder
    private var bodyPane: some View {
        paneHeader("Body", "Your weight first, the rest explains it")
        ProgressWeightChart(vm: viewModel)

        CardCarousel {
            CarouselCard { BodyCompositionCard() }
            CarouselCard { BodyRecompCard() }
            CarouselCard { VO2MaxCard() }
            CarouselCard { FitnessAgeCard() }
            if !bodySignals.isEmpty {
                CarouselCard { BodySignalsCard(insights: bodySignals) }
            }
            CarouselCard {
                Button { showBodyTracking = true } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(Pulse.ai.opacity(0.15))
                                .frame(width: 40, height: 40)
                            Image(systemName: "ruler.fill")
                                .font(.pulse(size: 16))
                                .foregroundColor(Pulse.ai)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Tr.t("Body Tracking"))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                            Text(Tr.t("Measurements & progress photos"))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        HStack {
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pulseSurfaceGlow(color: Pulse.ai, padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                .buttonStyle(PulsePress())
            }
        }
    }

    // MARK: - Load (shares the time range)

    @ViewBuilder
    private var loadPane: some View {
        // Yük (C3): his render front + back, lit by this week's sets, with set-count chips.
        WeekBodyLoadCard(sessions: viewModel.allSessions)
        FatigueWeeksCard(sessions: viewModel.allSessions)   // backlog wave 3 · 4A
        paneHeader("Training load", "Are you doing enough, and not too much?")
        rangePicker
        let ss = rangeSessions
        loadSummaryCard
        ACWRCard()
        LoadVarietyCard()
        ActivityCostCard()

        PulseCollapsible(title: "Volume and variety", icon: "chart.bar.fill", color: Pulse.ai) {
            DeepTileGrid(refresh: DeepTileKey.of(ss, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Training Phase"), color: Pulse.ai, summary: { await DeepSummary.periodization(ss, modelContext) }) {
                    PeriodizationCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Weekly Trends"), color: Pulse.ai, summary: { await DeepSummary.weeklyVolumeTrend(ss, modelContext) }) {
                    WeeklyVolumeTrendCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Rep Range Distribution"), color: Pulse.ai, summary: { await DeepSummary.repRangeAnalysis(ss, modelContext) }) {
                    RepRangeAnalysisCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Workout Density"), color: Pulse.ai, summary: { await DeepSummary.workoutDensity(ss, modelContext) }) {
                    WorkoutDensityCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Volume by Muscle (4 wk)"), color: Pulse.ai, summary: { await DeepSummary.muscleVolume(ss, modelContext) }) {
                    MuscleVolumeChart(sessions: ss)
                }
                DeepTile(title: Tr.t("Weekly Rhythm"), color: Pulse.ai, summary: { await DeepSummary.weeklyLoad(ss, modelContext) }) {
                    WeeklyLoadCard(sessions: ss)
                }
            }
        }

        PulseCollapsible(title: "Tiredness and rest", icon: "battery.75percent", color: Pulse.warning) {
            DeepTileGrid(refresh: DeepTileKey.of(ss, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Session Intensity"), color: Pulse.warning, summary: { await DeepSummary.workoutIntensityScore(ss, modelContext) }) {
                    WorkoutIntensityScoreCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Fatigue Index"), color: Pulse.warning, summary: { await DeepSummary.fatigueIndex(ss, modelContext) }) {
                    FatigueIndexCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Muscle Freshness"), color: Pulse.warning, summary: { await DeepSummary.muscleFreshness(ss, modelContext) }) {
                    MuscleFreshnessMap(sessions: ss)
                }
                DeepTile(title: Tr.t("Muscle Balance"), color: Pulse.warning, summary: { await DeepSummary.muscleBalance(ss, modelContext) }) {
                    MuscleBalanceCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Rest Time Analytics"), color: Pulse.warning, summary: { await DeepSummary.restTimeAnalytics(ss, modelContext) }) {
                    RestTimeAnalyticsCard(sessions: ss)
                }
            }
        }

        PulseGaugesCard(sessions: ss)   // backlog wave 6 · 1A: load and recovery as two dials (tiles below stay)

        PulseCollapsible(title: "Heart rate", icon: "heart.fill", color: Pulse.hydration) {
            DeepTileGrid(refresh: DeepTileKey.of(ss, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("HR Zone Distribution"), color: Pulse.hydration, summary: { await DeepSummary.hrZoneDistribution(ss, modelContext) }) {
                    HRZoneDistributionCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Your HR zones"), color: Pulse.hydration, summary: { await DeepSummary.personalHRZones(ss, modelContext) }) {
                    PersonalHRZoneCard()
                }
                DeepTile(title: Tr.t("30-day Load"), color: Pulse.hydration, summary: { await DeepSummary.trimpTimeline(ss, modelContext) }) {
                    TrimpTimelineCard(sessions: ss)
                }
                DeepTile(title: Tr.t("HR Recovery"), color: Pulse.hydration, summary: { await DeepSummary.hrRecovery(ss, modelContext) }) {
                    HRRecoveryCard(sessions: ss)
                }
            }
        }

        PulseCollapsible(title: "Apple Watch", icon: "applewatch", color: Pulse.recovery) {
            DeepTileGrid(refresh: DeepTileKey.of(ss, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Apple Watch · last 30 days"), color: Pulse.recovery, summary: { await DeepSummary.watchReport(ss, modelContext) }) {
                    WatchReportCard()
                }
            }
        }

        PulseCollapsible(title: "Session notes", icon: "clock.fill", color: Pulse.recovery) {
            DeepTileGrid(refresh: DeepTileKey.of(ss, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Effort trend"), color: Pulse.recovery, summary: { await DeepSummary.rpeTrend(ss, modelContext) }) {
                    RPETrendCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Mood → performance"), color: Pulse.recovery, summary: { await DeepSummary.moodPerformance(ss, modelContext) }) {
                    MoodPerformanceCard()
                }
                DeepTile(title: Tr.t("Session Duration"), color: Pulse.recovery, summary: { await DeepSummary.sessionDurationTrend(ss, modelContext) }) {
                    SessionDurationTrendCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Session Baselines"), color: Pulse.recovery, summary: { await DeepSummary.sessionBaselines(ss, modelContext) }) {
                    SessionBaselinesCard(sessions: ss)
                }
                DeepTile(title: Tr.t("Felt vs Measured"), color: Pulse.recovery, summary: { await DeepSummary.feltVsMeasured(ss, modelContext) }) {
                    FeltVsMeasuredCard(sessions: ss)
                }
            }
        }
    }

    /// One plain sentence + three numbers for the chosen range (no jargon).
    private var loadSummaryCard: some View {
        let ss = rangeSessions.filter { GymWeek.isGym($0) }   // gym workouts only: walks are not "workouts"
        let weeks = max(1.0, Double(range.days ?? 84) / 7.0)
        let perWeek = Double(ss.count) / weeks
        let vol = volume(of: ss)
        let sentence: String
        if ss.isEmpty {
            sentence = Tr.t("No workouts in this period yet. One session starts your trend.")
        } else {
            // Frequency only: the "is this week too much?" verdict lives in the load card below,
            // so the two can never disagree.
            sentence = Tr.f("You trained about %@ times a week in this period.", num1(perWeek))
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text(sentence)
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 0) {
                journeyStat(value: "\(ss.count)", label: Tr.t("Workouts"), delta: nil, color: Pulse.energy)
                journeyStat(value: num1(perWeek), label: Tr.t("Per week"), delta: nil, color: Pulse.positive)
                journeyStat(value: compactVolume(vol), label: Tr.t("Volume (kg)"), delta: nil, color: Pulse.nutrition)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
    }

    // MARK: - History

    @ViewBuilder
    private var historyPane: some View {
        paneHeader("History", "Every session, day by day")
        TrainingCalendarV2()
        SessionHistoryCardV2()

        PulseCollapsible(title: "Milestones", icon: "star.fill", color: Pulse.nutrition) {
            DeepTileGrid(refresh: DeepTileKey.of(viewModel.allSessions, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Milestones"), color: Pulse.nutrition, summary: { await DeepSummary.workoutMilestones(viewModel.allSessions, modelContext) }) {
                    WorkoutMilestonesCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("Training Activity"), color: Pulse.nutrition, summary: { await DeepSummary.trainingHeatmap(viewModel.allSessions, modelContext) }) {
                    TrainingHeatmapCard()
                }
                DeepTile(title: Tr.t("Weekly Training Volume"), color: Pulse.nutrition, summary: { await DeepSummary.weeklyVolume(viewModel.allSessions, modelContext) }) {
                    WeeklyVolumeChart(vm: viewModel)
                }
            }
        }

        PulseCollapsible(title: "How you train", icon: "calendar", color: Pulse.hydration) {
            DeepTileGrid(refresh: DeepTileKey.of(viewModel.allSessions, appState.dataRefreshTrigger)) {
                DeepTile(title: Tr.t("Best training time"), color: Pulse.hydration, summary: { await DeepSummary.trainingTimeAnalysis(viewModel.allSessions, modelContext) }) {
                    TrainingTimeAnalysisCard().requiresPro()
                }
                DeepTile(title: Tr.t("Your exercise preferences"), color: Pulse.hydration, summary: { await DeepSummary.exercisePreference(viewModel.allSessions, modelContext) }) {
                    ExercisePreferenceCard().requiresPro()
                }
                DeepTile(title: Tr.t("Training Split"), color: Pulse.hydration, summary: { await DeepSummary.trainingSplit(viewModel.allSessions, modelContext) }) {
                    TrainingSplitCard(sessions: viewModel.allSessions)
                }
                DeepTile(title: Tr.t("When You Train"), color: Pulse.hydration, summary: { await DeepSummary.trainingFrequency(viewModel.allSessions, modelContext) }) {
                    TrainingFrequencyCard()
                }
            }
        }
    }

    // MARK: - Insights

    @ViewBuilder
    private var insightsPane: some View {
        paneHeader("Patterns", "What Paya noticed in your data (hints, not proof)")
        GymBrainSummaryCard(sessionCount: viewModel.allSessions.count)
        MetricExplorerView()   // Noop D15: pick a signal, see its trend
        HabitCalendarCard()    // Noop D5: a habit's days vs the next morning's heart recovery
        CorrelationInsightsCard()
    }
}


extension PulseProgressView {
    /// Weeks in a row that reached the planned number of workout days (same as Home).
    var weekStreak: Int {
        GymWeek.streak(viewModel.allSessions, planned: max(1, TrainingDayStore.allSnapshots(context: modelContext).count))
    }
}
