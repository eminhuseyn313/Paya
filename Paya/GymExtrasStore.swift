import Foundation
import SwiftData
import Observation

// MARK: - Gym extras store
//
// Reads SwiftData once, converts to the plain GX* values the pure engines use, runs
// the seven engines, applies one Benjamini-Hochberg pass across every test that
// produced a p-value (GymExtras.applyFDR) and caches the result for 30 minutes.
// Display-only: nothing here writes user data (the only write, a "try it for a week"
// experiment, is a user tap in GymExtrasCard through ExperimentStore).
//
// Rest before each set is recorded when a set is completed (TrainViewModel.toggleSet) and
// saved on SetLog.restBeforeSeconds; sessions logged before this build have nil (not tracked).

@MainActor
@Observable
final class GymExtrasStore {

    static let shared = GymExtrasStore()

    struct Snapshot {
        let insights: [GymExtraInsight]
        let computedAt: Date
    }

    private(set) var snapshot: Snapshot?
    private(set) var isLoading = false
    private let ttl: TimeInterval = 30 * 60

    // MARK: Summary line

    /// Best insight for the collapsed card: confirmed findings first (in priority
    /// order), nil when there is none.
    var topFinding: GymExtraInsight? {
        snapshot?.insights.filter(\.isFinding).sorted { $0.kind.priority < $1.kind.priority }.first
    }

    var findingCount: Int { snapshot?.insights.filter(\.isFinding).count ?? 0 }

    var collectingCount: Int {
        snapshot?.insights.filter { if case .collecting = $0.status { return true } else { return false } }.count ?? 0
    }

    // MARK: Refresh

    func refresh(context: ModelContext, profile: UserProfile, force: Bool = false) async {
        if !force, let s = snapshot, Date().timeIntervalSince(s.computedAt) < ttl { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        let now = Date()
        let cal = Calendar.current
        let pid = ActiveProfile.id
        let since = cal.date(byAdding: .day, value: -150, to: now) ?? now

        let sessionModels = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        let weightModels = (try? context.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid && $0.date >= since }))) ?? []
        let nutritionModels = (try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= since }))) ?? []
        let drinkModels = (try? context.fetch(FetchDescriptor<WaterEventLog>(
            predicate: #Predicate<WaterEventLog> { $0.profileId == pid && $0.date >= since }))) ?? []
        let sorenessModels = (try? context.fetch(FetchDescriptor<SorenessRegionLog>(
            predicate: #Predicate<SorenessRegionLog> { $0.profileId == pid && $0.date >= since }))) ?? []

        let metrics = await CorrelationEngine.gatherDailyMetrics(daysBack: 150, context: context)
        let deload = DeloadEngine.evaluate(context: context)

        // MARK: convert
        let appSessions = sessionModels.filter { $0.sourceRaw == "app" }
        let gx: [GXSession] = appSessions.map { s in
            GXSession(
                id: s.id, date: s.date, avgHR: s.sessionAvgHR, hrRecovery60: s.hrRecovery60,
                lifts: s.exercises.map { e in
                    GXLift(name: e.exerciseName,
                           regions: MuscleActivationEngine.regions(for: e.muscleGroup).map(\.rawValue),
                           sets: e.sets.filter { $0.countsAsWork }.map {
                               GXSet(weightKg: $0.weightKg,
                                     reps: $0.repsRight > 0 ? min($0.reps, $0.repsRight) : $0.reps,
                                     rpe: $0.rpe,
                                     avgHR: $0.avgHR, restBeforeSeconds: $0.restBeforeSeconds)
                           })
                })
        }
        let weights = weightModels.map { GXWeight(date: $0.date, kg: $0.weightKg) }
        let nutrition = nutritionModels.map { n in
            GXNutritionDay(date: n.date, calories: n.totalCalories, protein: n.totalProtein,
                           mealProteins: n.meals.map(\.protein))
        }
        let drinks = drinkModels.map {
            GXDrink(date: $0.date, caffeineMg: Double($0.ml) / 250.0 * $0.drinkType.caffeineMgPer250ml)
        }
        let drinkDays = Set(drinkModels.map { cal.startOfDay(for: $0.date) })
        var deepByDay: [Date: Double] = [:]
        for m in metrics { if let d = m.sleepDeepHours { deepByDay[cal.startOfDay(for: m.date)] = d } }
        let soreness = sorenessModels.map { log in
            GXSoreness(date: log.date,
                       domsRegions: Set(log.entries.filter { $0.kind == .doms }.map { $0.region.rawValue }))
        }

        // MARK: analyse (pure)
        let pi = PerformanceIndexEngine.compute(sessions: sessionModels)
        let fallbackKg = profile.currentWeightKg

        let insights = GymExtrasEngine.analyze(
            sessions: gx, weights: weights, nutrition: nutrition, drinks: drinks, drinkLogDays: drinkDays,
            deepSleepHoursByDay: deepByDay, soreness: soreness, pi: pi, fallbackWeightKg: fallbackKg,
            weeksTrained: deload.weeksTrained, deloadActive: DeloadEngine.isDeloadActive, now: now)

        snapshot = Snapshot(insights: insights, computedAt: now)
    }
}

// MARK: - Orchestration (pure)

enum GymExtrasEngine {
    static func analyze(sessions: [GXSession], weights: [GXWeight], nutrition: [GXNutritionDay],
                        drinks: [GXDrink], drinkLogDays: Set<Date>, deepSleepHoursByDay: [Date: Double],
                        soreness: [GXSoreness], pi: PerformanceIndexEngine.Result, fallbackWeightKg: Double,
                        weeksTrained: Int, deloadActive: Bool, now: Date) -> [GymExtraInsight] {
        var out: [GymExtraInsight] = []
        out.append(GymDeficitGuardEngine.analyze(.init(
            weights: weights, sessions: sessions, nutrition: nutrition, fallbackWeightKg: fallbackWeightKg, now: now)))
        out += GymProteinEngine.analyze(.init(
            nutrition: nutrition, weights: weights, fallbackWeightKg: fallbackWeightKg, pi: pi, now: now))
        out.append(GymFatigueDriftEngine.analyze(.init(
            sessions: sessions, weeksTrained: weeksTrained, deloadActive: deloadActive, now: now)))
        out += GymCaffeineEngine.analyze(.init(
            pi: pi, drinks: drinks, drinkLogDays: drinkLogDays, deepSleepHoursByDay: deepSleepHoursByDay, now: now))
        out.append(GymSorenessGateEngine.analyze(.init(pi: pi, sessions: sessions, soreness: soreness)))
        out.append(GymRestDropoffEngine.analyze(.init(sessions: sessions)))
        out.append(GymTimeOfDayEngine.analyze(.init(pi: pi)))
        return GymExtras.applyFDR(out).sorted { $0.kind.priority < $1.kind.priority }
    }
}
