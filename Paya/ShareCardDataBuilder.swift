import SwiftUI
import SwiftData

// Fills `ShareCardData` from what Paya really has. Anything missing stays nil / empty, and the
// cards that need it are hidden. No number here is ever made up.

enum ShareCardDataBuilder {

    @MainActor
    static func build(session: TrainingSession?, data: SessionSummaryData?, day: Date? = nil, context: ModelContext,
                      prefersLbs: Bool, name: String, readiness: Int?) async -> ShareCardData {
        var d = ShareCardData()
        let ref = day ?? session?.date ?? Date()
        let cal = GymWeek.calendar
        let pid = ActiveProfile.id
        let factor = prefersLbs ? WeightUnit.lbPerKg : 1.0
        _ = factor   // cards show kg; the unit switch lives in the existing share cards

        d.name = name
        d.title = session.map { SessionTitle.name(for: $0) } ?? ""
        d.dateText = ref.formatted(.dateTime.day().month(.abbreviated).year())
        d.weekday = ref.formatted(.dateTime.weekday(.wide))
        d.dayNumber = cal.component(.day, from: ref)
        d.monthName = ref.formatted(.dateTime.month(.wide))
        d.weekNumber = cal.component(.weekOfYear, from: ref)
        d.year = cal.component(.year, from: ref)
        d.hour = cal.component(.hour, from: ref)

        // MARK: workout (only when a workout was given)
        if let session, let data {
            d.hasWorkout = true
            d.durationSec = data.durationSec
            d.volumeKg = data.volumeKg
            d.sets = data.completedSets
            d.reps = data.totalReps
            d.avgHR = data.watch?.avgHR
            d.exerciseLines = session.exercises.sorted { $0.orderIndex < $1.orderIndex }.compactMap { ex in
                let done = ex.sets.filter { $0.isCompleted && !$0.isWarmUp }
                guard !done.isEmpty else { return nil }
                let total = done.reduce(0) { $0 + $1.volumeKg }
                let top = done.map(\.weightKg).max() ?? 0
                let reps = done.map(\.reps).max() ?? 0
                return ShareCardData.Line(name: ex.exerciseName, sets: done.count, reps: reps, kg: top, total: total)
            }
            d.peakHR = session.exercises.flatMap(\.sets).compactMap(\.peakHR).max()
            let rests = session.exercises.flatMap(\.sets).compactMap(\.restBeforeSeconds)
            if rests.count >= 3 { d.restRatio = Double(rests.reduce(0, +)) / Double(rests.count) }

            var muscle: [String: Int] = [:]
            for ex in session.exercises where !ex.muscleGroup.isEmpty {
                muscle[ex.muscleGroup, default: 0] += ex.sets.filter { $0.isCompleted && !$0.isWarmUp }.count
            }
            d.muscleSets = muscle.sorted { $0.value > $1.value }.map { (muscle: $0.key, sets: $0.value) }

            // PRs from the summary (new best estimated max vs the earlier best)
            d.prs = data.prs.map { p in
                ShareCardData.PR(name: p.name, newKg: p.e1rmKg, oldKg: p.previousKg, e1rm: p.e1rmKg, trend: [])
            }

        }

        // MARK: history
        let all = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        let gym = all.filter { GymWeek.isGym($0) }
        func vol(_ s: TrainingSession) -> Double {
            s.exercises.reduce(0) { t, ex in t + ex.sets.filter { $0.isCompleted && !$0.isWarmUp }.reduce(0) { $0 + $1.volumeKg } }
        }
        d.lifetimeSessions = gym.count
        d.lifetimeVolumeKg = gym.reduce(0) { $0 + vol($1) }

        let weekStart = GymWeek.start(of: ref)
        let weekEnd = cal.date(byAdding: .day, value: 7, to: weekStart) ?? ref
        let weekGym = gym.filter { $0.date >= weekStart && $0.date < weekEnd }
        for s in weekGym {
            let idx = (cal.component(.weekday, from: s.date) + 5) % 7
            if idx >= 0 && idx < 7 { d.weekDays[idx] = true }
        }
        d.weekSessions = Set(weekGym.map { cal.startOfDay(for: $0.date) }).count
        d.weekVolumeKg = weekGym.reduce(0) { $0 + vol($1) }
        var weekMuscle: [String: Int] = [:]
        for s in weekGym {
            for ex in s.exercises where !ex.muscleGroup.isEmpty {
                weekMuscle[ex.muscleGroup, default: 0] += ex.sets.filter { $0.isCompleted && !$0.isWarmUp }.count
            }
        }
        d.weekMuscleSets = weekMuscle.filter { $0.value > 0 }.sorted { $0.value > $1.value }.map { (muscle: $0.key, sets: $0.value) }

        // month heat-map + longest run of consecutive trained days
        if let month = cal.dateInterval(of: .month, for: ref) {
            d.daysInMonth = cal.range(of: .day, in: .month, for: ref)?.count ?? 30
            d.monthTrained = Set(gym.filter { month.contains($0.date) }.map { cal.component(.day, from: $0.date) })
        }
        let trainedDays = Set(gym.map { cal.startOfDay(for: $0.date) }).sorted()
        var run = 0, best = 0, prevDay: Date?
        for day in trainedDays {
            if let p = prevDay, cal.date(byAdding: .day, value: 1, to: p) == day { run += 1 } else { run = 1 }
            best = max(best, run); prevDay = day
        }
        d.longestRunDays = best

        d.streakWeeks = GymWeek.streak(dates: gym.map { $0.date }, planned: max(1, TrainingDayStore.all(context: context).count), now: ref)   // Jan 2 2027: one streak rule

        // year totals + top lift
        if let yr = cal.dateInterval(of: .year, for: ref) {
            let yg = gym.filter { yr.contains($0.date) }
            d.yearSessions = yg.count
            d.yearVolumeKg = yg.reduce(0) { $0 + vol($1) }
            var topLift: (String, Double) = ("", 0)
            for s in yg { for ex in s.exercises {
                let w = ex.sets.filter { $0.isCompleted && !$0.isWarmUp }.map(\.weightKg).max() ?? 0
                if w > topLift.1 { topLift = (ex.exerciseName, w) }
            } }
            if topLift.1 > 0 { d.yearTopLift = (name: topLift.0, kg: topLift.1) }
        }

        // estimated-max history for the lift with the most sessions (oldest first)
        var perLift: [String: [Double]] = [:]
        for s in gym { for ex in s.exercises {
            let e = ex.sets.filter { $0.isCompleted && !$0.isWarmUp && $0.reps > 0 && $0.weightKg > 0 }
                .map { LoadMath.e1RM(weight: $0.weightKg, reps: $0.reps) }.max() ?? 0
            if e > 0 { perLift[ex.exerciseName, default: []].append(e) }
        } }
        if let top = perLift.max(by: { $0.value.count < $1.value.count }), top.value.count >= 4 {
            d.e1rmHistory = (lift: top.key, values: Array(top.value.suffix(24)))
        }
        // add the trend to each PR
        d.prs = d.prs.map { p in
            var q = p
            q.trend = Array((perLift[p.name] ?? []).suffix(10))
            return q
        }

        // MARK: heart rate series for this session (from Apple Health)
        if let session, let data {
            let end = session.date.addingTimeInterval(Double(max(data.durationSec, 60)))
            let samples = await HealthKitManager.shared.fetchHeartRateSamples(since: session.date, until: end)
            if samples.count >= 8 {
                let bpm = samples.map { $0.bpm }
                d.hrSeries = downsample(bpm, to: 64)
                d.peakHR = Int((bpm.max() ?? 0).rounded())
                if d.avgHR == nil { d.avgHR = Int((bpm.reduce(0, +) / Double(bpm.count)).rounded()) }
                let maxHR = max(190.0, bpm.max() ?? 190)
                var z = [Double](repeating: 0, count: 5)
                for i in 0..<samples.count {
                    let dt = i + 1 < samples.count ? samples[i + 1].date.timeIntervalSince(samples[i].date) : 5
                    let p = samples[i].bpm / maxHR
                    let k = p < 0.6 ? 0 : p < 0.7 ? 1 : p < 0.8 ? 2 : p < 0.9 ? 3 : 4
                    z[k] += min(dt, 120) / 60
                }
                d.zoneMinutes = z
            }

        }

        // MARK: sleep + activity (BiometricStore = Apple Health, incl. the wristband)
        let hist = BiometricStore.shared.history.sorted { $0.date < $1.date }
        let lastWeek = Array(hist.suffix(7))
        d.weekSleep = lastWeek.map { $0.sleepHours }
        if let last = hist.last(where: { $0.sleepHours != nil }) {
            d.sleepHours = last.sleepHours
            d.deepHours = last.sleepDeep
            d.remHours = last.sleepREM
            d.awakenings = last.sleepAwakenings
            d.wasoMin = last.wasoMin
        }
        if let rhr = hist.last(where: { $0.restingHR != nil })?.restingHR {
            d.restingHR = rhr
            let others = hist.suffix(8).dropLast().compactMap(\.restingHR)
            if others.count >= 3 { d.restingHRChange = rhr - others.reduce(0, +) / Double(others.count) }
        }
        d.weekStepDays = lastWeek.map { $0.steps }
        d.weekSteps = lastWeek.compactMap(\.steps).reduce(0, +)
        d.stepsToday = hist.last?.steps
        d.readiness = readiness

        // MARK: food + drinks
        let dayStart = cal.startOfDay(for: ref)
        let nutrition = (try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid }))) ?? []
        if let today = nutrition.first(where: { cal.isDate($0.date, inSameDayAs: dayStart) }) {
            d.proteinG = today.totalProtein
            d.proteinTargetG = today.proteinTarget
            d.calories = today.totalCalories
            d.carbsG = today.totalCarbs
            d.fatG = today.totalFat
            d.foodsToday = today.meals.sorted { $0.loggedAt < $1.loggedAt }
                .map { (name: $0.food.isEmpty ? $0.name : $0.food, kcal: $0.calories, protein: $0.protein) }
        }
        let weekNut = nutrition.filter { $0.date >= weekStart && $0.date < weekEnd }
        d.weekFoodDays = weekNut.filter { !$0.meals.isEmpty }.count
        d.weekProteinHitDays = weekNut.filter { $0.proteinTarget > 0 && $0.totalProtein >= $0.proteinTarget * 0.9 }.count
        // snacks logged late at night (00:00 - 04:00) this week
        for n in weekNut { for m in n.meals {
            let h = cal.component(.hour, from: m.loggedAt)
            if h < 4 { d.lateSnacks.append(m.food.isEmpty ? m.name : m.food) }
        } }
        // most logged foods this month vs last month
        if let month = cal.dateInterval(of: .month, for: ref),
           let prevMonth = cal.dateInterval(of: .month, for: cal.date(byAdding: .month, value: -1, to: ref) ?? ref) {
            func counts(_ r: DateInterval) -> [String: Int] {
                var c: [String: Int] = [:]
                for n in nutrition where r.contains(n.date) { for m in n.meals {
                    let k = (m.food.isEmpty ? m.name : m.food).trimmingCharacters(in: .whitespaces)
                    if !k.isEmpty { c[k, default: 0] += 1 }
                } }
                return c
            }
            let now = counts(month), before = counts(prevMonth)
            let prevRank = Dictionary(before.sorted { $0.value > $1.value }.enumerated().map { ($1.key, $0 + 1) }, uniquingKeysWith: { a, _ in a })
            d.topFoodsMonth = now.sorted { $0.value > $1.value }.prefix(6).map { (name: $0.key, count: $0.value, previousRank: prevRank[$0.key]) }
        }
        let drinks = (try? context.fetch(FetchDescriptor<WaterEventLog>(
            predicate: #Predicate<WaterEventLog> { $0.profileId == pid }))) ?? []
        let teaTypes: Set<String> = [DrinkType.tea.rawValue, DrinkType.greenTea.rawValue]
        if let month = cal.dateInterval(of: .month, for: ref) {
            let tea = drinks.filter { month.contains($0.date) && teaTypes.contains($0.drinkTypeRaw) }
            d.teaGlassesMonth = tea.count
            d.teaPeakDay = Dictionary(grouping: tea) { cal.startOfDay(for: $0.date) }.values.map(\.count).max() ?? 0
        }
        let todayDrinks = drinks.filter { cal.isDate($0.date, inSameDayAs: dayStart) }
        d.teaGlassesToday = todayDrinks.filter { teaTypes.contains($0.drinkTypeRaw) }.count
        let caf: Set<String> = [DrinkType.coffee.rawValue, DrinkType.espresso.rawValue, DrinkType.tea.rawValue,
                                DrinkType.energyDrink.rawValue]
        d.lateCaffeine = todayDrinks.contains { caf.contains($0.drinkTypeRaw) && cal.component(.hour, from: $0.date) >= 15 }
        d.waterMl = todayDrinks.filter { $0.drinkTypeRaw == DrinkType.water.rawValue }.reduce(0) { $0 + $1.ml }

        // Gym Duo friend cards: the crew data Paya already loaded (no extra network call here).
        let crew = CrewService.shared
        if let me = crew.me {
            let week = CrewDay.thisWeek(), todayKey = CrewDay.key(Date())
            let friends = crew.people.filter { !$0.isMe }
            if let f = friends.max(by: { ($0.total(.days, over: week) ?? 0) < ($1.total(.days, over: week) ?? 0) }) {
                d.friendName = f.name
                d.duelMyDays = Int(me.total(.days, over: week) ?? 0)
                d.duelFriendDays = Int(f.total(.days, over: week) ?? 0)
                d.duelMyVol = me.total(.volume, over: week)
                d.duelFriendVol = f.total(.volume, over: week)
                d.duelMySets = me.total(.sets, over: week).map { Int($0) }
                d.duelFriendSets = f.total(.sets, over: week).map { Int($0) }
                d.todayMyVol = me.days[todayKey]?.volumeKg
                d.todayFriendVol = f.days[todayKey]?.volumeKg
            }
        }
        d.doseStreakDays = DoseStore.streak(context: context)
        d.weekFlights = await HealthKitManager.shared.fetchWeekFlightsClimbed()
        d.starSign = ProfileStore.current(context: context)?.birthDate.map(StarSign.index(for:))
        return d
    }

    private static func downsample(_ v: [Double], to n: Int) -> [Double] {
        guard v.count > n else { return v }
        let step = Double(v.count) / Double(n)
        return (0..<n).map { i in
            let a = Int(Double(i) * step), b = min(v.count, Int(Double(i + 1) * step))
            let slice = v[a..<max(a + 1, b)]
            return slice.reduce(0, +) / Double(slice.count)
        }
    }
}
