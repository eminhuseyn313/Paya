import SwiftUI
import SwiftData

// MARK: - Exercises sheet (opened from the n/N counter in the live top bar)
//
// Replaces the truncated horizontal chip strip. Grouped Done / Current / Up next with
// check state and sets done / total; tap focuses that exercise. Exercises that have not
// been started can be removed from today (swipe, or the context menu). The session
// progress wave and time-remaining estimate that used to sit in the scrolling header
// live here, one tap away.

struct LiveExercisesSheet: View {
    @Environment(\.dismiss) private var dismiss
    var vm: TrainViewModel
    var visible: [ExerciseDefinition]
    var activeId: String?
    var onRemove: (ExerciseDefinition) -> Void
    var onAdd: () -> Void

    private enum Filter: String, CaseIterable { case all = "All", left = "Remaining", finished = "Done" }
    @State private var query = ""
    @State private var filter: Filter = .all
    @State private var lastSession: TrainingSession?
    @State private var showLastSession = false
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    private var shown: [ExerciseDefinition] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return visible.filter { ex in
            (filter == .all || (filter == .finished) == isDone(ex))
                && (q.isEmpty || ex.name.localizedCaseInsensitiveContains(q)
                    || MuscleNames.display(ex.muscleGroup).localizedCaseInsensitiveContains(q)
                    || ex.muscleGroup.localizedCaseInsensitiveContains(q))
        }
    }

    private func state(_ ex: ExerciseDefinition) -> TrainViewModel.ExerciseState? { vm.exerciseStates[ex.id] }
    private func isDone(_ ex: ExerciseDefinition) -> Bool { state(ex)?.allSetsCompleted == true }

    private var done: [ExerciseDefinition] { shown.filter(isDone) }
    private var current: ExerciseDefinition? {
        guard let activeId else { return nil }
        let ex = shown.first { $0.id == activeId }
        return (ex.map(isDone) ?? true) ? nil : ex
    }
    private var upNext: [ExerciseDefinition] {
        shown.filter { !isDone($0) && $0.id != current?.id }
    }

    private var progress: Double {
        let total = visible.reduce(0) { $0 + (state($1)?.sets.count ?? $1.sets) }
        let completed = visible.reduce(0) { $0 + (state($1)?.completedSetsCount ?? 0) }
        return total > 0 ? Double(completed) / Double(total) : 0
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        WaveProgressBar(progress: progress, color: vm.selectedDayColor, height: 6)
                        HStack {
                            Text(verbatim: Tr.f("%d of %d exercises done", visible.filter(isDone).count, visible.count))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .monospacedDigit()
                            Spacer()
                            if let eta = vm.estimatedTimeRemaining {
                                Text(verbatim: "~" + eta)   // eta already reads "54 min left"
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                        }
                    }
                    .listRowBackground(Color.clear)

                    Picker("Filter", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text(Tr.t($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)

                    if lastSession != nil {
                        Button { showLastSession = true } label: {
                            Label(Tr.f("Last session %@", vm.selectedDay.code), systemImage: "clock.arrow.circlepath")
                                .frame(minHeight: 44)
                        }
                        .listRowBackground(Pulse.surfaceFallback)
                    }
                }

                if !done.isEmpty {
                    Section("Done") { ForEach(done) { row($0, kind: .done) } }
                }
                if let current {
                    Section("Current") { row(current, kind: .current) }
                }
                if !upNext.isEmpty {
                    Section("Up next") { ForEach(upNext) { row($0, kind: .upNext) } }
                }

                Section {
                    Button {
                        // Dec 30 (Emin: couldn't add from the library mid-session): opening the picker
                        // 0.35 s after this sheet started closing often failed silently on iOS 26
                        // (a sheet can't open while another is still closing). The parent now opens
                        // the picker once this sheet has fully closed.
                        onAdd()
                    } label: {
                        Label("Add exercise", systemImage: "plus.circle.fill")
                            .foregroundColor(Pulse.energyText)
                            .frame(minHeight: 44)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text("Search name or muscle"))
            .task {
                let pid = ActiveProfile.id
                let code = vm.selectedDay.code
                let d = FetchDescriptor<TrainingSession>(
                    predicate: #Predicate { $0.profileId == pid && $0.isCompleted && $0.sessionType == code },
                    sortBy: [SortDescriptor(\.date, order: .reverse)]
                )
                lastSession = (try? modelContext.fetch(d))?.first { $0.sourceRaw == "app" }
            }
            .fullScreenCover(isPresented: $showLastSession) {
                if let lastSession {
                    SessionCelebrationView(session: lastSession, mode: .review) { showLastSession = false }
                        .environment(appState)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private enum Kind { case done, current, upNext }

    private func canRemove(_ ex: ExerciseDefinition) -> Bool {
        (state(ex)?.completedSetsCount ?? 0) == 0
    }

    private func row(_ ex: ExerciseDefinition, kind: Kind) -> some View {
        let st = state(ex)
        let index = (visible.firstIndex { $0.id == ex.id } ?? 0) + 1
        let color = vm.selectedDayColor
        return Button {
            Haptics.light()
            vm.focusExercise(exerciseId: ex.id)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(kind == .done ? Pulse.positive : (kind == .current ? color : Pulse.surfaceElevatedFallback))
                        .frame(width: 28, height: 28)
                    if kind == .done {
                        Image(systemName: "checkmark").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.onFill)
                    } else {
                        Text("\(index)")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(kind == .current ? Pulse.onFill : Pulse.textSecondary)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: ex.name)
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(kind == .done ? Pulse.textSecondary : Pulse.textPrimary)
                        .lineLimit(1)
                    if kind == .done, CoachSettings.isEnabled, let verdict = vm.coachSummaries[ex.id]?.verdict {
                        Text(verbatim: verdict)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.positive)
                            .lineLimit(1)
                    } else {
                        Text(verbatim: MuscleNames.display(ex.muscleGroup))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Text(verbatim: "\(st?.completedSetsCount ?? 0)/\(st?.sets.count ?? ex.sets)")
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(kind == .done ? Pulse.positive : (kind == .current ? color : Pulse.textSecondary))
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(.plain)
        .listRowBackground(kind == .current ? color.opacity(0.10) : Pulse.surfaceFallback)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { removeButton(ex) }
        .contextMenu { removeButton(ex) }
    }

    @ViewBuilder
    private func removeButton(_ ex: ExerciseDefinition) -> some View {
        if canRemove(ex) {
            Button(role: .destructive) {
                withAnimation { onRemove(ex) }
                Haptics.light()
            } label: { Label("Remove from today", systemImage: "minus.circle") }
        } else if !isDone(ex) {
            Button {
                withAnimation { vm.skipRemainingSets(exerciseId: ex.id) }
                Haptics.light()
            } label: { Label("Skip remaining sets", systemImage: "forward.end") }
            .tint(.orange)
        }
    }
}
