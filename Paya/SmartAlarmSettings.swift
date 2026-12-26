import SwiftUI
import UserNotifications
import WatchConnectivity
import Observation

// MARK: - Smart alarm (phone side)
//
// What the phone can do: schedule local notifications. Nothing more.
//  - "Latest time" notification at your wake time. Always scheduled while the
//    alarm is on. This is the safety net: you are never woken later than this.
//  - "Window start" notification (wake time minus the window). Only scheduled
//    when the Apple Watch is NOT asked to find a light moment. Without the
//    watch the phone cannot sense your sleep, so it simply rings at the start.
//  - Time-sensitive interruption level so it can break through a Focus mode
//    (the time-sensitive entitlement is already in Paya.entitlements).
//    It is NOT a critical alert: a phone on silent stays quiet. Use the
//    system Clock app as well if you must not miss a flight.
// The settings are copied to the watch with transferUserInfo (queued,
// guaranteed delivery). See PayaWatch Watch App/SmartAlarmSession.swift.
//
// Keys are shared by name with the watch copy of these settings:
//   paya_smartalarm_enabled, paya_smartalarm_wake_minutes,
//   paya_smartalarm_window_min, paya_smartalarm_watch_assist

@MainActor
@Observable
final class SmartAlarmSettings {
    static let shared = SmartAlarmSettings()

    static let enabledKey = "paya_smartalarm_enabled"
    static let wakeKey = "paya_smartalarm_wake_minutes"
    static let windowKey = "paya_smartalarm_window_min"
    static let watchKey = "paya_smartalarm_watch_assist"

    /// Off by default.
    var isOn: Bool
    /// Wake time as minutes since midnight (default 07:00).
    var wakeMinutes: Int
    /// 10, 20 or 30.
    var windowMinutes: Int
    /// Ask the Apple Watch to find a light-sleep moment inside the window.
    var watchAssist: Bool
    /// False when the user turned the alarm on but notifications are blocked.
    var notificationsAllowed = true

    private init() {
        let d = UserDefaults.standard
        isOn = d.bool(forKey: Self.enabledKey)
        wakeMinutes = d.object(forKey: Self.wakeKey) as? Int ?? 7 * 60
        let w = d.object(forKey: Self.windowKey) as? Int ?? 20
        windowMinutes = [10, 20, 30].contains(w) ? w : 20
        watchAssist = d.object(forKey: Self.watchKey) as? Bool ?? true
    }

    private func persist() {
        let d = UserDefaults.standard
        d.set(isOn, forKey: Self.enabledKey)
        d.set(wakeMinutes, forKey: Self.wakeKey)
        d.set(windowMinutes, forKey: Self.windowKey)
        d.set(watchAssist, forKey: Self.watchKey)
    }

    /// Save, reschedule the notifications and tell the watch.
    func commit() {
        persist()
        Task { @MainActor in
            notificationsAllowed = await SmartAlarmScheduler.apply(self)
            if !notificationsAllowed { isOn = false; persist() }
        }
    }

    /// Wake time as a Date (today's date, only hour and minute matter).
    var wakeDate: Date {
        get {
            let cal = Calendar.current
            return cal.date(bySettingHour: wakeMinutes / 60, minute: wakeMinutes % 60, second: 0, of: Date()) ?? Date()
        }
        set {
            let c = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            wakeMinutes = (c.hour ?? 7) * 60 + (c.minute ?? 0)
        }
    }

    /// Minutes since midnight at which the window opens.
    var windowStartMinutes: Int { (wakeMinutes - windowMinutes + 24 * 60) % (24 * 60) }
}

// MARK: - Scheduler

enum SmartAlarmScheduler {
    static let latestId = "paya.smartalarm.latest"
    static let startId = "paya.smartalarm.start"

    /// Reschedules everything. Returns false only if the user is on and notifications are denied.
    @MainActor
    @discardableResult
    static func apply(_ s: SmartAlarmSettings) async -> Bool {
        syncToWatch(s)
        guard s.isOn else { await removeAll(); return true }

        var status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else { return false }
        await replan(s)
        return true
    }

    // Backlog NC 27 A (Emin, Dec 26): the last ring is dropped on a morning you are already up.
    // A repeating alarm can't skip one day, so each morning is planned on its own, 3 days ahead,
    // and planned again every time Paya wakes.
    private static let skipKey = "paya.smartalarm.skipDay"

    @MainActor
    static func replan(_ s: SmartAlarmSettings = .shared) async {
        await removeAll()
        guard s.isOn else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let skipped = UserDefaults.standard.string(forKey: skipKey)
        for offset in 0...2 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let stamp = NotifyGate.stamp(day)
            if stamp == skipped { continue }
            // Latest time: always.
            schedule(id: latestId + "_" + stamp, at: day.addingTimeInterval(Double(s.wakeMinutes) * 60),
                     title: Tr.t("Time to wake up"),
                     body: Tr.t("Good morning. This is your latest wake-up time."))
            // Window start: only when the watch is not looking for a light moment.
            if !s.watchAssist {
                var start = day.addingTimeInterval(Double(s.windowStartMinutes) * 60)
                if s.windowStartMinutes > s.wakeMinutes { start = start.addingTimeInterval(-24 * 3600) }
                schedule(id: startId + "_" + stamp, at: start,
                         title: Tr.t("Your wake-up window is open"),
                         body: Tr.t("Time to start easing into the day."))
            }
        }
    }

    /// You are already up this morning: today's rings are taken back.
    @MainActor
    static func skipToday() {
        let stamp = NotifyGate.stamp(.now)
        guard UserDefaults.standard.string(forKey: skipKey) != stamp else { return }
        UserDefaults.standard.set(stamp, forKey: skipKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [latestId + "_" + stamp, startId + "_" + stamp])
    }

    @MainActor
    private static func removeAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("paya.smartalarm.") }
        center.removePendingNotificationRequests(withIdentifiers: ids + [latestId, startId])
    }

    private static func schedule(id: String, at date: Date, title: String, body: String) {
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = "smartalarm"
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Queue the settings for the watch. transferUserInfo is delivered even if
    /// the watch app is not running; older queued copies are dropped first.
    @MainActor
    static func syncToWatch(_ s: SmartAlarmSettings) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        for t in WCSession.default.outstandingUserInfoTransfers
        where (t.userInfo["action"] as? String) == "smartAlarm" {
            t.cancel()
        }
        WCSession.default.transferUserInfo([
            "action": "smartAlarm",
            "enabled": s.isOn,
            "wakeMinutes": s.wakeMinutes,
            "windowMinutes": s.windowMinutes,
            "watchAssist": s.watchAssist
        ])
    }
}

// MARK: - Card (Health > Sleep)

struct SmartAlarmCard: View {
    @State private var s = SmartAlarmSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "alarm.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.ai)
                    .frame(width: 28, height: 28)
                    .background(Pulse.ai.opacity(0.12))
                    .clipShape(Circle())
                Toggle(isOn: Binding(get: { s.isOn }, set: { s.isOn = $0; s.commit() })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Tr.t("Smart alarm"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        Text(Tr.t("Wakes you in a light moment, never later than your time"))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(Pulse.ai)
                .frame(minHeight: 44)
            }

            if s.isOn {
                HStack {
                    Text(Tr.t("Wake up by"))
                        .font(.pulse(.body))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    DatePicker("", selection: Binding(get: { s.wakeDate }, set: { s.wakeDate = $0; s.commit() }),
                               displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .tint(Pulse.ai)
                }
                .frame(minHeight: 44)

                VStack(alignment: .leading, spacing: 6) {
                    Text(Tr.t("Wake-up window"))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    Picker(Tr.t("Wake-up window"), selection: Binding(get: { s.windowMinutes }, set: { s.windowMinutes = $0; s.commit() })) {
                        ForEach([10, 20, 30], id: \.self) { m in
                            Text(Tr.f("%lld min", m)).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                }

                Toggle(isOn: Binding(get: { s.watchAssist }, set: { s.watchAssist = $0; s.commit() })) {
                    Text(Tr.t("Use my Apple Watch to find a light moment"))
                        .font(.pulse(.body))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .tint(Pulse.ai)
                .frame(minHeight: 44)

                Text(verbatim: explanation)
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !s.notificationsAllowed {
                Text(Tr.t("Notifications are off for Paya. Turn them on in Settings to use the alarm."))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .payaCard(padding: 14)
    }

    private var explanation: String {
        if s.watchAssist {
            return Tr.t("Before bed, open Paya on your watch and tap Arm alarm. The watch then watches for movement in your window and buzzes at a light moment. If you forget, your iPhone still alerts you at your wake-up time.")
        }
        return Tr.t("Your iPhone alerts you when the window opens and again at your wake-up time. It cannot sense your sleep by itself.")
    }
}
