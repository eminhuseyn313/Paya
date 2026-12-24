import Foundation
import SwiftData

/// One place that answers "how much / how many" for a day or a week, so no screen
/// computes its own total. (Wearable numbers come from `BiometricStore.history`.)
enum DayTotals {
    struct Week {
        var workouts = 0
        var plannedWorkouts = 0
        var volumeKg = 0.0
        var lastWeekVolumeKg = 0.0
        var proteinDays = 0          // days at or above ~90% of the protein goal
        var loggedFoodDays = 0
        var avgSleepHours: Double? = nil
        var sleepNights = 0
    }

    /// Monday-based week start is the user's calendar default (`Calendar.current`).
    @MainActor
    static func week(context: ModelContext, proteinTarget: Double, plannedPerWeek: Int) -> Week {
        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .weekOfYear, for: Date()),
              let lastStart = cal.date(byAdding: .day, value: -7, to: interval.start) else { return Week() }
        var w = Week()
        w.plannedWorkouts = plannedPerWeek

        let pid = ActiveProfile.id
        let sDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= lastStart && $0.isCompleted }
        )
        // Gym workouts only (walks and other Apple Fitness activities are not "məşq" here),
        // counted as days, the same rule as the week ring and the 7-day chart (Dec 24: the sheet
        // said "7 / 7" with one gym day because every imported activity counted).
        var gymDays = Set<Date>()
        for s in (try? context.fetch(sDesc)) ?? [] where GymWeek.isGym(s) {
            let vol = s.exercises.reduce(0.0) { acc, e in
                acc + e.sets.filter { $0.isCompleted && !$0.isWarmUp && !SetOutlierGuard.implausible(weightKg: $0.weightKg, exerciseName: e.exerciseName) }.reduce(0.0) { $0 + $1.weightKg * Double($1.reps) }
            }
            if s.date >= interval.start { gymDays.insert(cal.startOfDay(for: s.date)); w.volumeKg += vol } else { w.lastWeekVolumeKg += vol }
        }
        w.workouts = gymDays.count

        let start = interval.start
        let nDesc = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= start }
        )
        for n in (try? context.fetch(nDesc)) ?? [] where n.totalCalories > 0 {
            w.loggedFoodDays += 1
            if proteinTarget > 0 && n.totalProtein >= proteinTarget * 0.9 { w.proteinDays += 1 }
        }

        let nights = BiometricStore.shared.history.filter { $0.date >= start && ($0.sleepHours ?? 0) > 0 }
        w.sleepNights = nights.count
        if !nights.isEmpty { w.avgSleepHours = nights.compactMap(\.sleepHours).reduce(0, +) / Double(nights.count) }
        return w
    }
}


/// The ONE weekly-streak rule used by Home, the finish screen and every share card:
/// consecutive weeks that reached the planned number of workout days. The current week
/// counts once its goal is hit and never breaks the streak before then.
enum WeekStreak {
    static func compute(dates: [Date], planned: Int, calendar: Calendar = .current, now: Date = Date()) -> Int {
        detail(dates: dates, planned: planned, calendar: calendar, now: now).weeks
    }

    /// Backlog U4 A (Emin, Dec 24): the streak protects itself once a month.
    /// A past week that is one workout short keeps the streak alive (it doesn't add to it),
    /// at most one such week per calendar month. `frozen` lists the start of each saved week.
    static func detail(dates: [Date], planned: Int, calendar: Calendar = .current, now: Date = Date()) -> (weeks: Int, frozen: [Date]) {
        let need = max(1, planned)
        let days = Set(dates.map { calendar.startOfDay(for: $0) })
        func trainedDays(from start: Date) -> Int {
            (0..<7).reduce(0) { n, i in
                guard let d = calendar.date(byAdding: .day, value: i, to: start) else { return n }
                return days.contains(calendar.startOfDay(for: d)) ? n + 1 : n
            }
        }
        func month(_ d: Date) -> Int {
            let c = calendar.dateComponents([.year, .month], from: d)
            return (c.year ?? 0) * 12 + (c.month ?? 0)
        }
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return (0, []) }
        var weeks = trainedDays(from: thisWeek) >= need ? 1 : 0
        var frozen: [Date] = [], pending: Date? = nil
        var usedMonths = Set<Int>()
        for back in 1...104 {
            guard let start = calendar.date(byAdding: .day, value: -7 * back, to: thisWeek) else { break }
            let n = trainedDays(from: start)
            if n >= need {
                weeks += 1
                if let p = pending { frozen.append(p); pending = nil }   // a saved week only counts between real ones
            } else if n == need - 1, pending == nil, !usedMonths.contains(month(start)) {
                usedMonths.insert(month(start))
                pending = start
            } else { break }
        }
        return (weeks, frozen)
    }

    /// True when this month's one saved week has been used.
    static func usedThisMonth(_ frozen: [Date], calendar: Calendar = .current, now: Date = Date()) -> Bool {
        frozen.contains { calendar.isDate($0, equalTo: now, toGranularity: .month) }
    }
}


/// Weights in plain customer words: "31 800 kg", never "31.8 t" or "klbs".
enum VolumeText {
    /// "13 079": the same grouping as `text(kg:useLbs:)`, without the unit.
    static func number(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v.rounded()))"
    }
    static func text(kg: Double, useLbs: Bool) -> String {
        let v = useLbs ? kg * WeightUnit.lbPerKg : kg
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        let n = f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v.rounded()))"
        return n + " " + WeightUnit.label(useLbs)
    }
}
