import SwiftUI
import SwiftData
import Charts

// MARK: - Progress Tab (Redesigned)
//
// Before: 57 cards across 4 segments, each segment a vertical card dump.
// After: Same 4 segments, but each uses collapsible thematic groups so
// users see 3-4 sections per segment, not 13-21 cards. Nothing removed —
// every card still renders, just grouped by function.
//
// Design principle: Lead with the HERO visualization per segment, then
// group related analytics into collapsible sections with descriptive headers.

enum ProgressSection: String, CaseIterable, Identifiable {
    case strength = "Strength"
    case body = "Body"
    case load = "Load"
    case consistency = "Consistency"
    var id: String { rawValue }
}

struct ProgressTabView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var viewModel = ProgressViewModel()
    @State private var bodySignals: [WellnessCorrelationEngine.Insight] = []
    @State private var showBodyTracking = false
    @State private var section: ProgressSection = .strength

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 10) {

                    // Summary stats — always visible
                    ProgressStatsRow(vm: viewModel, onSelectSection: { section = $0 })

                    Picker("Section", selection: $section) {
                        ForEach(ProgressSection.allCases) { s in
                            Text(Tr.t(s.rawValue)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.top, 4)

                    switch section {
                    case .strength:
                        strengthSection
                    case .body:
                        bodySection
                    case .load:
                        loadSection
                    case .consistency:
                        consistencySection
                    }

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(width: geo.size.width)
            }
            }
            .navigationTitle("Progress")
            .navigationBarTitleDisplayMode(.large)
        }
        .onAppear {
            viewModel.loadAll(context: modelContext)
            Task { bodySignals = await WellnessCorrelationEngine.analyzeToday(context: modelContext) }
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            viewModel.loadAll(context: modelContext)
            Task { bodySignals = await WellnessCorrelationEngine.analyzeToday(context: modelContext) }
        }
        .sheet(isPresented: $showBodyTracking) {
            BodyTrackingView()
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // STRENGTH (18 cards → 3 groups)
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    @ViewBuilder
    private var strengthSection: some View {
        // HERO: Achievements + PRs (always visible)
        TrophyCaseCard()
        StrengthStandardsCard(sessions: viewModel.allSessions)

        // Group 1: Personal Records
        ProgressCollapsible(
            title: Tr.t("Personal records"),
            icon: "trophy.fill",
            color: "F59E0B"
        ) {
            PersonalBestTimelineCard()
            PRWallCard(sessions: viewModel.allSessions)
            PRTimelineCard(sessions: viewModel.allSessions)
            RecentPRsCard(sessions: viewModel.allSessions)
            VolumePRCard(sessions: viewModel.allSessions)
            VolumeLandmarkCard(sessions: viewModel.allSessions)
        }

        // Group 2: Strength Analysis
        ProgressCollapsible(
            title: Tr.t("Strength analysis"),
            icon: "chart.line.uptrend.xyaxis",
            color: "2563EB"
        ) {
            StrengthRadarCard(sessions: viewModel.allSessions)
            StrengthToWeightCard(sessions: viewModel.allSessions)
            EstimatedOneRMCard(sessions: viewModel.allSessions)
            ExerciseSparklineCard(sessions: viewModel.allSessions)
            ProgressiveOverloadCard(sessions: viewModel.allSessions)
            ExerciseAlternativesCard(sessions: viewModel.allSessions)
            ExerciseProgressionCard(sessions: viewModel.allSessions)
        }

        // Group 3: Muscle & Recovery
        ProgressCollapsible(
            title: Tr.t("Muscle & recovery"),
            icon: "figure.strengthtraining.traditional",
            color: "059669"
        ) {
            WeeklyBodyMapCard(sessions: viewModel.allSessions)
            MuscleRecoveryInsightCard(sessions: viewModel.allSessions)
            if !PlateauEngine.detect(sessions: viewModel.allSessions).isEmpty {
                PlateauCard(sessions: viewModel.allSessions)
            }
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // BODY (5 cards — already manageable)
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    @ViewBuilder
    private var bodySection: some View {
        ProgressWeightChart(vm: viewModel)
        BodyCompositionCard()
        BodyRecompCard()
        VO2MaxCard()
        if !bodySignals.isEmpty {
            BodySignalsCard(insights: bodySignals)
        }
        Button { showBodyTracking = true } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Pulse.ai.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: "ruler.fill")
                        .foregroundColor(Pulse.ai)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Body Tracking")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Measurements & progress photos")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // LOAD (21 cards → 4 groups)
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    @ViewBuilder
    private var loadSection: some View {
        // HERO: Intensity score + ACWR (always visible)
        WorkoutIntensityScoreCard(sessions: viewModel.allSessions)
        ACWRCard()

        // Group 1: Volume & Periodization
        ProgressCollapsible(
            title: Tr.t("Volume & periodization"),
            icon: "chart.bar.fill",
            color: "8B5CF6"
        ) {
            PeriodizationCard(sessions: viewModel.allSessions)
            WeeklyVolumeTrendCard(sessions: viewModel.allSessions)
            RepRangeAnalysisCard(sessions: viewModel.allSessions)
            WorkoutDensityCard(sessions: viewModel.allSessions)
            MuscleVolumeChart(sessions: viewModel.allSessions)
            WeeklyLoadCard(sessions: viewModel.allSessions)
        }

        // Group 2: Fatigue & Recovery
        ProgressCollapsible(
            title: Tr.t("Fatigue & recovery"),
            icon: "battery.75percent",
            color: "F59E0B"
        ) {
            FatigueIndexCard(sessions: viewModel.allSessions)
            MuscleFreshnessMap(sessions: viewModel.allSessions)
            MuscleBalanceCard(sessions: viewModel.allSessions)
            RestTimeAnalyticsCard(sessions: viewModel.allSessions)
        }

        // Group 3: Heart Rate & Biometrics
        ProgressCollapsible(
            title: Tr.t("Heart rate & biometrics"),
            icon: "heart.fill",
            color: "DC2626"
        ) {
            HRZoneDistributionCard(sessions: viewModel.allSessions)
            PersonalHRZoneCard()
            TrimpTimelineCard(sessions: viewModel.allSessions)
            HRRecoveryCard(sessions: viewModel.allSessions)
        }

        // Group 4: Session Trends
        ProgressCollapsible(
            title: Tr.t("Session trends"),
            icon: "clock.fill",
            color: "0891B2"
        ) {
            RPETrendCard(sessions: viewModel.allSessions)
            MoodPerformanceCard()
            SessionDurationTrendCard(sessions: viewModel.allSessions)
            SessionBaselinesCard(sessions: viewModel.allSessions)
            FeltVsMeasuredCard(sessions: viewModel.allSessions)
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // CONSISTENCY (13 cards → 3 groups)
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    @ViewBuilder
    private var consistencySection: some View {
        // HERO: Score + summary
        WeeklySummaryShareCard()
        ConsistencyScoreCard(
            sessions: viewModel.allSessions,
            plannedPerWeek: 3
        )

        // Group 1: Training Patterns
        ProgressCollapsible(
            title: Tr.t("Training patterns"),
            icon: "calendar",
            color: "2563EB"
        ) {
            TrainingTimeAnalysisCard()
                .requiresPro()
            ExercisePreferenceCard()
                .requiresPro()
            TrainingSplitCard(sessions: viewModel.allSessions)
            TrainingFrequencyCard()
        }

        // Group 2: History & Milestones
        ProgressCollapsible(
            title: Tr.t("History & milestones"),
            icon: "star.fill",
            color: "F59E0B"
        ) {
            WorkoutMilestonesCard(sessions: viewModel.allSessions)
            TrainingHeatmapCard()
            WeeklyVolumeChart(vm: viewModel)
            TrainingCalendarV2()
        }

        // Group 3: Insights
        ProgressCollapsible(
            title: Tr.t("Insights"),
            icon: "lightbulb.fill",
            color: "059669"
        ) {
            SessionHistoryCardV2()
            CorrelationInsightsCard()
        }
    }
}

// MARK: - Collapsible Section Component

struct ProgressCollapsible<Content: View>: View {
    let title: String
    let icon: String
    let color: String
    @ViewBuilder let content: () -> Content

    @State private var isExpanded = false

    var body: some View {
        VStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.pulse(.caption))
                        .foregroundColor(Color(hex: color))
                        .frame(width: 26, height: 26)
                        .background(Color(hex: color).opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    Text(title)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Pulse.surfaceFallback)
                .clipShape(RoundedRectangle(cornerRadius: 14))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
            .buttonStyle(PulsePress())

            if isExpanded {
                content()
            }
        }
    }
}

// MARK: - Body Signals Card

struct BodySignalsCard: View {
    var insights: [WellnessCorrelationEngine.Insight]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg.rectangle")
                    .foregroundColor(Pulse.recovery)
                Text("Body signals today")
                    .font(.pulse(size: 15, weight: .bold))
                Spacer()
            }
            ForEach(insights) { insight in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: insight.icon)
                        .font(.pulse(.caption))
                        .foregroundColor(Color(hex: insight.colorHex))
                        .padding(.top, 1)
                    Text(insight.text)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("Based on today's heart rate against logged meals and water — patterns worth noticing. Estimate, not medical.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .padding(.top, 2)
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Stats Row

struct ProgressStatsRow: View {
    @Environment(AppState.self) private var appState
    var vm: ProgressViewModel
    var onSelectSection: (ProgressSection) -> Void

    private var useLbs: Bool { appState.profile.prefersLbs }

    var body: some View {
        HStack(spacing: 10) {
            ProgressStatChip(
                value: "\(vm.totalSessionCount)",
                label: Tr.t("Total Sessions"),
                icon: "dumbbell.fill",
                color: Pulse.hydration,
                action: { onSelectSection(.consistency) }
            )
            ProgressStatChip(
                value: "\(vm.currentStreak)",
                label: Tr.t("Week Streak"),
                icon: "flame.fill",
                color: Pulse.warning,
                action: { onSelectSection(.consistency) }
            )
            ProgressStatChip(
                value: vm.weightLogs.isEmpty
                    ? "--"
                    : num1(useLbs ? vm.totalWeightChange * WeightUnit.lbPerKg : vm.totalWeightChange),
                label: useLbs ? Tr.t("lbs Change") : Tr.t("kg Change"),
                icon: "arrow.up.arrow.down",
                color: Pulse.hydration,
                action: { onSelectSection(.body) }
            )
        }
    }
}

struct ProgressStatChip: View {
    var value: String
    var label: String
    var icon: String
    var color: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.pulse(.caption))
                    .foregroundColor(color)
                Text(value)
                    .font(.pulse(size: 16, weight: .bold))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .foregroundColor(Pulse.textPrimary)
                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PulsePress())
    }
}

// MARK: - Weight Chart

struct ProgressWeightChart: View {
    @Environment(AppState.self) private var appState
    var vm: ProgressViewModel

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }
    private func convert(_ kg: Double) -> Double { useLbs ? kg * WeightUnit.lbPerKg : kg }

    /// Y range hugs the data (min-1 ... max+1) so the line is never flat against a 0 baseline.
    private var weightDomain: ClosedRange<Double> {
        let vals = vm.last30Weights.map { convert($0.weightKg) }
        guard let lo = vals.min(), let hi = vals.max() else { return 0...1 }
        return (lo - 1)...(hi + 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Tr.t("Body Weight"))
                        .font(.pulse(size: 15, weight: .semibold))
                    if !vm.weightLogs.isEmpty {
                        HStack(spacing: 8) {
                            Text(Tr.f("%.1f %@ now",
                                        convert(vm.weightLogs.last?.weightKg ?? 0), Tr.t(unit)))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                            if vm.weightLogs.count >= 2 {
                                Text(Tr.f("%+.1f %@ total",
                                            convert(vm.totalWeightChange), Tr.t(unit)))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }
                    }
                }
                Spacer()
                Text(Tr.t("Last 30 entries"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            if vm.last30Weights.isEmpty {
                EmptyChartPlaceholder(
                    icon: "scalemass.fill",
                    message: Tr.t("Log your weight to see the trend")
                )
            } else {
                Chart(vm.last30Weights, id: \.id) { entry in
                    LineMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", convert(entry.weightKg))
                    )
                    .foregroundStyle(Pulse.hydration)
                    .interpolationMethod(.catmullRom)

                    AreaMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", convert(entry.weightKg))
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Pulse.hydration.opacity(0.2),
                                Pulse.hydration.opacity(0.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", convert(entry.weightKg))
                    )
                    .foregroundStyle(Pulse.hydration)
                    .symbolSize(16)
                }
                .frame(height: 85)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) {
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: false)
                            .font(.pulse(.caption))
                    }
                }
                .chartYScale(domain: weightDomain)
                .chartYAxis {
                    AxisMarks(position: .trailing,
                              values: .automatic(desiredCount: 4)) {
                        AxisValueLabel()
                            .font(.pulse(.caption))
                    }
                }
            }

            if vm.weightLogs.count >= 2 {
                HStack(spacing: 6) {
                    Image(systemName: "scalemass")
                        .foregroundColor(Pulse.textTertiary)
                        .font(.pulse(.caption))
                    Text(Tr.f("%+.1f %@ over the last 7 entries",
                                convert(vm.weeklyWeightChange), Tr.t(unit)))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    Spacer()
                }
            }

            if let projection = ProjectionEngine.weightProjection(logs: vm.weightLogs), abs(projection.weeklyRateKg) >= 0.05 {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.up.right.circle")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Text(Tr.f("If this pace continues: ~%.1f %@ in 4 weeks, ~%.1f %@ in 8. A straight-line estimate, not a guarantee.", convert(projection.projectedIn4Weeks), Tr.t(unit), convert(projection.projectedIn8Weeks), Tr.t(unit)))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
        }
        .payaCard(padding: 12)
    }
}

// MARK: - Weekly Volume Chart

struct WeeklyVolumeChart: View {
    @Environment(AppState.self) private var appState
    var vm: ProgressViewModel

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Weekly Training Volume")
                .font(.pulse(size: 15, weight: .semibold))

            if vm.weeklyVolumes.isEmpty {
                EmptyChartPlaceholder(
                    icon: "chart.bar.fill",
                    message: Tr.t("Complete sessions to see volume trends")
                )
            } else {
                Chart(vm.weeklyVolumes) { week in
                    BarMark(
                        x: .value("Week", week.weekStart,
                                  unit: .weekOfYear),
                        y: .value("Volume", useLbs ? week.volume * WeightUnit.lbPerKg : week.volume)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Pulse.hydration,
                                     Color(hex: "7c3aed")],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .cornerRadius(6)
                }
                .frame(height: 120)
                // Dec 30 (Emin's screenshot: "19 okt26 okt2 noy…" ran into each other): a label every 3rd week,
                // day + short month, and labels that would still touch are dropped.
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear, count: 3)) {
                        AxisGridLine().foregroundStyle(Color.clear)
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated), collisionResolution: .greedy)
                            .font(.pulse(.caption))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing,
                              values: .automatic(desiredCount: 3)) {
                        AxisValueLabel()
                            .font(.pulse(.caption))
                    }
                }

                if let latest = vm.weeklyVolumes.last {
                    let vol = useLbs ? latest.volume * WeightUnit.lbPerKg : latest.volume
                    HStack(spacing: 6) {
                        Image(systemName: "dumbbell.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.hydration)
                        Text(Tr.f("%.0f %@ this week · %d sessions",
                                    vol, Tr.t(unit),
                                    latest.sessionCount)
                             .replacingOccurrences(of: String(format: "%.0f", vol), with: Int(vol.rounded()).formatted()))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
            }
        }
        .payaCard(padding: 12)
    }
}

// MARK: - Section Header

struct ProgressSectionHeader: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.pulse(size: 13, weight: .bold))
            .foregroundColor(Pulse.textTertiary)
            .textCase(.uppercase)
            .padding(.horizontal, 2)
            .padding(.top, 4)
    }
}

// MARK: - Empty Placeholder

struct EmptyChartPlaceholder: View {
    var icon: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.pulse(size: 32))
                .foregroundColor(Pulse.textDisabled)
            Text(message)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
    }
}
