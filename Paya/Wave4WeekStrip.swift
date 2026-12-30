import SwiftUI
import SwiftData

// MARK: - Backlog wave 4 · 4A: weekly plan strip (dots)
//
// Home's "This week" card, with what Emin picked: each day is a dot with its status —
// done (green ✓), partial (amber ring, e.g. 4 of 6 sets... counted as under 70% of planned
// sets), missed (grey dashed, never red, so the week never leads with a negative), today
// (orange ring with the day's split icon), rest (moon), planned (split icon). Under the strip,
// today's workout with one Start button. Everything HomeWeekCard showed stays: "This week
// n/goal", last workout, and a tap on the header opens the calendar. HomeWeekCard itself is kept
// in the code; Home shows this card in its place.

struct WeekPlanStripCard: View {
    let lastWorkout: String?
    let onOpen: () -> Void
    let onStart: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var days: [Day] = []
    @State private var selected: Int?

    enum Status { case done, partial, missed, today, rest, planned }

    struct Day: Identifiable {
        let id: Int
        let date: Date
        let label: String
        let kind: SplitKind
        let status: Status
        let doneSets: Int
        let plannedSets: Int
        let plannedExercises: Int
        let planName: String?
        var isGym: Bool = false
        var isToday: Bool { GymWeek.calendar.isDateInToday(date) }
    }

    var body: some View {
        // Dec 30 (Home showed "Məşq 1/3" and "Bu həftə 2/3" together): the count is gym days against
        // planned days, the same rule as the Məşq number above; a walk day still gets its tick on the strip.
        let done = days.filter(\.isGym).count
        let planned = max(done, days.filter { $0.planName != nil || $0.plannedExercises > 0 }.count)
        VStack(alignment: .leading, spacing: 12) {
            Button { Haptics.light(); onOpen() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: Tr.t("This week"))
                        .font(.pulse(size: 17, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: "\(done)/\(planned)")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textSecondary)
                        .monospacedDigit()
                    Spacer(minLength: 8)
                    if let lastWorkout {
                        Text(verbatim: Tr.f("Last workout: %@", lastWorkout))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textTertiary)
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(W3.t("Opens the training calendar")))

            HStack(spacing: 0) {
                ForEach(days) { d in
                    Button {
                        Haptics.light()
                        selected = selected == d.id ? nil : d.id
                    } label: {
                        VStack(spacing: 6) {
                            Text(verbatim: d.label)
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(d.isToday ? Pulse.energy : Pulse.textSecondary)
                            dot(d)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(RoundedRectangle(cornerRadius: 12).fill(selected == d.id ? Pulse.textTertiary.opacity(0.15) : .clear))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "\(d.label), \(statusText(d))"))
                }
            }

            if let i = selected, let d = days.first(where: { $0.id == i }), !d.isToday {
                Text(verbatim: "\(d.kind.title) · \(statusText(d))")
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity)
            }

            todayRow
        }
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
        .task { load() }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in load() }
    }

    // MARK: Today

    @ViewBuilder private var todayRow: some View {
        if let t = days.first(where: \.isToday) {
            if appState.isSessionActive {
                startButton(W3.t("Resume workout"), icon: "play.fill")
            } else if t.status == .done || t.status == .partial {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                    Text(W3.t("Today's workout is done")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                }
                .frame(minHeight: 44)
            } else if t.kind == .rest {
                HStack(spacing: 10) {
                    Image(systemName: SplitKind.rest.icon).foregroundColor(SplitKind.rest.color)
                    Text(W3.t("Rest day")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                }
                .frame(minHeight: 44)
            } else {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: t.kind.icon)
                            .font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(t.kind.color)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(t.kind.color.opacity(0.18)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: W3.f("Today · %@", t.planName.map { Tr.t($0) } ?? t.kind.title))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                                .lineLimit(1)
                            Text(verbatim: W3.f("%lld exercises · ~%lld min", t.plannedExercises, Int((Double(t.plannedSets) * 2.25).rounded())))
                                .font(.pulse(size: 13))
                                .foregroundColor(Pulse.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    startButton(W3.t("Begin"), icon: "figure.strengthtraining.traditional")
                }
            }
        }
    }

    private func startButton(_ title: String, icon: String) -> some View {
        Button { Haptics.success(); onStart() } label: {
            Label(title, systemImage: icon)
                .font(.pulse(size: 16, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.bordered)
        .tint(Pulse.energy)
    }

    // MARK: Dot

    @ViewBuilder private func dot(_ d: Day) -> some View {
        let size: CGFloat = 34
        switch d.status {
        case .done:
            Image(systemName: "checkmark")
                .font(.pulse(size: 14, weight: .heavy))
                .foregroundColor(Pulse.onFill)
                .frame(width: size, height: size)
                .background(Circle().fill(Pulse.positive))
        case .partial:
            let p = d.plannedSets > 0 ? Double(d.doneSets) / Double(d.plannedSets) : 0.5
            ZStack {
                Circle().stroke(Pulse.textTertiary.opacity(0.3), lineWidth: 4)
                Circle().trim(from: 0, to: p).stroke(Pulse.warning, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: d.kind.icon).font(.pulse(size: 12, weight: .bold)).foregroundColor(d.kind.color)
            }
            .frame(width: size - 4, height: size - 4)
            .frame(width: size, height: size)
        case .missed:
            Image(systemName: d.kind.icon)
                .font(.pulse(size: 12, weight: .bold))
                .foregroundColor(Pulse.textTertiary)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Pulse.textTertiary.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [3, 3])))
                .opacity(0.7)
        case .today:
            Image(systemName: d.kind.icon)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(d.kind.color)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Pulse.energy, lineWidth: 3))
        case .rest:
            Image(systemName: SplitKind.rest.icon)
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(SplitKind.rest.color)
                .frame(width: size, height: size)
        case .planned:
            Image(systemName: d.kind.icon)
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(d.kind.color)
                .frame(width: size, height: size)
                .background(Circle().fill(Pulse.textTertiary.opacity(0.15)))
        }
    }

    private func statusText(_ d: Day) -> String {
        switch d.status {
        case .done: return W3.t("Done")
        case .partial: return W3.f("Partial · %lld/%lld sets", d.doneSets, d.plannedSets)
        case .missed: return W3.t("Skipped")
        case .today: return W3.t("Today")
        case .rest: return W3.t("Rest")
        case .planned: return W3.t("Planned")
        }
    }

    // MARK: Data

    private func load() {
        let cal = GymWeek.calendar
        let start = GymWeek.start()
        guard let end = cal.date(byAdding: .day, value: 7, to: start) else { return }
        let pid = ActiveProfile.id
        let sessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.date >= start && $0.date < end && $0.isCompleted }))) ?? []
        let plan = TrainingDayStore.allSnapshots(context: modelContext)
        var planInfo: [String: (kind: SplitKind, sets: Int, count: Int)] = [:]
        for p in plan where (1...7).contains(p.weekday) {
            let ex = CustomSessionStore.effectiveExercises(forCode: p.code, context: modelContext)
            let kind = SplitKind.from(muscles: ex.map(\.muscleGroup)) ?? SplitKind.from(focus: p.focus) ?? .full
            planInfo[p.code] = (kind, ex.reduce(0) { $0 + $1.sets }, ex.count)
        }
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        var c = cal
        c.locale = lang == "system" ? .autoupdatingCurrent : Locale(identifier: lang)
        let symbols = c.veryShortStandaloneWeekdaySymbols
        let today = cal.startOfDay(for: .now)

        days = (0..<7).compactMap { i -> Day? in
            guard let date = cal.date(byAdding: .day, value: i, to: start) else { return nil }
            let wd = Calendar.current.component(.weekday, from: date)
            let snap = plan.first { $0.weekday == wd }
            let info = snap.flatMap { planInfo[$0.code] }
            let mine = sessions.filter { cal.isDate($0.date, inSameDayAs: date) }
            let gym = mine.filter { GymWeek.isGym($0) }
            let doneSets = gym.flatMap(\.exercises).flatMap(\.sets).filter { $0.isCompleted && !$0.isWarmUp }.count
            let planned = info?.sets ?? 0
            let kind: SplitKind = gym.first.map { SplitKind.from(session: $0) } ?? (mine.isEmpty ? (info?.kind ?? .rest) : .cardio)
            let status: Status
            if !mine.isEmpty {
                status = (!gym.isEmpty && planned > 0 && doneSets > 0 && Double(doneSets) < Double(planned) * 0.7) ? .partial : .done
            } else if info == nil {
                status = .rest
            } else if cal.isDate(date, inSameDayAs: today) {
                status = .today
            } else {
                status = date < today ? .missed : .planned
            }
            return Day(id: i, date: date, label: symbols[wd - 1], kind: kind, status: status,
                       doneSets: doneSets, plannedSets: planned, plannedExercises: info?.count ?? 0, planName: snap?.name,
                       isGym: !gym.isEmpty)
        }
    }
}
