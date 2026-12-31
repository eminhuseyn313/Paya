import Foundation
import HealthKit
import UserNotifications
import SwiftData

// MARK: - Backlog NC (Emin, Dec 26): the moments notifications wait for
//
// Paya wakes on: opening the app, new sleep / workouts / steps in Apple Health, the hourly background
// refresh. Each wake runs `refresh`, which:
//   - reads what you are doing (NotifyFacts) and lets one held notification through when you are free (X2 A)
//   - moves planned ones due in the next 15 min while you sleep, train or drive (X1 A)
//   - notices you woke up → the morning notifications (picks 11, 12, 14, 18, 20)
//   - notices a workout or a long walk ended → water (16), supplements (15)
//   - drops the alarm's last ring if you are already up (27), eye breaks while moving (19)
//   - takes back today's training reminder once you trained (5) and food nudges once you ate (6, 9)

@MainActor
enum NotificationEvents {

    enum Reason { case foreground, background, launch }

    private static let healthStore = HKHealthStore()
    private static var observing = false
    private static var running = false

    // MARK: Observers (registered at launch so a background wake has them)

    static func startObserving() {
        guard !observing, HKHealthStore.isHealthDataAvailable() else { return }
        observing = true
        var types: [HKSampleType] = [HKObjectType.workoutType()]
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.append(t) }
        for t in types {
            healthStore.enableBackgroundDelivery(for: t, frequency: .immediate) { _, _ in }
            healthStore.execute(makeObserver(type: t))
        }
    }

    nonisolated private static func makeObserver(type: HKSampleType) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            nonisolated(unsafe) let done = completion
            Task { @MainActor in
                await NotificationEvents.refresh(.background)
                done()
            }
        }
    }

    // MARK: The check

    private static var lastRun = Date.distantPast

    static func refresh(_ reason: Reason) async {
        guard !running else { return }
        // Background wakes can come in bursts (steps every few minutes): at most one check per 5 minutes.
        if reason == .background, Date().timeIntervalSince(lastRun) < 5 * 60 { return }
        lastRun = Date()
        running = true
        defer { running = false }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        // QA Dec 31: dose reminders are re-planned on EVERY run (background wakes too), not only when the
        // wake/bed anchors moved. Each plan covers at most 28 requests (up to 7 days), so without this the
        // reminders ran out a few days after the app was last opened. iOS keeps 64 pending in all.
        _ = await DoseAnchors.refresh()
        await DoseReminders.syncAllAndWait(context: SharedModelContainer.shared.mainContext)
        let s = await NotifyFacts.refresh(force: true)
        let context = SharedModelContainer.shared.mainContext
        let d = UserDefaults.standard
        let today = NotifyGate.stamp(.now)

        // Woke up today (Apple Health sleep ended) → morning notifications once.
        if let woke = DoseAnchors.wokeToday, d.string(forKey: wakeHandledKey) != today, !s.asleep {
            d.set(today, forKey: wakeHandledKey)
            await didWake(at: woke, context: context)
        }

        // A workout in another app (Apple Watch Workout, Strava…) ended since last time.
        if let end = NotifyFacts.otherAppWorkoutEnds.max(), end.timeIntervalSince1970 > d.double(forKey: otherWorkoutKey) {
            d.set(end.timeIntervalSince1970, forKey: otherWorkoutKey)
            await workoutEnded(at: end, context: context)
        }

        // A walk of 10+ minutes ended → water check (16 A).
        if let walk = s.lastLongWalkEnd, !s.walking, walk.timeIntervalSince1970 > d.double(forKey: walkHandledKey),
           Date().timeIntervalSince(walk) < 45 * 60 {
            d.set(walk.timeIntervalSince1970, forKey: walkHandledKey)
            await waterCheckAfterActivity(context: context)
        }

        cleanUpOldRepeating()
        await NotifyGate.flushHeld(s)
        await NotifyGate.deferPendingIfBlocked(s)
        await SmartAlarmScheduler.replan()
        await alarmCheck(s)
        await MorningBundle.schedule(at: nil)
        eyeBreakCheck(s)
        foodChecks(context: context)
        if let profile = storedProfile(), profile.reminderEnabled {
            // Planned day by day now (5 A), so keep a week ahead; today is skipped once you trained.
            await NotificationManager.shared.scheduleTrainingReminders(at: profile.reminderTime, profile: profile, context: context)
        }
        if NotifyFacts.trainedToday(context: context) { cancelTodaysTrainingReminder() }
        // The week notice is planned one Sunday at a time so it can be moved like the others (13 A).
        if let profile = storedProfile() { await NotificationManager.shared.scheduleWeeklyReview(profile: profile) }
    }

    private static let wakeHandledKey = "nc_wake_handled_day"
    private static let otherWorkoutKey = "nc_other_workout_end"
    private static let walkHandledKey = "nc_walk_handled_end"
    private static let lastWorkoutEndKey = "nc_last_workout_end"

    // MARK: Woke up (11, 12, 14, 18, 20)

    static func didWake(at woke: Date, context: ModelContext) async {
        let start = max(woke, Date())
        await MorningBundle.schedule(at: start.addingTimeInterval(10 * 60))
        if let profile = storedProfile() {
            LifestyleReminderScheduler.evaluate(profile: profile, context: context)   // weigh-in +15, light +30
            await NotificationManager.shared.scheduleMonthlyRecap(profile: profile, context: context)
        }
    }

    // MARK: Workouts

    /// Paya workout started: today's training reminder is no longer needed (5 A), and what is due in the
    /// next 2 hours waits until the workout ends (X1 A + X2 A).
    static func workoutStarted() {
        cancelTodaysTrainingReminder()
        Task {
            let center = UNUserNotificationCenter.current()
            let soon = Date().addingTimeInterval(2 * 3600)
            for r in await center.pendingNotificationRequests() {
                let k = NotifyKind.of(id: r.identifier, userInfo: r.content.userInfo)
                guard !k.isMedicine, !k.isExempt else { continue }
                let next = (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                    ?? (r.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
                guard let next, next <= soon, !(r.trigger?.repeats ?? false) else { continue }
                center.removePendingNotificationRequests(withIdentifiers: [r.identifier])
                NotifyGate.hold(r.content, id: r.identifier, kind: k)
            }
        }
    }

    /// Any workout ended (Paya calls this directly; other apps through Apple Health).
    static func workoutEnded(at end: Date = .now, context: ModelContext) async {
        UserDefaults.standard.set(end.timeIntervalSince1970, forKey: lastWorkoutEndKey)
        cancelTodaysTrainingReminder()
        let s = await NotifyFacts.refresh(force: true)
        await NotifyGate.flushHeld(s)
        if let profile = storedProfile() {
            LifestyleReminderScheduler.evaluate(profile: profile, context: context)   // supplements 30 min after (15 A)
        }
        await waterCheckAfterActivity(context: context)
    }

    static var lastWorkoutEnd: Date? {
        let t = UserDefaults.standard.double(forKey: lastWorkoutEndKey)
        guard t > 0 else { return nil }
        let d = Date(timeIntervalSince1970: t)
        return Calendar.current.isDateInToday(d) ? d : nil
    }

    // MARK: 16 A: water after a workout or a walk, if under 40 %

    private static let waterSentKey = "nc_water_sent_day"

    static func waterCheckAfterActivity(context: ModelContext) async {
        guard let profile = storedProfile(), profile.notificationCategoryEnabled[NotificationCategory.hydration.rawValue] ?? false else { return }
        let d = UserDefaults.standard
        let today = NotifyGate.stamp(.now)
        guard d.string(forKey: waterSentKey) != today else { return }
        let h = Calendar.current.component(.hour, from: .now)
        guard (8...21).contains(h) else { return }
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: .now)
        let desc = FetchDescriptor<HealthLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= start })
        let ml = ((try? context.fetch(desc)) ?? []).first?.waterMl ?? 0
        guard Double(ml) < Double(WaterStore.dailyTargetMl) * 0.4 else { return }
        d.set(today, forKey: waterSentKey)
        // The fixed-time water check is no longer needed today.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["lifestyle_water_\(today)"])
        let c = UNMutableNotificationContent()
        c.title = NCopy.t("Water 💧", "Su 💧")
        c.body = NCopy.t("Under 40% of your target. Drink a glass", "Hədəfin 40%-dən azdır. Bir stəkan iç")
        c.sound = .default
        c.threadIdentifier = "lifestyle"
        c.categoryIdentifier = PayaNotificationDelegate.hydrationCategoryId
        c.userInfo = ["destination": NotificationDestination.health.rawValue]
        await NotifyGate.deliver(c, id: "lifestyle_water_after_\(today)", kind: .water, after: 5 * 60)
    }

    static var waterSentToday: Bool { UserDefaults.standard.string(forKey: waterSentKey) == NotifyGate.stamp(.now) }

    // MARK: 5 A: no training reminder once you trained or reached the gym

    static func cancelTodaysTrainingReminder() {
        let today = NotifyGate.stamp(.now)
        Task {
            let center = UNUserNotificationCenter.current()
            let ids = await center.pendingNotificationRequests().map(\.identifier)
                .filter { $0.hasPrefix("training_reminder_") && $0.hasSuffix("_\(today)") }
            if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
        }
    }

    // MARK: 6 A / 9 A: food nudges taken back once you ate

    /// Runs on every wake and when Paya goes to the background (that is right after you log food).
    static func foodChecks(context: ModelContext) {
        let today = NotifyGate.stamp(.now)
        let lastMeal = NotifyFacts.lastMealLogged(context: context)
        let workoutEnd = NotifyFacts.lastWorkoutEnd(context: context)
        Task {
            let center = UNUserNotificationCenter.current()
            var drop: [String] = []
            for r in await center.pendingNotificationRequests() {
                let id = r.identifier
                let next = (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                    ?? (r.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
                // 6 A: pre-workout food nudge not needed if you ate in the 2 hours before it.
                if id.hasPrefix("training_reminder_fuel_"), id.hasSuffix("_\(today)"), let next, let meal = lastMeal,
                   meal >= next.addingTimeInterval(-2 * 3600) { drop.append(id) }
                // 9 A: refuel reminder not needed once protein is logged after the workout.
                if id.hasPrefix("postworkout_nutrition_"), let end = workoutEnd,
                   NotifyFacts.proteinLogged(since: end, context: context) { drop.append(id) }
            }
            if !drop.isEmpty { center.removePendingNotificationRequests(withIdentifiers: drop) }
        }
    }

    // MARK: 19 A: eye breaks only while sitting (eye-drop times stay)

    static func eyeBreakCheck(_ s: NotifyNow) {
        guard s.walking || s.running || s.driving || s.inWorkout else { return }
        let soon = Date().addingTimeInterval(30 * 60)
        Task {
            let center = UNUserNotificationCenter.current()
            var drop: [String] = []
            for r in await center.pendingNotificationRequests() where r.identifier.hasPrefix("lifestyle_eyecare_") {
                guard (r.content.userInfo["nc_drops"] as? String) != "1",
                      let next = (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(), next <= soon else { continue }
                drop.append(r.identifier)
            }
            if !drop.isEmpty { center.removePendingNotificationRequests(withIdentifiers: drop) }
        }
    }

    // MARK: 27 A: the alarm's last ring is dropped if you are already up

    static func alarmCheck(_ s: NotifyNow) async {
        let settings = SmartAlarmSettings.shared
        guard settings.isOn else { return }
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: .now)
        let windowStart = dayStart.addingTimeInterval(Double(settings.windowStartMinutes) * 60)
        let latest = dayStart.addingTimeInterval(Double(settings.wakeMinutes) * 60)
        guard Date() >= windowStart, Date() < latest else { return }
        let woke = DoseAnchors.wokeToday.map { $0 >= windowStart.addingTimeInterval(-30 * 60) } ?? false
        let moving = (s.lastActiveEnd.map { $0 >= windowStart } ?? false) && !s.asleep
        guard woke || moving else { return }
        SmartAlarmScheduler.skipToday()
    }

    // MARK: Old repeating notifications (before Backlog NC) that can't be checked

    private static let cleanedKey = "nc_cleaned_v1"

    /// Removes, once, the repeating notifications that the picks replaced: the consultant's morning one
    /// (now inside "Sabahın xeyir"), a separate daily briefing already planned, and the consultant's
    /// week one when "Weekly review" carries the week.
    static func cleanUpOldRepeating() {
        guard !UserDefaults.standard.bool(forKey: cleanedKey) else { return }
        UserDefaults.standard.set(true, forKey: cleanedKey)
        Task {
            let center = UNUserNotificationCenter.current()
            var ids = [DailyConsultant.morningID]
            if let p = storedProfile(), NotificationManager.shared.isCategoryEnabled(.weeklyDigest, profile: p) {
                ids.append(DailyConsultant.weeklyID)
            }
            ids += await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("daily_briefing_") }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    // MARK: Helpers

    static func storedProfile() -> UserProfile? {
        guard let data = UserDefaults.standard.data(forKey: "userProfile") else { return nil }
        return try? JSONDecoder().decode(UserProfile.self, from: data)
    }
}

// MARK: - 12 A: one morning notification (all three inside), 11 A: recovery line in it

@MainActor
enum MorningBundle {
    static let prefix = "morning_bundle_"
    private static let briefingKey = "nc_morning_briefing"   // "yyyyMMdd|headline"

    /// The daily briefing's headline for today (written by NotificationManager.scheduleDailyBriefing).
    static func setBriefing(_ headline: String) {
        UserDefaults.standard.set("\(NotifyGate.stamp(.now))|\(headline)", forKey: briefingKey)
        Task { await schedule(at: nil) }
    }

    private static var todaysBriefing: String? {
        guard let s = UserDefaults.standard.string(forKey: briefingKey) else { return nil }
        let p = s.split(separator: "|", maxSplits: 1)
        guard p.count == 2, String(p[0]) == NotifyGate.stamp(.now) else { return nil }
        return String(p[1])
    }

    /// Plans the morning notification. `at` = you woke (+10 min); nil = keep the time already planned, or
    /// your usual wake + 60 min (no sleep data: the consultant's time, else 08:00).
    static func schedule(at: Date?) async {
        let profile = NotificationEvents.storedProfile()
        let briefingOn = profile.map { NotificationManager.shared.isCategoryEnabled(.dailyBriefing, profile: $0) } ?? false
        let briefOn = MorningBriefPrefs.shared.snapshot.enabled
        let consultant = DailyConsultant.shared
        let consultantOn = consultant.isOn && consultant.reminderOn
        let recoveryOn = profile.map { NotificationManager.shared.isCategoryEnabled(.recovery, profile: $0) } ?? false

        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard briefingOn || briefOn || consultantOn || recoveryOn else {
            let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
            return
        }

        // Body: the briefing headline if there is one, else what is waiting inside.
        var parts: [String] = []
        if briefOn { parts.append(NCopy.t("morning brief", "səhər icmalı")) }
        if consultantOn { parts.append(NCopy.t("daily feedback", "gündəlik rəy")) }
        if recoveryOn { parts.append(NCopy.t("recovery score", "bərpa xalı")) }
        if briefingOn { parts.append(NCopy.t("today's plan", "bugünkü plan")) }
        let list = parts.joined(separator: ", ")
        let body = todaysBriefing.map { NCopy.oneLine($0) } ?? NCopy.f("Ready: %@", "Hazırdır: %@", list)

        func fallback(for day: Date) -> Date {
            if let w = DoseAnchors.usualSleepWindow { return day.addingTimeInterval(Double((w.wake % 1440) + 60) * 60) }
            if consultantOn { return day.addingTimeInterval(Double(consultant.reminderMinutes) * 60) }
            return day.addingTimeInterval(8 * 3600)
        }

        let pending = await center.pendingNotificationRequests()
        for offset in 0...1 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let id = prefix + NotifyGate.stamp(day)
            var when: Date
            if offset == 0, let at {
                when = at
            } else if let planned = pending.first(where: { $0.identifier == id }),
                      let t = (planned.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() {
                when = t
            } else {
                when = fallback(for: day)
            }
            // Already came today (its planned time has passed): never twice.
            if offset == 0, let fired = firedTime(day), fired <= Date() { continue }
            guard when > Date() else { continue }
            let c = UNMutableNotificationContent()
            c.title = NCopy.t("Good morning", "Sabahın xeyir")
            c.body = offset == 0 ? body : NCopy.f("Ready: %@", "Hazırdır: %@", list)
            c.categoryIdentifier = NCopy.viewCategory
            c.threadIdentifier = "morning_bundle"
            c.interruptionLevel = .active
            c.userInfo = ["destination": NotificationDestination.home.rawValue, "nc_morning": NotifyGate.stamp(day)]
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: when)
            center.removePendingNotificationRequests(withIdentifiers: [id])
            await NotifyGate.schedule(UNNotificationRequest(identifier: id, content: c,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)),
                                      kind: .morning)
            UserDefaults.standard.set("\(NotifyGate.stamp(day))|\(when.timeIntervalSince1970)", forKey: plannedKey + "\(offset)")
        }
    }

    private static let plannedKey = "nc_morning_planned_"

    /// When today's morning notification was planned for (it has come once that time has passed).
    private static func firedTime(_ day: Date) -> Date? {
        let stamp = NotifyGate.stamp(day)
        for k in [plannedKey + "0", plannedKey + "1"] {
            guard let s = UserDefaults.standard.string(forKey: k) else { continue }
            let p = s.split(separator: "|")
            if p.count == 2, String(p[0]) == stamp, let t = Double(p[1]) { return Date(timeIntervalSince1970: t) }
        }
        return nil
    }
}
