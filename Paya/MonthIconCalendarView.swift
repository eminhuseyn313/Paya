import SwiftUI
import SwiftData

// MARK: - Backlog wave 3 · 7A: training calendar, month with icons
//
// The month view Emin picked: each day shows an icon for what it was or will be (push, pull,
// legs, full body, cardio, rest) instead of A / B / C letters. Done days get a green tint,
// planned days you missed are dimmed, today has an orange ring, and the page flips when you
// change month. Tap a day to see it; tap a workout to open it (same review / edit screens
// as before). The previous calendar (TrainingCalendarSheet) is kept and opens from the
// toolbar, nothing removed.

struct MonthIconCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var monthStart = Self.startOfMonth(.now)
    @State private var selected: Date? = Calendar.current.startOfDay(for: .now)
    @State private var sessions: [TrainingSession] = []
    @State private var plan: [DaySnapshot] = []
    @State private var planKinds: [String: SplitKind] = [:]    // day code → kind
    @State private var flip = 0.0
    @State private var showClassic = false
    @State private var sessionToReview: TrainingSession?
    @State private var sessionToEdit: TrainingSession?
    @State private var activityToOpen: TrainingSession?
    /// Day of your first finished workout. Planned days before it are not "missed".
    @State private var firstWorkoutDay: Date?

    private var cal: Calendar { GymWeek.calendar }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    monthCard
                        .rotation3DEffect(.degrees(flip), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.6)
                    legend
                    dayCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Training calendar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // The previous calendar, one tap away (kept, not replaced). Text, not a bare icon, so it's findable.
                    Button(W3.t("Classic view")) { showClassic = true }
                }
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
            .sheet(isPresented: $showClassic, onDismiss: load) { TrainingCalendarSheet().environment(appState) }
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

    private var header: some View {
        let count = Set(sessions.filter { GymWeek.isGym($0) && cal.isDate($0.date, equalTo: monthStart, toGranularity: .month) }
            .map { cal.startOfDay(for: $0.date) }).count
        return VStack(spacing: 4) {
            HStack {
                Button { shift(-1) } label: {
                    Image(systemName: "chevron.left").font(.pulse(size: 17, weight: .bold)).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text(W3.t("Previous month")))
                Spacer()
                Text(verbatim: monthTitle)
                    .font(.pulse(size: 18, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Button { shift(1) } label: {
                    Image(systemName: "chevron.right").font(.pulse(size: 17, weight: .bold)).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text(W3.t("Next month")))
            }
            .foregroundColor(Pulse.textPrimary)
            Text(verbatim: W3.f("%lld workouts this month", count))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
        }
    }

    private var monthTitle: String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let f = DateFormatter()
        f.locale = lang == "system" ? .autoupdatingCurrent : Locale(identifier: lang)
        f.setLocalizedDateFormatFromTemplate("LLLL yyyy")
        return f.string(from: monthStart).capitalized(with: f.locale)
    }

    // MARK: Month grid

    private var monthCard: some View {
        let days = monthDays
        let lead = (cal.component(.weekday, from: monthStart) - cal.firstWeekday + 7) % 7
        let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
        return VStack(spacing: 6) {
            LazyVGrid(columns: cols, spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    Text(verbatim: weekdaySymbol(i)).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                }
            }
            LazyVGrid(columns: cols, spacing: 3) {
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 50) }
                ForEach(days, id: \.self) { d in cell(d) }
            }
        }
        .pulseSurface(radius: 20, padding: 10)
    }

    private func cell(_ d: Date) -> some View {
        let info = dayInfo(d)
        let isToday = cal.isDateInToday(d)
        let isSel = selected.map { cal.isDate($0, inSameDayAs: d) } ?? false
        let tint: Color = info.done || !info.past ? info.kind.color : Pulse.textTertiary
        return Button {
            Haptics.light()
            selected = d
        } label: {
            VStack(spacing: 2) {
                Text(verbatim: "\(cal.component(.day, from: d))")
                    .font(.pulse(size: 13, weight: isToday ? .bold : .regular))
                    .foregroundColor(isToday ? Pulse.energy : Pulse.textSecondary)
                Image(systemName: info.kind.icon)
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(tint)
                    .opacity(info.missed ? 0.3 : 1)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 10).fill(info.done ? Pulse.positive.opacity(0.14) : (isSel ? Pulse.textTertiary.opacity(0.15) : .clear)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isToday ? Pulse.energy : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(cal.component(.day, from: d)), \(info.kind.title)\(info.done ? ", ✓" : "")"))
    }

    private var legend: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 8) {
            ForEach(SplitKind.allCases) { k in
                HStack(spacing: 5) {
                    Image(systemName: k.icon).font(.pulse(size: 13, weight: .bold)).foregroundColor(k.color)
                    Text(verbatim: k.title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: Selected day

    @ViewBuilder private var dayCard: some View {
        if let d = selected {
            let info = dayInfo(d)
            let list = sessions.filter { cal.isDate($0.date, inSameDayAs: d) && $0.isCompleted }   // same rule as the grid
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: info.kind.icon)
                        .font(.pulse(size: 16, weight: .bold))
                        .foregroundColor(info.kind.color)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(info.kind.color.opacity(0.18)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: dayTitle(d)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: info.kind.title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                ForEach(list) { s in
                    Button {
                        if s.sourceRaw == "appleFitness" { activityToOpen = s } else { sessionToReview = s }
                    } label: {
                        HStack {
                            let k = SplitKind.from(session: s)
                            Image(systemName: k.icon).foregroundColor(k.color).frame(width: 24)
                            // Apple Fitness rows carry the activity name; Paya rows never show the A / B / C code.
                            Text(verbatim: s.sourceRaw == "appleFitness" ? Tr.t(s.sessionType)
                                 : (s.exercises.isEmpty ? k.title : W3.f("%lld exercises", s.exercises.count)))
                                .font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                            Spacer()
                            if s.durationMinutes > 0 {
                                Text(verbatim: W3.f("%lld min", s.durationMinutes)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            }
                            Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if list.isEmpty, let p = planned(d) {
                    Text(verbatim: W3.f("Planned: %@", DayText.name(p.name))).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .pulseSurface(radius: 20, padding: 14)
        }
    }

    // MARK: Data

    private struct DayInfo { let kind: SplitKind; let done: Bool; let past: Bool; let missed: Bool }

    private func dayInfo(_ d: Date) -> DayInfo {
        let today = cal.startOfDay(for: .now)
        let past = d < today
        let done = sessions.filter { cal.isDate($0.date, inSameDayAs: d) && $0.isCompleted }
        if let first = done.first(where: { GymWeek.isGym($0) }) ?? done.first {
            return DayInfo(kind: SplitKind.from(session: first), done: true, past: past, missed: false)
        }
        let kind = planned(d).map { planKinds[$0.code] ?? SplitKind.from(focus: $0.focus) ?? .full } ?? .rest
        let started = firstWorkoutDay.map { d >= $0 } ?? false
        return DayInfo(kind: kind, done: false, past: past, missed: past && started && kind != .rest)
    }

    private func planned(_ d: Date) -> DaySnapshot? {
        let wd = Calendar.current.component(.weekday, from: d)
        return plan.first { $0.weekday == wd }
    }

    private var monthDays: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: monthStart) }
    }

    private func weekdaySymbol(_ i: Int) -> String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        var c = cal
        c.locale = lang == "system" ? .autoupdatingCurrent : Locale(identifier: lang)
        let syms = c.veryShortStandaloneWeekdaySymbols
        // cal.firstWeekday (Monday), not c's: changing the locale may reset it, and the grid uses cal's.
        return syms[(i + cal.firstWeekday - 1) % 7]
    }

    private func dayTitle(_ d: Date) -> String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let f = DateFormatter()
        f.locale = lang == "system" ? .autoupdatingCurrent : Locale(identifier: lang)
        f.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return f.string(from: d)
    }

    private func load() {
        let pid = ActiveProfile.id
        let from = cal.date(byAdding: .day, value: -7, to: monthStart) ?? monthStart
        let to = cal.date(byAdding: .month, value: 1, to: monthStart)?.addingTimeInterval(7 * 86_400) ?? monthStart
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.date >= from && $0.date < to },
            sortBy: [SortDescriptor(\.date)]
        )
        sessions = (try? modelContext.fetch(descriptor)) ?? []
        var firstD = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)])
        firstD.fetchLimit = 1
        firstWorkoutDay = (try? modelContext.fetch(firstD))?.first.map { cal.startOfDay(for: $0.date) }
        plan = TrainingDayStore.allSnapshots(context: modelContext)
        var kinds: [String: SplitKind] = [:]
        for p in plan {
            let muscles = CustomSessionStore.effectiveExercises(forCode: p.code, context: modelContext).map(\.muscleGroup)
            kinds[p.code] = SplitKind.from(muscles: muscles) ?? SplitKind.from(focus: p.focus) ?? .full
        }
        planKinds = kinds
    }

    private func shift(_ by: Int) {
        guard let m = cal.date(byAdding: .month, value: by, to: monthStart) else { return }
        Haptics.light()
        let reduce = UIAccessibility.isReduceMotionEnabled
        if reduce {
            monthStart = Self.startOfMonth(m)
        } else {
            withAnimation(.easeIn(duration: 0.18)) { flip = by > 0 ? -80 : 80 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                monthStart = Self.startOfMonth(m)
                flip = by > 0 ? 80 : -80
                withAnimation(.easeOut(duration: 0.25)) { flip = 0 }
            }
        }
        selected = nil
    }

    private static func startOfMonth(_ date: Date) -> Date {
        let c = GymWeek.calendar
        return c.date(from: c.dateComponents([.year, .month], from: date)) ?? date
    }
}
