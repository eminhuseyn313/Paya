import Foundation
import HealthKit
import UserNotifications
import Observation
import UIKit

// MARK: - Morning Brief: settings, memory, the HealthKit observer, the one notification
//
// Spec: docs/design/22_morning_brief_spec.md. Research: docs/design/21_morning_brief_research.md.
//
// How it works (and what iOS allows):
//  - OFF by default. Saved per profile. Needs the Daily health consultant to be on too.
//  - When ON, an HKObserverQuery on sleepAnalysis wakes Paya when new sleep arrives in Apple Health
//    (background delivery, entitlement `com.apple.developer.healthkit.background-delivery` is already in
//    Paya.entitlements; the Xcode capability HealthKit > Background Delivery must be ticked too).
//    iOS decides when (often hourly at best, sometimes late, never after a force-quit).
//  - The SAME check also runs every time the app becomes active, so opening Paya always works.
//  - The check reads sleep, finds the main sleep and the wake time (WakeDetector), and applies the
//    frequency rules (BriefNotifier). At most one quiet local notification per wake. No health numbers in it.
//  - iOS has NO API for "the phone was unlocked" or "the alarm was dismissed". Paya only knows what
//    reached Apple Health. The wristband's own app must sync first.
//
// Swift 5 mode with default MainActor isolation: everything here runs on the main actor, except the
// HealthKit query helper which is `nonisolated` and hands back plain tuples.

// MARK: Settings (per profile)

@MainActor @Observable
final class MorningBriefPrefs {

    static let shared = MorningBriefPrefs()

    private var loading = false
    private var pid = "none"

    var isOn = false { didSet { if !loading { save("on", isOn); MorningBrief.shared.settingsChanged() } } }
    /// Minutes after midnight. Default 06:30.
    var earliestMinutes = 6 * 60 + 30 { didSet { if !loading { saveInt("earliest", earliestMinutes); MorningBrief.shared.settingsChanged() } } }
    var anyTime = false { didSet { if !loading { save("anyTime", anyTime); MorningBrief.shared.settingsChanged() } } }
    var quietOn = false { didSet { if !loading { save("quietOn", quietOn); MorningBrief.shared.settingsChanged() } } }
    var quietStartMinutes = 22 * 60 { didSet { if !loading { saveInt("quietStart", quietStartMinutes); MorningBrief.shared.settingsChanged() } } }
    var quietEndMinutes = 6 * 60 + 30 { didSet { if !loading { saveInt("quietEnd", quietEndMinutes); MorningBrief.shared.settingsChanged() } } }

    private init() {
        reload()
        // A profile switch changes "current_profile_id": load that profile's own settings.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if (ActiveProfile.id?.uuidString ?? "none") != self.pid {
                    self.reload()
                    MorningBrief.shared.profileChanged()
                }
            }
        }
    }

    private func key(_ name: String) -> String { "morningBrief_\(name)_\(pid)" }
    private func save(_ name: String, _ v: Bool) { UserDefaults.standard.set(v, forKey: key(name)) }
    private func saveInt(_ name: String, _ v: Int) { UserDefaults.standard.set(v, forKey: key(name)) }
    private func readInt(_ name: String, _ fallback: Int) -> Int {
        (UserDefaults.standard.object(forKey: key(name)) as? Int) ?? fallback
    }

    func reload() {
        loading = true
        pid = ActiveProfile.id?.uuidString ?? "none"
        isOn = UserDefaults.standard.bool(forKey: key("on"))
        anyTime = UserDefaults.standard.bool(forKey: key("anyTime"))
        quietOn = UserDefaults.standard.bool(forKey: key("quietOn"))
        earliestMinutes = readInt("earliest", 6 * 60 + 30)
        quietStartMinutes = readInt("quietStart", 22 * 60)
        quietEndMinutes = readInt("quietEnd", 6 * 60 + 30)
        loading = false
    }

    /// What the rules see. The brief needs BOTH switches: the consultant and the Morning brief.
    var snapshot: BriefPrefs {
        BriefPrefs(enabled: isOn && DailyConsultant.shared.isOn,
                   earliestMinutes: earliestMinutes, anyTime: anyTime,
                   quietOn: quietOn, quietStartMinutes: quietStartMinutes, quietEndMinutes: quietEndMinutes)
    }

    /// Turning the switch on asks for notification permission (only now, never at launch).
    func setOn(_ on: Bool) {
        guard on else { isOn = false; return }
        isOn = true
        Task {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            if status == .notDetermined {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
            }
            await MorningBrief.shared.refresh(.settings)
        }
    }
}

// MARK: Memory (per profile): which wake was seen, notified, or looked at

enum BriefMemoryStore {
    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static func key(_ n: String) -> String { "morningBriefMem_\(n)_\(pid)" }
    private static func read(_ n: String) -> Date? {
        let t = UserDefaults.standard.double(forKey: key(n))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    private static func write(_ n: String, _ d: Date?) {
        UserDefaults.standard.set(d?.timeIntervalSince1970 ?? 0, forKey: key(n))
    }

    static func load() -> BriefMemory {
        BriefMemory(seenWake: read("seen"), notifiedWake: read("notified"), notifiedAt: read("notifiedAt"), activeWake: read("active"))
    }
    static func save(_ m: BriefMemory) {
        write("seen", m.seenWake); write("notified", m.notifiedWake)
        write("notifiedAt", m.notifiedAt); write("active", m.activeWake)
    }
}

// MARK: The service

@MainActor @Observable
final class MorningBrief {

    static let shared = MorningBrief()

    enum Reason { case foreground, background, settings, manual }

    /// What Home and the Settings read.
    private(set) var status: BriefStatus = .off
    private(set) var wake: WakeResult?
    private(set) var checkedAt: Date?

    nonisolated static let notificationPrefix = "morning_brief_"
    static let route = "morningBrief"

    @ObservationIgnored private let healthStore = HKHealthStore()
    @ObservationIgnored private var observer: HKObserverQuery?
    @ObservationIgnored private var running = false

    private init() {}

    // MARK: Observer (background delivery)

    /// Call at launch (App.init) and whenever the switch changes. Safe to call many times.
    func startObserving() {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return }
        let enabled = MorningBriefPrefs.shared.snapshot.enabled
        if enabled, observer == nil {
            healthStore.enableBackgroundDelivery(for: type, frequency: .immediate) { _, _ in }
            let q = Self.makeObserver(type: type)
            healthStore.execute(q)
            observer = q
        } else if !enabled, let q = observer {
            // Switched off: stop being woken up for sleep data at all.
            healthStore.stop(q)
            observer = nil
            healthStore.disableBackgroundDelivery(for: type) { _, _ in }
        }
    }

    /// Built in a `nonisolated` helper so the HealthKit callback (which arrives on a background queue)
    /// is not treated as main-actor code. It hops to the main actor by hand.
    nonisolated private static func makeObserver(type: HKSampleType) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            nonisolated(unsafe) let done = completion
            Task { @MainActor in
                await MorningBrief.shared.refresh(.background)
                done()
            }
        }
    }

    func settingsChanged() {
        startObserving()
        if !MorningBriefPrefs.shared.snapshot.enabled {
            status = .off
            cancelPending()
        } else {
            Task { await refresh(.settings) }
        }
    }

    func profileChanged() {
        cancelPending()
        startObserving()
        Task { await refresh(.manual) }
    }

    // MARK: The check (same code for background and foreground)

    func refresh(_ reasonIn: Reason) async {
        // Another check is already running: wait for it (up to 3 s) instead of dropping this one,
        // so opening the brief never shows a stale "not arrived yet".
        var waited = 0
        while running, waited < 15 { try? await Task.sleep(nanoseconds: 200_000_000); waited += 1 }
        guard !running else { return }
        running = true
        defer { running = false }

        let prefs = MorningBriefPrefs.shared.snapshot
        guard prefs.enabled else {
            status = .off; wake = nil
            return
        }
        // A background wake-up while the app is on screen counts as "the person is looking".
        var reason = reasonIn
        if reason == .background, UIApplication.shared.applicationState == .active { reason = .foreground }

        let now = Date()
        let raw = await Self.fetchRaw(since: now.addingTimeInterval(-36 * 3600))
        let intervals = raw.map {
            SleepInterval(start: Date(timeIntervalSince1970: $0.start), end: Date(timeIntervalSince1970: $0.end),
                          kind: $0.kind == 1 ? .inBed : .asleep, source: $0.source)
        }
        let result = WakeDetector.evaluate(intervals: intervals, now: now)
        wake = result
        checkedAt = now

        var memory = BriefMemoryStore.load()
        var newStatus = BriefStatus.resolve(prefs: prefs, memory: memory, wake: result)

        switch reason {
        case .foreground, .manual, .settings:
            // The person has Paya open and the brief is ready: they are already looking. No notification.
            if case .ready(let w) = newStatus {
                memory.activeWake = w
                BriefMemoryStore.save(memory)
                cancelPending()
            } else if case .seen = newStatus {
                cancelPending()
            }
        case .background:
            let decision = BriefNotifier.decide(prefs: prefs, memory: memory, wake: result, now: now)
            if case .send(let at) = decision, let w = result.wake {
                if await schedule(at: at, wake: w) {
                    memory.notifiedWake = w
                    memory.notifiedAt = now
                    BriefMemoryStore.save(memory)
                }
            }
        }
        newStatus = BriefStatus.resolve(prefs: prefs, memory: memory, wake: result)
        status = newStatus
    }

    // MARK: Seen

    /// Call when the Morning Brief screen is opened.
    func markSeen() {
        guard let w = wake?.wake else { return }
        var memory = BriefMemoryStore.load()
        memory.seenWake = w
        memory.activeWake = w
        BriefMemoryStore.save(memory)
        status = BriefStatus.resolve(prefs: MorningBriefPrefs.shared.snapshot, memory: memory, wake: wake ?? WakeResult(state: .noData, main: nil, sessions: [], evaluatedAt: Date()))
        cancelPending()
        UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
            let ids = delivered.map { $0.request.identifier }.filter { $0.hasPrefix(MorningBrief.notificationPrefix) }
            if !ids.isEmpty { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }

    // MARK: Notification (generic text, no health numbers)

    private func schedule(at: Date, wake w: Date) async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard s == .authorized || s == .provisional || s == .ephemeral else { return false }

        let content = UNMutableNotificationContent()
        content.title = NCopy.t("Good morning", "Sabahın xeyir")
        content.body = NCopy.t("Your morning brief is ready", "Səhər icmalın hazırdır")
        content.categoryIdentifier = NCopy.viewCategory
        content.interruptionLevel = .active          // never Time Sensitive: it must not break through a Focus
        content.threadIdentifier = "morning_brief"
        content.userInfo = ["destination": NotificationDestination.home.rawValue]
        // No sound and no badge on purpose.

        let trigger: UNNotificationTrigger
        if at.timeIntervalSinceNow <= 10 {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        } else {
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        }
        // One identifier per wake: scheduling again replaces, never duplicates.
        let id = Self.notificationPrefix + WakeDetector.dayStamp(w)
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    func cancelPending() {
        let prefix = MorningBrief.notificationPrefix
        UNUserNotificationCenter.current().getPendingNotificationRequests { reqs in
            let ids = reqs.map { $0.identifier }.filter { $0.hasPrefix(prefix) }
            if !ids.isEmpty { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
        }
    }

    // MARK: HealthKit read (background-safe: plain tuples out)

    /// Sleep samples since `since` as plain tuples: kind 0 = asleep (any stage), 1 = in bed. "Awake" is left out.
    /// `nonisolated` because the query result arrives on a HealthKit queue.
    nonisolated static func fetchRaw(since: Date) async -> [(start: Double, end: Double, kind: Int, source: String)] {
        guard await MainActor.run(body: { SourcePrefs.appleHealthOn }) else { return [] }
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let store = HKHealthStore()
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil, options: [])
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                var out: [(start: Double, end: Double, kind: Int, source: String)] = []
                for s in (samples as? [HKCategorySample]) ?? [] {
                    let kind: Int
                    if s.value == HKCategoryValueSleepAnalysis.inBed.rawValue { kind = 1 }
                    else if s.value == HKCategoryValueSleepAnalysis.awake.rawValue { continue }
                    else { kind = 0 }
                    out.append((s.startDate.timeIntervalSince1970, s.endDate.timeIntervalSince1970, kind, s.sourceRevision.source.bundleIdentifier))
                }
                continuation.resume(returning: out)
            }
            store.execute(query)
        }
    }

    // MARK: Navigation helper (used by buttons inside sheets)

    /// Opens the Train tab through the same bridge Siri Shortcuts use. ContentView reads it.
    static func openTrainTab() {
        UserDefaults.standard.set(1, forKey: PayaIntentNavigation.requestedTabKey)
        NotificationCenter.default.post(name: PayaNotificationDelegate.didNavigateNotification, object: nil)
    }
}
