import SwiftUI
import SwiftData

// MARK: - Məşq › Tarixçə tab (Məşq C · Siyahı, FIXES-23DEC §6 row 15)
//
// Mock (docs/mocks/mesq.html, pane "hist"): one card, one row per real workout: a date tile
// ("19"), the workout name, the date; tap opens that workout with "Təkrarla".
// FIXES-23DEC: gym workouts first, walks marked. Brief row 15: one row per real workout.
//
// Kept from the old Session History card (SessionHistoryCardV2, still used on İrəliləyiş and
// elsewhere): day colour, Apple Fitness source, volume (kq / lb), duration or "not recorded",
// flare flame, share button, long-press menu (share, edit, delete), Apple workouts open their
// activity page, Paya workouts open the full summary ("Məşq xülasəsi"), empty state.
// Added from the mock: the workout sheet with sets per exercise and "Təkrarla".

struct TrainHistoryPaneC: View {
    /// Day codes that still exist in the plan (Təkrarla only for those).
    var canRepeat: (String) -> Bool
    /// Opens that day on the Məşq tab, ready to start.
    var onRepeat: (String) -> Void
    var onLogPast: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var gym: [TrainingSession] = []
    @State private var other: [TrainingSession] = []
    @State private var dayMap: [String: (name: String, colorHex: String)] = [:]
    @State private var showAllGym = false
    @State private var showAllOther = false

    @State private var pastSession: TrainingSession?
    @State private var activityToOpen: TrainingSession?
    @State private var sessionToReview: TrainingSession?
    @State private var sessionToShare: TrainingSession?
    @State private var sessionToEdit: TrainingSession?

    private static let gymShown = 15
    private static let otherShown = 5

    var body: some View {
        VStack(spacing: 14) {
            if gym.isEmpty && other.isEmpty {
                emptyState
            } else {
                if !gym.isEmpty {
                    list(Tr.t("Gym workouts"), gym, limit: Self.gymShown, showAll: $showAllGym)
                }
                if !other.isEmpty {
                    list(Tr.t("Other activities"), other, limit: Self.otherShown, showAll: $showAllOther)
                }
            }
        }
        .sheet(item: $pastSession) { s in
            PastWorkoutSheet(
                session: s,
                dayInfo: dayMap[s.sessionType],
                canRepeat: canRepeat(s.sessionType),
                onAction: { action in handle(action, s) }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $activityToOpen) { s in ActivityDetailView(session: s) }
        .sheet(item: $sessionToShare) { s in SessionShareSheet(session: s) }
        .sheet(item: $sessionToEdit) { s in SessionEditView(session: s) }
        .fullScreenCover(item: $sessionToReview) { s in
            SessionCelebrationView(session: s, mode: .review, onEdit: {
                sessionToReview = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { sessionToEdit = s }
            }) { sessionToReview = nil }
        }
        .onAppear { reload() }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in reload() }
    }

    // MARK: List

    private func list(_ title: String, _ items: [TrainingSession], limit: Int, showAll: Binding<Bool>) -> some View {
        let shown = showAll.wrappedValue ? items : Array(items.prefix(limit))
        return MesqPHCard(rows: true) {
            MesqPHLabel(text: title)
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, s in
                if i > 0 { MesqPHDivider() }
                row(s)
            }
            if items.count > limit {
                MesqPHDivider()
                Button {
                    withAnimation(Pulse.Motion.standard) { showAll.wrappedValue.toggle() }
                    Haptics.select()
                } label: {
                    Text(verbatim: showAll.wrappedValue ? Tr.t("Show less") : Tr.t("Show all") + " · \(items.count)")
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.hydrationText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func row(_ s: TrainingSession) -> some View {
        HStack(spacing: 4) {
            Button { open(s) } label: {
                HistoryRowC(session: s, dayInfo: dayMap[s.sessionType])
                    .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
            if s.sourceRaw != "appleFitness" {
                Button { sessionToShare = s } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(Tr.t("Share workout")))
            }
        }
        .contextMenu {
            Button { sessionToShare = s } label: { Label(Tr.t("Share workout"), systemImage: "square.and.arrow.up") }
            if s.sourceRaw != "appleFitness" {
                Button { sessionToEdit = s } label: { Label(Tr.t("Edit session"), systemImage: "pencil") }
            }
            Button(role: .destructive) { delete(s) } label: { Label(Tr.t("Delete session"), systemImage: "trash") }
        }
    }

    private var emptyState: some View {
        MesqPHCard {
            VStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath").font(.pulse(size: 24)).foregroundColor(Pulse.textTertiary)
                Text(verbatim: Tr.t("No sessions completed yet")).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                Button { Haptics.select(); onLogPast() } label: {
                    Text(verbatim: Tr.t("Log Past Workout")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.energyText)
                        .frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    // MARK: Actions

    private func open(_ s: TrainingSession) {
        if s.sourceRaw == "appleFitness", s.externalWorkoutId != nil { activityToOpen = s }
        else if s.sourceRaw == "appleFitness" { sessionToReview = s }
        else { pastSession = s }
    }

    private func handle(_ action: PastWorkoutSheet.Action, _ s: TrainingSession) {
        pastSession = nil
        let later: (@escaping () -> Void) -> Void = { f in DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: f) }
        switch action {
        case .repeatDay: later { onRepeat(s.sessionType) }
        case .summary: later { sessionToReview = s }
        case .share: later { sessionToShare = s }
        case .edit: later { sessionToEdit = s }
        case .delete: later { delete(s) }
        }
    }

    private func reload() {
        let pid = ActiveProfile.id
        var d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        d.fetchLimit = 120
        let all = Self.oneRowPerWorkout((try? modelContext.fetch(d)) ?? [])
        gym = all.filter { GymWeek.isGym($0) }
        other = all.filter { !GymWeek.isGym($0) }

        var map: [String: (String, String)] = [:]
        for c in TrainingDayStore.all(context: modelContext) { map[c.code] = (c.name, c.colorHex) }
        dayMap = map
    }

    /// Display-only safety net (SessionDedup already cleans the store on launch): the same Apple
    /// workout id, or the same source and day started within 10 minutes, shows once — the copy
    /// with the most finished sets. Nothing is deleted here.
    static func oneRowPerWorkout(_ newestFirst: [TrainingSession]) -> [TrainingSession] {
        func score(_ s: TrainingSession) -> Int {
            s.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count } * 100 + s.exercises.count
        }
        var out: [TrainingSession] = []
        for s in newestFirst {
            if let i = out.firstIndex(where: { k in
                (s.externalWorkoutId != nil && s.externalWorkoutId == k.externalWorkoutId)
                || (s.sourceRaw == k.sourceRaw && s.sessionType == k.sessionType && abs(s.date.timeIntervalSince(k.date)) <= 600)
            }) {
                if score(s) > score(out[i]) { out[i] = s }
            } else {
                out.append(s)
            }
        }
        return out
    }

    private func delete(_ s: TrainingSession) {
        modelContext.delete(s)
        try? modelContext.save()
        reload()
        Haptics.warning()
    }
}

// MARK: - Row

struct HistoryRowC: View {
    @Environment(AppState.self) private var appState
    let session: TrainingSession
    let dayInfo: (name: String, colorHex: String)?

    private var isApple: Bool { session.sourceRaw == "appleFitness" }
    private var isGym: Bool { GymWeek.isGym(session) }
    private var color: Color { Color(hex: dayInfo?.colorHex ?? "9AA1AE") }

    private var name: String {
        isApple ? Tr.t(session.sessionType) : (dayInfo.map { DayText.name($0.name) } ?? Tr.t("Workout"))
    }

    private var volume: Double { session.exercises.reduce(0.0) { $0 + $1.volumeKg } }

    var body: some View {
        HStack(spacing: 12) {
            // Gym: the day of the month in the day's colour. Walks and other activities: their icon.
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Pulse.surfaceElevatedFallback)
                if isGym {
                    Text(verbatim: "\(Calendar.current.component(.day, from: session.date))")
                        .font(.pulse(size: 14, weight: .bold)).foregroundColor(isApple ? Pulse.textSecondary : color)
                        .monospacedDigit()
                } else {
                    Image(systemName: HistoryRowC.icon(session.sessionType))
                        .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.hydrationText)
                }
            }
            .frame(width: 38, height: 38)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 5) {
                    Text(verbatim: dateText).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    if isApple {
                        Image(systemName: "applelogo").font(.pulse(size: 11)).foregroundColor(Pulse.textTertiary)
                            .accessibilityLabel(Text(verbatim: "Apple Fitness"))
                    }
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 1) {
                if !isApple && volume > 0 {
                    Text(verbatim: volumeText).font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                }
                HStack(spacing: 4) {
                    if session.isFlareDay {
                        Image(systemName: "flame.fill").font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.energyText)
                            .accessibilityLabel(Text(Tr.t("Flare day")))
                    }
                    Text(verbatim: durationText).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                }
            }

            Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
        }
        .frame(minHeight: 56)
        .accessibilityElement(children: .combine)
    }

    private var dateText: String {
        var f = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
        f.locale = MesqPHFormat.locale
        return session.date.formatted(f)
    }

    private var volumeText: String {
        let lbs = appState.profile.prefersLbs
        return MesqPHFormat.whole(lbs ? volume * WeightUnit.lbPerKg : volume) + " " + WeightUnit.label(lbs)
    }

    private var durationText: String {
        session.durationMinutes > 0 ? Tr.f("%d min", session.durationMinutes) : Tr.t("Duration not recorded")
    }

    static func icon(_ type: String) -> String {
        switch type {
        case "Walk": return "figure.walk"
        case "Run": return "figure.run"
        case "Ride": return "figure.outdoor.cycle"
        case "Swim": return "figure.pool.swim"
        case "Yoga": return "figure.yoga"
        case "Hike": return "figure.hiking"
        case "HIIT": return "figure.highintensity.intervaltraining"
        case "Core": return "figure.core.training"
        case "Elliptical": return "figure.elliptical"
        case "Row": return "figure.rower"
        case "Stairs": return "figure.stair.stepper"
        case "Dance": return "figure.dance"
        case "Pilates": return "figure.pilates"
        case "Boxing": return "figure.boxing"
        default: return "figure.mixed.cardio"
        }
    }
}

// MARK: - One workout (mock sheet "past")

struct PastWorkoutSheet: View {
    enum Action { case repeatDay, summary, share, edit, delete }

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let session: TrainingSession
    let dayInfo: (name: String, colorHex: String)?
    let canRepeat: Bool
    let onAction: (Action) -> Void

    @State private var confirmDelete = false

    private var name: String { dayInfo.map { DayText.name($0.name) } ?? Tr.t("Workout") }
    private var color: Color { Color(hex: dayInfo?.colorHex ?? "FF7A45") }
    private var lbs: Bool { appState.profile.prefersLbs }
    private var exercises: [ExerciseLog] { session.exercises.sorted { $0.orderIndex < $1.orderIndex } }
    private var setCount: Int { session.exercises.reduce(0) { $0 + $1.workingSets.count } }
    private var volume: Double { session.exercises.reduce(0.0) { $0 + $1.volumeKg } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        tile("\(setCount)", Tr.t("sets"))
                        tile(volume > 0 ? MesqPHFormat.whole(lbs ? volume * WeightUnit.lbPerKg : volume) : "—", WeightUnit.label(lbs))
                        tile(session.durationMinutes > 0 ? "\(session.durationMinutes)" : "—", Tr.t("min"))
                    }

                    if !exercises.isEmpty {
                        MesqPHCard(rows: true) {
                            ForEach(Array(exercises.enumerated()), id: \.element.id) { i, ex in
                                if i > 0 { MesqPHDivider() }
                                exerciseRow(i + 1, ex)
                            }
                        }
                    }

                    if canRepeat {
                        Button { Haptics.select(); onAction(.repeatDay) } label: {
                            Label(Tr.t("Repeat"), systemImage: "arrow.counterclockwise")
                                .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(PulsePress())
                    } else {
                        Text(verbatim: Tr.t("This day is no longer in your plan"))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                    }

                    MesqPHCard(rows: true) {
                        MesqPHRow(title: Tr.t("Session summary")) { onAction(.summary) }
                        MesqPHDivider()
                        MesqPHRow(title: Tr.t("Share workout")) { onAction(.share) }
                        MesqPHDivider()
                        MesqPHRow(title: Tr.t("Edit session")) { onAction(.edit) }
                        MesqPHDivider()
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Text(verbatim: Tr.t("Delete session")).font(.pulse(size: 16, weight: .semibold))
                                .foregroundColor(Pulse.criticalText)
                                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Text(verbatim: name + " · " + MesqPHFormat.dayMonth(session.date)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { dismiss() } } }
            .confirmationDialog(Tr.t("Delete this session?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(Tr.t("Delete"), role: .destructive) { onAction(.delete) }
                Button(Tr.t("Cancel"), role: .cancel) {}
            }
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value).font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 74)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// "4 set · 75 kq × 12" (heaviest working set).
    private func exerciseRow(_ n: Int, _ ex: ExerciseLog) -> some View {
        let work = ex.workingSets
        let top = work.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }
        var line = Tr.f("%lld sets", work.count)
        if let top {
            if top.weightKg > 0 {
                let w = lbs ? top.weightKg * WeightUnit.lbPerKg : top.weightKg
                line += " · " + MesqPHFormat.decimal(w) + " " + WeightUnit.label(lbs) + " × " + top.repsText
            } else {
                line += " · " + top.repsText + " " + Tr.t("reps")
            }
        }
        return HStack(spacing: 12) {
            Text(verbatim: "\(n)").font(.pulse(size: 13, weight: .bold)).foregroundColor(color)
                .frame(width: 26, height: 26).background(color.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(verbatim: Tr.exercise(ex.exerciseName)).font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary).lineLimit(2)
                    if ex.isPersonalBest {
                        Image(systemName: "trophy.fill").font(.pulse(size: 11)).foregroundColor(Pulse.warning)
                            .accessibilityLabel(Text(Tr.t("Personal best")))
                    }
                }
                Text(verbatim: line).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}
