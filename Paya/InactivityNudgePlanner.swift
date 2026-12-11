import Foundation

// MARK: - Inactivity nudge planner (Foundation only)
// Pure scheduling maths for the inactivity nudge. No HealthKit, no UIKit, no
// notifications — so it can be compiled and tested anywhere (including Linux).
// InactivityNudge.swift feeds it real data and posts the notifications.

struct InactivityNudgeConfig: Equatable {
    /// Minutes without movement before a nudge is due (45 / 60 / 90).
    var idleMinutes: Int = 60
    /// Active window, minutes since midnight. If start > end the window wraps past midnight.
    var activeStartMinute: Int = 9 * 60
    var activeEndMinute: Int = 18 * 60
    /// Minimum gap between two nudges. Never below `minimumCooldownMinutes`.
    var cooldownMinutes: Int = 120

    static let minimumCooldownMinutes = 120
    static let allowedIdleMinutes = [45, 60, 90]

    var effectiveCooldownMinutes: Int { max(cooldownMinutes, Self.minimumCooldownMinutes) }
    var effectiveIdleMinutes: Int { max(idleMinutes, 15) }
}

enum InactivityNudgePlanner {

    /// True when `date` sits inside the active window (supports a window that wraps past midnight).
    static func isWithinActiveHours(_ date: Date, startMinute: Int, endMinute: Int, calendar: Calendar = .current) -> Bool {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        let m = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        if startMinute == endMinute { return true }          // degenerate: treat as all day
        if startMinute < endMinute { return m >= startMinute && m < endMinute }
        return m >= startMinute || m < endMinute
    }

    /// Returns the fire dates for the next nudges, oldest first.
    /// - Parameters:
    ///   - lastMovement: when the user last moved (end of the latest step burst).
    ///   - lastNudge: when the previous nudge fired (nil if none yet).
    ///   - isQuiet: true if the date falls in the user's quiet hours.
    ///   - horizonMinutes: how far ahead to plan. Kept short because the app
    ///     cannot cancel a pending nudge unless it wakes up and sees movement.
    static func plan(
        now: Date,
        lastMovement: Date,
        lastNudge: Date?,
        config: InactivityNudgeConfig,
        isQuiet: (Date) -> Bool,
        calendar: Calendar = .current,
        horizonMinutes: Int = 6 * 60,
        maxCount: Int = 3
    ) -> [Date] {
        let idle = TimeInterval(config.effectiveIdleMinutes * 60)
        let cooldown = TimeInterval(config.effectiveCooldownMinutes * 60)
        let horizonEnd = now.addingTimeInterval(TimeInterval(horizonMinutes * 60))
        let step: TimeInterval = 5 * 60

        var candidate = lastMovement.addingTimeInterval(idle)
        if let lastNudge { candidate = max(candidate, lastNudge.addingTimeInterval(cooldown)) }
        candidate = max(candidate, now.addingTimeInterval(60))

        var result: [Date] = []
        while result.count < maxCount {
            // Slide forward in 5 minute steps until the time is allowed.
            while candidate <= horizonEnd,
                  !(isWithinActiveHours(candidate, startMinute: config.activeStartMinute, endMinute: config.activeEndMinute, calendar: calendar)
                    && !isQuiet(candidate)) {
                candidate = candidate.addingTimeInterval(step)
            }
            guard candidate <= horizonEnd else { break }
            result.append(candidate)
            candidate = candidate.addingTimeInterval(cooldown)
        }
        return result
    }
}
