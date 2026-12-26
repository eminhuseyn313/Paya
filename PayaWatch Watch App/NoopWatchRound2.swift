import SwiftUI
import HealthKit
import CoreMotion
import UserNotifications
import WatchKit

// Watch parts of Emin's round 2 picks (Dec 23), new file only:
//   D9 B  RestReadyBanner     - "Hazırsan · Set 4" when pulse has recovered during rest
//   D11 A BreathHRVResult     - breathing result as a big "48 → 61" (HRV, or pulse when no HRV)
//   D12 A StressBreathNudge   - offers a 1-minute breath after a fresh HRV dip while still.
//                              Off by default, max 2 a day, quiet 22:00-08:00.
// Idea source: github.com/ryanbr/noop feature list; no code copied.

private enum NW {
    static func t(_ en: String) -> String {
        let lang = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        let row: [String: [String: String]] = [
            "Ready": ["az": "Hazırsan", "tr": "Hazırsın", "ru": "Готов"],
            "Next set": ["az": "Növbəti set", "tr": "Sonraki set", "ru": "Следующий подход"],
            "Pulse recovered": ["az": "Nəbz bərpa oldu", "tr": "Nabız toparlandı", "ru": "Пульс восстановился"],
            "Before": ["az": "Əvvəl", "tr": "Önce", "ru": "До"],
            "After": ["az": "Sonra", "tr": "Sonra", "ru": "После"],
            "HRV, ms": ["az": "HRV, ms", "tr": "HRV, ms", "ru": "ВСР, мс"],
            "Pulse · no heart-recovery reading": ["az": "Nəbz · bərpa ölçülmədi", "tr": "Nabız · toparlanma ölçülemedi", "ru": "Пульс · восстановление не измерено"],
            "1 min breathing?": ["az": "1 dəq nəfəs?", "tr": "1 dk nefes?", "ru": "Подышать 1 мин?"],
            "Your heart recovery dropped": ["az": "Ürək bərpan düşdü", "tr": "Kalp toparlanman düştü", "ru": "Восстановление снизилось"],
            "Now": ["az": "İndi", "tr": "Şimdi", "ru": "Сейчас"],
            "Later": ["az": "Sonra", "tr": "Sonra", "ru": "Позже"],
            "Breathing nudges": ["az": "Nəfəs təklifi", "tr": "Nefes önerisi", "ru": "Подсказки дыхания"],
            "Max 2 a day · quiet 22–08": ["az": "Gündə ən çox 2 · 22–08 səssiz", "tr": "Günde en çok 2 · 22–08 sessiz", "ru": "Не более 2 в день · тихо 22–08"],
        ]
        return row[en]?[lang] ?? en
    }
}

// MARK: - D9 B Ready for the next set

/// Overlay for the rest screen. Pass `isReady` = the existing smart-rest cue
/// (ContentView's `hrCued`). Shows a green "Hazırsan" card with one extra buzz.
struct RestReadyBanner: View {
    let isReady: Bool
    var nextSet: String? = nil
    @AppStorage("noopRestReadyBanner") private var enabled = true

    var body: some View {
        Group {
            if enabled && isReady {
                // Pick 17 B (Dec 23): compact green card above the rest screen, Pulse type and colours.
                VStack(spacing: 0) {
                    Text(NW.t("Ready"))
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(nextSet ?? NW.t("Pulse recovered"))
                        .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundColor(WatchPulse.onFill)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WatchPulse.positive))
                .accessibilityElement(children: .combine)
                .transition(.scale.combined(with: .opacity))
                .onAppear { WKInterfaceDevice.current().play(.notification) }
            }
        }
        .animation(.spring(response: 0.3), value: isReady)
    }
}

// MARK: - D11 A Breathing result, big before → after

/// Replaces the small Before/After rows on the breathing "Complete" screen with
/// one big line. Uses HRV when the watch recorded it before and after; otherwise
/// the pulse result (BreathCalmResult), labelled as pulse.
struct BreathHRVResult: View {
    let preHRV: Double?
    let postHRV: Double?
    let calm: BreathCalmResult?

    var body: some View {
        if let a = preHRV, let b = postHRV {
            pair(Int(a.rounded()), Int(b.rounded()), better: b >= a, caption: NW.t("HRV, ms"))
        } else if let c = calm {
            pair(c.before, c.after, better: c.after <= c.before, caption: NW.t("Pulse · no heart-recovery reading"))
        }
    }

    private func pair(_ a: Int, _ b: Int, better: Bool, caption: String) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                VStack(spacing: 0) {
                    Text(NW.t("Before")).font(.system(size: 11)).foregroundColor(.secondary)
                    Text("\(a)").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundColor(.secondary)
                }
                Image(systemName: "arrow.right").foregroundColor(Color(hex: "3DD6C8"))
                VStack(spacing: 0) {
                    Text(NW.t("After")).font(.system(size: 11)).foregroundColor(.secondary)
                    Text("\(b)").font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(better ? Color(hex: "3DD6C8") : .primary)
                }
            }
            Text(caption).font(.system(size: 12)).foregroundColor(.secondary)
        }
    }
}

// MARK: - D12 A Stress breathing nudge

@MainActor
final class StressBreathNudge {
    static let shared = StressBreathNudge()
    static let category = "PAYA_BREATH_NUDGE"
    static let enabledKey = "noopBreathNudge"     // off by default
    static let openBreathe = Notification.Name("paya.openBreathe")

    private let store = HKHealthStore()
    private var query: HKObserverQuery?

    /// Call once at launch (PayaWatchApp). Does nothing unless the user turned it on.
    func start() {
        guard UserDefaults.standard.bool(forKey: Self.enabledKey), query == nil else { return }
        let hrv = HKQuantityType(.heartRateVariabilitySDNN)
        store.requestAuthorization(toShare: nil, read: [hrv, HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate)]) { [weak self] ok, _ in
            guard ok, let self else { return }
            Task { @MainActor in self.observe() }
        }
        registerCategory()
    }

    func stop() {
        if let q = query { store.stop(q) }
        query = nil
        store.disableBackgroundDelivery(for: HKQuantityType(.heartRateVariabilitySDNN)) { _, _ in }
    }

    private func observe() {
        let hrv = HKQuantityType(.heartRateVariabilitySDNN)
        let q = HKObserverQuery(sampleType: hrv, predicate: nil) { [weak self] _, done, _ in
            guard let self else { done(); return }
            Task { @MainActor in
                await self.check()
                done()
            }
        }
        store.execute(q)
        store.enableBackgroundDelivery(for: hrv, frequency: .immediate) { _, _ in }
        query = q
    }

    private func registerCategory() {
        let now = UNNotificationAction(identifier: "now", title: NW.t("Now"), options: [.foreground])
        let later = UNNotificationAction(identifier: "later", title: NW.t("Later"), options: [])
        UNUserNotificationCenter.current().setNotificationCategories(
            [UNNotificationCategory(identifier: Self.category, actions: [now, later], intentIdentifiers: [], options: [])])
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// New HRV sample ≥25 % under the 14-day normal, made in the last 15 minutes,
    /// while still (pulse within 15 of resting) and not during a workout.
    private func check() async {
        guard UserDefaults.standard.bool(forKey: Self.enabledKey), !WorkoutManager.shared.isActive else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        guard hour >= 8 && hour < 22 else { return }
        let dayKey = "noopBreathNudgeDay", countKey = "noopBreathNudgeCount"
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        if UserDefaults.standard.double(forKey: dayKey) != today {
            UserDefaults.standard.set(today, forKey: dayKey); UserDefaults.standard.set(0, forKey: countKey)
        }
        guard UserDefaults.standard.integer(forKey: countKey) < 2 else { return }

        guard let latest = await latestSample(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli)),
              latest.date > Date().addingTimeInterval(-15 * 60),
              let normal = await average(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), days: 14),
              latest.value <= normal * 0.75 else { return }
        let bpm = HKUnit.count().unitDivided(by: .minute())
        if let hr = await latestSample(.heartRate, unit: bpm), let rest = await latestSample(.restingHeartRate, unit: bpm),
           hr.value > rest.value + 15 { return }

        // Backlog NC 26 A (Emin, Dec 26): a drop right after moving is not stress. Not sent if you walked
        // (300+ steps), trained or were driving in the last 30 minutes.
        if await movedRecently() { return }

        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: countKey) + 1, forKey: countKey)
        let c = UNMutableNotificationContent()
        c.title = NW.t("1 min breathing?")
        c.body = NW.t("Your heart recovery dropped")
        c.categoryIdentifier = Self.category
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: "paya.breath.\(Int(Date().timeIntervalSince1970))", content: c, trigger: nil))
    }

    /// "Later" = ask again in one hour (does not count toward the daily 2).
    static func snooze() {
        let c = UNMutableNotificationContent()
        c.title = NW.t("1 min breathing?")
        c.categoryIdentifier = category
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "paya.breath.snooze", content: c,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)))
    }

    private func latestSample(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> (value: Double, date: Date)? {
        await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: HKQuantityType(id), predicate: nil, limit: 1,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, s, _ in
                guard let x = s?.first as? HKQuantitySample else { cont.resume(returning: nil); return }
                cont.resume(returning: (x.quantity.doubleValue(for: unit), x.endDate))
            }
            store.execute(q)
        }
    }

    private func movedRecently() async -> Bool {
        let since = Date().addingTimeInterval(-30 * 60)
        let steps: Double = await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(quantityType: HKQuantityType(.stepCount),
                                      quantitySamplePredicate: HKQuery.predicateForSamples(withStart: since, end: Date()),
                                      options: .cumulativeSum) { _, st, _ in
                cont.resume(returning: st?.sumQuantity()?.doubleValue(for: .count()) ?? 0)
            }
            store.execute(q)
        }
        if steps >= 300 { return true }
        let workout: Bool = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: HKObjectType.workoutType(),
                                  predicate: HKQuery.predicateForSamples(withStart: since, end: nil, options: []),
                                  limit: 1, sortDescriptors: nil) { _, s, _ in
                cont.resume(returning: !(s ?? []).isEmpty)
            }
            store.execute(q)
        }
        if workout { return true }
        guard CMMotionActivityManager.isActivityAvailable(),
              CMMotionActivityManager.authorizationStatus() == .authorized else { return false }
        let manager = CMMotionActivityManager()
        return await withCheckedContinuation { cont in
            manager.queryActivityStarting(from: since, to: Date(), to: OperationQueue()) { acts, _ in
                _ = manager
                cont.resume(returning: (acts ?? []).contains { $0.automotive && $0.confidence != .low })
            }
        }
    }

    private func average(_ id: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> Double? {
        let from = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        return await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(quantityType: HKQuantityType(id),
                                      quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: Date()),
                                      options: .discreteAverage) { _, st, _ in
                cont.resume(returning: st?.averageQuantity()?.doubleValue(for: unit))
            }
            store.execute(q)
        }
    }
}

/// Toggle for the nudge (watch settings or the Breathe page). Off by default.
struct StressNudgeToggle: View {
    @AppStorage(StressBreathNudge.enabledKey) private var on = false
    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(NW.t("Breathing nudges"))
                Text(NW.t("Max 2 a day · quiet 22–08")).font(.footnote).foregroundColor(.secondary)
            }
        }
        .onChange(of: on) { _, v in if v { StressBreathNudge.shared.start() } else { StressBreathNudge.shared.stop() } }
    }
}
