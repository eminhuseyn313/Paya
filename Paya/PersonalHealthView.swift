import SwiftUI
import SwiftData
import CoreLocation
import Charts

struct PersonalHealthView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var overview: DayOverview?
    @State private var isLoading = true
    @State private var calendarService = CalendarService.shared
    @State private var weatherService = WeatherService.shared
    @State private var showFullDay = false
    @State private var selectedDate = Date()
    @State private var weekSummaries: [WeekDaySummary] = []
    @State private var isLoadingWeek = true
    @State private var readiness: ReadinessEngine.Report?
    @State private var showReadinessDetail = false
    @State private var dayProgress = LoadProgress(total: 6)
    @State private var weekProgress = LoadProgress(total: 7)

    private var isToday: Bool { Calendar.current.isDateInToday(selectedDate) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {

                    DayNavigator(selectedDate: $selectedDate, isToday: isToday) {
                        Task { await load() }
                    }

                    if !calendarService.isAuthorized || permissionNeedsWeather {
                        PermissionBanner(
                            calendarService: calendarService,
                            weatherService: weatherService,
                            onGranted: { Task { await load() } }
                        )
                    }

                    if isLoading {
                        RealProgressBar(
                            progress: dayProgress,
                            title: isToday ? Tr.t("Building today's picture…") : Tr.t("Loading that day…")
                        )
                        .padding(.top, 60)
                    } else if let overview {

                        // Readiness card (today only)
                        if isToday, let readiness {
                            Button { showReadinessDetail = true } label: {
                                ReadinessMiniCard(report: readiness)
                            }
                            .buttonStyle(PulsePress())
                        }

                        // Walk nudge
                        if isToday, let nudge = PersonalHealthTimelineEngine.suggestedWalkWindow(blocks: overview.hours) {
                            NudgeCard(text: nudge)
                        }

                        // Symptom log — quick entry + today's logged symptoms
                        if isToday {
                            SymptomTimelineCard(symptomLogs: overview.symptomLogs, onLogged: { Task { await load() } })
                        }

                        // Quick stats — 2x2 grid
                        SummaryStatsGrid(overview: overview)

                        // Today's connections
                        if !overview.insights.isEmpty {
                            InsightsCard(insights: overview.insights)
                        }

                        // BODY section — biometrics grouped (always shown; includes sleep-missing hint)
                        BodySection(overview: overview)

                        // ACTIVITY section — steps + calories
                        ActivitySection(overview: overview)

                        // ENVIRONMENT section — weather + noise
                        if hasEnvironmentData(overview) {
                            EnvironmentSection(overview: overview)
                        }

                        // Timeline — hour by hour
                        TimelineSection(hours: displayedHours(overview), showFullDay: $showFullDay)

                        // Weekly patterns
                        if isLoadingWeek {
                            RealProgressBar(progress: weekProgress, title: Tr.t("Building this week's picture…"))
                                .padding(.top, 8)
                        } else if !weekSummaries.isEmpty {
                            WeeklyPatternsCard(summaries: weekSummaries)
                        }
                    }

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .navigationTitle("Personal Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .task { await load() }
            .task { await loadWeek() }
            .sheet(isPresented: $showReadinessDetail) {
                if let readiness {
                    ReadinessDetailView(report: readiness)
                }
            }
        }
    }

    private func loadWeek() async {
        isLoadingWeek = true
        weekProgress.reset(total: 7)
        weekSummaries = await PersonalHealthTimelineEngine.buildWeekSummary(context: modelContext, progress: weekProgress)
        isLoadingWeek = false
    }

    private var permissionNeedsWeather: Bool {
        weatherService.authorizationStatus != .authorizedWhenInUse && weatherService.authorizationStatus != .authorizedAlways
    }

    private func displayedHours(_ overview: DayOverview) -> [HourBlock] {
        showFullDay ? overview.hours : overview.hours.filter { $0.hasAnyData || (6...23).contains($0.hour) }
    }

    private func load() async {
        isLoading = true
        dayProgress.reset(total: 6)
        overview = await PersonalHealthTimelineEngine.build(for: selectedDate, context: modelContext, progress: dayProgress)
        if isToday {
            readiness = ReadinessEngine.compute(store: BiometricStore.shared, context: modelContext)
        }
        isLoading = false
    }

    private func hasBodyData(_ o: DayOverview) -> Bool {
        o.hours.contains { $0.avgHR != nil } || o.sleepHours != nil
    }

    private func hasEnvironmentData(_ o: DayOverview) -> Bool {
        o.hours.contains { $0.weather != nil || $0.noiseDb != nil }
    }
}

// MARK: - Day Navigator

struct DayNavigator: View {
    @Binding var selectedDate: Date
    let isToday: Bool
    var onChange: () -> Void

    private var label: String {
        if isToday { return Tr.t("Today") }
        if Calendar.current.isDateInYesterday(selectedDate) { return Tr.t("Yesterday") }
        return selectedDate.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        HStack {
            Button {
                selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
                onChange()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.pulse(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Pulse.surfaceFallback)
                    .clipShape(Circle())
            }
            .accessibilityLabel("Previous day")

            Spacer()

            Text(label)
                .font(.pulse(size: 15, weight: .bold))

            Spacer()

            Button {
                selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
                onChange()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(isToday ? Color.clear : Pulse.surfaceFallback)
                    .clipShape(Circle())
                    .opacity(isToday ? 0.3 : 1)
            }
            .disabled(isToday)
            .accessibilityLabel("Next day")
        }
    }
}

// MARK: - Permission Banner

struct PermissionBanner: View {
    var calendarService: CalendarService
    var weatherService: WeatherService
    var onGranted: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundColor(Pulse.ai)
                Text("Connect the full picture")
                    .font(.pulse(size: 15, weight: .bold))
            }
            Text("Add your calendar and location to see events and weather alongside your health data.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)

            HStack(spacing: 8) {
                if !calendarService.isAuthorized {
                    Button {
                        Task {
                            _ = await calendarService.requestAccess()
                            onGranted()
                        }
                    } label: {
                        Label("Calendar", systemImage: "calendar")
                            .font(.pulse(.caption))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Pulse.ai.opacity(0.12))
                            .foregroundColor(Pulse.aiText)
                            .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                }
                if weatherService.authorizationStatus != .authorizedWhenInUse && weatherService.authorizationStatus != .authorizedAlways {
                    Button {
                        weatherService.requestAccess()
                    } label: {
                        Label("Weather", systemImage: "location.fill")
                            .font(.pulse(.caption))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Pulse.ai.opacity(0.12))
                            .foregroundColor(Pulse.aiText)
                            .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                }
            }
        }
        .padding(14)
        .background(Pulse.ai.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Pulse.ai.opacity(0.2), lineWidth: 1))
    }
}

// MARK: - Readiness Mini Card

struct ReadinessMiniCard: View {
    let report: ReadinessEngine.Report
    private var state: PulseState { Pulse.state(.recovery, Double(report.score)) }
    private var color: Color { state.color }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.15), lineWidth: 6)
                    .frame(width: 54, height: 54)
                Circle()
                    .trim(from: 0, to: Double(report.score) / 100.0)
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 54, height: 54)
                    .rotationEffect(.degrees(-90))
                    .animation(PayaAnimation.dataChange, value: report.score)
                HeroNumberText(value: "\(report.score)", size: 17, color: color)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Tr.t("Recovery")) \(report.score) \(Tr.t("of 100")), \(state.label)")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(Tr.t("Recovery"))
                        .font(.pulse(size: 15, weight: .bold))
                    PulseStateChip(state: state)
                }
                if let note = report.journeyNotes.first {
                    Text(note)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(Tr.t("Estimate, not medical."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            Spacer()
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Nudge Card

struct NudgeCard: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "figure.walk.circle.fill")
                .font(.title3)
                .foregroundColor(Pulse.warning)
            Text(text)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(12)
        .background(Pulse.warning.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Pulse.warning.opacity(0.2), lineWidth: 1))
    }
}

// MARK: - Summary Stats Grid

struct SummaryStatsGrid: View {
    let overview: DayOverview

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: HomeSpace.gridGap) {
            StatTile(icon: "figure.walk", value: "\(overview.totalSteps)", label: "Steps today", color: "059669")
            StatTile(icon: "moon.fill", value: overview.sleepHours.map { DurationText.hm($0) } ?? "—", label: "Sleep", color: "8B5CF6")
            StatTile(icon: "fork.knife", value: "\(overview.mealCount)", label: "Meals logged", color: "D97706")
            StatTile(icon: "drop.fill", value: "\(overview.totalWaterMl)ml", label: "Water", color: "0891B2")
        }
    }
}

struct StatTile: View {
    let icon: String
    let value: String
    let label: String
    let color: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.pulse(.bodySm))
                .foregroundColor(Color(hex: color))
            Text(value)
                .font(.pulse(size: 20, weight: .bold))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 12)
    }
}

// MARK: - Insights Card

struct InsightsCard: View {
    let insights: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .foregroundColor(Pulse.hydration)
                Text("Today's connections")
                    .font(.pulse(size: 15, weight: .bold))
            }
            ForEach(insights, id: \.self) { insight in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(Pulse.hydration)
                        .frame(width: 4, height: 4)
                        .padding(.top, 6)
                    Text(insight)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Body Section (HR + Sleep)

struct BodySection: View {
    let overview: DayOverview

    private var hrData: [(hour: Int, hr: Double)] {
        overview.hours.compactMap { block in
            guard let hr = block.avgHR else { return nil }
            return (block.hour, hr)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(icon: "heart.text.clipboard", title: "Body", color: "FF5A8A")

            if !hrData.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Heart Rate")
                            .font(.pulse(.caption))
                        Spacer()
                        if let min = hrData.map(\.hr).min(), let max = hrData.map(\.hr).max() {
                            Text("\(Int(min))–\(Int(max)) bpm")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    Chart(hrData, id: \.hour) { point in
                        LineMark(
                            x: .value("Hour", point.hour),
                            y: .value("BPM", point.hr)
                        )
                        .foregroundStyle(Pulse.vitals)
                        .interpolationMethod(.catmullRom)

                        AreaMark(
                            x: .value("Hour", point.hour),
                            y: .value("BPM", point.hr)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Pulse.vitals.opacity(0.15), Color.clear],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.catmullRom)
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18]) { val in
                            AxisValueLabel {
                                if let h = val.as(Int.self) {
                                    Text(h == 0 ? "12A" : h == 12 ? "12P" : h < 12 ? "\(h)A" : "\(h-12)P")
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 80)
                }
                .payaCard(padding: 12)
            }

            if let sleep = overview.sleepHours {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Pulse.ai.opacity(0.12))
                            .frame(width: 40, height: 40)
                        Image(systemName: "moon.fill")
                            .font(.pulse(size: 16))
                            .foregroundColor(Pulse.ai)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: DurationText.hm(sleep))
                            .font(.pulse(size: 15, weight: .bold))
                        let quality = sleep >= 7 ? Tr.t("Within the usual 7-9 h") : sleep >= 6 ? Tr.t("A little below the usual 7-9 h") : Tr.t("Below the usual 7-9 h")
                        Text(quality)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.positive)
                    }
                    Spacer()
                    if let onset = overview.sleepOnsetHour {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Bedtime")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                            let hr = Int(onset) % 24
                            let mn = Int((onset - Double(Int(onset))) * 60)
                            let h12 = hr % 12 == 0 ? 12 : hr % 12
                            Text(String(format: "%d:%02d%@", h12, mn, hr < 12 || hr == 24 ? "am" : "pm"))
                                .font(.pulse(.caption))
                        }
                    }
                }
                .payaCard(padding: 12)
            } else {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Pulse.ai.opacity(0.12))
                            .frame(width: 40, height: 40)
                        Image(systemName: "moon.fill")
                            .font(.pulse(size: 16))
                            .foregroundColor(Pulse.ai)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sleep")
                            .font(.pulse(size: 15, weight: .bold))
                        Text("No sleep data — wear your Apple Watch to bed, or check Health app permissions for Sleep.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    Spacer()
                }
                .payaCard(padding: 12)
            }
        }
    }
}

// MARK: - Activity Section (Steps chart)

struct ActivitySection: View {
    let overview: DayOverview

    private var stepData: [(hour: Int, steps: Int)] {
        overview.hours.filter { $0.steps > 0 }.map { ($0.hour, $0.steps) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(icon: "figure.walk", title: "Activity", color: "059669")

            if !stepData.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Steps by Hour")
                            .font(.pulse(.caption))
                        Spacer()
                        Text("\(overview.totalSteps) total")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }

                    Chart(stepData, id: \.hour) { point in
                        BarMark(
                            x: .value("Hour", point.hour),
                            y: .value("Steps", point.steps)
                        )
                        .foregroundStyle(Pulse.positive.opacity(0.7))
                        .cornerRadius(3)
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18]) { val in
                            AxisValueLabel {
                                if let h = val.as(Int.self) {
                                    Text(h == 0 ? "12A" : h == 12 ? "12P" : h < 12 ? "\(h)A" : "\(h-12)P")
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 70)
                }
                .payaCard(padding: 12)
            }

            if overview.sunnyHoursWalked > 0 || overview.timeInDaylightMin > 0 {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Pulse.warning.opacity(0.12))
                            .frame(width: 36, height: 36)
                        Image(systemName: "sun.max.fill")
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.warning)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        if overview.timeInDaylightMin > 0 {
                            Text("\(overview.timeInDaylightMin) min in daylight")
                                .font(.pulse(.caption))
                        }
                        if overview.sunnyHoursWalked > 0 {
                            Text(verbatim: Tr.f("%lld sunny hours with steps", overview.sunnyHoursWalked))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                    Spacer()
                }
                .payaCard(padding: 12)
            }
        }
    }
}

// MARK: - Environment Section (Weather + Noise)

struct EnvironmentSection: View {
    let overview: DayOverview

    private var weatherHours: [(hour: Int, temp: Double, icon: String, sunny: Bool)] {
        overview.hours.compactMap { block in
            guard let w = block.weather else { return nil }
            return (block.hour, w.temperatureC, w.systemImage, w.isSunny)
        }
    }

    private var noiseHours: [(hour: Int, db: Double)] {
        overview.hours.compactMap { block in
            guard let n = block.noiseDb else { return nil }
            return (block.hour, n)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(icon: "cloud.sun", title: "Environment", color: "0891B2")

            if !weatherHours.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Temperature")
                            .font(.pulse(.caption))
                        Spacer()
                        if let min = weatherHours.map(\.temp).min(), let max = weatherHours.map(\.temp).max() {
                            Text("\(Int(min))°–\(Int(max))°C")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    Chart(weatherHours, id: \.hour) { point in
                        LineMark(
                            x: .value("Hour", point.hour),
                            y: .value("Temp", point.temp)
                        )
                        .foregroundStyle(Pulse.recovery)
                        .interpolationMethod(.catmullRom)
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18]) { val in
                            AxisValueLabel {
                                if let h = val.as(Int.self) {
                                    Text(h == 0 ? "12A" : h == 12 ? "12P" : h < 12 ? "\(h)A" : "\(h-12)P")
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 60)

                    // Weather condition icons row
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 2) {
                            ForEach(weatherHours.filter { [6,8,10,12,14,16,18,20].contains($0.hour) }, id: \.hour) { w in
                                VStack(spacing: 2) {
                                    Image(systemName: w.icon)
                                        .font(.pulse(.caption))
                                        .foregroundColor(w.sunny ? Pulse.warning : .secondary)
                                    Text("\(Int(w.temp))°")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                    Text(hourLabel(w.hour))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                .frame(width: 36)
                            }
                        }
                    }
                }
                .payaCard(padding: 12)
            }

            if !noiseHours.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Ambient Noise")
                            .font(.pulse(.caption))
                        Spacer()
                        let loud = noiseHours.filter { $0.db >= 70 }.count
                        if loud > 0 {
                            Text(verbatim: Tr.f("%lld hours above 70 dB", loud))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.warning)
                        }
                    }

                    Chart(noiseHours, id: \.hour) { point in
                        BarMark(
                            x: .value("Hour", point.hour),
                            y: .value("dB", point.db)
                        )
                        .foregroundStyle(point.db >= 70 ? Pulse.warning.opacity(0.8) : Pulse.recovery.opacity(0.5))
                        .cornerRadius(3)
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18]) { val in
                            AxisValueLabel {
                                if let h = val.as(Int.self) {
                                    Text(h == 0 ? "12A" : h == 12 ? "12P" : h < 12 ? "\(h)A" : "\(h-12)P")
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 60)
                }
                .payaCard(padding: 12)
            }
        }
    }

    private func hourLabel(_ h: Int) -> String {
        let h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h12)\(h < 12 ? "a" : "p")"
    }
}

// MARK: - Section Label

struct SectionLabel: View {
    let icon: String
    let title: String
    let color: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(Color(hex: color))
            Text(title.uppercased())
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(.top, 4)
    }
}

// MARK: - Weekly Patterns

struct WeeklyPatternsCard: View {
    let summaries: [WeekDaySummary]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.day.timeline.left")
                    .foregroundColor(Pulse.positive)
                Text("This week's pattern")
                    .font(.pulse(size: 15, weight: .bold))
            }

            Chart(summaries) { day in
                BarMark(
                    x: .value("Day", day.weekdayLabel),
                    y: .value("Steps", day.totalSteps)
                )
                .foregroundStyle(Pulse.positive.opacity(0.8))
                .cornerRadius(4)
            }
            .frame(height: 110)
            .chartYAxis(.hidden)

            HStack(spacing: 0) {
                ForEach(summaries) { day in
                    VStack(spacing: 3) {
                        if let sleep = day.sleepHours {
                            Text(DurationText.hm(sleep))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.aiText)
                        } else {
                            Text("—")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        if let energy = day.checkInEnergy {
                            Image(systemName: energy >= 3 ? "bolt.fill" : "bolt.slash")
                                .font(.pulse(.caption))
                                .foregroundColor(energy >= 3 ? Pulse.warning : .secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                ForEach(PersonalHealthTimelineEngine.buildWeekInsights(summaries), id: \.self) { insight in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(Pulse.positive)
                            .frame(width: 4, height: 4)
                            .padding(.top, 6)
                        Text(insight)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Timeline (Hour by Hour)

struct TimelineSection: View {
    let hours: [HourBlock]
    @Binding var showFullDay: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(icon: "clock", title: "Timeline", color: "6B7280")
                Spacer()
                Button(showFullDay ? Tr.t("Waking hours") : Tr.t("Full 24h")) {
                    withAnimation { showFullDay.toggle() }
                }
                .font(.pulse(.caption))
            }

            VStack(spacing: 0) {
                ForEach(hours) { hour in
                    HourRow(block: hour)
                    if hour.id != hours.last?.id {
                        Divider().padding(.leading, 52)
                    }
                }
            }
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: PayaRadius.card))
        }
    }
}

struct HourRow: View {
    let block: HourBlock

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(block.label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .frame(width: 42, alignment: .leading)
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 4) {
                // Primary data chips
                HStack(spacing: 6) {
                    if block.isAsleep {
                        DataChip(icon: "moon.fill", text: "Sleep", color: "8B5CF6")
                    }
                    if block.steps > 0 {
                        DataChip(icon: "figure.walk", text: "\(block.steps)", color: "059669")
                    }
                    if let hr = block.avgHR {
                        DataChip(icon: "heart.fill", text: "\(Int(hr))", color: "FF5A8A")
                    }
                    if !block.meals.isEmpty {
                        DataChip(icon: "fork.knife", text: "\(block.meals.count)", color: "D97706")
                    }
                    if block.waterMl > 0 {
                        DataChip(icon: "drop.fill", text: "\(block.waterMl)ml", color: "0891B2")
                    }
                    Spacer()
                }

                // Events
                ForEach(block.events) { event in
                    Text(event.title)
                        .font(.pulse(.caption))
                        .foregroundColor(Color(hex: event.calendarColorHex))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(hex: event.calendarColorHex).opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }

                // Meals
                ForEach(block.meals, id: \.id) { meal in
                    Text("\(meal.name): \(meal.food)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 8)

            Spacer()
        }
        .padding(.horizontal, 12)
        .background(block.isAsleep ? Pulse.ai.opacity(0.05) : Color.clear)
        .opacity(block.hasAnyData ? 1.0 : 0.45)
    }
}

// MARK: - Data Chip

struct DataChip: View {
    let icon: String
    let text: String
    let color: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.pulse(.caption))
            Text(text)
                .font(.pulse(.caption))
        }
        .foregroundColor(Color(hex: color))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color(hex: color).opacity(0.08))
        .clipShape(Capsule())
    }
}
