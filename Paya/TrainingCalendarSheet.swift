import SwiftUI
import SwiftData

// MARK: - Training Calendar
// Opened from Home's "This week" card. A full month view: every day shows whether you
// trained (✓), what is planned (the day's session letter), or nothing. Tap a day to see
// what you did. Month arrows move through history. Read-only; data comes from the same
// TrainingSession / TrainingDay stores the rest of the app uses.

struct TrainingCalendarSheet: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var monthStart: Date = Self.startOfMonth(.now)
    @State private var selectedDay: Date? = Calendar.current.startOfDay(for: .now)
    @State private var sessions: [TrainingSession] = []
    @State private var plan: [DaySnapshot] = []
    @State private var sessionToReview: TrainingSession?
    @State private var sessionToEdit: TrainingSession?
    @State private var activityToOpen: TrainingSession?
    @Environment(AppState.self) private var appState

    private var calendar: Calendar { Calendar.current }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    monthHeader
                    summaryRow
                    weekdayHeader
                    monthGrid
                    selectedDayCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Training calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .fullScreenCover(item: $sessionToReview) { session in
                SessionCelebrationView(session: session, mode: .review, onEdit: {
                    sessionToReview = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { sessionToEdit = session }
                }) {
                    sessionToReview = nil
                }
                .environment(appState)
            }
            .sheet(item: $sessionToEdit, onDismiss: load) { SessionEditView(session: $0) }
            .sheet(item: $activityToOpen) { ActivityDetailView(session: $0) }
            .task { load() }
            .onChange(of: monthStart) { _, _ in load() }
        }
    }

    // MARK: Header

    private var monthHeader: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous month")
            Spacer()
            Text(monthStart, format: .dateTime.month(.wide).year())
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(calendar.isDate(monthStart, equalTo: .now, toGranularity: .month))
            .accessibilityLabel("Next month")
        }
        .foregroundColor(Pulse.textPrimary)
    }

    private var summaryRow: some View {
        let monthSessions = sessions.filter { calendar.isDate($0.date, equalTo: monthStart, toGranularity: .month) && $0.isCompleted }
        let minutes = monthSessions.reduce(0) { $0 + $1.durationMinutes }
        let activeDays = Set(monthSessions.map { calendar.startOfDay(for: $0.date) }).count
        return HStack(spacing: 10) {
            stat("\(monthSessions.count)", "sessions")
            stat("\(activeDays)", "active days")
            stat(minutes >= 60 ? Tr.f("%lldh %lldm", minutes / 60, minutes % 60) : Tr.f("%lldm", minutes), "trained")
        }
    }

    private func stat(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Text(label)
                .font(.pulse(size: 11, weight: .medium))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Grid

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(Array(orderedWeekdaySymbols.enumerated()), id: \.offset) { _, s in
                Text(s)
                    .font(.pulse(size: 11, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var orderedWeekdaySymbols: [String] {
        // Calendar's own very-short symbols come out as digits in Azerbaijani.
        let symbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].map { Tr.t($0) }
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private var gridDays: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: leading)
        for d in range { days.append(calendar.date(byAdding: .day, value: d - 1, to: monthStart)) }
        return days
    }

    private var monthGrid: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return LazyVGrid(columns: cols, spacing: 6) {
            ForEach(Array(gridDays.enumerated()), id: \.offset) { _, day in
                if let day { dayCell(day) } else { Color.clear.frame(height: 48) }
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let start = calendar.startOfDay(for: day)
        let trained = sessions.contains { $0.isCompleted && calendar.isDate($0.date, inSameDayAs: day) }
        let planned = plan.first { $0.weekday == calendar.component(.weekday, from: day) }
        let isToday = calendar.isDateInToday(day)
        let isFuture = start > calendar.startOfDay(for: .now)
        let selected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        return Button {
            Haptics.select()
            selectedDay = start
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.pulse(size: 14, weight: isToday ? .bold : .medium))
                    .foregroundColor(isFuture ? Pulse.textTertiary : Pulse.textPrimary)
                if trained {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.pulse(size: 12))
                        .foregroundColor(Pulse.positive)
                } else if let planned {
                    Text(String(DayText.name(planned.name).prefix(1)))
                        .font(.pulse(size: 10, weight: .bold))
                        .foregroundColor(planned.color.opacity(isFuture ? 0.9 : 0.4))
                } else {
                    Text("·").font(.pulse(size: 10)).foregroundColor(Pulse.textTertiary.opacity(0.5))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? Pulse.energy.opacity(0.16) : (trained ? Pulse.positive.opacity(0.08) : Pulse.surfaceFallback))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isToday ? Pulse.energy : (selected ? Pulse.energy.opacity(0.5) : .clear), lineWidth: isToday ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (trained ? ", trained" : ""))
    }

    // MARK: Selected day

    @ViewBuilder
    private var selectedDayCard: some View {
        if let selectedDay {
            let daySessions = sessions.filter { $0.isCompleted && calendar.isDate($0.date, inSameDayAs: selectedDay) }
            let planned = plan.first { $0.weekday == calendar.component(.weekday, from: selectedDay) }
            VStack(alignment: .leading, spacing: 10) {
                Text(selectedDay, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                if daySessions.isEmpty {
                    if let planned, selectedDay >= calendar.startOfDay(for: .now) {
                        Label("Planned: \(planned.name) · \(planned.focus)", systemImage: "calendar.badge.clock")
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                    } else {
                        Text("No workout logged this day.")
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textTertiary)
                    }
                } else {
                    ForEach(daySessions, id: \.id) { s in
                        Button {
                            Haptics.light()
                            if s.sourceRaw == "appleFitness" { activityToOpen = s } else { sessionToReview = s }
                        } label: {
                            HStack {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: DayText.name(plan.first { $0.code == s.sessionType }?.name ?? "Session \(s.sessionType)"))
                                        .font(.pulse(size: 14, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                    Text("\(s.durationMinutes) min · \(s.exercises.count) exercises")
                                        .font(.pulse(size: 12))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.pulse(size: 12, weight: .semibold))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    // MARK: Data

    private func load() {
        let pid = ActiveProfile.id
        let from = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
        let to = calendar.date(byAdding: .month, value: 2, to: monthStart) ?? monthStart
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.date >= from && $0.date < to },
            sortBy: [SortDescriptor(\.date)]
        )
        sessions = (try? modelContext.fetch(descriptor)) ?? []
        plan = TrainingDayStore.allSnapshots(context: modelContext)
    }

    private func shiftMonth(_ by: Int) {
        if let m = calendar.date(byAdding: .month, value: by, to: monthStart) {
            monthStart = Self.startOfMonth(m)
            selectedDay = nil
            Haptics.light()
        }
    }

    private static func startOfMonth(_ date: Date) -> Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: date)) ?? date
    }
}
