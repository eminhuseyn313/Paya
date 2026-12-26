import Foundation
import SwiftData
import HealthKit

// MARK: - Sleep & Lifestyle insights: data layer
//
// Plain value types + one gatherer. Everything the nine lifestyle engines read goes
// through `LifestyleDataset`, so the engines themselves are pure (no SwiftData, no
// HealthKit) and can be compiled and sanity-checked in a standalone script.
//
// Day keys: every metric is keyed by the calendar day it is *attributed to*. Sleep,
// HRV and resting HR belong to the wake-up day (the night that ENDS that morning),
// matching BiometricStore / CorrelationEngine. So "next-day" effects of an evening
// exposure on day D are read on day D+1.

struct LifestyleDay {
    let date: Date

    // Wearable / HealthKit
    var sleepH: Double?
    var deepH: Double?
    var remH: Double?
    var rhr: Double?
    var hrv: Double?
    var steps: Double?
    var glucoseCV: Double?
    var bedtime: Date?            // sleep onset of the night that ended this morning
    var wake: Date?
    var latencyMin: Double?       // in-bed start -> first asleep sample (proxy, see engine caveat)

    // Nutrition (kcal is nil unless the day looks completely logged: >= 2 meals, >= 800 kcal)
    var kcal: Double?
    var kcalTarget: Double?
    var snackKcal: Double?
    var eveningKcal: Double?      // eaten at/after 18:00
    var mealCount = 0
    var meals: [Meal] = []
    var waterMl: Double?          // nil = no drink logged at all that day
    var caffeineMg = 0.0
    var caffeineLateMg = 0.0      // caffeine drunk at/after 14:00
    var drinkLogged = false

    // Tags / symptoms / body
    var alcohol: Bool?            // nil = no behavior log that day
    var stress: Bool?
    var alcoholDrinks: Int?       // only when the user recorded a count
    var weightKg: Double?         // first weigh-in of the day, taken before noon
    var bloating = false
    var outdoorMin = 0.0
    var firstOutdoorAt: Date?
    var checkedIn = false
    var behaviorLogged = false

    struct Meal {
        let at: Date
        let kcal: Double
        let protein: Double
        let carbs: Double
    }

    /// Any logging at all (meals, drinks, check-in, behaviour tags).
    var engaged: Bool { mealCount > 0 || drinkLogged || checkedIn || behaviorLogged }
    /// Habit-tracking definition of a "logged" day (own heuristic: any of meal/drink/check-in).
    var logged: Bool { mealCount > 0 || drinkLogged || checkedIn }
    var eveningShare: Double? {
        guard let k = kcal, k > 0, let e = eveningKcal else { return nil }
        return e / k
    }
}

struct LifestyleSession {
    let id: UUID
    let start: Date
    let end: Date?                // nil when the duration was not recorded
    let meanRPE: Double?          // mean of set-level RPE (6-10), falling back to the post-session RPE
    let pi: Double?               // Performance Index (1.0 = typical), detrended by PerformanceIndexEngine
    let carbsWindowG: Double?     // carbs logged from 3 h before start to 2 h after end
}

struct LifestyleDataset {
    var days: [Date: LifestyleDay] = [:]
    var sessions: [LifestyleSession] = []
    var today: Date = Calendar.current.startOfDay(for: .now)
    var now: Date = .now
    var weightKg: Double = 75
    var trainingWeekdays: [Int] = []       // Calendar weekday numbers the user plans to train on
    var hydrationTargetMl: Double = 2500
    var userRemoved = false

    var cal: Calendar { Calendar.current }

    func day(_ d: Date) -> LifestyleDay? { days[cal.startOfDay(for: d)] }
    func shifted(_ d: Date, by n: Int) -> Date { cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: d)) ?? d }
    var sortedDays: [LifestyleDay] { days.values.sorted { $0.date < $1.date } }
    /// Days that are over (today is partial for anything logged by hand).
    var completeDays: [LifestyleDay] { sortedDays.filter { $0.date < today } }

    /// Calendar days from the first day with any logging or wearable data to today.
    var historySpanDays: Int {
        guard let first = sortedDays.first(where: { $0.engaged || $0.sleepH != nil })?.date else { return 0 }
        return max(0, cal.dateComponents([.day], from: first, to: today).day ?? 0) + 1
    }
}

// MARK: - Gatherer

enum LifestyleDataGatherer {

    @MainActor
    static func gather(context: ModelContext, profile: UserProfile, daysBack: Int = 120) async -> LifestyleDataset {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let windowStart = cal.date(byAdding: .day, value: -daysBack, to: today) else { return LifestyleDataset() }
        let pid = ActiveProfile.id

        // Wearables + tags: reuse the shared metrics gatherer (same pipeline as every other card).
        let store = BiometricStore.shared
        let cutoff = cal.date(byAdding: .day, value: -(daysBack - 20), to: .now) ?? .now
        if (store.history.map(\.date).min() ?? .now) > cutoff {
            await store.loadHistory(daysBack: daysBack + 5)
        }
        let metrics = await CorrelationEngine.gatherDailyMetrics(daysBack: daysBack, context: context)
        let timing = await fetchSleepTiming(since: windowStart)

        var days: [Date: LifestyleDay] = [:]
        func get(_ d: Date) -> LifestyleDay { days[cal.startOfDay(for: d)] ?? LifestyleDay(date: cal.startOfDay(for: d)) }
        func put(_ day: LifestyleDay) { days[day.date] = day }

        for m in metrics {
            var d = get(m.date)
            d.sleepH = m.sleepHours; d.deepH = m.sleepDeepHours; d.remH = m.sleepREMHours
            d.rhr = m.restingHR; d.hrv = m.hrv; d.steps = m.steps
            d.glucoseCV = m.glucoseCV
            put(d)
        }
        for (key, t) in timing {
            var d = get(key)
            d.bedtime = t.onset; d.wake = t.wake; d.latencyMin = t.latencyMin
            put(d)
        }

        // Nutrition
        let nut = (try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.date >= windowStart && $0.profileId == pid }))) ?? []
        var perDayMeals: [Date: [MealLog]] = [:]
        var targets: [Date: Double] = [:]
        for log in nut {
            let k = cal.startOfDay(for: log.date)
            perDayMeals[k, default: []] += log.meals
            targets[k] = log.calorieTarget
        }
        for (k, meals) in perDayMeals {
            var d = get(k)
            d.mealCount = meals.count
            d.meals = meals.map { LifestyleDay.Meal(at: $0.loggedAt, kcal: $0.calories, protein: $0.protein, carbs: $0.carbsG) }
            let total = meals.reduce(0) { $0 + $1.calories }
            d.kcalTarget = targets[k]
            if meals.count >= 2 && total >= 800 {
                d.kcal = total
                d.snackKcal = meals.filter { $0.name.lowercased().contains("snack") }.reduce(0) { $0 + $1.calories }
                d.eveningKcal = meals.filter { cal.component(.hour, from: $0.loggedAt) >= 18 }.reduce(0) { $0 + $1.calories }
            }
            put(d)
        }

        // Drinks (water + caffeine, with timestamps)
        let water = (try? context.fetch(FetchDescriptor<WaterEventLog>(
            predicate: #Predicate<WaterEventLog> { $0.date >= windowStart && $0.profileId == pid }))) ?? []
        for e in water {
            var d = get(e.date)
            d.drinkLogged = true
            d.waterMl = (d.waterMl ?? 0) + Double(e.ml)
            let mg = e.drinkType.caffeineMgPer250ml * Double(e.ml) / 250.0
            d.caffeineMg += mg
            if cal.component(.hour, from: e.date) >= 14 { d.caffeineLateMg += mg }
            put(d)
        }

        // Behaviour tags (+ optional alcohol drink count)
        let beh = (try? context.fetch(FetchDescriptor<BehaviorLog>(
            predicate: #Predicate<BehaviorLog> { $0.date >= windowStart && $0.profileId == pid }))) ?? []
        for b in beh {
            var d = get(b.date)
            d.behaviorLogged = true
            d.alcohol = (d.alcohol ?? false) || b.tagIds.contains("alcohol")
            d.stress = (d.stress ?? false) || b.tagIds.contains("high_stress")
            if b.alcoholDrinks > 0 { d.alcoholDrinks = max(d.alcoholDrinks ?? 0, b.alcoholDrinks) }
            put(d)
        }

        // Check-ins
        let checks = (try? context.fetch(FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate<DailyCheckIn> { $0.date >= windowStart && $0.profileId == pid }))) ?? []
        for c in checks { var d = get(c.date); d.checkedIn = true; put(d) }

        // Weigh-ins: first one before noon counts as "morning". A weigh-in stamped exactly
        // 00:00 has no real time-of-day, so it is accepted too.
        let weights = ((try? context.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.date >= windowStart && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]))) ?? [])
        for w in weights {
            let h = cal.component(.hour, from: w.date)
            guard h < 12 else { continue }
            var d = get(w.date)
            if d.weightKg == nil { d.weightKg = w.weightKg }
            put(d)
        }

        // Bloating (symptom log, by onset day)
        let sym = (try? context.fetch(FetchDescriptor<SymptomLog>(
            predicate: #Predicate<SymptomLog> { $0.date >= windowStart && $0.profileId == pid }))) ?? []
        for s in sym where s.tag.lowercased() == "bloating" {
            var d = get(s.onsetDate)
            d.bloating = true
            put(d)
        }

        // Outdoor log (timestamp = when it was logged, used as a proxy for when you were out)
        let outdoor = (try? context.fetch(FetchDescriptor<OutdoorTimeLog>(
            predicate: #Predicate<OutdoorTimeLog> { $0.date >= windowStart && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        for o in outdoor {
            var d = get(o.date)
            d.outdoorMin += o.minutes
            if o.minutes >= 10, d.firstOutdoorAt == nil { d.firstOutdoorAt = o.date }
            put(d)
        }

        // Sessions + Performance Index (PI needs the whole history for its rolling norm)
        let allDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)])
        let allSessions = (try? context.fetch(allDescriptor)) ?? []
        let pi = PerformanceIndexEngine.compute(sessions: allSessions)
        let piById = Dictionary(pi.sessions.map { ($0.id, $0.pi) }, uniquingKeysWith: { a, _ in a })
        var sessions: [LifestyleSession] = []
        for s in allSessions where s.date >= windowStart {
            let rpes = s.exercises.flatMap { $0.sets }.filter { $0.isCompleted && (6...10).contains($0.rpe) }.map { Double($0.rpe) }
            let rpe: Double? = rpes.isEmpty ? s.subjectiveRPE.map(Double.init) : GymBrainMath.mean(rpes)
            let end: Date? = s.durationMinutes > 0 ? s.date.addingTimeInterval(Double(s.durationMinutes) * 60) : nil
            var carbs: Double? = nil
            if let dayMeals = days[cal.startOfDay(for: s.date)]?.meals, !dayMeals.isEmpty {
                let from = s.date.addingTimeInterval(-3 * 3600)
                let to = (end ?? s.date).addingTimeInterval(2 * 3600)
                carbs = dayMeals.filter { $0.at >= from && $0.at <= to }.reduce(0) { $0 + $1.carbs }
            }
            sessions.append(LifestyleSession(id: s.id, start: s.date, end: end, meanRPE: rpe,
                                             pi: piById[s.id], carbsWindowG: carbs))
        }

        var ds = LifestyleDataset()
        ds.days = days
        ds.sessions = sessions
        ds.today = today
        ds.now = .now
        ds.weightKg = profile.currentWeightKg > 0 ? profile.currentWeightKg : 75
        ds.trainingWeekdays = profile.trainingDays
        ds.hydrationTargetMl = Double(LifestyleReminderSettings.hydrationTargetMl)
        return ds
    }

    // MARK: Sleep timing (HealthKit)

    struct SleepTiming { let onset: Date?; let wake: Date?; let latencyMin: Double? }

    /// Onset / wake / in-bed-to-asleep gap per night, keyed by wake-up day. Samples are
    /// attributed with `endDate + 6 h` so a stage segment that ends before midnight still
    /// lands on the same night as the rest of it; segments starting between 06:00 and 18:00
    /// (naps) are ignored. Returns [:] when sleep data is not authorised.
    static func fetchSleepTiming(since start: Date) async -> [Date: SleepTiming] {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [:] }
        let store = HealthKitManager.shared.healthStore
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now, options: [])
        let samples: [HKCategorySample] = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                cont.resume(returning: (s as? [HKCategorySample]) ?? [])
            }
            store.execute(q)
        }
        let cal = Calendar.current
        var asleepStart: [Date: Date] = [:], inBedStart: [Date: Date] = [:], wakeEnd: [Date: Date] = [:]
        for s in samples {
            let h = cal.component(.hour, from: s.startDate)
            guard h >= 18 || h < 6 else { continue }
            let key = cal.startOfDay(for: s.endDate.addingTimeInterval(6 * 3600))
            switch s.value {
            case HKCategoryValueSleepAnalysis.inBed.rawValue:
                if inBedStart[key].map({ s.startDate < $0 }) ?? true { inBedStart[key] = s.startDate }
            case HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                 HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                 HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                 HKCategoryValueSleepAnalysis.asleepREM.rawValue:
                if asleepStart[key].map({ s.startDate < $0 }) ?? true { asleepStart[key] = s.startDate }
                if wakeEnd[key].map({ s.endDate > $0 }) ?? true { wakeEnd[key] = s.endDate }
            default: break
            }
        }
        var out: [Date: SleepTiming] = [:]
        for (k, onset) in asleepStart {
            var lat: Double? = nil
            if let bed = inBedStart[k] {
                let m = onset.timeIntervalSince(bed) / 60
                if m >= 0 && m <= 120 { lat = m }
            }
            out[k] = SleepTiming(onset: onset, wake: wakeEnd[k], latencyMin: lat)
        }
        return out
    }
}
