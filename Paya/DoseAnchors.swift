import Foundation
import SwiftData
import UserNotifications

// MARK: - Backlog T5 A (Emin, Dec 24): dose reminders tied to what happens in the day
// - Morning doses: 15 min after you wake (today's wake from Health, else your usual one).
// - Evening doses: 30 min before your usual bedtime.
// - After-workout doses: a reminder 5 min after you finish a workout.
// - Before-workout doses: a reminder when you start a workout, if not taken yet.
// - Missed: one more reminder 1 hour later, then quiet.
// Without Health sleep data or a workout, the old fixed times keep working.

@MainActor
enum DoseAnchors {
    private static let wakeTodayKey = "dose_anchor_wake_today"   // "yyyy-MM-dd|HH:mm"
    private static let wakeUsualKey = "dose_anchor_wake_usual"   // "HH:mm"
    private static let bedUsualKey = "dose_anchor_bed_usual"     // "HH:mm"

    private static func hm(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
    private static func minutes(_ t: String) -> Int? {
        let p = t.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : nil
    }
    private static func text(_ m: Int) -> String {
        let v = ((m % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", v / 60, v % 60)
    }

    /// The time a dose is really reminded at today (or on `day`). Custom times stay as set.
    static func effective(_ when: DoseWhen, _ fixed: String, on day: Date = .now) -> String {
        let d = UserDefaults.standard
        switch when {
        case .morning:
            var wake: String? = nil
            if Calendar.current.isDateInToday(day), let s = d.string(forKey: wakeTodayKey) {
                let parts = s.split(separator: "|")
                if parts.count == 2, parts[0] == Substring(DoseStore.dayKey) { wake = String(parts[1]) }
            }
            guard let w = wake ?? d.string(forKey: wakeUsualKey), let m = minutes(w) else { return fixed }
            return text(min(max(m + 15, 5 * 60), 11 * 60))          // 05:00 … 11:00
        case .evening:
            guard let b = d.string(forKey: bedUsualKey), let m = minutes(b) else { return fixed }
            // Before midnight only, so the reminder stays on the same day: 19:00 … 23:30.
            let bed = m < 12 * 60 ? m + 24 * 60 : m
            return text(min(max(bed - 30, 19 * 60), 23 * 60 + 30))
        default:
            return fixed
        }
    }

    // MARK: Backlog NC: the learned sleep window, shared with the notification check

    /// Usual bedtime and wake time (minutes after midnight; bed may be past 24:00), nil until 3 nights are known.
    static var usualSleepWindow: (bed: Int, wake: Int)? {
        let d = UserDefaults.standard
        guard let b = d.string(forKey: bedUsualKey).flatMap({ minutes($0) }), let w = d.string(forKey: wakeUsualKey).flatMap({ minutes($0) }) else { return nil }
        return (b, w)
    }

    /// Today's wake time from Apple Health, nil until today's sleep has arrived.
    static var wokeToday: Date? {
        guard let s = UserDefaults.standard.string(forKey: wakeTodayKey) else { return nil }
        let parts = s.split(separator: "|")
        guard parts.count == 2, parts[0] == Substring(DoseStore.dayKey), let m = minutes(String(parts[1])) else { return nil }
        return Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(m) * 60)
    }

    /// Learns today's wake time and the usual wake and bed times from the last 14 nights.
    /// Returns true when a learned time changed, so reminders can be rebuilt.
    @discardableResult
    static func refresh() async -> Bool {
        let cal = Calendar.current
        guard let since = cal.date(byAdding: .day, value: -14, to: cal.startOfDay(for: .now)) else { return false }
        let nights = await LifestyleDataGatherer.fetchSleepTiming(since: since)
        guard !nights.isEmpty else { return false }
        let d = UserDefaults.standard
        let before = [wakeTodayKey, wakeUsualKey, bedUsualKey].map { d.string(forKey: $0) ?? "" }
        if let t = nights[cal.startOfDay(for: .now)]?.wake {
            d.set("\(DoseStore.dayKey)|\(hm(t))", forKey: wakeTodayKey)
        }
        func median(_ xs: [Int]) -> Int? { xs.isEmpty ? nil : xs.sorted()[xs.count / 2] }
        let wakes = nights.values.compactMap { $0.wake }.compactMap { minutes(hm($0)) }
        // Bedtimes after midnight count as late evening (00:30 → 24:30) so the median is right.
        let beds = nights.values.compactMap { $0.onset }.compactMap { minutes(hm($0)) }.map { $0 < 12 * 60 ? $0 + 1440 : $0 }
        if wakes.count >= 3, let w = median(wakes) { d.set(text(w), forKey: wakeUsualKey) }
        if beds.count >= 3, let b = median(beds) { d.set(text(b), forKey: bedUsualKey) }
        return [wakeTodayKey, wakeUsualKey, bedUsualKey].map { d.string(forKey: $0) ?? "" } != before
    }

    // MARK: Workout events

    /// Called when a workout starts: before-workout doses that are still open get a reminder now.
    static func workoutStarted(context: ModelContext) {
        remindNow(DoseStore.slots(context: context).filter { $0.when == .beforeWorkout && $0.state == .due && !$0.restDay },
                  after: 5, body: NCopy.t("Before your workout", "Məşqdən əvvəl"))
    }

    /// Called when a workout is finished: after-workout doses get a reminder in 5 minutes.
    static func workoutFinished(context: ModelContext) {
        remindNow(DoseStore.slots(context: context).filter { $0.when == .afterWorkout && $0.state != .taken && $0.state != .skipped },
                  after: 5 * 60, body: NCopy.t("After your workout", "Məşqdən sonra"))
    }

    /// Called when a meal is logged: midday doses still open get a reminder in 2 minutes.
    static func mealLogged(context: ModelContext) {
        let h = Calendar.current.component(.hour, from: .now)
        guard (10...16).contains(h) else { return }
        remindNow(DoseStore.slots(context: context).filter { $0.when == .noon && $0.state != .taken && $0.state != .skipped },
                  after: 2 * 60, body: NCopy.t("With your meal", "Yeməklə birlikdə"))
    }

    /// The short reason shown on the Home card and in reminders.
    static func reason(_ s: DoseSlot) -> String {
        switch s.when {
        case .morning: return NCopy.t("you're up", "oyananda")
        case .noon: return NCopy.t("with a meal", "yeməklə")
        case .evening: return NCopy.t("before bed", "yatmazdan əvvəl")
        case .beforeWorkout: return NCopy.t("before workout", "məşqdən əvvəl")
        case .afterWorkout: return NCopy.t("after workout", "məşqdən sonra")
        case .customTimes: return s.time
        }
    }

    // MARK: Snooze from the Home card (30 min)

    private static let snoozeKey = "dose_home_snooze"   // slotId -> until (seconds)
    static func snoozed(_ id: String) -> Bool {
        let m = UserDefaults.standard.dictionary(forKey: snoozeKey) as? [String: Double] ?? [:]
        return (m[id] ?? 0) > Date().timeIntervalSince1970
    }
    static func snooze(_ s: DoseSlot) {
        var m = UserDefaults.standard.dictionary(forKey: snoozeKey) as? [String: Double] ?? [:]
        let now = Date().timeIntervalSince1970
        m = m.filter { $0.value > now }
        m[s.id] = now + 30 * 60
        UserDefaults.standard.set(m, forKey: snoozeKey)
        let content = DoseReminders.reminderContent(name: s.name, dose: s.dose, slotId: s.id, body: reason(s))
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "dosesnooze_\(s.id)", content: content,
                                                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: 30 * 60, repeats: false)))
    }

    private static func remindNow(_ slots: [DoseSlot], after seconds: TimeInterval, body: String) {
        let c = UNUserNotificationCenter.current()
        for s in slots {
            let content = DoseReminders.reminderContent(name: s.name, dose: s.dose, slotId: s.id, body: body)
            c.add(UNNotificationRequest(identifier: "dose_\(s.id)_\(DoseStore.dayKey)_event", content: content,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(5, seconds), repeats: false)))
        }
    }
}
