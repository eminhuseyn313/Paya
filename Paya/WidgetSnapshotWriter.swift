import Foundation
import WidgetKit
import SwiftData

// MARK: - Widget Snapshot Writer
// The Home Screen widget runs in a separate process with no access to
// SwiftData directly, so this writes a small, deliberately narrow snapshot
// to an App Group-shared UserDefaults suite whenever the Dashboard loads,
// then tells WidgetKit to redraw immediately rather than waiting for the
// timeline's own refresh policy.

struct PayaWidgetSnapshot: Codable {
    var recoveryScore: Int?
    var recoveryBand: String?
    var trainingDayLabel: String?
    var isTrainingDay: Bool
    var waterMl: Int
    var waterTargetMl: Int
    var proteinG: Double
    var proteinTargetG: Double
    var calories: Double
    var calorieTarget: Double
    var streak: Int
    var stepsToday: Int?
    var stepGoal: Int?
    var nextExercises: [String]?
    var exerciseCount: Int?
    var weekWorkoutsDone: Int?
    var weekWorkoutsPlanned: Int?
    var updatedAt: Date

    init(
        recoveryScore: Int? = nil, recoveryBand: String? = nil,
        trainingDayLabel: String? = nil, isTrainingDay: Bool = false,
        waterMl: Int = 0, waterTargetMl: Int = 2500,
        proteinG: Double = 0, proteinTargetG: Double = 0,
        calories: Double = 0, calorieTarget: Double = 0,
        streak: Int = 0, stepsToday: Int? = nil, stepGoal: Int? = nil,
        nextExercises: [String]? = nil,
        exerciseCount: Int? = nil, weekWorkoutsDone: Int? = nil, weekWorkoutsPlanned: Int? = nil,
        updatedAt: Date = .now
    ) {
        self.recoveryScore = recoveryScore
        self.recoveryBand = recoveryBand
        self.trainingDayLabel = trainingDayLabel
        self.isTrainingDay = isTrainingDay
        self.waterMl = waterMl
        self.waterTargetMl = waterTargetMl
        self.proteinG = proteinG
        self.proteinTargetG = proteinTargetG
        self.calories = calories
        self.calorieTarget = calorieTarget
        self.streak = streak
        self.stepsToday = stepsToday
        self.stepGoal = stepGoal
        self.nextExercises = nextExercises
        self.exerciseCount = exerciseCount
        self.weekWorkoutsDone = weekWorkoutsDone
        self.weekWorkoutsPlanned = weekWorkoutsPlanned
        self.updatedAt = updatedAt
    }
}

enum WidgetSnapshotWriter {
    static let appGroupId = "group.Paya.Paya.shared"
    static let snapshotKey = "widget_snapshot"
    /// One app-group store for the whole run. Opening a new one on every write printed
    /// "CFPrefsPlistSource ... kCFPreferencesAnyUser ... detaching from cfprefsd" each time (build log, Dec 25).
    static let groupDefaults = UserDefaults(suiteName: appGroupId)

    static func write(
        recoveryScore: Int?,
        recoveryBand: String?,
        trainingDayLabel: String?,
        isTrainingDay: Bool,
        waterMl: Int,
        waterTargetMl: Int,
        proteinG: Double = 0,
        proteinTargetG: Double = 0,
        calories: Double = 0,
        calorieTarget: Double = 0,
        streak: Int = 0,
        nextExercises: [String]? = nil,
        exerciseCount: Int? = nil,
        weekWorkoutsDone: Int? = nil,
        weekWorkoutsPlanned: Int? = nil
    ) {
        guard let defaults = groupDefaults else { return }
        // Mirror the in-app language so the widget (separate process) can match it.
        defaults.set(UserDefaults.standard.string(forKey: "paya_language") ?? "system", forKey: "paya_language")
        let snapshot = PayaWidgetSnapshot(
            recoveryScore: recoveryScore,
            recoveryBand: recoveryScore.map { Pulse.state(.recovery, Double($0)).label } ?? recoveryBand,
            trainingDayLabel: trainingDayLabel,
            isTrainingDay: isTrainingDay,
            waterMl: waterMl,
            waterTargetMl: waterTargetMl,
            proteinG: proteinG,
            proteinTargetG: proteinTargetG,
            calories: calories,
            calorieTarget: calorieTarget,
            streak: streak,
            nextExercises: nextExercises,
            exerciseCount: exerciseCount,
            weekWorkoutsDone: weekWorkoutsDone,
            weekWorkoutsPlanned: weekWorkoutsPlanned,
            updatedAt: .now
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Quick patch (audit fix, Dec 24): the widget used to change only when Home loaded.
    // Logging water or food now updates those numbers in the saved snapshot right away.
    // Widget reloads are batched (1.5 s) because iOS limits how often a widget may refresh.

    @MainActor private static var reloadTask: Task<Void, Never>?

    @MainActor
    static func patchToday(waterMl: Int? = nil, proteinG: Double? = nil, calories: Double? = nil) {
        guard let defaults = groupDefaults,
              let data = defaults.data(forKey: snapshotKey),
              var snap = try? JSONDecoder().decode(PayaWidgetSnapshot.self, from: data) else { return }
        if let waterMl { snap.waterMl = waterMl }
        if let proteinG { snap.proteinG = proteinG }
        if let calories { snap.calories = calories }
        snap.updatedAt = .now
        guard let out = try? JSONEncoder().encode(snap) else { return }
        defaults.set(out, forKey: snapshotKey)
        reloadTask?.cancel()
        reloadTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Training-widget numbers: how many exercises today, and workouts done this
    /// week (Mon-Sun) out of the days the user scheduled. Days with weekday 0 are unscheduled.
    static func trainingExtras(
        context: ModelContext,
        todayCode: String?,
        completedSessionDates: [Date]
    ) -> (exerciseCount: Int?, weekDone: Int, weekPlanned: Int) {
        var count: Int? = nil
        if let code = todayCode {
            count = ProgramData.exercises(for: SessionType(rawValue: code) ?? .a).count
        }
        let planned = TrainingDayStore.allSnapshots(context: context).filter { (1...7).contains($0.weekday) }.count
        var cal = Calendar(identifier: .iso8601)
        cal.firstWeekday = 2
        let startOfToday = cal.startOfDay(for: Date())
        let monday = cal.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday
        let days = Set(completedSessionDates.filter { $0 >= monday }.map { cal.startOfDay(for: $0) })
        return (count, days.count, planned)
    }
}
