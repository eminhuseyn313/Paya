import Foundation
import UserNotifications
import SwiftData

@MainActor
class NotificationManager {

    static let shared = NotificationManager()

    private nonisolated static let trainingReminderPrefix = "training_reminder_"
    private static let preFlareAlertPrefix = "preflare_alert_"

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    // MARK: - Preferences gating

    func isCategoryEnabled(_ category: NotificationCategory, profile: UserProfile) -> Bool {
        profile.notificationCategoryEnabled[category.rawValue] ?? false
    }

    /// Whether the given clock time falls inside the profile's quiet hours window (wraps past midnight).
    func isQuietHours(hour: Int, minute: Int, profile: UserProfile) -> Bool {
        guard profile.notificationsQuietHoursEnabled else { return false }
        let calendar = Calendar.current
        let startComps = calendar.dateComponents([.hour, .minute], from: profile.quietHoursStart)
        let endComps = calendar.dateComponents([.hour, .minute], from: profile.quietHoursEnd)
        guard let startHour = startComps.hour, let startMinute = startComps.minute,
              let endHour = endComps.hour, let endMinute = endComps.minute else { return false }

        let target = hour * 60 + minute
        let start = startHour * 60 + startMinute
        let end = endHour * 60 + endMinute
        guard start != end else { return false }

        if start < end {
            return target >= start && target < end
        } else {
            return target >= start || target < end
        }
    }

    func isQuietHoursNow(profile: UserProfile) -> Bool {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: .now)
        return isQuietHours(hour: comps.hour ?? 0, minute: comps.minute ?? 0, profile: profile)
    }

    // MARK: - In-app notification center

    func recordInInbox(
        category: NotificationCategory,
        title: String,
        body: String,
        destination: NotificationDestination?,
        deduplicationKey: String,
        context: ModelContext
    ) {
        guard let profileId = ActiveProfile.id else { return }
        let record = NotificationRecord(
            category: category,
            title: title,
            message: body,
            profileId: profileId,
            destination: destination,
            deduplicationKey: deduplicationKey
        )
        _ = try? NotificationCenterStore.createIfNeeded(record, context: context)
    }

    // MARK: - Training reminders

    /// Schedules one recurring reminder per day actually configured in the
    /// user's installed program (TrainingDayStore), on that day's real
    /// weekday, with that day's real name/focus — replacing a previous
    /// version that hardcoded "Tue/Thu/Sat, Push·Front Delt / Pull·Rear
    /// Delt / Volume·V-Taper" regardless of what program was installed, so
    /// anyone on a generated program (different day count, different split,
    /// different weekdays) got a notification describing someone else's
    /// training day.
    func scheduleTrainingReminders(at time: Date, profile: UserProfile, context: ModelContext) async {
        // Awaited removal — the old fire-and-forget cancel ran its
        // completion AFTER the adds below and deleted the freshly scheduled
        // requests (same identifiers), so reminders silently never existed.
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(Self.trainingReminderPrefix) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: stale)

        guard isCategoryEnabled(.training, profile: profile) else { return }

        let calendar = Calendar.current
        let comps = calendar.dateComponents([.hour, .minute], from: time)
        guard let pickedHour = comps.hour, let pickedMinute = comps.minute else { return }
        // Learned habit: when most workouts start after 19:00 the reminder moves there (undoable).
        let learnedLate = LearnedRules.isActive("lateWorkouts")
        let hour = learnedLate ? 19 : pickedHour
        let minute = learnedLate ? 0 : pickedMinute

        guard !isQuietHours(hour: hour, minute: minute, profile: profile) else { return }

        for day in TrainingDayStore.allSnapshots(context: context) where (1...7).contains(day.weekday) {
            let content = UNMutableNotificationContent()
            content.title = NCopy.f("Today: %@", "Bu gün: %@", day.focus)
            content.body = NCopy.t("Your plan is ready", "Planın hazırdır")
            content.categoryIdentifier = NCopy.startCategory
            content.sound = .default
            content.threadIdentifier = "training"
            content.userInfo = ["destination": NotificationDestination.train.rawValue]

            var trigger = DateComponents()
            trigger.weekday = day.weekday
            trigger.hour = hour
            trigger.minute = minute

            let request = UNNotificationRequest(
                identifier: "\(Self.trainingReminderPrefix)\(day.code)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: trigger, repeats: true)
            )
            try? await UNUserNotificationCenter.current().add(request)
        }
        await scheduleFuelNudges(context: context, profile: profile, fallbackHour: hour, fallbackMinute: minute)
    }

    // MARK: Backlog U7 A (Emin, Dec 24): one food nudge 90 min before the usual workout time

    nonisolated static let fuelEnabledKey = "fuel_nudge_enabled"
    static var fuelEnabled: Bool { UserDefaults.standard.object(forKey: fuelEnabledKey) as? Bool ?? true }

    /// The usual start time of the last 10 workouts (median), or the reminder time.
    private func usualWorkoutStart(context: ModelContext, fallbackHour: Int, fallbackMinute: Int) -> Int {
        let pid = ActiveProfile.id
        var d = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.profileId == pid && $0.isCompleted },
                                                 sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 10
        let cal = Calendar.current
        let mins = ((try? context.fetch(d)) ?? []).map { cal.component(.hour, from: $0.date) * 60 + cal.component(.minute, from: $0.date) }
        guard mins.count >= 3 else { return fallbackHour * 60 + fallbackMinute }
        return mins.sorted()[mins.count / 2]
    }

    private func scheduleFuelNudges(context: ModelContext, profile: UserProfile, fallbackHour: Int, fallbackMinute: Int) async {
        guard Self.fuelEnabled else { return }
        let start = usualWorkoutStart(context: context, fallbackHour: fallbackHour, fallbackMinute: fallbackMinute)
        let at = start - 90
        guard at >= 6 * 60 else { return }   // no food nudges before 06:00
        guard !isQuietHours(hour: at / 60, minute: at % 60, profile: profile) else { return }
        let startText = String(format: "%02d:%02d", start / 60, start % 60)
        for day in TrainingDayStore.allSnapshots(context: context) where (1...7).contains(day.weekday) {
            let content = UNMutableNotificationContent()
            content.title = NCopy.f("Workout at %@", "%@ məşq", startText)
            content.body = NCopy.t("Eat something light now: a banana or yoghurt", "İndi yüngül ye: banan və ya yoqurt")
            content.categoryIdentifier = NCopy.doneCategory
            content.sound = .default
            content.threadIdentifier = "training"
            content.userInfo = ["destination": NotificationDestination.nutrition.rawValue]
            var trigger = DateComponents()
            trigger.weekday = day.weekday
            trigger.hour = at / 60
            trigger.minute = at % 60
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "\(Self.trainingReminderPrefix)fuel_\(day.code)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: trigger, repeats: true)))
        }
    }

    func cancelAllTrainingReminders() {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let ids = requests
                .map { $0.identifier }
                .filter { $0.hasPrefix(Self.trainingReminderPrefix) }
            UNUserNotificationCenter.current().removePendingNotificationRequests(
                withIdentifiers: ids
            )
        }
    }

    // MARK: - Pre-flare alerts

    /// Schedules a same-day pre-flare notification if risk is elevated or high.
    /// De-duplicates by date so at most one alert fires per day.
    func schedulePreFlareAlert(
        riskLevel: FlareRiskLevel,
        recommendation: String,
        context: ModelContext,
        profile: UserProfile,
        atHour hour: Int = 9
    ) async {
        // One flare alert per day per severity. Previously every Home load
        // cancelled and re-added the same identifier, so once delivered it fired
        // again (60 s after each app open) — the "repeating flare risk" ping.
        let sentKey = "paya_preflare_sent"
        let tag = "\(Self.todayStamp())|\(riskLevel == .high ? "high" : "elevated")"
        if riskLevel == .elevated || riskLevel == .high {
            let prior = UserDefaults.standard.string(forKey: sentKey) ?? ""
            if prior == tag || (riskLevel == .elevated && prior == "\(Self.todayStamp())|high") { return }
        }

        cancelPreFlareAlertForToday()

        guard riskLevel == .elevated || riskLevel == .high else { return }
        // Never interrupt a workout in progress with a flare warning; it stays
        // visible in the Health tab.
        guard !UserDefaults.standard.bool(forKey: "paya_session_active") else { return }

        UserDefaults.standard.set(tag, forKey: sentKey)
        let id = "\(Self.preFlareAlertPrefix)\(Self.todayStamp())"

        let content = UNMutableNotificationContent()
        content.title = riskLevel == .high
            ? NCopy.t("Take it easy today", "Bu gün yüngül gün")
            : NCopy.t("Go a bit easier today", "Bu gün bir az yüngül")
        content.body = NCopy.oneLine(recommendation)
        content.categoryIdentifier = NCopy.viewCategory
        content.sound = .default
        content.threadIdentifier = "preflare"
        // A flare warning is the one alert worth breaking through Focus and
        // Notification Summary for (Apple HIG: Time Sensitive = act-now events).
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["destination": NotificationDestination.health.rawValue]

        recordInInbox(
            category: .flareRisk,
            title: content.title,
            body: recommendation,
            destination: .health,
            deduplicationKey: "preflare_\(Self.todayStamp())",
            context: context
        )

        guard isCategoryEnabled(.flareRisk, profile: profile) else { return }

        let calendar = Calendar.current
        var target = calendar.dateComponents([.year, .month, .day], from: Date())
        target.hour = hour
        target.minute = 0

        if let targetDate = calendar.date(from: target), targetDate > Date() {
            guard !isQuietHours(hour: hour, minute: 0, profile: profile) else { return }
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents(
                    [.year, .month, .day, .hour, .minute],
                    from: targetDate
                ),
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: id, content: content, trigger: trigger
            )
            try? await UNUserNotificationCenter.current().add(request)
        } else {
            guard !isQuietHoursNow(profile: profile) else { return }
            // Past 9 AM — deliver in 60 seconds
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: 60, repeats: false
            )
            let request = UNNotificationRequest(
                identifier: id, content: content, trigger: trigger
            )
            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    // MARK: - Daily briefing
    //
    // One synthesized morning notification instead of the scattered
    // training-day / recovery / flare-risk pings that already fire
    // separately — this is DailyNarrativeEngine's headline, delivered
    // proactively rather than only visible if the user happens to open the
    // Health tab. Scheduled ahead for a fixed morning hour, same pattern as
    // schedulePreFlareAlert, and deduplicated per day.
    private static let dailyBriefingPrefix = "daily_briefing_"

    func hasScheduledDailyBriefingToday() -> Bool {
        UserDefaults.standard.string(forKey: "last_daily_briefing_date") == Self.todayStamp()
    }

    /// Sunday 6:30 pm, repeating: "your week in review is ready".
    func scheduleWeeklyReview(profile: UserProfile) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["weekly_review"])
        guard isCategoryEnabled(.weeklyDigest, profile: profile) else { return }
        let content = UNMutableNotificationContent()
        content.title = NCopy.t("Your week is ready", "Həftən hazırdır")
        content.body = NCopy.t("Training, food and sleep vs last week", "Məşq, qida və yuxu: keçən həftə ilə")
        content.categoryIdentifier = NCopy.viewCategory
        content.sound = .default
        content.userInfo = ["destination": NotificationDestination.home.rawValue]
        var when = DateComponents()
        when.weekday = 1   // Sunday
        when.hour = 18
        when.minute = 30
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: "weekly_review", content: content, trigger: trigger))
    }

    /// 1st of the month, ~9:00: "Your <month> recap is ready". A repeating
    /// calendar trigger cannot know the workout count, so this schedules ONE
    /// non-repeating request for the next 1st and is refreshed on every launch
    /// and every time the app becomes active (count = completed sessions in
    /// the month that ends at that 1st). Uses the Milestones toggle (Progress group).
    func scheduleMonthlyRecap(profile: UserProfile, context: ModelContext) async {
        let id = "monthly_recap"
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard isCategoryEnabled(.milestone, profile: profile) else { return }
        guard !isQuietHours(hour: 9, minute: 0, profile: profile) else { return }

        let calendar = Calendar.current
        // Next "day 1, 09:00" strictly in the future.
        guard let fireDate = calendar.nextDate(
            after: Date(),
            matching: DateComponents(day: 1, hour: 9, minute: 0),
            matchingPolicy: .nextTime
        ) else { return }
        // The month being recapped is the one just before the fire date.
        guard let monthStart = calendar.date(byAdding: .month, value: -1, to: fireDate),
              let recapStart = calendar.dateInterval(of: .month, for: monthStart)?.start,
              let recapEnd = calendar.dateInterval(of: .month, for: monthStart)?.end else { return }

        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.isCompleted && $0.date >= recapStart && $0.date < recapEnd
            }
        )
        let activeId = ActiveProfile.id
        let sessions = ((try? context.fetch(descriptor)) ?? []).filter {
            $0.profileId == nil || $0.profileId == activeId
        }
        let count = sessions.count
        guard count > 0 else { return }   // never say "0 times"

        let language = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let formatter = DateFormatter()
        formatter.locale = language == "system" ? Locale.autoupdatingCurrent : Locale(identifier: language)
        formatter.dateFormat = "LLLL"
        let monthName = formatter.string(from: recapStart)

        let content = UNMutableNotificationContent()
        content.title = NCopy.f("Your %@ is ready", "%@ ayın hazırdır", monthName)
        content.body = NCopy.f("%lld workouts", "%lld məşq", count)
        content.categoryIdentifier = NCopy.viewCategory
        content.sound = .default
        content.threadIdentifier = "monthly_recap"
        content.userInfo = ["destination": NotificationDestination.progress.rawValue]

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
            repeats: false
        )
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func scheduleDailyBriefing(
        headline: String,
        context: ModelContext,
        profile: UserProfile,
        atHour hour: Int = 8
    ) async {
        guard isCategoryEnabled(.dailyBriefing, profile: profile) else { return }
        guard !hasScheduledDailyBriefingToday() else { return }
        UserDefaults.standard.set(Self.todayStamp(), forKey: "last_daily_briefing_date")

        let id = "\(Self.dailyBriefingPrefix)\(Self.todayStamp())"
        let content = UNMutableNotificationContent()
        content.title = NCopy.t("Today", "Bu gün")
        content.body = NCopy.oneLine(headline)
        content.categoryIdentifier = NCopy.viewCategory
        content.sound = .default
        content.userInfo = ["destination": NotificationDestination.health.rawValue]

        recordInInbox(
            category: .dailyBriefing,
            title: content.title,
            body: headline,
            destination: .health,
            deduplicationKey: id,
            context: context
        )

        let calendar = Calendar.current
        var target = calendar.dateComponents([.year, .month, .day], from: Date())
        target.hour = hour
        target.minute = 0

        if let targetDate = calendar.date(from: target), targetDate > Date() {
            guard !isQuietHours(hour: hour, minute: 0, profile: profile) else { return }
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: targetDate),
                repeats: false
            )
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
        // Past the target hour: the in-inbox record above still lands (via
        // recordInInbox) so it's visible in the notification center even
        // without a push — unlike pre-flare, this one isn't urgent enough
        // to justify an immediate catch-up push if the window already passed.
    }

    func cancelPreFlareAlertForToday() {
        let id = "\(Self.preFlareAlertPrefix)\(Self.todayStamp())"
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [id]
        )
    }

    // MARK: - Recovery prompt
    // Unlike the pre-flare alert (scheduled ahead for a fixed morning hour),
    // the recovery score is only known once ReadinessEngine.compute() has
    // actually run on this dashboard load — so this fires close to
    // immediately rather than being scheduled in advance, deduped per day
    // via recordInInbox so a second dashboard load the same day doesn't
    // resend it.
    private static let recoveryPromptPrefix = "recovery_prompt_"

    /// `drivers` should be sorted worst-first (lowest score = biggest drag
    /// on today's number) — pass `readiness.drivers` directly, since
    /// ReadinessEngine already orders them that way for the driver-strip UI.
    /// Without real driver context, this notification used to say nothing
    /// more than "Today's score is 62" — a number with no explanation is
    /// the exact complaint that motivated this change.
    func scheduleRecoveryPrompt(
        score: Int,
        bandLabel: String,
        drivers: [ReadinessEngine.Driver] = [],
        context: ModelContext,
        profile: UserProfile
    ) {
        let dedupKey = "\(Self.recoveryPromptPrefix)\(Self.todayStamp())"
        let title = Tr.f("Recovery: %@", Tr.t(bandLabel))

        let body: String
        if let worst = drivers.min(by: { $0.score < $1.score }) {
            body = Tr.f("%lld/100 — %@ is today's biggest factor (%lld).", score, Tr.t(worst.label), Int(worst.score))
        } else {
            body = Tr.f("Today's score is %lld.", score)
        }

        recordInInbox(
            category: .recovery,
            title: title,
            body: body,
            destination: .home,
            deduplicationKey: dedupKey,
            context: context
        )
    }

    private static func todayStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: Date())
    }

    // MARK: - Post-workout nutrition

    /// Fires ~90 minutes after a completed session. Not the strict 30-minute
    /// "anabolic window" popular fitness culture overstates — the actual
    /// evidence (Schoenfeld BJ, Aragon AA. "How much protein can the body
    /// use in a single meal for muscle-building?" J Int Soc Sports Nutr.
    /// 2018; Aragon AA, Schoenfeld BJ. "Nutrient timing revisited." J Int
    /// Soc Sports Nutr. 2013) puts the practically meaningful window at
    /// several hours around training, not a race against a half-hour clock
    /// — 90 minutes lands inside that window while still reading as
    /// "shortly after," not an arbitrary daily ping.
    func schedulePostWorkoutNutritionReminder(context: ModelContext, profile: UserProfile) {
        guard isCategoryEnabled(.postWorkoutNutrition, profile: profile) else { return }

        let fireDate = Date().addingTimeInterval(90 * 60)
        guard !isQuietHours(hour: Calendar.current.component(.hour, from: fireDate), minute: Calendar.current.component(.minute, from: fireDate), profile: profile) else { return }

        let title = Tr.t("Refuel 🍽️")
        let body = Tr.t("Protein sometime in the next couple hours supports recovery from today's session — the meaningful window is hours wide, not a 30-minute sprint.")
        let id = "postworkout_nutrition_\(UUID().uuidString)"

        recordInInbox(
            category: .postWorkoutNutrition,
            title: title,
            body: body,
            destination: .nutrition,
            deduplicationKey: id,
            context: context
        )

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = "postworkout"
        content.userInfo = ["destination": NotificationDestination.nutrition.rawValue]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 90 * 60, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }
}//
//  NotificationManager.swift
//  Paya
//
//  Created by Emin Huseynzade on 05.07.26.
//
