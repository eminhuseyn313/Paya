import Foundation
import SwiftData
import UserNotifications

// MARK: - Lifestyle Reminder Scheduler
// Turns the four "coming soon" notification categories into real, data-aware
// reminders. Each one is conditional on today's actual logged state — no
// dumb clock alarms — and self-cancels the moment the user completes the
// thing it was going to nag about.
//
//   supplement — 20:00, only if today's stack isn't fully checked off
//   hydration  — 15:00, only if water is under 40% of the daily target
//   meal       — 18:30, only if protein is under 60% of target
//   weighIn    — 09:00, only if there's been no weigh-in for 7+ days
//
// Re-evaluated on every dashboard load, so completing a task cancels its
// pending reminder (and removes the matching inbox record).

@MainActor
enum LifestyleReminderScheduler {

    private struct Reminder {
        let category: NotificationCategory
        let idPrefix: String
        let hour: Int
        let minute: Int
        let title: String
        let body: String
        let destination: NotificationDestination
        /// Backlog NC: an exact time for today instead of hour:minute (after a workout, after you wake…).
        var fireAt: Date? = nil
        var extraInfo: [String: String] = [:]
    }

    /// "HH:mm" → today's (or `day`'s) date at that time.
    private static func at(_ hm: String, on day: Date = .now) -> Date? {
        let p = hm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return nil }
        return Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: day)
    }

    private static func kind(_ c: NotificationCategory) -> NotifyKind {
        switch c {
        case .supplement: return .supplement
        case .hydration: return .water
        case .meal: return .protein
        case .weighIn: return .weighIn
        case .eyeCare: return .eyes
        case .circadian: return .light
        case .medication: return .medicine
        default: return NotifyKind(name: "other", priority: 30)
        }
    }

    static func evaluate(profile: UserProfile, context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // Supplement — outstanding items in today's stack
        // Backlog NC 15 A (Emin, Dec 26): training day → 30 min after the workout (20:00 until it happens);
        // rest day → after-workout supplements don't count (unless set to "rest days too").
        let trained = NotifyFacts.trainedToday(context: context)
        let trainingDay = trained || TrainingDayStore.today(context: context) != nil
        let supplements = UserSupplementStore.active(context: context).filter { s in
            guard !trainingDay, let m = DoseStore.savedMeta(DoseStore.key(s), profileId: ActiveProfile.id) else { return true }
            return !(m.when.isWorkout && !m.onRestDays)
        }
        let taken = Set(todaysHealthLog(context: context)?.supplementsTaken ?? [])
        let supplementsOutstanding = !supplements.isEmpty && supplements.contains { !taken.contains($0.name) }
        var suppAt: Date? = nil
        if trained, let end = NotifyFacts.lastWorkoutEnd(context: context), end.addingTimeInterval(30 * 60) > Date() {
            suppAt = end.addingTimeInterval(30 * 60)
        }
        apply(
            Reminder(
                category: .supplement, idPrefix: "lifestyle_supp", hour: 20, minute: 0,
                title: NCopy.t("Supplements 💊", "Qida əlavələri 💊"),
                body: NCopy.t("Some are still not taken today", "Bu gün bəziləri hələ qəbul olunmayıb"),
                destination: .nutrition, fireAt: suppAt
            ),
            condition: supplementsOutstanding, profile: profile, context: context
        )

        // Hydration — behind pace by mid-afternoon
        let waterMl = todaysHealthLog(context: context)?.waterMl ?? 0
        // Backlog NC 16 A: the main water check comes after a workout or walk (NotificationEvents);
        // this fixed-time one stays only for days with neither.
        let waterBehind = Double(waterMl) < Double(WaterStore.dailyTargetMl) * 0.4 && !NotificationEvents.waterSentToday
        apply(
            Reminder(
                category: .hydration, idPrefix: "lifestyle_water",
                hour: LifestyleReminderSettings.hydrationCheckHour, minute: 0,
                title: NCopy.t("Water 💧", "Su 💧"),
                body: NCopy.t("Under 40% of your target. Drink a glass", "Hədəfin 40%-dən azdır. Bir stəkan iç"),
                destination: .health
            ),
            condition: waterBehind, profile: profile, context: context
        )

        // Meal — protein badly behind by evening
        let nutritionPid = ActiveProfile.id
        let nutritionDescriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == nutritionPid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let todayLog = ((try? context.fetch(nutritionDescriptor)) ?? [])
            .first { calendar.isDate($0.date, inSameDayAs: today) }
        let proteinBehind: Bool
        // Jan 2 2027 (expert review): "under 60%" came every evening for people who never log food.
        // It now comes only on a day with food logged (the text claims a number, so it needs one).
        if let todayLog, todayLog.proteinTarget > 0, todayLog.totalProtein > 0 {
            proteinBehind = todayLog.totalProtein < todayLog.proteinTarget * 0.6
        } else {
            proteinBehind = false
        }
        // Backlog NC 17 A: 30 min before your usual dinner (from your food log), 18:30 until it is known.
        let dinner = NotifyFacts.usualDinnerMinutes(context: context).map { $0 - 30 } ?? (18 * 60 + 30)
        apply(
            Reminder(
                category: .meal, idPrefix: "lifestyle_meal", hour: dinner / 60, minute: dinner % 60,
                title: NCopy.t("Protein 🍽️", "Zülal 🍽️"),
                body: NCopy.t("Under 60% of your target. Add it at dinner", "Hədəfin 60%-dən azdır. Axşam yeməyində tamamla"),
                destination: .nutrition
            ),
            condition: proteinBehind, profile: profile, context: context
        )

        // Weigh-in — weekly cadence
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let weightPid = ActiveProfile.id
        let weightDescriptor = FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == weightPid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let lastWeighIn = ((try? context.fetch(weightDescriptor)) ?? []).first?.date
        // Backlog NC 18 A: a weight from another app or scale in Apple Health counts too; comes 15 min after
        // you wake (your usual wake + 45 min until today's wake is known; 09:00 without sleep data).
        let weighInDue = (lastWeighIn ?? .distantPast) < weekAgo && (NotifyFacts.lastHealthWeight ?? .distantPast) < weekAgo
        let usualWake = DoseAnchors.usualSleepWindow.map { $0.wake % 1440 }
        let weighAt = DoseAnchors.wokeToday?.addingTimeInterval(15 * 60)
            ?? usualWake.map { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double($0 + 45) * 60) }
        apply(
            Reminder(
                category: .weighIn, idPrefix: "lifestyle_weigh", hour: 9, minute: 0,
                title: NCopy.t("Weigh-in ⚖️", "Çəki ⚖️"),
                body: NCopy.t("A week since the last one. Morning is best", "Sonuncudan bir həftə keçib. Səhər ən yaxşısıdır"),
                destination: .home, fireAt: weighAt
            ),
            condition: weighInDue, profile: profile, context: context
        )

        // Eye care — periodic reminders through the waking day. No screen-time
        // signal exists to make this conditional (Screen Time/DeviceActivity
        // needs the com.apple.developer.family-controls entitlement, which
        // is hard-blocked for this app's current free/personal developer
        // team — see the comment in Paya.entitlements), so this is a fixed
        // schedule rather than a behavior-triggered one. Alternates two
        // distinct, real pieces of eye-health guidance: lubricating drops on
        // a roughly 4-hour cadence (typical OTC dosing spacing for dry-eye
        // relief) and the 20-20-20 rule (American Optometric Association:
        // every ~20 minutes of screen work, look at something 20 feet away
        // for 20 seconds, to reduce digital eye strain).
        let eyeCareStart = LifestyleReminderSettings.eyeCareStartHour
        let eyeCareEnd = max(eyeCareStart + 1, LifestyleReminderSettings.eyeCareEndHour)
        let eyeCareSpan = eyeCareEnd - eyeCareStart
        let eyeCareSlotCount = 4
        let eyeCareSlots: [(hour: Int, minute: Int, isDropReminder: Bool)] = (0..<eyeCareSlotCount).map { i in
            // Spread by minutes so two reminders can never land on the same time (the old whole-hour maths could).
            let total = eyeCareStart * 60 + (eyeCareSpan * 60 * i) / (eyeCareSlotCount - 1)
            return (total / 60, total % 60, i % 2 == 0)
        }
        for (index, slot) in eyeCareSlots.enumerated() {
            let title = slot.isDropReminder ? NCopy.t("Eye drops 👁️", "Göz damcısı 👁️") : NCopy.t("Rest your eyes 👁️", "Gözlərə fasilə 👁️")
            let body = slot.isDropReminder
                ? NCopy.t("Good time for your drops", "Damcı üçün yaxşı vaxtdır")
                : NCopy.t("Look 6 m away for 20 seconds", "20 saniyə 6 metr uzağa bax")
            apply(
                Reminder(
                    category: .eyeCare, idPrefix: "lifestyle_eyecare_\(index)", hour: slot.hour, minute: slot.minute,
                    title: title, body: body, destination: .health,
                    // Backlog NC 19 A: eye breaks are taken back while you walk, train or drive; drop times stay.
                    extraInfo: slot.isDropReminder ? ["nc_drops": "1"] : [:]
                ),
                condition: true, profile: profile, context: context
            )
        }

        // Morning light — a single fixed-time nudge, same honesty caveat as
        // eye care: there's no live "minutes of daylight so far today"
        // signal cheap enough to check at schedule-evaluation time (Personal
        // Health Management's daylight tracking looks at completed past
        // days), so this is a schedule, not a sensor-triggered prompt.
        // Grounded in circadian photoentrainment research (Czeisler et al.
        // on light's role in resetting the human circadian pacemaker):
        // bright light exposure soon after waking is the strongest daily
        // anchor for the sleep/wake rhythm, which is also why Personal
        // Health's retrospective insights flag sunny hours spent indoors.
        // Backlog NC 20 A: 30 min after you wake; not if your Watch already counted 5+ minutes of daylight.
        apply(
            Reminder(
                category: .circadian, idPrefix: "lifestyle_circadian",
                hour: LifestyleReminderSettings.morningLightHour,
                minute: LifestyleReminderSettings.morningLightMinute,
                title: NCopy.t("Morning light ☀️", "Səhər işığı ☀️"),
                body: NCopy.t("5 minutes outside, better sleep tonight", "5 dəqiqə çölə çıx, gecə yaxşı yatarsan"),
                destination: .health, fireAt: DoseAnchors.wokeToday?.addingTimeInterval(30 * 60)
            ),
            condition: (NotifyFacts.daylightMinutesToday ?? 0) < 5, profile: profile, context: context
        )

        // Calorie deficit end-of-day summary
        CalorieDeficitEngine.scheduleEndOfDayNotification(context: context, profile: profile)

        // Medication — one reminder per due-and-not-yet-taken medication,
        // since each can be on its own schedule (unlike the fixed-condition
        // reminders above).
        // Backlog NC 22 A (Emin, Dec 26): the same morning time as the dose reminders (15 min after you
        // wake, usual wake otherwise, 09:30 without sleep data); the follow-up 30 min later. Every medicine stays.
        let medAt = at(DoseAnchors.effective(.morning, "09:30"))
        let medFollowAt = medAt?.addingTimeInterval(30 * 60)
        for medication in MedicationStore.active(context: context) {
            guard medication.frequency != .asNeeded else { continue }
            let due = MedicationStore.isDueToday(medication, context: context)
                && !MedicationStore.takenToday(medication, context: context)
            apply(
                Reminder(
                    category: .medication, idPrefix: "lifestyle_med_\(medication.id.uuidString)", hour: 9, minute: 30,
                    title: NCopy.f("%@ 💊", "%@ 💊", medication.name),
                    body: NCopy.f("%@ · now", "%@ · indi", medication.dose),
                    destination: .health, fireAt: medAt
                ),
                condition: due, profile: profile, context: context
            )
            // Follow-up 30 min later if it still hasn't been logged (Apple Health
            // does the same). Cancelled the moment a dose is logged.
            apply(
                Reminder(
                    category: .medication, idPrefix: "lifestyle_medfollow_\(medication.id.uuidString)", hour: 10, minute: 0,
                    title: NCopy.f("Did you take %@?", "%@ qəbul etdin?", medication.name),
                    body: NCopy.t("Not marked yet", "Hələ qeyd olunmayıb"),
                    destination: .health, fireAt: medFollowAt
                ),
                condition: due, profile: profile, context: context, quietInbox: true
            )
            // Daily medications: also queue the next two mornings so a reminder
            // still fires on days the app isn't opened first. (Evaluation only
            // ran when Home appeared, so a late or skipped open meant no reminder.)
            if medication.frequency == .daily {
                for offset in 1...2 {
                    let usual = at(DoseAnchors.effective(.morning, "09:30", on: Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now)) ?? .now
                    let mins = Calendar.current.component(.hour, from: usual) * 60 + Calendar.current.component(.minute, from: usual)
                    apply(
                        Reminder(
                            category: .medication, idPrefix: "lifestyle_med_\(medication.id.uuidString)", hour: mins / 60, minute: mins % 60,
                            title: NCopy.f("%@ 💊", "%@ 💊", medication.name),
                            body: NCopy.f("%@ · now", "%@ · indi", medication.dose),
                            destination: .health
                        ),
                        condition: true, profile: profile, context: context,
                        dayOffset: offset, quietInbox: true
                    )
                }
            }
        }
    }

    // MARK: - Core

    private static func apply(
        _ reminder: Reminder,
        condition: Bool,
        profile: UserProfile,
        context: ModelContext,
        dayOffset: Int = 0,
        quietInbox: Bool = false
    ) {
        let targetDay = Calendar.current.date(byAdding: .day, value: dayOffset, to: Date()) ?? Date()
        let id = "\(reminder.idPrefix)_\(stamp(for: targetDay))"
        let dedupKey = id

        let enabled = profile.notificationCategoryEnabled[reminder.category.rawValue] ?? false
        guard enabled, condition else {
            // Condition resolved (or category off): cancel pending + remove stale inbox record.
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
            if !quietInbox { deleteInboxRecord(dedupKey: dedupKey, context: context) }
            return
        }

        // Only schedule while the slot is still ahead of us today.
        let calendar = Calendar.current
        var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
        comps.hour = reminder.hour
        comps.minute = reminder.minute
        guard var fireDate = calendar.date(from: comps) else { return }
        if dayOffset == 0, let exact = reminder.fireAt { fireDate = exact }
        guard fireDate > Date() else { return }
        let fireComps = calendar.dateComponents([.hour, .minute], from: fireDate)
        guard !NotificationManager.shared.isQuietHours(hour: fireComps.hour ?? 0, minute: fireComps.minute ?? 0, profile: profile) else { return }

        if !quietInbox {
            NotificationManager.shared.recordInInbox(
                category: reminder.category,
                title: reminder.title,
                body: reminder.body,
                destination: reminder.destination,
                deduplicationKey: dedupKey,
                context: context
            )
        }

        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.threadIdentifier = "lifestyle"
        if reminder.category == .medication { content.interruptionLevel = .timeSensitive }
        var info: [String: String] = ["destination": reminder.destination.rawValue]
        for (k, v) in reminder.extraInfo { info[k] = v }
        content.userInfo = info
        if reminder.category == .hydration {
            content.categoryIdentifier = PayaNotificationDelegate.hydrationCategoryId
        } else {
            // T4 A: one button. Morning light gets "Etdim", the rest open the screen.
            content.categoryIdentifier = reminder.category == .circadian || reminder.category == .eyeCare
                ? NCopy.doneCategory : NCopy.viewCategory
        }

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
            repeats: false
        )
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        // Backlog NC: through the shared check (daily limit of 6; medicine always comes).
        let k = kind(reminder.category)
        Task {
            // A reminder the shared check moved later stays as it is.
            if let p = await UNUserNotificationCenter.current().pendingNotificationRequests().first(where: { $0.identifier == id }),
               NotifyGate.isDeferred(p) { return }
            await NotifyGate.schedule(request, kind: k)
        }
    }

    // MARK: - Helpers

    private static func todaysHealthLog(context: ModelContext) -> HealthLog? {
        let pid = ActiveProfile.id
        let startOfDay = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate { $0.profileId == pid && $0.date >= startOfDay },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return (try? context.fetch(descriptor))?.first
    }

    private static func deleteInboxRecord(dedupKey: String, context: ModelContext) {
        guard let pid = ActiveProfile.id else { return }
        let descriptor = FetchDescriptor<NotificationRecord>(
            predicate: #Predicate { $0.profileId == pid && $0.deduplicationKey == dedupKey }
        )
        for record in (try? context.fetch(descriptor)) ?? [] {
            // Only silently retract unread reminders — if the user already saw
            // it in the inbox, leave their history alone.
            if record.readAt == nil {
                context.delete(record)
            }
        }
        try? context.save()
    }

    private static func stamp(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: date)
    }

    /// Removes today's pending reminder + follow-up once a dose is logged.
    static func cancelTodaysMedicationReminders(medicationId: UUID) {
        let day = stamp(for: Date())
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "lifestyle_med_\(medicationId.uuidString)_\(day)",
            "lifestyle_medfollow_\(medicationId.uuidString)_\(day)"
        ])
    }

    private static func todayStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: Date())
    }
}
