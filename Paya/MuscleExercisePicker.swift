import SwiftUI
import SwiftData

// MARK: - Add exercises for one muscle to a day of this week (Dec 27)
// Emin: "əlavə et basanda training tab a aparır amma exercise lib açıb həmin əzələ filterli list gətirsə
// və ordan əlavə etsəm yaxşı deyil?" The muscle sheet's "Add <muscle> to your plan this week" now opens the
// exercise list already filtered to that muscle, with the week's days on top; a tap adds the move to the
// picked day's program (same place Məşq reads it from). The sheet stays open to add more.

struct MuscleExercisePickerSheet: View {
    let region: BodyRegion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    var db: ExerciseDatabase = .shared
    @State private var days: [DaySnapshot] = []
    @State private var dayCode: String = ""
    @State private var added: Set<String> = []
    @State private var toast: String? = nil

    private var matches: [Exercise] {
        db.exercises
            .filter { MuscleActivationEngine.regions(for: $0.primaryMuscles.joined(separator: " ")).contains(region) }
            .sorted { ($0.isRecommended ? 0 : 1, $0.name) < ($1.isRecommended ? 0 : 1, $1.name) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if days.count > 1 {
                        Text(verbatim: NCopy.t("Add to", "Hansı günə"))
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(days, id: \.code) { d in
                                    Button { dayCode = d.code; Haptics.select() } label: {
                                        Text(verbatim: DayText.name(d.name))
                                            .font(.pulse(size: 15, weight: .semibold))
                                            .foregroundColor(dayCode == d.code ? Pulse.onFill : Pulse.textPrimary)
                                            .padding(.horizontal, 14).frame(minHeight: 40)
                                            .background(Capsule().fill(dayCode == d.code ? d.color : Pulse.surfaceFallback))
                                    }
                                    .buttonStyle(.plain)
                                    .frame(minHeight: 44)
                                }
                            }
                        }
                    }
                    if db.exercises.isEmpty {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 80)
                    } else if matches.isEmpty {
                        Text(Tr.t("No exercises found for this muscle."))
                            .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                    }
                    LazyVStack(spacing: 8) {
                        ForEach(matches.prefix(60)) { ex in
                            ExerciseRow(exercise: ex, isAdded: added.contains(ex.name.lowercased())) { add(ex) }
                        }
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(verbatim: toast)
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Capsule().fill(Pulse.surfaceElevatedFallback))
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(Tr.f("%@ exercises", Tr.t(region.displayName)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { dismiss() } } }
        }
        .onAppear {
            db.loadIfNeeded()
            days = TrainingDayStore.allSnapshots(context: modelContext)
            if dayCode.isEmpty { dayCode = Self.nextDay(days)?.code ?? days.first?.code ?? "" }
        }
    }

    private func add(_ ex: Exercise) {
        guard !dayCode.isEmpty else { return }
        let ok = PlanAdd.add(ex, toDay: dayCode, context: modelContext)
        added.insert(ex.name.lowercased())
        let dayName = days.first { $0.code == dayCode }.map { DayText.name($0.name) } ?? ""
        withAnimation { toast = ok ? NCopy.f("Added to %@", "%@ gününə əlavə olundu", dayName)
                                   : NCopy.f("Already in %@", "%@ günündə artıq var", dayName) }
        Haptics.success()
        Task { try? await Task.sleep(nanoseconds: 1_800_000_000); withAnimation { toast = nil } }
    }

    /// The next planned day from today on (this week first), by weekday; nil when days have no weekday.
    static func nextDay(_ days: [DaySnapshot]) -> DaySnapshot? {
        let today = Calendar.current.component(.weekday, from: .now)
        return days.filter { $0.weekday > 0 }.min { a, b in ((a.weekday - today + 7) % 7) < ((b.weekday - today + 7) % 7) }
    }
}

/// Writes one library move into a day's program (the same rows Məşq builds its list from).
@MainActor
enum PlanAdd {
    @discardableResult
    static func add(_ ex: Exercise, toDay code: String, context: ModelContext) -> Bool {
        let custom = CustomSessionStore.fetch(code: code, context: context)
            ?? CustomSessionStore.createSeeded(code: code, context: context)
        guard !CustomSessionStore.containsExercise(named: ex.name, in: custom) else { return false }
        let poolMatch = ExercisePool.all.first { $0.name == ex.name }
        ExerciseSetupStore.setLibraryEquipment(ex.equipment, for: ex.name)
        let start = poolMatch?.startWeightKg ?? ExerciseSetupStore.profile(for: ex.name).defaultStartKg
        let measurement = ExerciseMeasurement.infer(name: ex.name, startWeightKg: start)
        let sanitized = ex.name.lowercased()
            .replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
        let cse = CustomSessionExercise(
            exerciseId: "user_\(code)_\(sanitized)",
            exerciseName: ex.name,
            orderIndex: (custom.exercises.map(\.orderIndex).max() ?? -1) + 1,
            sets: 3, repMin: 10, repMax: 12,
            startWeightKg: measurement == .bodyweightReps ? 0 : start,
            restSeconds: 90,
            isJointSensitive: poolMatch?.jointSensitive ?? false,
            notes: "",
            muscleGroup: poolMatch?.muscleGroup ?? (ex.primaryMuscles.first?.capitalized ?? "General"),
            sourceRaw: CustomSessionExercise.Source.library.rawValue
        )
        context.insert(cse)
        cse.session = custom
        try? context.save()
        NotificationCenter.default.post(name: .payaPlanChanged, object: nil)
        return true
    }
}

extension Notification.Name {
    /// A day's program changed outside Məşq (Dec 27: exercise added from the muscle sheet).
    static let payaPlanChanged = Notification.Name("payaPlanChanged")
}
