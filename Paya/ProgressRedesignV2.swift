import SwiftUI
import SwiftData

private func historyDurationLabel(_ minutes: Int) -> String {
    minutes > 0 ? Tr.f("%d min", minutes) : Tr.t("Duration not recorded")
}

// MARK: - Training Calendar V2
// Month-based calendar: real dates, day-code colors from your actual
// training days, month navigation, tap a day to see its sessions.

struct TrainingCalendarV2: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var monthOffset = 0
    @State private var sessionsByDay: [Date: [TrainingSession]] = [:]
    @State private var dayColors: [String: String] = [:]   // code -> hex
    @State private var selectedDate: Date? = nil

    private var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2   // Monday
        return c
    }

    private var displayedMonth: Date {
        calendar.date(byAdding: .month, value: monthOffset, to: Date()) ?? Date()
    }

    private var monthTitle: String {
        displayedMonth.formatted(.dateTime.month(.wide).year())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                Text("Training Calendar")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Button {
                    monthOffset -= 1
                    selectedDate = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(width: 44, height: 44)
                        .background(Pulse.surfaceElevatedFallback, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel("Previous month")
                Text(monthTitle)
                    .font(.pulse(.caption))
                    .lineLimit(1)
                    .frame(minWidth: 54)
                Button {
                    if monthOffset < 0 {
                        monthOffset += 1
                        selectedDate = nil
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(monthOffset < 0 ? Pulse.textSecondary : Pulse.textDisabled)
                        .frame(width: 44, height: 44)
                        .background(Pulse.surfaceElevatedFallback, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel("Next month")
                .disabled(monthOffset >= 0)
            }

            // Weekday labels
            HStack(spacing: 4) {
                ForEach([
                    (abbreviation: "Mo", name: "Monday"),
                    (abbreviation: "Tu", name: "Tuesday"),
                    (abbreviation: "We", name: "Wednesday"),
                    (abbreviation: "Th", name: "Thursday"),
                    (abbreviation: "Fr", name: "Friday"),
                    (abbreviation: "Sa", name: "Saturday"),
                    (abbreviation: "Su", name: "Sunday")
                ], id: \.abbreviation) { day in
                    Text(day.abbreviation)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Tr.t(day.name))
                }
            }

            // Grid
            let days = monthDays()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let date = day {
                        CalendarDayCell(
                            date: date,
                            sessions: sessionsByDay[calendar.startOfDay(for: date)] ?? [],
                            dayColors: dayColors,
                            isToday: calendar.isDateInToday(date),
                            isSelected: selectedDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false,
                            isFuture: date > Date()
                        )
                        .onTapGesture {
                            let key = calendar.startOfDay(for: date)
                            if !(sessionsByDay[key] ?? []).isEmpty {
                                withAnimation(.spring(response: 0.25)) {
                                    selectedDate = selectedDate == date ? nil : date
                                }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(date.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue((sessionsByDay[calendar.startOfDay(for: date)] ?? []).isEmpty ? "No session" : "Session logged")
                        .accessibilityAddTraits((sessionsByDay[calendar.startOfDay(for: date)] ?? []).isEmpty ? [] : .isButton)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }

            // Selected day detail
            if let selected = selectedDate {
                let key = calendar.startOfDay(for: selected)
                let daySessions = sessionsByDay[key] ?? []
                if !daySessions.isEmpty {
                    Divider()
                    ForEach(daySessions, id: \.id) { session in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color(hex: dayColors[session.sessionType] ?? "6B7280"))
                                .frame(width: 8, height: 8)
                            Text(session.sessionType)
                                .font(.pulse(size: 13, weight: .bold))
                            Text(historyDurationLabel(session.durationMinutes))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                            Spacer()
                            Text(selected.formatted(.dateTime.day().month()))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
            }

            // Month summary
            HStack {
                let count = sessionsInDisplayedMonth()
                Image(systemName: "checkmark.circle.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.positive)
                Text("\(count) session\(count == 1 ? "" : "s") this month")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                Spacer()
            }
        }
        .payaCard(padding: 14)
        .onAppear { reload() }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in reload() }
        .onChange(of: monthOffset) { _, _ in reload() }
    }

    // MARK: - Data

    private func reload() {
        let pid = ActiveProfile.id

        // Sessions in a generous window around the displayed month
        let monthStart = calendar.dateInterval(of: .month, for: displayedMonth)?.start ?? Date()
        let windowStart = calendar.date(byAdding: .day, value: -7, to: monthStart) ?? monthStart
        let windowEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? Date()

        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate {
                $0.profileId == pid && $0.isCompleted == true &&
                $0.date >= windowStart && $0.date <= windowEnd
            }
        )
        let sessions = (try? modelContext.fetch(descriptor)) ?? []

        var grouped: [Date: [TrainingSession]] = [:]
        for s in sessions {
            let key = calendar.startOfDay(for: s.date)
            grouped[key, default: []].append(s)
        }
        sessionsByDay = grouped

        // Day code -> color from current training day configs
        var colors: [String: String] = [:]
        for config in TrainingDayStore.all(context: modelContext) {
            colors[config.code] = config.colorHex
        }
        dayColors = colors
    }

    private func monthDays() -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth) else { return [] }
        let firstDay = interval.start
        let dayCount = calendar.range(of: .day, in: .month, for: displayedMonth)?.count ?? 30

        // Leading blanks so day 1 lands on its weekday (Monday-first)
        let weekdayOfFirst = calendar.component(.weekday, from: firstDay)   // 1=Sun...7=Sat
        let leadingBlanks = (weekdayOfFirst - calendar.firstWeekday + 7) % 7

        var days: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for offset in 0..<dayCount {
            days.append(calendar.date(byAdding: .day, value: offset, to: firstDay))
        }
        return days
    }

    private func sessionsInDisplayedMonth() -> Int {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth) else { return 0 }
        return sessionsByDay
            .filter { $0.key >= interval.start && $0.key < interval.end }
            .reduce(0) { $0 + $1.value.count }
    }
}

struct CalendarDayCell: View {
    let date: Date
    let sessions: [TrainingSession]
    let dayColors: [String: String]
    let isToday: Bool
    let isSelected: Bool
    let isFuture: Bool

    private var dayNumber: String {
        "\(Calendar.current.component(.day, from: date))"
    }

    private var cellColor: Color {
        guard let first = sessions.first else {
            return Pulse.surfaceElevatedFallback
        }
        return Color(hex: dayColors[first.sessionType] ?? "2563EB")
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(sessions.isEmpty
                      ? Pulse.surfaceElevatedFallback
                      : cellColor.opacity(isSelected ? 1.0 : 0.85))
            Text(dayNumber)
                .font(.pulse(size: 13, weight: sessions.isEmpty ? .regular : .bold))
                .foregroundColor(
                    sessions.isEmpty
                        ? (isFuture ? .secondary.opacity(0.35) : .secondary)
                        : .white
                )
        }
        .frame(height: 44)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isToday ? Pulse.warning : .clear, lineWidth: 2)
        )
    }
}

// MARK: - Session History V2
// Profile-scoped, resolves names + colors from your ACTUAL training days.

struct SessionHistoryCardV2: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var sessions: [TrainingSession] = []
    @State private var dayMap: [String: (name: String, colorHex: String)] = [:]
    @State private var sessionToEdit: TrainingSession? = nil
    @State private var sessionToShare: TrainingSession? = nil
    @State private var sessionToReview: TrainingSession? = nil
    @State private var activityToOpen: TrainingSession? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Session History")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text("Tap for summary")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            if sessions.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.pulse(size: 22))
                            .foregroundColor(Pulse.textTertiary)
                        Text("No sessions completed yet")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                }
                .padding(.vertical, 20)
            } else {
                ForEach(sessions, id: \.id) { session in
                  HStack(spacing: 4) {
                    Button {
                        if session.sourceRaw == "appleFitness", session.externalWorkoutId != nil {
                            activityToOpen = session
                        } else {
                            sessionToReview = session
                        }
                    } label: {
                        HistoryRowV2(
                            session: session,
                            dayInfo: dayMap[session.sessionType]
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PulsePress())
                    if session.sourceRaw != "appleFitness" {
                        Button {
                            sessionToShare = session
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textSecondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Share workout")
                    }
                  }
                    .contextMenu {
                        Button {
                            sessionToShare = session
                        } label: {
                            Label("Share workout", systemImage: "square.and.arrow.up")
                        }
                        if session.sourceRaw != "appleFitness" {
                            Button {
                                sessionToEdit = session
                            } label: {
                                Label("Edit session", systemImage: "pencil")
                            }
                        }
                        Button(role: .destructive) {
                            delete(session)
                        } label: {
                            Label("Delete session", systemImage: "trash")
                        }
                    }
                    if session.id != sessions.last?.id {
                        Divider()
                    }
                }
            }
        }
        .payaCard(padding: 16)
        .sheet(item: $sessionToEdit) { session in
            SessionEditView(session: session)
        }
        .sheet(item: $sessionToShare) { session in
            SessionShareSheet(session: session)
        }
        .fullScreenCover(item: $sessionToReview) { session in
            SessionCelebrationView(session: session, mode: .review, onEdit: {
                sessionToReview = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { sessionToEdit = session }
            }) {
                sessionToReview = nil
            }
        }
        .sheet(item: $activityToOpen) { session in
            ActivityDetailView(session: session)
        }
        .onAppear { reload() }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in reload() }
    }

    private func reload() {
        let pid = ActiveProfile.id
        var descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 15
        sessions = (try? modelContext.fetch(descriptor)) ?? []

        var map: [String: (String, String)] = [:]
        for config in TrainingDayStore.all(context: modelContext) {
            map[config.code] = (config.name, config.colorHex)
        }
        dayMap = map
    }

    private func delete(_ session: TrainingSession) {
        modelContext.delete(session)
        try? modelContext.save()
        reload()
        Haptics.warning()
    }
}

struct HistoryRowV2: View {
    @Environment(AppState.self) private var appState
    var session: TrainingSession
    var dayInfo: (name: String, colorHex: String)?

    private var color: Color {
        Color(hex: dayInfo?.colorHex ?? "6B7280")
    }

    private var displayName: String {
        session.sourceRaw == "appleFitness" ? session.sessionType : (dayInfo.map { DayText.name($0.name) } ?? Tr.t("Workout"))
    }

    private var totalVolume: Double {
        session.exercises.reduce(0.0) { total, ex in
            total + ex.sets.filter { $0.isCompleted }
                .reduce(0.0) { $0 + ($1.weightKg * Double($1.reps)) }
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(color.opacity(0.15))
                    .frame(width: 36, height: 36)
                if session.sourceRaw == "appleFitness" {
                    Image(systemName: "figure.run")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(color)
                } else {
                    Image(systemName: "dumbbell.fill")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(color)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(displayName)
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if session.sourceRaw == "appleFitness" {
                        Text("Apple Fitness")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(Capsule())
                    }
                }
                Text(verbatim: session.date.formatted(.dateTime.day().month(.abbreviated).weekday(.abbreviated)))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if session.sourceRaw != "appleFitness" && totalVolume > 0 {
                    Text(verbatim: String(format: "%.0f %@", appState.profile.prefersLbs ? totalVolume * 2.20462 : totalVolume, appState.profile.prefersLbs ? "lbs" : "kg"))
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                        .monospacedDigit()
                }
                HStack(spacing: 4) {
                    if session.isFlareDay {
                        Image(systemName: "flame.fill")
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.energyText)
                    }
                    Text(historyDurationLabel(session.durationMinutes))
                        .font(.pulse(size: 13, weight: .regular))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundColor(Pulse.textSecondary)
                        .monospacedDigit()
                }
            }

            Image(systemName: "chevron.right")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(.vertical, 4)
    }
}
