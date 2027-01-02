import SwiftUI
import SwiftData

// MARK: - Session Composer View
// Full editor for a session's exercise composition. Drag to reorder,
// tap to edit params, add from library, remove, reset to default.

struct SessionComposerView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let dayCode: String
    let dayName: String
    let dayColor: Color
    var onSave: () -> Void

    var hasBuiltInDefault: Bool {
        SessionType(rawValue: dayCode) != nil
    }

    @State private var custom: CustomSession? = nil
    @State private var showLibraryPicker: Bool = false
    @State private var showResetConfirm: Bool = false
    @State private var exerciseToEdit: CustomSessionExercise? = nil

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {

                    ComposerHeaderCard(dayCode: dayCode, dayName: dayName, dayColor: dayColor, isCustomized: custom != nil)

                    if custom != nil {
                        Button {
                            showLibraryPicker = true
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                Text("Add exercise from library")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundColor(dayColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(dayColor.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    if let custom = custom {
                        let sorted = custom.sortedExercises
                        ForEach(Array(sorted.enumerated()), id: \.element.id) { index, exercise in
                            ComposerExerciseCard(
                                exercise: exercise,
                                sessionColor: dayColor,
                                onEdit: { exerciseToEdit = exercise },
                                onMoveUp: { move(exercise, direction: -1) },
                                onMoveDown: { move(exercise, direction: 1) },
                                onDelete: { remove(exercise) },
                                canMoveUp: exercise.orderIndex > 0,
                                canMoveDown: exercise.orderIndex < (custom.exercises.count - 1),
                                isLinkedWithNext: index + 1 < sorted.count
                                    && exercise.supersetGroup != nil
                                    && exercise.supersetGroup == sorted[index + 1].supersetGroup,
                                hasNext: index + 1 < sorted.count,
                                onToggleSuperset: { toggleSuperset(exercise, next: index + 1 < sorted.count ? sorted[index + 1] : nil) }
                            )
                        }
                    }

                    if custom != nil && hasBuiltInDefault {
                                            Button {
                                                showResetConfirm = true
                        } label: {
                            HStack {
                                Image(systemName: "arrow.uturn.backward")
                                Text("Reset to default program")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.red.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .padding(.top, 8)
                    }

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(width: geo.size.width)
            }
            }
            .navigationTitle("Customize \(dayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showLibraryPicker) {
                LibraryPickerSheet { picked in
                    add(fromLibrary: picked)
                }
            }
            .sheet(item: $exerciseToEdit) { ex in
                ExerciseParamEditor(
                    exercise: ex,
                    sessionColor: dayColor,
                    onSave: {
                        touchLastEdited()
                    }
                )
            }
            .alert("Reset to default?", isPresented: $showResetConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    reset()
                }
            } message: {
                Text("Your custom \(dayName) composition will be lost. The built-in V-taper program will be restored.")
            }
        }
        .onAppear {
            loadOrCreate()
        }
    }

    // MARK: - Data ops

    private func loadOrCreate() {
        if let existing = CustomSessionStore.fetch(code: dayCode, context: modelContext) {
            custom = existing
        } else {
            custom = CustomSessionStore.createSeeded(code: dayCode, context: modelContext)
        }
    }

    private func touchLastEdited() {
        custom?.lastEditedAt = Date()
        try? modelContext.save()
    }

    private func move(_ exercise: CustomSessionExercise, direction: Int) {
        guard let custom = custom else { return }
        let sorted = custom.sortedExercises
        guard let currentIndex = sorted.firstIndex(where: { $0.id == exercise.id }) else { return }
        let targetIndex = currentIndex + direction
        guard targetIndex >= 0, targetIndex < sorted.count else { return }
        let other = sorted[targetIndex]
        let tmp = exercise.orderIndex
        exercise.orderIndex = other.orderIndex
        other.orderIndex = tmp
        touchLastEdited()
        Haptics.light()
    }

    /// Toggles a superset link between an exercise and the next one in
    /// order — same group number means "back to back, no rest between
    /// them." Reuses either exercise's existing group if one already has
    /// one (so linking a third exercise into an existing pair extends the
    /// group rather than creating a separate one).
    private func toggleSuperset(_ exercise: CustomSessionExercise, next: CustomSessionExercise?) {
        guard let next else { return }
        if exercise.supersetGroup != nil, exercise.supersetGroup == next.supersetGroup {
            // Already linked — unlink. If either side is still linked to a
            // THIRD exercise via the same group, leave the group id alone
            // (breaking only the boundary between these two would need
            // renumbering neighbors, out of scope for a simple toggle).
            exercise.supersetGroup = nil
            next.supersetGroup = nil
        } else {
            let group = exercise.supersetGroup ?? next.supersetGroup ?? Int(Date().timeIntervalSince1970)
            exercise.supersetGroup = group
            next.supersetGroup = group
        }
        touchLastEdited()
        Haptics.light()
    }

    private func remove(_ exercise: CustomSessionExercise) {
        guard let custom = custom else { return }
        modelContext.delete(exercise)
        // Renumber remaining
        let remaining = custom.sortedExercises.filter { $0.id != exercise.id }
        for (idx, ex) in remaining.enumerated() {
            ex.orderIndex = idx
        }
        touchLastEdited()
        Haptics.warning()
    }

    private func add(fromLibrary libraryExercise: Exercise) {
        guard let custom = custom else { return }
        guard !CustomSessionStore.containsExercise(named: libraryExercise.name, in: custom) else { return }
        let nextIndex = (custom.exercises.map { $0.orderIndex }.max() ?? -1) + 1
        let primaryMuscle = libraryExercise.primaryMuscles.first ?? "General"
        let cse = CustomSessionExercise(
            exerciseId: libraryExercise.id,
            exerciseName: libraryExercise.name,
            orderIndex: nextIndex,
            sets: 3,
            repMin: 8,
            repMax: 12,
            startWeightKg: 20,
            restSeconds: 90,
            isJointSensitive: false,
            notes: "",
            muscleGroup: primaryMuscle.capitalized,
            sourceRaw: CustomSessionExercise.Source.library.rawValue
        )
        modelContext.insert(cse)
        cse.session = custom
        touchLastEdited()
        Haptics.success()
    }

    private func reset() {
        CustomSessionStore.resetToDefault(code: dayCode, context: modelContext)
        custom = nil
        Haptics.warning()
        dismiss()
        onSave()
    }
}

// MARK: - Header

struct ComposerHeaderCard: View {
    let dayCode: String
    let dayName: String
    let dayColor: Color
    let isCustomized: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(dayColor.opacity(0.15))
                    .frame(width: 56, height: 56)
                Text(dayCode)
                    .font(.title2.bold())
                    .foregroundColor(dayColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(dayName)
                    .font(.subheadline.weight(.semibold))
                Text(isCustomized ? Tr.t("Custom composition") : Tr.t("Using default program"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            Spacer()
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Exercise Card

struct ComposerExerciseCard: View {
    let exercise: CustomSessionExercise
    let sessionColor: Color
    let onEdit: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void
    let canMoveUp: Bool
    let canMoveDown: Bool
    var isLinkedWithNext: Bool = false
    var hasNext: Bool = false
    var onToggleSuperset: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.exerciseName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        // QA Dec 31: the muscle group showed in English; translated at display time only.
                        Text(verbatim: MuscleNames.display(exercise.muscleGroup))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                        if exercise.source == .library {
                            Text("Library")
                                .font(.pulse(.micro))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Pulse.hydration.opacity(0.15))
                                .foregroundColor(Pulse.hydrationText)
                                .clipShape(Capsule())
                        }
                        if exercise.isJointSensitive {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.warning)
                        }
                    }
                }

                Spacer()

                VStack(spacing: 4) {
                    Button(action: onMoveUp) {
                        Image(systemName: "chevron.up")
                            .font(.pulse(.caption))
                            .foregroundColor(canMoveUp ? sessionColor : Pulse.textDisabled)
                            .frame(width: 44, height: 44)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .disabled(!canMoveUp)
                    .accessibilityLabel("Move exercise up")
                    Button(action: onMoveDown) {
                        Image(systemName: "chevron.down")
                            .font(.pulse(.caption))
                            .foregroundColor(canMoveDown ? sessionColor : Pulse.textDisabled)
                            .frame(width: 44, height: 44)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .disabled(!canMoveDown)
                    .accessibilityLabel("Move exercise down")
                }
            }

            HStack(spacing: 8) {
                ParamPill(icon: "square.stack.3d.up.fill",
                          label: "\(exercise.sets) × \(exercise.repMin)-\(exercise.repMax)")
                ParamPill(icon: "scalemass",
                          label: String(format: "%.1f \(Tr.t("kg"))", exercise.startWeightKg))
                ParamPill(icon: "timer",
                          label: Tr.f("%llds rest", exercise.restSeconds))
            }

            if hasNext {
                Button(action: onToggleSuperset) {
                    HStack(spacing: 6) {
                        Image(systemName: isLinkedWithNext ? "link.circle.fill" : "link")
                        Text(isLinkedWithNext ? Tr.t("Superset with next — tap to unlink") : Tr.t("Link with next as superset"))
                    }
                    .font(.pulse(.caption))
                    .foregroundColor(isLinkedWithNext ? Pulse.onFill : Pulse.aiText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, 8)
                    .background(isLinkedWithNext ? Pulse.ai : Pulse.ai.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            HStack {
                            Spacer()
                            FormGuideButton(exerciseName: exercise.exerciseName, tint: sessionColor)
                        }

            HStack(spacing: 10) {
                Button(action: onEdit) {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                        Text("Edit")
                    }
                    .font(.pulse(.caption))
                    .foregroundColor(sessionColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(sessionColor.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                Button(action: onDelete) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                        Text("Remove")
                    }
                    .font(.pulse(.caption))
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
            }
        }
        .payaCard(padding: 12)
    }
}

struct ParamPill: View {
    let icon: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(.caption))
            Text(label)
                .font(.pulse(.micro))
                .monospacedDigit()
        }
        .foregroundColor(Pulse.textTertiary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(Capsule())
    }
}

// MARK: - Parameter Editor

struct ExerciseParamEditor: View {

    @Environment(\.dismiss) private var dismiss

    @Bindable var exercise: CustomSessionExercise
    let sessionColor: Color
    let onSave: () -> Void

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {

                    Text(exercise.exerciseName)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)

                    // Sets stepper
                    ParamRow(label: Tr.t("Sets"), value: "\(exercise.sets)") {
                        Stepper("", value: $exercise.sets, in: 1...10)
                            .labelsHidden()
                    }

                    // Rep range
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Rep range")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                        HStack(spacing: 8) {
                            HStack {
                                Text("Min")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                Stepper("\(exercise.repMin)", value: $exercise.repMin, in: 1...30)
                                    .labelsHidden()
                                Text("\(exercise.repMin)")
                                    .font(.subheadline.weight(.bold))
                            }
                            .padding(10)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            HStack {
                                Text("Max")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                Stepper("\(exercise.repMax)", value: $exercise.repMax, in: 1...30)
                                    .labelsHidden()
                                Text("\(exercise.repMax)")
                                    .font(.subheadline.weight(.bold))
                            }
                            .padding(10)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .payaCard(padding: 12)

                    // Starting weight
                    ParamRow(
                        label: Tr.t("Starting weight"),
                        value: String(format: "%.1f \(Tr.t("kg"))", exercise.startWeightKg)
                    ) {
                        Stepper("", value: $exercise.startWeightKg, in: 0...500, step: 1.25)
                            .labelsHidden()
                    }

                    // Rest
                    ParamRow(label: Tr.t("Rest between sets"), value: "\(exercise.restSeconds)s") {
                        Stepper("", value: $exercise.restSeconds, in: 30...300, step: 15)
                            .labelsHidden()
                    }

                    // Joint-sensitive toggle
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(Pulse.warning)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Joint-sensitive")
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: ConditionGate.isOnNow ? Tr.t("Flags for extra caution on flare days")
                                                                 : Tr.t("Flags for extra caution on days with joint pain"))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $exercise.isJointSensitive)
                            .labelsHidden()
                    }
                    .payaCard(padding: 12)

                    // Notes
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notes")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                        TextField("Form cues, warnings", text: $exercise.notes, axis: .vertical)
                            .lineLimit(2...5)
                            .padding(10)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .payaCard(padding: 12)

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .frame(width: geo.size.width)
            }
            }
            .navigationTitle("Edit Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

struct ParamRow<Control: View>: View {
    let label: String
    let value: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundColor(Pulse.hydrationText)
                .frame(minWidth: 60, alignment: .trailing)
            control
        }
        .payaCard(padding: 12)
    }
}

// MARK: - Library Picker Sheet

struct LibraryPickerSheet: View {

    @Environment(\.dismiss) private var dismiss
    var db: ExerciseDatabase = .shared

    var addedNames: Set<String> = []
    let onPick: (Exercise) -> Void

    @State private var filter: ExerciseDatabase.Filter = ExerciseDatabase.Filter()
    @State private var results: [Exercise] = []
    @State private var recomputeTask: Task<Void, Never>? = nil
    @State private var byBody = false
    @AppStorage("paya_library_big_cards") private var bigCards = true   // same switch as the library
    @State private var muscleCounts: [String: Int] = [:]
    // Dec 31 (Emin: filters take too much room): search, switch, filters and muscle tiles hide on scroll down
    // and come back on any scroll up. Nothing is removed; the count line stays.
    @State private var headerHidden = false
    @State private var memo = LibraryScrollMemo()

    private func recount() {
        var c: [String: Int] = [:]
        for m in db.allMuscles {
            var f = ExerciseDatabase.Filter(); f.muscle = m
            c[m] = db.filtered(f).count
        }
        muscleCounts = c
    }

    func recomputeResults() {
        recomputeTask?.cancel()
        recomputeTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            let filtered = db.filtered(filter)
            if Task.isCancelled { return }
            results = filtered
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $byBody) {
                    Text(Tr.t("List")).tag(false)
                    Text(Tr.t("Body")).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.top, 8)

                if byBody {
                    BodyExerciseBrowser(db: db, addedNames: addedNames) { ex in
                        onPick(ex)
                        dismiss()
                    }
                } else {
                if !headerHidden {
                LibrarySearchBar(text: $filter.query)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                RecommendedToggleRow(db: db, showsCount: false)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                LibraryFilterChips(filter: $filter, db: db)
                    .padding(.bottom, 4)

                // Pick the muscle first, then browse its exercises as big photo cards.
                MuscleSwipeBar(muscles: db.allMuscles, selected: $filter.muscle, counts: muscleCounts)
                    .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Text(verbatim: filter.muscle.map { Tr.f("%lld exercises · %@", results.count, LibraryText.value($0)) }
                         ?? Tr.f("%lld exercises", results.count))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                    Spacer()
                    Button { bigCards.toggle(); Haptics.select() } label: {
                        Image(systemName: bigCards ? "list.bullet" : "square.grid.2x2")
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Tr.t(bigCards ? "Compact list" : "Big cards"))
                }
                .padding(.horizontal, 16)

                if results.isEmpty {
                    LibraryEmptyState(
                        filter: filter,
                        hasError: db.loadError != nil,
                        isLoading: db.isLoading
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: bigCards ? HomeSpace.cardGap : HomeSpace.gridGap) {   // Dec 30 spacing rule (was 14 / 8)
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, exercise in
                                Group {
                                    if bigCards {
                                        ExerciseBigCard(exercise: exercise) { onPick(exercise); dismiss() }
                                            .overlay(alignment: .topTrailing) {
                                                if addedNames.contains(exercise.name.lowercased()) {
                                                    Label(Tr.t("Added"), systemImage: "checkmark.circle.fill")
                                                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.onFill)
                                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                                        .background(Capsule().fill(Pulse.positive))
                                                        .padding(10)
                                                }
                                            }
                                    } else {
                                        ExerciseRow(exercise: exercise, isAdded: addedNames.contains(exercise.name.lowercased())) {
                                            onPick(exercise)
                                            dismiss()
                                        }
                                    }
                                }
                                .onAppear {
                                    for offset in 1...10 {
                                        let prefetchIndex = index + offset
                                        guard prefetchIndex < results.count,
                                              let url = results[prefetchIndex].thumbnailURL else {
                                            continue
                                        }
                                        Task.detached(priority: .background) {
                                            _ = await ImageCache.shared.load(
                                                from: url,
                                                targetSize: CGSize(width: 60, height: 60)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)   // Dec 30: the first card no longer starts flush under the count line
                        .padding(.bottom, 20)
                    }
                    .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, new in
                        if let hide = memo.headerState(offset: new, hidden: headerHidden) {
                            withAnimation(.easeOut(duration: 0.2)) { headerHidden = hide }
                        }
                    }
                }
                }
            }
            .navigationTitle("Pick an exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onAppear {
            db.loadIfNeeded()
            recomputeResults()
        }
        .onChange(of: filter) { _, _ in recomputeResults() }
        .onChange(of: db.isLoaded) { _, _ in recomputeResults() }
        .onChange(of: db.showOnlyRecommended) { _, _ in recomputeResults(); recount() }   // Dec 31: tiles follow the switch
        .task(id: db.isLoaded) { recount() }
    }
}//
//  SessionComposerView.swift
//  Paya
//
//  Created by Emin Huseynzade on 08.07.26.
//

