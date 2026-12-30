import SwiftUI
import SwiftData

// MARK: - Retroactive Workout Logger
// Lets users log a full workout session for a past date — exercises, sets, weights, reps, and notes.

struct RetroactiveWorkoutView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var selectedDate: Date = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    @State private var exercises: [RetroExerciseEntry] = []
    @State private var sessionType: String = "Manual"
    @State private var durationMinutes: Int = 60
    @State private var sessionNotes: String = ""
    @State private var showExercisePicker = false
    @State private var hasAppeared = false
    @State private var showSavedConfirmation = false
    @State private var showPasteSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                BreathingOrb(color: Pulse.energy, size: 220)
                    .offset(y: -280)
                    .opacity(0.3)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // Date picker
                        dateSection
                            .opacity(hasAppeared ? 1 : 0)
                            .offset(y: hasAppeared ? 0 : 12)

                        // Session info
                        sessionInfoSection

                        // Exercises
                        exercisesSection

                        // Add exercise button
                        addExerciseButton
                        pasteButton

                        Spacer().frame(height: 100)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Log Past Workout")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(Pulse.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { saveSession() }
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(exercises.isEmpty ? Pulse.textTertiary : Pulse.energyText)
                        .disabled(exercises.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !exercises.isEmpty {
                    saveBar
                }
            }
            .sheet(isPresented: $showPasteSheet) {
                WorkoutPasteSheet { fill(from: $0) }
            }
            .sheet(isPresented: $showExercisePicker) {
                RetroExercisePickerView { name, muscle in
                    exercises.append(RetroExerciseEntry(name: name, muscleGroup: muscle))
                }
            }
            .overlay {
                if showSavedConfirmation {
                    savedOverlay
                }
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.5).delay(0.1)) { hasAppeared = true }
        }
    }

    // MARK: - Date Section

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.energy)
                Text("DATE")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            DatePicker(
                "Workout date",
                selection: $selectedDate,
                in: ...Date.now,
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .tint(Pulse.energy)
            .labelsHidden()

            Text(selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(Pulse.textPrimary)
        }
        .payaCard(padding: 14)
    }

    // MARK: - Session Info

    private var sessionInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.recovery)
                Text("SESSION")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            HStack {
                Text("Duration")
                    .font(.pulse(size: 14, weight: .medium))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Stepper(value: $durationMinutes, in: 10...240, step: 5) {
                    Text("\(durationMinutes) min")
                        .font(.pulse(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundColor(Pulse.textPrimary)
                }
                .tint(Pulse.energy)
                .frame(width: 180)
            }

            HStack {
                Text("Notes")
                    .font(.pulse(size: 14, weight: .medium))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
            }
            TextField("Optional session notes", text: $sessionNotes)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textPrimary)
                .padding(10)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .payaCard(padding: 14)
    }

    // MARK: - Exercises

    private var exercisesSection: some View {
        VStack(spacing: 10) {
            if !exercises.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "dumbbell.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.energy)
                    Text("EXERCISES (\(exercises.count))")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Spacer()
                }
                .padding(.horizontal, 4)
            }

            ForEach($exercises) { $exercise in
                RetroExerciseCard(exercise: $exercise, onDelete: {
                    exercises.removeAll { $0.id == exercise.id }
                })
            }
        }
    }

    // MARK: - Add Exercise

    private var addExerciseButton: some View {
        Button { showExercisePicker = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.pulse(size: 16))
                Text("Add Exercise")
                    .font(.pulse(size: 15, weight: .semibold))
            }
            .foregroundColor(Pulse.energyText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Pulse.energy.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PulsePress())
    }

    // MARK: - Fill from text (Dec 30)

    private var pasteButton: some View {
        Button { showPasteSheet = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard")
                    .font(.pulse(size: 16))
                Text(verbatim: NCopy.t("Fill from text", "Mətndən doldur"))
                    .font(.pulse(size: 15, weight: .semibold))
            }
            .foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PulsePress())
    }

    /// Names from the person's own history and program, so pasted moves land on the same exercise.
    private func knownExerciseNames() -> [String] {
        var d = FetchDescriptor<ExerciseLog>(sortBy: [SortDescriptor(\.orderIndex)])
        d.fetchLimit = 3000   // preflight-ok: one small fetch when the paste sheet fills the form, names only
        let logged = (try? modelContext.fetch(d))?.map(\.exerciseName) ?? []
        let program = ((try? modelContext.fetch(FetchDescriptor<CustomSessionExercise>())) ?? []).map(\.exerciseName)
        var seen = Set<String>()
        return (logged + program + ExercisePool.all.map(\.name)).filter { seen.insert($0.lowercased()).inserted }
    }

    private func fill(from text: String) {
        let parsed = WorkoutTextImport.parse(text)
        guard !parsed.isEmpty else { return }
        let known = knownExerciseNames()
        for p in parsed {
            let name = WorkoutTextImport.bestMatch(for: p.name, in: known) ?? p.name
            var entry = RetroExerciseEntry(name: name)
            entry.sets = p.sets.enumerated().map { i, st in
                RetroSetEntry(setNumber: i + 1, weightKg: st.weightKg, reps: st.reps, setType: st.type)
            }
            if name != p.name { entry.note = NCopy.f("Written as: %@", "Yazılmışdı: %@", p.name) }
            exercises.append(entry)
        }
        Haptics.success()
    }

    // MARK: - Save Bar

    private var saveBar: some View {
        Button { saveSession() } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.pulse(size: 18))
                Text("Save \(exercises.count) Exercise\(exercises.count == 1 ? "" : "s")")
                    .font(.pulse(size: 16, weight: .bold))
            }
            .foregroundColor(Pulse.onFill)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Pulse.energy)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: Pulse.energy.opacity(0.3), radius: 12, y: 4)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Pulse.canvasFallback, Pulse.canvasFallback.opacity(0.95)],
                startPoint: .bottom,
                endPoint: .top
            )
            .ignoresSafeArea()
        )
    }

    // MARK: - Saved Overlay

    private var savedOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.pulse(size: 56))
                .foregroundColor(Pulse.positive)
                .shadow(color: Pulse.positive.opacity(0.3), radius: 16)

            Text("Workout Saved!")
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)

            Text(selectedDate.formatted(.dateTime.month(.wide).day().year()))
                .font(.pulse(size: 14, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
        }
        .padding(40)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Save

    private func saveSession() {
        guard !exercises.isEmpty else { return }

        // Set the date to midday of the selected date to avoid timezone edge issues
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDate) ?? selectedDate

        let session = TrainingSession(
            sessionType: sessionType,
            date: noon,
            durationMinutes: durationMinutes,
            isCompleted: true,
            notes: sessionNotes
        )
        session.sourceRaw = "manual"
        if session.profileId == nil { session.profileId = ActiveProfile.id }
        modelContext.insert(session)

        for (orderIdx, entry) in exercises.enumerated() {
            let exerciseLog = ExerciseLog(
                exerciseId: entry.name.lowercased().replacingOccurrences(of: " ", with: "_"),
                exerciseName: entry.name,
                orderIndex: orderIdx,
                muscleGroup: entry.muscleGroup
            )
            exerciseLog.note = entry.note
            modelContext.insert(exerciseLog)
            exerciseLog.session = session

            for setEntry in entry.sets {
                let setLog = SetLog(
                    setNumber: setEntry.setNumber,
                    weightKg: setEntry.weightKg,
                    reps: setEntry.reps,
                    isCompleted: true,
                    rpe: 0
                )
                // Same raw values as live sets: "dropSet", "amrap", "" for a working set.
                setLog.setTypeRaw = setEntry.setType == "drop" ? "dropSet" : (setEntry.setType == "amrap" ? "amrap" : "")
                modelContext.insert(setLog)
                setLog.exercise = exerciseLog
            }
        }

        try? modelContext.save()
        appState.dataRefreshTrigger = UUID()

        Haptics.success()

        withAnimation(.spring(response: 0.5)) {
            showSavedConfirmation = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            dismiss()
        }
    }
}

// MARK: - Data Models

struct RetroExerciseEntry: Identifiable {
    let id = UUID()
    var name: String
    var muscleGroup: String = ""
    var note: String = ""
    var sets: [RetroSetEntry] = [
        RetroSetEntry(setNumber: 1),
        RetroSetEntry(setNumber: 2),
        RetroSetEntry(setNumber: 3)
    ]
}

struct RetroSetEntry: Identifiable {
    let id = UUID()
    var setNumber: Int
    var weightKg: Double = 0
    var reps: Int = 10
    /// "", "drop", "amrap" (Dec 30: kept when the workout is filled from text).
    var setType: String = ""
}

// MARK: - Paste sheet (Dec 30)

struct WorkoutPasteSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onFill: (String) -> Void
    @State private var text = ""

    private var count: Int { WorkoutTextImport.parse(text).count }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: NCopy.t("One exercise per line, e.g. Preacher curl 30,30-12x, 35-8x",
                                       "Hər sətirdə bir hərəkət, məs. Preacher curl 30,30-12x, 35-8x"))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                TextEditor(text: $text)
                    .font(.pulse(size: 15))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Pulse.surfaceFallback))
                    .frame(minHeight: 240)
                Button {
                    if let s = UIPasteboard.general.string { text = s }
                } label: {
                    Label(NCopy.t("Paste", "Yapışdır"), systemImage: "doc.on.clipboard")
                        .font(.pulse(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(NCopy.t("Fill from text", "Mətndən doldur"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(NCopy.t("Cancel", "Ləğv et")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(count > 0 ? NCopy.f("Fill %lld", "%lld doldur", count) : NCopy.t("Fill", "Doldur")) {
                        onFill(text); dismiss()
                    }
                    .disabled(count == 0)
                }
            }
        }
    }
}

// MARK: - Exercise Card

struct RetroExerciseCard: View {

    @Binding var exercise: RetroExerciseEntry
    var onDelete: () -> Void

    @State private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            Button { withAnimation(Pulse.Motion.standard) { isExpanded.toggle() } } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                            .font(.pulse(size: 14, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                        if !exercise.muscleGroup.isEmpty {
                            Text(exercise.muscleGroup)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    Spacer()

                    Text("\(exercise.sets.count) sets")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.energyText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Pulse.energy.opacity(0.1))
                        .clipShape(Capsule())

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                // Dec 30: the name can be corrected (e.g. after filling from text).
                TextField(NCopy.t("Exercise name", "Hərəkətin adı"), text: $exercise.name)
                    .font(.pulse(size: 15))
                    .padding(.horizontal, 10).frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Pulse.track.opacity(0.5)))
                // Sets
                VStack(spacing: 6) {
                    // Header row
                    HStack {
                        Text("SET")
                            .frame(width: 30, alignment: .leading)
                        Text("WEIGHT (kg)")
                            .frame(maxWidth: .infinity, alignment: .center)
                        Text("REPS")
                            .frame(width: 60, alignment: .center)
                    }
                    .font(.pulse(.micro))
                    .foregroundColor(Pulse.textTertiary)

                    ForEach($exercise.sets) { $set in
                        RetroSetRow(set: $set)
                    }
                }

                // Note field
                TextField("Note (optional)", text: $exercise.note)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .padding(8)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                // Actions
                HStack(spacing: 10) {
                    Button {
                        let newSet = RetroSetEntry(
                            setNumber: exercise.sets.count + 1,
                            weightKg: exercise.sets.last?.weightKg ?? 0,
                            reps: exercise.sets.last?.reps ?? 10
                        )
                        exercise.sets.append(newSet)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.pulse(.micro))
                            Text("Add Set")
                                .font(.pulse(.caption))
                        }
                        .foregroundColor(Pulse.energyText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Pulse.energy.opacity(0.1))
                        .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}

                    Spacer()

                    Button(action: onDelete) {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.pulse(.caption))
                            Text("Remove")
                                .font(.pulse(.caption))
                        }
                        .foregroundColor(Pulse.criticalText)
                    }
                }
            }
        }
        .payaCard(padding: 12)
    }
}

// MARK: - Set Row

struct RetroSetRow: View {
    @Binding var set: RetroSetEntry

    var body: some View {
        HStack {
            Text("\(set.setNumber)")
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textTertiary)
                .frame(width: 30, alignment: .leading)

            TextField("0", value: $set.weightKg, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.pulse(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundColor(Pulse.textPrimary)
                .padding(.vertical, 8)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            TextField("0", value: $set.reps, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.pulse(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundColor(Pulse.textPrimary)
                .frame(width: 60)
                .padding(.vertical, 8)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

// MARK: - Exercise Picker

struct RetroExercisePickerView: View {

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var customName = ""
    @State private var customMuscle = ""

    var onSelect: (String, String) -> Void

    struct Row: Hashable { let name: String; let muscle: String }

    /// The whole exercise library (1,000+ moves, same search as the workout picker) plus the program
    /// pool. The old list only had the program pool, so most moves (Butterfly variants, cable raises…)
    /// could not be found when logging a past workout.
    private var filteredExercises: [Row] {
        var rows: [Row] = []
        var seen = Set<String>()
        func add(_ name: String, _ muscle: String) {
            if seen.insert(name.lowercased()).inserted { rows.append(Row(name: name, muscle: muscle)) }
        }
        let query = searchText.trimmingCharacters(in: .whitespaces)
        var f = ExerciseDatabase.Filter(); f.query = query
        let lib = ExerciseDatabase.shared.filtered(f)
        let q = query.lowercased()
        for e in ExercisePool.all where q.isEmpty || e.name.lowercased().contains(q) || e.muscleGroup.lowercased().contains(q) {
            add(e.name, e.muscleGroup)
        }
        for e in lib.prefix(300) { add(e.name, e.primaryMuscles.first?.capitalized ?? "") }
        return rows
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()

                List {
                    // Custom exercise section
                    Section {
                        HStack(spacing: 10) {
                            VStack(spacing: 8) {
                                TextField("Exercise name", text: $customName)
                                    .font(.pulse(size: 14, weight: .medium))
                                    .foregroundColor(Pulse.textPrimary)
                                TextField("Muscle group", text: $customMuscle)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Button {
                                guard !customName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                                onSelect(customName.trimmingCharacters(in: .whitespaces), customMuscle)
                                dismiss()
                            } label: {
                                Text("Add")
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.onFill)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Pulse.energy)
                                    .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                        }
                    } header: {
                        Text("Custom Exercise")
                    }
                    .listRowBackground(Pulse.surfaceFallback)

                    // Pool exercises
                    Section {
                        ForEach(filteredExercises, id: \.name) { exercise in
                            Button {
                                onSelect(exercise.name, exercise.muscle)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(exercise.name)
                                            .font(.pulse(size: 14, weight: .medium))
                                            .foregroundColor(Pulse.textPrimary)
                                        Text(exercise.muscle)
                                            .font(.pulse(.caption))
                                            .foregroundColor(Pulse.textTertiary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle")
                                        .foregroundColor(Pulse.energy)
                                }
                            }
                            .listRowBackground(Pulse.surfaceFallback)
                        }
                    } header: {
                        Text("Exercise Library (\(filteredExercises.count))")
                    }
                }
                .searchable(text: $searchText, prompt: "Search exercises…")
                .scrollContentBackground(.hidden)
                .onAppear { ExerciseDatabase.shared.loadIfNeeded() }
            }
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
        }
    }
}
