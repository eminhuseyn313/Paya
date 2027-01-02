import SwiftUI
import SwiftData

/// QA Dec 31: remembers, per profile, that the user set the protein / calorie targets by hand in Settings,
/// so logging a weight no longer overwrites them. "Recompute targets" or picking a goal clears it again.
enum ManualTargets {
    private static func key(_ profileId: UUID?) -> String {
        "targetsSetByHand." + (profileId?.uuidString ?? "none")
    }
    static func isSet(profileId: UUID?) -> Bool {
        UserDefaults.standard.bool(forKey: key(profileId))
    }
    static func mark(_ on: Bool, profileId: UUID?) {
        UserDefaults.standard.set(on, forKey: key(profileId))
    }
}

@MainActor
@Observable
class DashboardViewModel {

    // MARK: - State

    var isLoading: Bool = false

    // Today's data
    var todaysNutrition: NutritionLog? = nil
    var todaysHealth: HealthLog? = nil
    var latestWeight: Double? = nil
    var latestWeightDate: Date? = nil
    var latestWeightSource: WeightSource = .none

    // Session progress
    var thisWeekSessions: Int = 0
    var thisWeekPossibleSessions: Int = 3
    /// QA Dec 31: false when no training days are set up (thisWeekPossibleSessions is still at least 1).
    var hasTrainingPlan: Bool = true
    var lastSession: TrainingSession? = nil
    var weekStreak: Int = 0
    var thisWeekVolume: Double = 0
    var allCompletedSessions: [TrainingSession] = []

    var freshMuscles: [String] {
        let calendar = Calendar.current
        let now = Date()
        var lastTrained: [String: Date] = [:]
        for session in allCompletedSessions {
            for log in session.exercises {
                guard log.sets.contains(where: \.isCompleted) else { continue }
                let group = log.muscleGroup
                if let existing = lastTrained[group] {
                    if session.date > existing { lastTrained[group] = session.date }
                } else {
                    lastTrained[group] = session.date
                }
            }
        }
        return lastTrained.filter { group, date in
            let hours = calendar.dateComponents([.hour], from: date, to: now).hour ?? 0
            return hours >= 48
        }.map(\.key).sorted()
    }

    var lastSessionDaysAgo: Int? {
        guard let last = lastSession else { return nil }
        return Calendar.current.dateComponents([.day], from: last.date, to: Date()).day
    }

    // Apple Health
    var appleHealthSleep: Double? = nil
    var appleHealthHR: Int? = nil
    /// True when `appleHealthHR` is a genuine resting-HR reading; false when it
    /// is only the latest (activity-influenced) sample used as a fallback.
    var appleHealthHRIsResting: Bool = false
    var appleHealthHRDate: Date? = nil
    var appleHealthHRV: Double? = nil
    var appleHealthSteps: Int? = nil
    var recoveryScore: Int? = nil
    var readiness: ReadinessEngine.Report? = nil
    var hasCheckedInToday: Bool = false
    var hasWearableData: Bool = false

    // TDEE (BMR + steps/TRIMP activity)
    var tdeeToday: TDEEEngine.Breakdown? = nil

    // Weekly AI insight
    var weeklyInsight: String? = nil
    var isFetchingInsight: Bool = false

    // Flare risk
    var flareAssessment: FlareRiskAssessment? = nil
    var flareForecast: FlareForecastEngine.Forecast? = nil

    enum WeightSource {
        case manual
        case appleHealth
        case none

        var displayLabel: String {
            switch self {
            case .manual: return "Manual"
            case .appleHealth: return "Apple Health"
            case .none: return ""
            }
        }
    }

    /// QA Dec 31: which profile the numbers above were loaded for (nil = nothing loaded yet).
    @ObservationIgnored private var loadedProfileKey: String? = nil

    // MARK: - Load

    func load(context: ModelContext) {
        isLoading = true
        defer { isLoading = false }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let weightPid = ActiveProfile.id

        // QA Dec 31: after a profile switch, clear what only the old profile had, so a value that
        // the new profile lacks (manual weight, readiness, check-in) does not linger from the other person.
        let profileKey = weightPid?.uuidString ?? "none"
        if let loadedProfileKey, loadedProfileKey != profileKey {
            latestWeight = nil
            latestWeightDate = nil
            latestWeightSource = .none
            readiness = nil
            recoveryScore = nil
            hasCheckedInToday = false
            flareAssessment = nil
            flareForecast = nil
            weeklyInsight = nil
        }
        loadedProfileKey = profileKey

        // The dashboard only displays today's logs. Keep history out of these fetches.
        let nDescriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> {
                $0.profileId == weightPid && $0.date >= today && $0.date < tomorrow
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        var limitedNutritionDescriptor = nDescriptor
        limitedNutritionDescriptor.fetchLimit = 1
        todaysNutrition = (try? context.fetch(limitedNutritionDescriptor))?.first

        let hDescriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> {
                $0.profileId == weightPid && $0.date >= today && $0.date < tomorrow
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        var limitedHealthDescriptor = hDescriptor
        limitedHealthDescriptor.fetchLimit = 1
        todaysHealth = (try? context.fetch(limitedHealthDescriptor))?.first

        // Manual weight
        var wDescriptor = FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == weightPid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        wDescriptor.fetchLimit = 1
        let wLogs = (try? context.fetch(wDescriptor)) ?? []
        if let latest = wLogs.first {
            latestWeight = latest.weightKg
            latestWeightDate = latest.date
            latestWeightSource = .manual
        }

        // Sessions this week
        let sDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == weightPid && $0.isCompleted },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let completedSessions = (try? context.fetch(sDescriptor)) ?? []
        allCompletedSessions = completedSessions
        let weekStart = GymWeek.start()
        let weekSessions = completedSessions.filter { $0.date >= weekStart }
        thisWeekSessions = GymWeek.dayCount(completedSessions)
        let plannedDays = TrainingDayStore.all(context: context).count
        hasTrainingPlan = plannedDays > 0   // QA Dec 31
        thisWeekPossibleSessions = max(1, plannedDays)
        lastSession = completedSessions.first

        // Weekly volume
        var vol: Double = 0
        for session in weekSessions {
            for log in session.exercises {
                for set in log.sets where set.isCompleted {
                    vol += set.volumeKg
                }
            }
        }
        thisWeekVolume = vol

        // Week streak: the one shared rule (see WeekStreak)
        // Jan 2 2027: same rule as Home's flame (gym days only, Monday weeks, each week's own goal).
        // It counted walks too and used the phone's week start, so two screens could show two streaks.
        weekStreak = GymWeek.streak(completedSessions, planned: max(1, plannedDays), recordGoal: true)
    }

    /// Loads the dashboard timeline and wearable metrics together so independent
    /// HealthKit and weather requests do not add their wait times serially.
    func loadDashboardSnapshot(context: ModelContext, profile: UserProfile) async -> DayOverview {
        async let timeline = PersonalHealthTimelineEngine.build(for: .now, context: context)
        async let wearableMetrics: Void = loadAppleHealthData(context: context, profile: profile)

        let overview = await timeline
        await wearableMetrics
        return overview
    }

    // MARK: - Apple Health load

    func loadAppleHealthData(context: ModelContext, profile: UserProfile) async {
        let manager = HealthKitManager.shared

        if !manager.isAuthorized {
            // The system Health sheet only appears after the in-app primer was
            // accepted (see PulseDashboard) — never as a cold prompt.
            guard UserDefaults.standard.bool(forKey: "healthPrimerAccepted") else {
                // QA Dec 31: without Apple Health the check-in still counts — the "Start your day"
                // card hides and readiness is worked out from the check-in (and training) alone.
                // No HealthKit permission is asked here.
                loadCheckInAndReadinessWithoutHealth(context: context)
                return
            }
            await manager.requestAuthorization()
            BiometricStore.shared.startLiveUpdates()   // Jan 2 2027: refresh when Health gets new samples
        }

        async let sleep = HealthMetricsProvider.shared.fetchSleepRobust()
        async let hr = manager.fetchRestingHR()
        async let hrv = manager.fetchHRV()
        async let appleWeight = manager.fetchLatestBodyWeight()
        async let steps = HealthMetricsProvider.shared.fetchStepsRobust()
        async let latestHR = manager.fetchLatestHRSample()

        let (sleepVal, hrVal, hrvVal, weightData, stepsVal, latestHRVal) = await (sleep, hr, hrv, appleWeight, steps, latestHR)

        appleHealthSleep = sleepVal
        // Prefer resting HR (clinically meaningful) but fall back to the
        // most recent heart-rate sample so the dashboard shows *something*
        // when the watch hasn't computed a resting value yet.
        appleHealthHR = hrVal ?? latestHRVal?.bpm
        appleHealthHRDate = hrVal == nil ? latestHRVal?.date : nil
        appleHealthHRIsResting = hrVal != nil
        appleHealthHRV = hrvVal
        appleHealthSteps = stepsVal
        hasWearableData = hrVal != nil || latestHRVal != nil || hrvVal != nil || (sleepVal != nil && sleepVal! > 0)
        tdeeToday = TDEEEngine.computeToday(profile: profile, steps: stepsVal ?? 0, context: context)

        // Weight resolution: Apple Health wins if newer than manual
        if let apple = weightData {
            let manualDate = latestWeightDate ?? .distantPast
            if apple.date > manualDate {
                latestWeight = apple.weight
                latestWeightDate = apple.date
                latestWeightSource = .appleHealth
            }
        }

        // Compute flare risk
        await loadFlareAssessment(context: context)

        // Single readiness source — ReadinessEngine uses z-scores against
        // the user's own 30-day baseline, which is what the detail view
        // displays. Using one source eliminates the mismatch where the
        // home card briefly showed the old absolute-threshold score while
        // the detail already showed the z-score result.
        if let report = ReadinessEngine.compute(store: BiometricStore.shared, context: context) {
            readiness = report
            recoveryScore = report.score
        } else {
            recoveryScore = manager.computeRecoveryScore(
                sleepHours: sleepVal,
                hrvMs: hrvVal,
                restingHR: hrVal
            )
        }

        let pid = ActiveProfile.id
        let todayStart = Calendar.current.startOfDay(for: .now)
        let checkInDescriptor = FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate { $0.date >= todayStart && $0.profileId == pid }
        )
        hasCheckedInToday = !((try? context.fetch(checkInDescriptor)) ?? []).isEmpty
    }

    /// QA Dec 31: the part of `loadAppleHealthData` that needs no HealthKit — today's check-in and
    /// readiness from the inputs Paya keeps itself (check-in, training load, variety).
    /// ReadinessEngine skips the HRV / resting HR / sleep inputs when there is no reading.
    private func loadCheckInAndReadinessWithoutHealth(context: ModelContext) {
        let pid = ActiveProfile.id
        let todayStart = Calendar.current.startOfDay(for: .now)
        let checkInDescriptor = FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate { $0.date >= todayStart && $0.profileId == pid }
        )
        hasCheckedInToday = !((try? context.fetch(checkInDescriptor)) ?? []).isEmpty
        let report = ReadinessEngine.compute(store: BiometricStore.shared, context: context)
        readiness = report
        recoveryScore = report?.score
    }

    // MARK: - Flare assessment

    func loadFlareAssessment(context: ModelContext) async {
        // Jan 2 2027: no flare risk for people who never said they have a condition (every card reading it hides).
        guard ConditionGate.isOnNow else { flareAssessment = nil; flareForecast = nil; return }
        let store = BiometricStore.shared
        await store.loadHistory(daysBack: 30)

        let pid = ActiveProfile.id
        let hDescriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> {
                $0.profileId == pid && $0.isFlareDay
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let healthLogs = (try? context.fetch(hDescriptor)) ?? []

        let calendar = Calendar.current
        let chronicWindowStart = calendar.date(byAdding: .day, value: -28, to: .now) ?? .now
        let sessionDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= chronicWindowStart }
        )
        let recentSessions = (try? context.fetch(sessionDescriptor)) ?? []
        let medications = (try? context.fetch(FetchDescriptor<Medication>(
            predicate: #Predicate<Medication> { $0.profileId == pid }
        ))) ?? []
        let doseLogs = (try? context.fetch(FetchDescriptor<MedicationDoseLog>(
            predicate: #Predicate<MedicationDoseLog> { $0.profileId == pid }
        ))) ?? []

        let startOfDay = calendar.startOfDay(for: .now)
        let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: startOfDay) ?? startOfDay
        let envDescriptor = FetchDescriptor<EnvironmentalReading>(
            predicate: #Predicate<EnvironmentalReading> { $0.date >= yesterdayStart && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]
        )
        let envReadings = (try? context.fetch(envDescriptor)) ?? []
        let todaysPressure = envReadings.last { $0.date >= startOfDay }?.barometricPressureKPa
        let yesterdaysPressure = envReadings.last { $0.date < startOfDay }?.barometricPressureKPa
        let pressureDrop: Double? = {
            guard let today = todaysPressure, let yesterday = yesterdaysPressure else { return nil }
            return yesterday - today
        }()
        let noiseByDay = await HealthKitManager.shared.fetchDailyEnvironmentalNoise(daysBack: 1)
        let todaysNoise = noiseByDay[startOfDay]
        let todaysAQI = envReadings.last { $0.date >= startOfDay }?.airQualityIndex
        // PM2.5/pollen aren't persisted to EnvironmentalReading (that model
        // only stores the composite AQI) — fetched fresh here, same
        // best-effort/nil-on-failure pattern as the AQI fetch above.
        async let pm25 = WeatherService.shared.currentPM25()
        async let pollen = WeatherService.shared.currentPollen()
        let (todaysPM25, todaysPollen) = await (pm25, pollen)

        let assessment = FlareDetectionEngine.shared.assess(
            biometrics: store,
            healthLogs: healthLogs,
            pressureDropKPa: pressureDrop,
            todaysNoiseDb: todaysNoise,
            recentSessions: recentSessions,
            medications: medications,
            medicationDoseLogs: doseLogs,
            todaysAQI: todaysAQI,
            todaysPM25: todaysPM25,
            todaysPollen: todaysPollen
        )
        flareAssessment = assessment
        let pressureForecast = await WeatherService.shared.pressureForecast()
        flareForecast = FlareForecastEngine.forecast(
            biometrics: store,
            todayAssessment: assessment,
            pressureForecastKPa: pressureForecast
        )
    }

    // MARK: - Log weight

    func logWeight(_ kg: Double, context: ModelContext, appState: AppState) async {
        let log = BodyWeightLog(weightKg: kg)
        // Without this, every profile on a shared device saw the SAME
        // combined weight history — corrupting each other's weight chart
        // and feeding AdaptiveCalorieEngine's trend calculation with
        // another person's weigh-ins.
        log.profileId = ActiveProfile.id
        context.insert(log)

        // Write through to the persisted PersonProfile, not just the
        // appState mirror — otherwise AdaptiveCalorieEngine, the AI
        // lifestyle plan, and ProfileSwitcherView all kept using the
        // pre-weigh-in weight.
        if let profile = ProfileStore.current(context: context) {
            profile.currentWeightKg = kg
        }
        try? context.save()

        appState.profile.currentWeightKg = kg

        // QA Dec 31: targets the user set by hand in Settings stay as they are; only automatic ones follow the weight.
        if !ManualTargets.isSet(profileId: ActiveProfile.id) {
            let targets = GoalEngine.targets(
                goal: appState.profile.goal,
                bodyWeightKg: kg,
                age: appState.profile.age,
                heightCm: appState.profile.heightCm,
                sexRaw: appState.profile.sexRaw
            )
            appState.profile.proteinTargetG = targets.proteinG
            appState.profile.trainingDayCalories = targets.trainingDayCalories
            appState.profile.restDayCalories = targets.restDayCalories
            if let profile = ProfileStore.current(context: context) {
                profile.proteinTargetG = targets.proteinG
                profile.trainingDayCalories = targets.trainingDayCalories
                profile.restDayCalories = targets.restDayCalories
                try? context.save()
            }
        }

        // Also write to Apple Health
        _ = await HealthKitManager.shared.saveBodyWeight(kg)

        load(context: context)
    }

    // MARK: - Weekly insight

    func fetchWeeklyInsight(context: ModelContext, apiKey: String, profile: UserProfile) async {
        isFetchingInsight = true
        defer { isFetchingInsight = false }

        let calendar = Calendar.current
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let pid = ActiveProfile.id

        // Get last week's data
        let sDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.date >= weekAgo
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let weekSessions = (try? context.fetch(sDescriptor)) ?? []

        let hDescriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> {
                $0.profileId == pid && $0.date >= weekAgo
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let weekHealth = (try? context.fetch(hDescriptor)) ?? []

        let flareDays = weekHealth.filter { $0.isFlareDay }.count
        let avgSleep = weekHealth.map { $0.sleepHours }.reduce(0, +) / Double(max(1, weekHealth.count))
        let avgPain = weekHealth.map { $0.jointPainLevel }.reduce(0, +) / max(1, weekHealth.count)

        let sexWord = profile.sexRaw.lowercased() == "female" ? "woman" : "man"
        let personProfile = ProfileStore.current(context: context)
        let conditionClause = (personProfile?.hasInflammatoryCondition == true && ConditionGate.isOnNow)
            ? ", managing \(personProfile?.chronicCondition.promptClause ?? "a chronic condition"),"
            : ""
        let focusClause = (personProfile?.priorityMuscle).flatMap { $0 == .none ? nil : $0.displayName }
            .map { " with \($0.lowercased()) as a training focus" } ?? ""

        let system = """
        You are a personal coach reviewing a client's week. \
        They're a \(profile.age)-year-old \(sexWord)\(conditionClause) \
        training \(max(1, TrainingDayStore.all(context: context).count))x/week for \(profile.goal.displayName.lowercased())\(focusClause). \
        Give one specific observation and one specific suggestion for next week. Direct tone. 3-4 sentences.
        """

        // Jan 2 2027 (expert review): the prompt always said "of 3 planned", "flare days" and "joint pain 0/10".
        // It now uses their planned days, and the condition lines go only to people with condition tracking on.
        let planned = max(1, TrainingDayStore.all(context: context).count)
        var weekLines = ["- \(GymWeek.dayCount(weekSessions)) gym days completed this week of \(planned) planned",
                         "- Avg sleep: \(num1(avgSleep))h"]
        if ConditionGate.isOnNow {
            weekLines.append("- \(flareDays) flare days")
            weekLines.append("- Avg joint pain: \(avgPain)/10")
        }
        let userMessage = "This week:\n" + weekLines.joined(separator: "\n") + "\n\nWhat's your take?"

        weeklyInsight = await AIService.shared.generate(
            system: system,
            userMessage: userMessage,
            apiKey: apiKey
        )
    }

    // MARK: - Computed

    var proteinProgress: Double {
        guard let log = todaysNutrition, log.proteinTarget > 0 else { return 0 }
        return min(1.0, log.totalProtein / log.proteinTarget)
    }

    var calorieProgress: Double {
        guard let log = todaysNutrition, log.calorieTarget > 0 else { return 0 }
        return min(1.0, log.totalCalories / log.calorieTarget)
    }
}
