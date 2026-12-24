import Foundation

// MARK: - Weekly gym-day count
//
// One definition used by the notification, Home and weekly summaries:
// Monday–Sunday, gym sessions only (Paya's own, plus Apple Fitness strength
// workouts — walks/runs/rides don't count), each calendar day counted once.

enum GymWeek {

    static var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }

    static func start(of date: Date = .now) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    static func isGym(_ s: TrainingSession) -> Bool {
        s.isCompleted && (s.sourceRaw != "appleFitness" || s.sessionType == "Strength")
    }

    /// Start-of-day dates of this week's workout days (same rule as `dayCount`).
    static func trainedDays(_ sessions: [TrainingSession], weekOf date: Date = .now) -> Set<Date> {
        let from = start(of: date)
        let to = calendar.date(byAdding: .day, value: 7, to: from) ?? .distantFuture
        return Set(sessions.filter { isGym($0) && $0.date >= from && $0.date < to }
            .map { calendar.startOfDay(for: $0.date) })
    }

    /// Week streak, the one number called "seriya" everywhere (Home, Məşq, İrəliləyiş, cards):
    /// consecutive weeks (Monday start) that reached the planned number of workout days.
    static func streak(_ sessions: [TrainingSession], planned: Int, now: Date = .now) -> Int {
        WeekStreak.compute(dates: sessions.filter { isGym($0) }.map(\.date), planned: planned, calendar: calendar, now: now)
    }

    /// Backlog U4 A: did this month's one saved short week keep the streak alive?
    static func freezeUsedThisMonth(_ sessions: [TrainingSession], planned: Int, now: Date = .now) -> Bool {
        let d = WeekStreak.detail(dates: sessions.filter { isGym($0) }.map(\.date), planned: planned, calendar: calendar, now: now)
        return WeekStreak.usedThisMonth(d.frozen, calendar: calendar, now: now)
    }

    static func dayCount(_ sessions: [TrainingSession], weekOf date: Date = .now) -> Int {
        let from = start(of: date)
        let to = calendar.date(byAdding: .day, value: 7, to: from) ?? .distantFuture
        return Set(sessions.filter { isGym($0) && $0.date >= from && $0.date < to }
            .map { calendar.startOfDay(for: $0.date) }).count
    }
}
