import Foundation
import SwiftUI
import UserNotifications

// MARK: - Smart Rest Coach
//
// Glue between RestTimerManager, live HR and RestReadinessEngine. It only ever
// SUGGESTS: it never changes the rest timer or logs anything. Tracking starts
// when a rest starts and continues after the countdown ends (that is how the
// "overdue" state is possible) until the next rest starts, the user taps
// "Start next set", or the safety cap runs out.

@MainActor
@Observable
final class SmartRestCoach {

    static let shared = SmartRestCoach()

    /// UserDefaults key for the Settings toggle ("Smart rest nudges", default on).
    static let enabledKey = "smart_rest_nudges"
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Latest suggestion; nil when not tracking or the feature is off.
    private(set) var advice: RestReadinessEngine.Advice?
    private(set) var isTracking = false
    /// Seconds since this rest began (keeps counting after the countdown ends).
    private(set) var elapsed: Int = 0

    private var startDate = Date()
    private var planned = 0
    private var preSetBPM: Int?
    private var setEndPeakBPM: Int?
    private var nudgeSent = false
    private var heavyExercise: Bool?
    private var lastRPE: Int?
    private var scheduledPlanned = 0
    private var allowNotifications = false
    private var task: Task<Void, Never>?

    private static let overdueNotificationId = "smart_rest_overdue"
    /// Stop tracking this long after the planned rest (safety cap, heuristic).
    private static let trackingCapSeconds = 15 * 60

    // MARK: Lifecycle

    func begin(plannedSeconds: Int, profile: UserProfile?, exerciseIsHeavy: Bool? = nil, lastSetRPE: Int? = nil) {
        end()
        guard Self.isEnabled, plannedSeconds > 0 else { return }
        let now = Date()
        startDate = now
        planned = plannedSeconds
        heavyExercise = exerciseIsHeavy
        lastRPE = lastSetRPE
        nudgeSent = false
        elapsed = 0
        isTracking = true

        // Baseline = lowest HR in the window before the set ended (conservative: a
        // low baseline makes "recovered" harder to reach). Needs >= 5 samples.
        let samples = HRSampleBuffer.shared.recentSamples
        let pre = samples.filter {
            $0.date >= now.addingTimeInterval(-180) && $0.date <= now.addingTimeInterval(-15)
        }.map(\.bpm)
        preSetBPM = pre.count >= 5 ? pre.min() : nil
        setEndPeakBPM = samples.filter { $0.date >= now.addingTimeInterval(-20) }.map(\.bpm).max()
            ?? LiveHRManager.shared.currentBPM

        quietProfile = profile
        allowNotifications = false
        if let profile, NotificationManager.shared.isCategoryEnabled(.restTimer, profile: profile) {
            allowNotifications = true
        }
        scheduleOverdueNotification(profile: profile)

        task = Task { @MainActor [weak self] in
            while let self, self.isTracking {
                self.tick()
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
        }
        tick()
    }

    func end() {
        task?.cancel()
        task = nil
        isTracking = false
        advice = nil
        elapsed = 0
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.overdueNotificationId])
    }

    /// "Start next set" tapped: end the rest (if still counting) and stop tracking.
    func userStartedNextSet() {
        if RestTimerManager.shared.isActive {
            RestTimerManager.shared.skip()   // also ends tracking via stop()
        }
        end()
    }

    // MARK: Tick

    private var currentPlanned: Int {
        let rest = RestTimerManager.shared
        // Follow +/-15 s edits while the countdown is live; frozen afterwards.
        if rest.isActive { planned = max(1, elapsed + rest.secondsRemaining) }
        return planned
    }

    private func tick() {
        elapsed = Int(Date().timeIntervalSince(startDate))
        guard elapsed < currentPlanned + Self.trackingCapSeconds else { end(); return }

        let hr = LiveHRManager.shared
        let now = Date()
        let window = HRSampleBuffer.shared.recentSamples.filter { $0.date >= now.addingTimeInterval(-45) }
        let slope = RestReadinessEngine.slopeBpmPerMin(window.map { ($0.date.timeIntervalSince(now), $0.bpm) })
        // Peak keeps updating during the first seconds of rest (HR often peaks after the set).
        if elapsed < 30, let cur = hr.currentBPM { setEndPeakBPM = max(setEndPeakBPM ?? cur, cur) }

        let result = RestReadinessEngine.evaluate(.init(
            plannedSeconds: currentPlanned,
            elapsedSeconds: elapsed,
            preSetBPM: preSetBPM,
            setEndPeakBPM: setEndPeakBPM,
            currentBPM: hr.currentBPM,
            hrSlopeBpmPerMin: slope,
            lastSetRPE: lastRPE,  // per-set RPE if the user logged one (nil otherwise)
            wristStill: nil,      // watch does not report stillness yet
            exerciseIsHeavy: heavyExercise
        ))
        if advice != result { advice = result }

        // Keep the background overdue notification aligned with +/-15 s edits.
        if currentPlanned != scheduledPlanned { scheduleOverdueNotification(profile: nil) }

        // One gentle nudge per rest, only for an early-ready (that is the new information;
        // the normal planned-rest-over alert already exists).
        if result.state == .ready, result.isEarly, !nudgeSent {
            nudgeSent = true
            fireReadyNudge()
        }
    }

    // MARK: Nudges (max one per rest)

    private func fireReadyNudge() {
        guard Self.isEnabled else { return }
        Haptics.light()
        WatchSessionManager.shared.pushHealth(["restNudgeAt": Date()])
        // Early nudge replaces the overdue notification so a rest never produces two.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.overdueNotificationId])
        if UIApplication.shared.applicationState != .active, allowNotifications, !isQuietNow(Date()) {
            let c = UNMutableNotificationContent()
            c.title = Tr.t("Ready when you are")
            c.body = advice?.reason ?? Tr.t("Heart rate has recovered.")
            c.sound = .default
            c.userInfo = ["destination": NotificationDestination.train.rawValue]
            c.categoryIdentifier = "REST_TIMER"
            UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: Self.overdueNotificationId + "_ready", content: c, trigger: nil)
            )
        }
    }

    /// Scheduled in advance so it still fires if iOS suspends the app mid-rest.
    private func scheduleOverdueNotification(profile: UserProfile?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.overdueNotificationId])
        scheduledPlanned = currentPlanned
        guard Self.isEnabled, allowNotifications, !nudgeSent else { return }
        let fireAt = startDate.addingTimeInterval(Double(RestReadinessEngine.overdueAfterSeconds(plannedSeconds: scheduledPlanned)))
        let delay = fireAt.timeIntervalSinceNow
        guard delay > 1, !isQuietNow(fireAt) else { return }
        let c = UNMutableNotificationContent()
        c.title = Tr.t("Still resting?")
        c.body = Tr.t("You are well past your planned rest. Start your next set when you are ready.")
        c.sound = .default
        c.interruptionLevel = .active
        c.userInfo = ["destination": NotificationDestination.train.rawValue]
        c.categoryIdentifier = "REST_TIMER"
        center.add(UNNotificationRequest(
            identifier: Self.overdueNotificationId, content: c,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
    }

    private func isQuietNow(_ date: Date) -> Bool {
        guard let profile = quietProfile else { return false }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return NotificationManager.shared.isQuietHours(hour: comps.hour ?? 0, minute: comps.minute ?? 0, profile: profile)
    }

    /// Profile captured at begin() so quiet hours are respected even on later re-schedules.
    private var quietProfile: UserProfile?
}

// MARK: - Rest bar hint (phone)

/// Calm one-line suggestion shown under the rest bar. Never blocks or auto-acts.
struct SmartRestHintView: View {
    var coach = SmartRestCoach.shared
    /// Compact = ONE truncated line for the live dock; "Start next set" is replaced by the
    /// dock's own Skip / Log buttons, and the (i) (or a long press) explains the measurement.
    var compact = false
    @State private var showInfo = false

    var body: some View {
        if coach.isTracking, let advice = coach.advice {
            let tint: Color = advice.state == .ready ? Pulse.positive
                : (advice.state == .overdue ? Pulse.warning : Pulse.textTertiary)
            if compact {
                HStack(spacing: 6) {
                    Image(systemName: advice.state == .ready ? "checkmark.circle.fill"
                          : (advice.state == .overdue ? "hourglass" : "waveform.path.ecg"))
                        .font(.pulse(size: 12, weight: .semibold))
                        .foregroundColor(tint)
                    Text(verbatim: compactLine(advice))
                        .font(.pulse(size: 12, weight: .medium))
                        .foregroundColor(advice.state == .keepResting ? Pulse.textSecondary : tint)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 2)
                    Button { showInfo = true } label: {
                        Image(systemName: "info.circle")
                            .font(.pulse(size: 14, weight: .regular))
                            .foregroundColor(Pulse.textTertiary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("How is this measured?")
                }
                .frame(minHeight: 28)
                .contentShape(Rectangle())
                .onLongPressGesture { showInfo = true }
                .sheet(isPresented: $showInfo) { SmartRestInfoSheet() }
            } else {
            HStack(spacing: 8) {
                Image(systemName: advice.state == .ready ? "checkmark.circle.fill"
                      : (advice.state == .overdue ? "hourglass" : "waveform.path.ecg"))
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(tint)
                VStack(alignment: .leading, spacing: 1) {
                    if advice.state != .keepResting {
                        Text(verbatim: advice.state == .ready ? (advice.isEarly ? Tr.t("Ready: HR recovered") : Tr.t("Ready")) : Tr.t("Overdue"))
                            .font(.pulse(size: 12, weight: .bold))
                            .foregroundColor(tint)
                    }
                    Text(verbatim: advice.reason)
                        .font(.pulse(size: 12, weight: .regular))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if advice.state != .keepResting {
                    Button { coach.userStartedNextSet() } label: {
                        Text("Start next set")
                            .font(.pulse(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(tint)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                }
                Button { showInfo = true } label: {
                    Image(systemName: "info.circle")
                        .font(.pulse(size: 14, weight: .regular))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("How is this measured?")
            }
            .padding(.horizontal, 12)
            .background(tint.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .transition(.opacity)
            .animation(.easeOut(duration: 0.2), value: advice)
            .sheet(isPresented: $showInfo) { SmartRestInfoSheet() }
            }
        }
    }

    private func compactLine(_ advice: RestReadinessEngine.Advice) -> String {
        switch advice.state {
        case .keepResting: return advice.reason
        case .ready: return "\(advice.isEarly ? Tr.t("Ready: HR recovered") : Tr.t("Ready")) · \(advice.reason)"
        case .overdue: return "\(Tr.t("Overdue")) · \(advice.reason)"
        }
    }
}

struct SmartRestInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Smart rest is a suggestion, never an order. Your timer keeps running and you decide when to lift.")
                    Text("It compares your planned rest for this lift, the time elapsed, and your heart rate from Apple Watch or a chest strap: how far it has dropped from the end of the set, whether it is back near your pre-set level, and whether it is still falling.")
                    Text("Heart rate shows cardiovascular recovery, which is only weak evidence that your muscles and nervous system are ready. So it can only move the suggestion earlier after a minimum rest (about 90 s for heavy compound lifts, about 60 s for lighter ones) and after most of your planned rest. A very hard last set keeps the full plan.")
                    Text("Longer rests between sets (around 3 minutes versus 1 minute) improved strength and muscle growth in trained men in a study by Schoenfeld and colleagues (2016, Journal of Strength and Conditioning Research). Reviews such as Henselmans and Schoenfeld (2014) point the same way. If you are resting much longer than planned, we nudge you gently, since long gaps stretch a session.")
                    Text("The cut-offs used here are practical rules of thumb, not published thresholds. Without heart rate data, you simply get the plain timer. You can turn the nudges off in Settings.")
                        .foregroundColor(Pulse.textSecondary)
                }
                .font(.pulse(size: 15, weight: .regular))
                .padding(20)
            }
            .navigationTitle("How is this measured?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
