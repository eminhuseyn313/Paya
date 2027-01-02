import Foundation

// Moved out of DayTotals.swift (Jan 2 2027) so tools/streak_logic_test can run it on Linux.
// Home's week streak showed 4, then 0 (Emin, Jan 1): every past week was judged against TODAY's plan,
// so adding training days to the program wiped weeks that had met their own goal. Each week's goal is
// now remembered (WeekGoalHistory) and past weeks are judged against the goal they had.

enum WeekStreak {
    static func compute(dates: [Date], planned: Int, calendar: Calendar = .current, now: Date = Date(),
                        goal: ((Date) -> Int?)? = nil) -> Int {
        detail(dates: dates, planned: planned, calendar: calendar, now: now, goal: goal).weeks
    }

    /// Backlog U4 A (Emin, Dec 24): the streak protects itself once a month.
    /// A past week that is one workout short keeps the streak alive (it doesn't add to it),
    /// at most one such week per calendar month. `frozen` lists the start of each saved week.
    /// goal: the weekly goal that was set for a past week (WeekGoalHistory), so raising the plan later
    /// does not wipe weeks that met the goal of their time. nil or no answer = today's plan.
    static func detail(dates: [Date], planned: Int, calendar: Calendar = .current, now: Date = Date(),
                       goal: ((Date) -> Int?)? = nil) -> (weeks: Int, frozen: [Date]) {
        func needFor(_ weekStart: Date) -> Int { max(1, min(goal?(weekStart) ?? planned, 7)) }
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
        var weeks = trainedDays(from: thisWeek) >= needFor(thisWeek) ? 1 : 0
        var frozen: [Date] = [], pending: Date? = nil
        var usedMonths = Set<Int>()
        for back in 1...104 {
            guard let start = calendar.date(byAdding: .day, value: -7 * back, to: thisWeek) else { break }
            let n = trainedDays(from: start)
            let need = needFor(start)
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



/// The weekly goal (planned training days) as it was in each week. Written for the current week every
/// time the streak is worked out; read for past weeks.
enum WeekGoalHistory {
    nonisolated(unsafe) static var defaults: UserDefaults = .standard
    private static let key = "weekGoalHistory_v1"

    private static func id(_ weekStart: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: weekStart)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func record(_ planned: Int, weekStart: Date, calendar: Calendar) {
        var d = (defaults.dictionary(forKey: key) as? [String: Int]) ?? [:]
        let k = id(weekStart, calendar)
        guard d[k] != planned else { return }
        d[k] = planned
        if d.count > 120 { for old in d.keys.sorted().prefix(d.count - 120) { d.removeValue(forKey: old) } }
        defaults.set(d, forKey: key)
    }
    static func goal(weekStart: Date, calendar: Calendar) -> Int? {
        ((defaults.dictionary(forKey: key) as? [String: Int]) ?? [:])[id(weekStart, calendar)]
    }
}
