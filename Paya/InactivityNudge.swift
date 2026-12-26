import Foundation
import HealthKit
import UserNotifications

// MARK: - Inactivity nudge
// A gentle "stand up and move for 2 minutes" notification when HealthKit step
// data shows no movement for a while, inside the user's active hours and
// outside quiet hours, never more often than every 2 hours. OFF by default.
//
// How it works (and what iOS allows):
//  - iOS gives apps no timer that runs while suspended, and a local
//    notification cannot be made conditional on "has the user moved".
//  - So we PLAN the next few nudges from the latest step data and schedule them
//    as local notifications. Every time the app sees fresh data we cancel the
//    old plan and schedule a new one. Fresh data arrives (a) every time the app
//    comes to the foreground and (b) via an HKObserverQuery that iOS wakes us
//    for in the background when new steps are written (Apple Watch syncs
//    count). Background delivery for stepCount is already enabled by
//    StepMilestoneObserver (same entitlement), so this adds no new capability.
//  - The plan only looks a few hours ahead, so a missed wake-up can cause at
//    most a couple of late nudges, never a flood.
// The pure maths lives in InactivityNudgePlanner.swift.

@MainActor
enum InactivityNudge {

    // MARK: Settings (UserDefaults, off by default)

    private static let enabledKey = "paya_inactivity_nudge_enabled"
    private static let idleKey = "paya_inactivity_nudge_idle_min"
    private static let startKey = "paya_inactivity_nudge_start_min"
    private static let endKey = "paya_inactivity_nudge_end_min"
    private static let lastFireKey = "paya_inactivity_nudge_last_fire"
    private static let plannedKey = "paya_inactivity_nudge_planned"
    static let idPrefix = "inactivity_nudge_"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var config: InactivityNudgeConfig {
        get {
            var c = InactivityNudgeConfig()
            let d = UserDefaults.standard
            if d.object(forKey: idleKey) != nil { c.idleMinutes = d.integer(forKey: idleKey) }
            if d.object(forKey: startKey) != nil { c.activeStartMinute = d.integer(forKey: startKey) }
            if d.object(forKey: endKey) != nil { c.activeEndMinute = d.integer(forKey: endKey) }
            return c
        }
        set {
            let d = UserDefaults.standard
            d.set(newValue.idleMinutes, forKey: idleKey)
            d.set(newValue.activeStartMinute, forKey: startKey)
            d.set(newValue.activeEndMinute, forKey: endKey)
        }
    }

    // MARK: Public API

    /// Re-plans the pending nudges from current step data. Safe to call often
    /// (foreground, settings change, background wake-up).
    static func refresh(profile: UserProfile? = nil) async {
        let center = UNUserNotificationCenter.current()
        guard isEnabled else { await cancelAll(); return }
        guard HKHealthStore.isHealthDataAvailable() else { return }

        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        // Never nudge in the middle of a workout.
        if UserDefaults.standard.bool(forKey: "paya_session_active") {
            await cancelAll()
            return
        }

        let now = Date()
        let samples = await recentStepSamples(since: now.addingTimeInterval(-24 * 3600))
        // No recent step data at all (no permission, phone not carried): stay silent
        // rather than nagging on a guess.
        guard !samples.isEmpty else { await cancelAll(); return }

        // A "movement" is a step burst of at least 20 steps.
        var lastMovement = samples.first(where: { $0.steps >= 20 })?.end ?? now.addingTimeInterval(-24 * 3600)

        // Backlog NC 1 A (Emin, Dec 26): "Qalx və gəz" came while he was walking. Watch and Fitbit steps
        // reach the phone late, so the phone's own motion chip (live) and the Watch's stand hour count too.
        let s = await NotifyFacts.refresh(force: true)
        if s.walking || s.running || s.inWorkout || s.driving || s.asleep {
            await cancelAll()
            return
        }
        if let active = s.lastActiveEnd, active > lastMovement { lastMovement = active }
        if s.stoodThisHour == true, let hourStart = Calendar.current.dateInterval(of: .hour, for: now)?.start,
           hourStart > lastMovement { lastMovement = hourStart }

        // Moved in the last 10 minutes: clear any nudge still sitting on the lock screen.
        if now.timeIntervalSince(lastMovement) < 10 * 60 {
            let delivered = await center.deliveredNotifications()
            let ids = delivered.map { $0.request.identifier }.filter { $0.hasPrefix(idPrefix) }
            if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
        }

        // Previously planned nudges whose time has passed count as "sent".
        let defaults = UserDefaults.standard
        var lastFire = defaults.double(forKey: lastFireKey)
        let previous = defaults.array(forKey: plannedKey) as? [Double] ?? []
        for t in previous where t < now.timeIntervalSince1970 && t > lastFire { lastFire = t }
        defaults.set(lastFire, forKey: lastFireKey)
        let lastNudge: Date? = lastFire > 0 ? Date(timeIntervalSince1970: lastFire) : nil

        let resolvedProfile = profile ?? loadProfile()
        let fireDates = InactivityNudgePlanner.plan(
            now: now,
            lastMovement: lastMovement,
            lastNudge: lastNudge,
            config: config,
            isQuiet: { date in
                guard let p = resolvedProfile else { return false }
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                return NotificationManager.shared.isQuietHours(hour: c.hour ?? 0, minute: c.minute ?? 0, profile: p)
            },
            // 1 A: only 15 minutes ahead, one nudge. Planning hours ahead is what made it fire on old data;
            // if Paya doesn't wake again in time to check, it stays quiet.
            horizonMinutes: 15,
            maxCount: 1
        )

        await removePending()
        for (index, fire) in fireDates.enumerated() {
            guard await NotifyFacts.refresh().blocks(.move) == false else { break }
            let content = UNMutableNotificationContent()
            content.title = NCopy.t("Move for 2 minutes", "2 dəqiqə hərəkət")
            content.body = NCopy.t("Stand up and walk a little", "Qalx və bir az gəz")
            content.categoryIdentifier = NCopy.doneCategory
            content.sound = .default
            content.threadIdentifier = "inactivity"
            content.userInfo = ["destination": NotificationDestination.home.rawValue]
            let seconds = max(60, fire.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            await NotifyGate.schedule(UNNotificationRequest(identifier: "\(idPrefix)\(index)", content: content, trigger: trigger), kind: .move)
        }
        defaults.set(fireDates.map { $0.timeIntervalSince1970 }, forKey: plannedKey)
    }

    /// Cancels every pending nudge (used when the user turns the feature off).
    static func cancelAll() async {
        await removePending()
        UserDefaults.standard.removeObject(forKey: plannedKey)
    }

    // MARK: Background wake-ups

    private static let healthStore = HKHealthStore()
    private static var hasStarted = false

    /// Call once at launch. New step samples (for example from the Apple Watch)
    /// wake the app and re-plan the nudges. Background delivery itself is
    /// enabled by StepMilestoneObserver for the same data type.
    static func startObserving() {
        guard !hasStarted,
              HKHealthStore.isHealthDataAvailable(),
              let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        hasStarted = true
        let observer = HKObserverQuery(sampleType: stepsType, predicate: nil) { _, completionHandler, _ in
            Task { @MainActor in
                if isEnabled { await refresh() }
                await NotificationEvents.refresh(.background)   // Backlog NC: new steps = a chance to re-check
                completionHandler()
            }
        }
        healthStore.execute(observer)
    }

    // MARK: Helpers

    private static func removePending() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map { $0.identifier }.filter { $0.hasPrefix(idPrefix) }
        if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
    }

    /// Newest first. Reads the same stepCount type the rest of the app already has permission for.
    private static func recentStepSamples(since start: Date) async -> [(end: Date, steps: Double)] {
        guard SourcePrefs.appleHealthOn else { return [] }
        guard let type = HKObjectType.quantityType(forIdentifier: .stepCount) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 500, sortDescriptors: [sort]) { _, results, _ in
                let quantities = (results as? [HKQuantitySample]) ?? []
                let mapped = quantities.map { (end: $0.endDate, steps: $0.quantity.doubleValue(for: HKUnit.count())) }
                continuation.resume(returning: mapped)
            }
            healthStore.execute(query)
        }
    }

    private static func loadProfile() -> UserProfile? {
        guard let data = UserDefaults.standard.data(forKey: "userProfile") else { return nil }
        return try? JSONDecoder().decode(UserProfile.self, from: data)
    }
}
