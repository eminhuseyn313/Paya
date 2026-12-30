import Foundation
import SwiftData

// MARK: - Deload Engine
// Suggests a deload week after sustained training blocks; tracks the active
// deload window per profile.
//
// The 5-week trigger and ~35%-lighter reduction follow the same RP/Israetel
// deload guidance already cited in PeriodizationEngine.swift (deload every
// ~4-6 weeks of accumulation, cutting volume/intensity by roughly a third
// to a half) — Israetel M, Hoffmann J, Smith CW. "Scientific Principles of
// Strength Training." The 7-day window length is this app's own choice
// (RP guidance itself doesn't mandate a fixed week count), not a cited
// figure.

enum DeloadEngine {

    private static func lastDeloadKey(_ pid: UUID?) -> String {
        "deload_start_\(pid?.uuidString ?? "none")"
    }

    // MARK: - Active deload window

    static var activeDeloadStart: Date? {
        get {
            let key = lastDeloadKey(ActiveProfile.id)
            guard let t = UserDefaults.standard.object(forKey: key) as? Date else { return nil }
            // Active only within 7 days of start
            return Date().timeIntervalSince(t) <= 7 * 86400 ? t : nil
        }
    }

    static var isDeloadActive: Bool {
        activeDeloadStart != nil
    }

    static var deloadDaysRemaining: Int {
        guard let start = activeDeloadStart else { return 0 }
        let elapsed = Date().timeIntervalSince(start)
        return max(0, 7 - Int(elapsed / 86400))
    }

    static func startDeload() {
        UserDefaults.standard.set(Date(), forKey: lastDeloadKey(ActiveProfile.id))
    }

    static func endDeloadEarly() {
        // Backdate 8 days so the window is expired but the "last deload"
        // reference point for week counting is preserved.
        let past = Calendar.current.date(byAdding: .day, value: -8, to: Date()) ?? Date()
        UserDefaults.standard.set(past, forKey: lastDeloadKey(ActiveProfile.id))
    }

    // MARK: - Suggestion logic

    struct Suggestion {
        let weeksTrained: Int
        let isDue: Bool
        let reason: String
    }

    @MainActor
    static func evaluate(context: ModelContext) -> Suggestion {
        let pid = ActiveProfile.id
        _ = Calendar.current

        // Reference point: last deload start, or earliest session
        let key = lastDeloadKey(pid)
        let lastDeload = UserDefaults.standard.object(forKey: key) as? Date

        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)]
        )
        let sessions = (try? context.fetch(descriptor)) ?? []

        let windowStart = lastDeload
            ?? sessions.first?.date
            ?? Date()

        // Count distinct calendar weeks with at least one session since windowStart
        // Dec 27: "yyyy-ww" used the calendar year with the week number, so the last days of December
        // landed in week 1 of the old year. Week starts (same calendar as the rest of the app) are safe.
        var weeks: Set<Date> = []
        for session in sessions where session.date > windowStart {
            weeks.insert(GymWeek.start(of: session.date))
        }
        // Dec 30 (Emin: "Ardıcıl 23 həftə" next to "Məşq bloku Həftə 2"): it counted every week with a
        // workout since the very first one, gaps included. Now it counts weeks IN A ROW, back from this week
        // (this week may still be open). A week with no training already acted as a rest week.
        let cal = GymWeek.calendar
        var cursor = GymWeek.start(of: .now)
        if !weeks.contains(cursor), let prev = cal.date(byAdding: .day, value: -7, to: cursor) { cursor = prev }
        var weeksTrained = 0
        while weeks.contains(cursor) {
            weeksTrained += 1
            guard let prev = cal.date(byAdding: .day, value: -7, to: cursor) else { break }
            cursor = prev
        }

        let due = weeksTrained >= 5
        let reason: String
        if due {
            reason = Tr.f("You've trained %lld consecutive weeks. A deload week (~35%% lighter) dissipates fatigue so progression can resume — and protects your joints.", weeksTrained)
        } else {
            reason = Tr.f("%lld/5 weeks into this training block.", weeksTrained)
        }

        return Suggestion(
            weeksTrained: weeksTrained,
            isDue: due && !isDeloadActive,
            reason: reason
        )
    }
}//
//  DeloadEngine.swift
//  Paya
//
//  Created by Emin Huseynzade on 14.07.26.
//

