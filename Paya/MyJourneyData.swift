import Foundation
import SwiftData

// MARK: - My journey: read the phone (SwiftData) and fill JourneyRaw
//
// The maths and the words are in JourneyEngine.swift (pure, tested on Linux).
// This file only reads. It never writes. Warm-up sets are left out (`workingSets`), and the
// estimated one-rep max comes from the shared load logic (`SetLog.e1RMKg`), so per-hand,
// assisted and bodyweight moves are right. Everything stays on the phone.

enum MyJourneyData {

    private static let tracked = ["Chest", "Back", "Quads", "Hamstrings", "Glutes", "Shoulders",
                                  "Rear Delts", "Biceps", "Triceps", "Calves", "Core"]
    private static let majors = ["Chest", "Back", "Quads", "Hamstrings", "Shoulders"]

    @MainActor
    static func raw(context: ModelContext, goal: TrainingGoal, now: Date = .now) -> JourneyRaw {
        let cal = GymWeek.calendar
        let pid = ActiveProfile.id
        var raw = JourneyRaw()
        raw.goal = goal.rawValue

        let all = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true }))) ?? []
        let gym = all.filter { GymWeek.isGym($0) }
        raw.totalSessions = Set(gym.map { cal.startOfDay(for: $0.date) }).count

        // Weeks, newest first. Week 0 = this week (Monday to Sunday).
        let thisWeek = GymWeek.start(of: now)
        func weekStart(_ w: Int) -> Date { cal.date(byAdding: .day, value: -7 * w, to: thisWeek) ?? thisWeek }
        func weekIndex(_ d: Date) -> Int? {
            let days = cal.dateComponents([.day], from: weekStart(0), to: cal.startOfDay(for: d)).day ?? 0
            let w = days >= 0 ? 0 : Int((Double(-days) / 7).rounded(.up))
            return w
        }

        for w in 0..<12 {
            let from = weekStart(w)
            let to = cal.date(byAdding: .day, value: 7, to: from) ?? from
            let days = Set(gym.filter { $0.date >= from && $0.date < to }.map { cal.startOfDay(for: $0.date) })
            raw.weeklyGymDays.append(days.count)
        }

        // Lifts: best e1RM per week for 8 weeks. Muscles: working sets over the last 4 weeks.
        let eightWeeksAgo = weekStart(7)
        let fourWeeksAgo = weekStart(3)
        var weekly: [String: [Double]] = [:]
        var displayName: [String: String] = [:]
        var prs: [String: Int] = [:]
        var setsByGroup: [String: Int] = [:]
        let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now
        for s in gym {
            let recent = s.date >= eightWeeksAgo
            for ex in s.exercises {
                // Dec 27: heaviest working set ever entered (for "First time you lifted X kg").
                let top = ex.workingSets.filter { $0.reps > 0 }.map(\.weightKg).max() ?? 0
                if top > raw.heaviestKg, top < 600 { raw.heaviestKg = top }
                if ex.isPersonalBest {
                    raw.prCount += 1
                    if s.date >= thirtyDaysAgo { raw.prsLast30 += 1 }
                }
                guard recent else { continue }
                let key = ex.exerciseName.lowercased()
                let sets = ex.workingSets
                let best = sets.map { $0.e1RMKg }.max() ?? 0
                if best > 0, let w = weekIndex(s.date), w >= 0, w < 8 {
                    var arr = weekly[key] ?? Array(repeating: 0, count: 8)
                    arr[w] = max(arr[w], best)
                    weekly[key] = arr
                    displayName[key] = ex.exerciseName
                    if ex.isPersonalBest { prs[key, default: 0] += 1 }
                }
                if s.date >= fourWeeksAgo {
                    var group = ex.muscleGroup
                    if group == "Side Delts" { group = "Shoulders" }
                    if tracked.contains(group) { setsByGroup[group, default: 0] += sets.count }
                }
            }
        }
        raw.lifts = weekly.map { key, arr in
            JourneyLiftRaw(name: displayName[key] ?? key, weeklyBest: arr, prs: prs[key] ?? 0)
        }
        for g in tracked {
            let sets = Double(setsByGroup[g] ?? 0) / 4
            guard sets > 0 || majors.contains(g), let lm = VolumeLandmarkEngine.landmarks[g] else { continue }
            raw.muscles.append(JourneyMuscleRaw(group: g, weeklySets: sets, low: lm.mavLow, high: lm.mavHigh))
        }

        // Body weight: last 7 days against days 21 to 35 ago, plus weekly averages for the small chart.
        let since = cal.date(byAdding: .day, value: -56, to: now) ?? now
        let logs = (try? context.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid && $0.date >= since }))) ?? []
        func avg(_ from: Int, _ to: Int) -> Double? {
            let a = cal.date(byAdding: .day, value: -to, to: now) ?? now
            let b = cal.date(byAdding: .day, value: -from, to: now) ?? now
            let v = logs.filter { $0.date >= a && $0.date <= b && $0.weightKg > 0 }.map { $0.weightKg }
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        raw.weightRecent = avg(0, 7)
        raw.weightBefore = avg(21, 35)
        for w in 0..<8 { if let a = avg(7 * w, 7 * (w + 1)) { raw.weightWeekly.append(a) } }
        return raw
    }
}
