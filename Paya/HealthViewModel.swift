import SwiftUI
import SwiftData

@MainActor
@Observable
class HealthViewModel {

    // MARK: - State

    var todaysLog: HealthLog? = nil
    var recentLogs: [HealthLog] = []
    var supplementsTakenToday: Set<String> = []
    var isLoading: Bool = false

    // Apple Health snapshot
    var applHealthSleepHours: Double? = nil
    var applHealthRestingHR: Int? = nil
    /// Dec 30: true when Rest HR was worked out from plain heart-rate readings (no daily value from the watch).
    var restingHRIsEstimate = false
    var applHealthHRV: Double? = nil
    var applHealthEnergyBurned: Double? = nil
    /// True when Active Energy has no reading and the number is estimated from today's steps.
    var energyIsEstimate = false
    var bodyWeightKg: Double = 70   // set by the Health tab from the profile
    var applHealthSteps: Int? = nil
    var applHealthAvgNoiseDb: Double? = nil
    var applHealthBloodOxygen: Double? = nil
    var applHealthRespiratoryRate: Double? = nil
    var healthKitAuthorized: Bool = false
    var hasWearableData: Bool = false
    var recoveryScore: Int? = nil

    // Sample timestamps for freshness display (Phase 3)
    var restingHRTimestamp: Date? = nil
    var hrvTimestamp: Date? = nil
    var bloodOxygenTimestamp: Date? = nil
    var respiratoryRateTimestamp: Date? = nil

    /// Returns a freshness label for a given metric timestamp (e.g. "2h ago").
    func freshnessLabel(for timestamp: Date?) -> String? {
        guard let ts = timestamp else { return nil }
        let interval = Date().timeIntervalSince(ts)
        let minutes = Int(interval / 60)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        let days = hours / 24
        return "\(days)d ago"
    }

    /// Whether a reading is fresh enough to be considered current (< 4h).
    func isFresh(_ timestamp: Date?) -> Bool {
        guard let ts = timestamp else { return false }
        return Date().timeIntervalSince(ts) < 4 * 3600
    }

    // AI supplement advice
    var supplementAdvice: String? = nil
    var isFetchingAI: Bool = false

    // MARK: - Load

    func load(context: ModelContext) {
        isLoading = true
        defer { isLoading = false }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let pid = ActiveProfile.id

        var descriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        // QA Dec 31: only the newest 14 are shown (recentLogs), and today's log is the newest one;
        // it fetched the whole history on the main thread on every load.
        descriptor.fetchLimit = 14
        let allLogs = (try? context.fetch(descriptor)) ?? []

        if let log = allLogs.first(where: { calendar.isDate($0.date, inSameDayAs: today) }) {
            todaysLog = log
            supplementsTakenToday = Set(log.supplementsTaken)
        } else {
            let newLog = HealthLog(date: Date())
            newLog.profileId = pid
            context.insert(newLog)
            try? context.save()
            todaysLog = newLog
        }

        recentLogs = Array(allLogs.prefix(14))
    }

    // MARK: - Apple Health Load

    func loadHealthKitData() async {
        let manager = HealthKitManager.shared

        if !manager.isAuthorized {
            // No cold system prompt: wait for the in-app primer on Home.
            guard UserDefaults.standard.bool(forKey: "healthPrimerAccepted") else { return }
            await manager.requestAuthorization()
        }
        healthKitAuthorized = manager.isAuthorized

        async let sleep = HealthMetricsProvider.shared.fetchSleepRobust()
        async let hrTs = manager.fetchRestingHRTimestamped()
        async let hrvTs = manager.fetchHRVTimestamped()
        async let energy = manager.fetchTodayActiveEnergy()
        async let steps = HealthMetricsProvider.shared.fetchStepsRobust()
        async let noise = manager.fetchHourlyEnvironmentalNoise(for: .now)
        async let spo2Ts = manager.fetchBloodOxygenTimestamped()
        async let respTs = manager.fetchRespiratoryRateTimestamped()

        let (sleepVal, hrResult, hrvResult, energyVal, stepsVal, noiseBuckets, spo2Result, respResult) = await (sleep, hrTs, hrvTs, energy, steps, noise, spo2Ts, respTs)

        applHealthSleepHours = sleepVal
        applHealthRestingHR = hrResult?.value
        // Dec 30: watches that write only plain heart rate (Amazfit / Zepp) get an estimate.
        if hrResult == nil, let est = await manager.fetchRestingHREstimate() {
            applHealthRestingHR = est.value
            restingHRTimestamp = est.sampleDate
            restingHRIsEstimate = true
        } else {
            restingHRIsEstimate = false
        }
        applHealthHRV = hrvResult?.value
        applHealthSteps = stepsVal
        if let energyVal {
            applHealthEnergyBurned = energyVal
            energyIsEstimate = false
        } else if let st = stepsVal, st > 0 {
            // No Active Energy reading but steps exist: show a labelled estimate, never "no data".
            let w = bodyWeightKg > 30 ? bodyWeightKg : 70
            applHealthEnergyBurned = Double(st) * 0.04 * w / 70
            energyIsEstimate = true
        } else {
            applHealthEnergyBurned = nil
            energyIsEstimate = false
        }
        applHealthAvgNoiseDb = noiseBuckets.isEmpty ? nil : noiseBuckets.values.reduce(0, +) / Double(noiseBuckets.count)
        applHealthBloodOxygen = spo2Result?.value
        applHealthRespiratoryRate = respResult?.value

        // Store sample timestamps for freshness display
        restingHRTimestamp = hrResult?.sampleDate ?? (restingHRIsEstimate ? restingHRTimestamp : nil)
        hrvTimestamp = hrvResult?.sampleDate
        bloodOxygenTimestamp = spo2Result?.sampleDate
        respiratoryRateTimestamp = respResult?.sampleDate

        // Detect wearable presence: if we have HR or HRV or sleep, a wearable contributed data
        let hrVal = hrResult?.value
        let hrvVal = hrvResult?.value
        hasWearableData = hrVal != nil || hrvVal != nil || (sleepVal != nil && sleepVal! > 0)

        recoveryScore = manager.computeRecoveryScore(
            sleepHours: sleepVal,
            hrvMs: hrvVal,
            restingHR: hrVal
        )
    }

    // MARK: - Update

    func updateFlareDay(_ value: Bool, context: ModelContext, appState: AppState) {
        todaysLog?.isFlareDay = value
        appState.isFlareDay = value
        save(context: context)
    }

    func updatePainLevel(_ level: Int, context: ModelContext, appState: AppState) {
        todaysLog?.jointPainLevel = level
        appState.todayPainLevel = level
        save(context: context)
    }

    func updateSleepHours(_ hours: Double, context: ModelContext, appState: AppState) {
        todaysLog?.sleepHours = hours
        appState.todaySleepHours = hours
        save(context: context)
    }

    func updateEnergyLevel(_ level: Int, context: ModelContext, appState: AppState) {
        todaysLog?.energyLevel = level
        appState.todayEnergyLevel = level
        save(context: context)
    }

    func updateNotes(_ notes: String, context: ModelContext) {
        todaysLog?.notes = notes
        save(context: context)
    }

    func toggleSupplement(_ name: String, context: ModelContext) {
        if supplementsTakenToday.contains(name) {
            supplementsTakenToday.remove(name)
        } else {
            supplementsTakenToday.insert(name)
        }
        todaysLog?.supplementsTaken = Array(supplementsTakenToday)
        save(context: context)
        // Dec 27 (Emin: "I got notification of the supplement that I took"): a tick here didn't touch the
        // reminders, so today's reminder still came. Rebuild them (a ticked dose gets none today).
        DoseReminders.syncAll(context: context)
    }

    private func save(context: ModelContext) {
        try? context.save()
    }

    // MARK: - AI Advice

    /// Jan 2 2027: `condition` is nil unless the person said they have one (ConditionGate). The prompt used to
    /// tell the AI that everyone had rheumatoid arthritis (the default of chronicCondition).
    func fetchSupplementAdvice(apiKey: String, condition: ChronicCondition?) async {
        isFetchingAI = true
        defer { isFetchingAI = false }

        let painLevel = todaysLog?.jointPainLevel ?? 0
        let sleepHours = todaysLog?.sleepHours ?? 7
        let energyLevel = todaysLog?.energyLevel ?? 2
        let isFlare = todaysLog?.isFlareDay ?? false

        let system = """
        \(condition.map { "You are a health advisor for someone managing \($0.promptClause).\nFocus on evidence-based supplement timing and general lifestyle advice for managing that condition." } ?? "You are a health advisor for a person who trains.\nFocus on evidence-based supplement timing and general lifestyle advice.")
        You are NOT a doctor — never make medical claims or diagnose. Be practical and concise.
        Keep responses under 3 sentences.
        """

        let userMessage = """
        Today's status:
        \(condition == nil ? "" : "- Joint pain: \(painLevel)/10\n")- Sleep last night: \(num1(sleepHours))h
        - Energy: \(["Low", "OK", "High"][min(max(energyLevel, 1), 3) - 1])
        \(condition == nil ? "" : "- Flare day: \(isFlare ? "Yes" : "No")")

        What should I prioritize today?
        """

        supplementAdvice = await AIService.shared.generate(
            system: system,
            userMessage: userMessage,
            apiKey: apiKey
        )
    }
}
