import SwiftUI
import WatchKit
import CoreMotion

// MARK: - Smart alarm (watch side)
//
// WHAT watchOS ALLOWS (read before changing anything here):
//  1. A WKExtendedRuntimeSession of the "smart alarm" type (Info.plist
//     WKBackgroundModes = "smart-alarm") may be SCHEDULED with
//     `session.start(at:)`. The call must be made while the watch app is in
//     the FOREGROUND, so the user has to open Paya on the watch before bed and
//     tap "Arm alarm". There is no way to arm it from the iPhone or in the
//     background.
//  2. When the scheduled time arrives, watchOS launches the app in the
//     background and runs the session for up to about 30 minutes. That is why
//     the wake-up window is capped at 30 minutes.
//  3. During the session the app may call `notifyUser(hapticType:repeatHandler:)`,
//     which taps the wrist even when the screen is off. It is a haptic alarm,
//     not a sound alarm.
//  4. The OS can end a session early (battery, user turns off, Sleep Focus
//     rules). We cannot detect that ahead of time. This is why the iPhone
//     ALWAYS keeps a notification at the latest wake time (see
//     Paya/SmartAlarmSettings.swift); the watch alarm is a bonus on top.
//  5. There is no public API that gives a LIVE sleep stage to a third-party
//     app. HealthKit sleep stages are written after the fact. So "light
//     sleep" here is a simple, honest proxy: wrist movement from the
//     accelerometer. Two or more restless 5-second spells within about 30
//     seconds is treated as light sleep. This is actigraphy, not a medical
//     measurement. Heart rate is NOT used (it needs a workout session).
//  6. Not verified on a device in this repo (no compiler here). Whether the
//     accelerometer keeps delivering while the screen is off inside a smart
//     alarm session must be checked on a real watch. If it does not, the
//     alarm simply rings at the wake time. It can never ring later than that.

@MainActor
@Observable
final class SmartAlarmSession: NSObject {
    static let shared = SmartAlarmSession()

    enum AlarmState: Equatable {
        case idle
        case armed        // scheduled with start(at:), waiting for the window
        case listening    // inside the window, watching movement
        case ringing
    }

    private(set) var state: AlarmState = .idle
    private(set) var wakeDate: Date?
    private(set) var windowStart: Date?
    private(set) var firedByLightSleep = false
    /// Settings mirrored from the phone (same keys as the phone's UserDefaults).
    private(set) var isEnabled = false
    private(set) var wakeMinutes = 7 * 60
    private(set) var windowMinutes = 20

    private var session: WKExtendedRuntimeSession?
    private let motion = CMMotionManager()
    private var deadlineTask: Task<Void, Never>?
    private var ringTask: Task<Void, Never>?

    // Movement analysis state.
    private var lastMagnitude: Double?
    private var epochStart = Date()
    private var epochDeltaSum = 0.0
    private var epochSamples = 0
    private var recentEpochs: [Bool] = []   // true = restless
    private var listeningSince = Date()

    nonisolated private static let enabledKey = "paya_smartalarm_enabled"
    nonisolated private static let wakeKey = "paya_smartalarm_wake_minutes"
    nonisolated private static let windowKey = "paya_smartalarm_window_min"
    /// Dec 27: the phone's "use watch" switch. Off = the phone rings at the window start, the watch stays out.
    nonisolated private static let assistKey = "paya_smartalarm_watch_assist"

    private override init() {
        super.init()
        reloadSettings()
    }

    // MARK: Settings from the phone

    /// Called from WatchConnectivityManager.didReceiveUserInfo (any thread).
    nonisolated static func store(settings info: [String: Any]) {
        let d = UserDefaults.standard
        if let on = info["enabled"] as? Bool { d.set(on, forKey: enabledKey) }
        if let w = info["wakeMinutes"] as? Int { d.set(w, forKey: wakeKey) }
        if let m = info["windowMinutes"] as? Int { d.set(m, forKey: windowKey) }
        if let a = info["watchAssist"] as? Bool { d.set(a, forKey: assistKey) }
    }

    func reloadSettings() {
        let d = UserDefaults.standard
        // Dec 27: the watch only listens when the phone asked it to (was ignored before).
        let assist = d.object(forKey: Self.assistKey) as? Bool ?? true
        isEnabled = d.bool(forKey: Self.enabledKey) && assist
        wakeMinutes = d.object(forKey: Self.wakeKey) as? Int ?? 7 * 60
        let w = d.object(forKey: Self.windowKey) as? Int ?? 20
        windowMinutes = min(30, max(5, w))
        // Phone turned the alarm off while armed: disarm.
        if !isEnabled && state != .idle { disarm() }
    }

    // MARK: Arm / disarm (call from the foreground only)

    func arm() {
        reloadSettings()
        guard isEnabled else { return }
        disarm()

        let now = Date()
        var comps = DateComponents()
        comps.hour = wakeMinutes / 60
        comps.minute = wakeMinutes % 60
        guard let wake = Calendar.current.nextDate(after: now, matching: comps, matchingPolicy: .nextTime) else { return }
        let start = wake.addingTimeInterval(-Double(windowMinutes) * 60)

        let s = WKExtendedRuntimeSession()
        s.delegate = self
        session = s
        wakeDate = wake
        windowStart = start

        if start > now.addingTimeInterval(5) {
            s.start(at: start)        // smart-alarm sessions only; foreground only
        } else {
            s.start()                 // already inside the window
        }
        state = .armed
        scheduleDeadline(at: wake)
    }

    func disarm() {
        deadlineTask?.cancel(); deadlineTask = nil
        ringTask?.cancel(); ringTask = nil
        stopMotion()
        if let s = session, s.state == .running || s.state == .scheduled { s.invalidate() }
        session = nil
        wakeDate = nil
        windowStart = nil
        state = .idle
    }

    /// User tapped Stop while ringing.
    func stopRinging() { disarm() }

    // MARK: Session callbacks (hopped to the main actor)

    fileprivate func sessionDidStart() {
        guard state == .armed || state == .listening else { return }
        state = .listening
        listeningSince = Date()
        recentEpochs = []
        lastMagnitude = nil
        epochStart = Date(); epochDeltaSum = 0; epochSamples = 0
        startMotion()
    }

    fileprivate func sessionWillExpire() {
        // Out of time: ring now rather than risk being late.
        if state == .listening || state == .armed { fire(byLightSleep: false) }
    }

    fileprivate func sessionInvalidated() {
        // If the OS ended the session early we cannot ring from here;
        // the iPhone notification at the wake time is the safety net.
        stopMotion()
        if state == .listening || state == .armed {
            // Keep the deadline task: it plays the haptic if the app is still alive.
        }
    }

    // MARK: Hard deadline (never later than the wake time)

    private func scheduleDeadline(at wake: Date) {
        deadlineTask?.cancel()
        deadlineTask = Task { @MainActor [weak self] in
            let wait = max(0, wake.timeIntervalSinceNow)
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            if self.state == .armed || self.state == .listening { self.fire(byLightSleep: false) }
        }
    }

    // MARK: Light-sleep proxy from wrist motion

    private func startMotion() {
        guard motion.isAccelerometerAvailable, !motion.isAccelerometerActive else { return }
        motion.accelerometerUpdateInterval = 0.2   // 5 Hz is plenty for stirring
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.ingest(data.acceleration) }
        }
    }

    private func stopMotion() {
        if motion.isAccelerometerActive { motion.stopAccelerometerUpdates() }
    }

    private func ingest(_ a: CMAcceleration) {
        guard state == .listening else { return }
        let now = Date()
        if let wake = wakeDate, now >= wake { fire(byLightSleep: false); return }

        let mag = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        if let last = lastMagnitude {
            epochDeltaSum += abs(mag - last)
            epochSamples += 1
        }
        lastMagnitude = mag

        // Close a 5-second epoch.
        guard now.timeIntervalSince(epochStart) >= 5 else { return }
        let mean = epochSamples > 0 ? epochDeltaSum / Double(epochSamples) : 0
        let restless = mean > 0.015   // in g; a still wrist on a mattress is well under this
        epochStart = now; epochDeltaSum = 0; epochSamples = 0
        recentEpochs.append(restless)
        if recentEpochs.count > 6 { recentEpochs.removeFirst(recentEpochs.count - 6) }

        // Settle for the first minute, then: 2 restless epochs in the last 30 s.
        let settled = now.timeIntervalSince(listeningSince) > 60
        if settled, recentEpochs.filter({ $0 }).count >= 2 { fire(byLightSleep: true) }
    }

    // MARK: Ring

    private func fire(byLightSleep: Bool) {
        guard state != .ringing else { return }
        deadlineTask?.cancel(); deadlineTask = nil
        stopMotion()
        firedByLightSleep = byLightSleep
        state = .ringing
        ringTask?.cancel()
        ringTask = Task { @MainActor [weak self] in
            var count = 0
            while !Task.isCancelled, count < 45 {   // about 3 minutes of taps
                guard let self else { return }
                if let s = self.session, s.state == .running {
                    // Works with the screen off. repeatHandler nil = one tap; we repeat ourselves.
                    s.notifyUser(hapticType: .notification, repeatHandler: nil)
                }
                // Plays when the app is in the foreground.
                WKInterfaceDevice.current().play(.notification)
                count += 1
                try? await Task.sleep(for: .seconds(4))
            }
            guard !Task.isCancelled, let self else { return }
            self.disarm()
        }
    }
}

// MARK: - WKExtendedRuntimeSessionDelegate

extension SmartAlarmSession: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor in SmartAlarmSession.shared.sessionDidStart() }
    }

    nonisolated func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor in SmartAlarmSession.shared.sessionWillExpire() }
    }

    nonisolated func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession,
                                            didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                            error: Error?) {
        Task { @MainActor in SmartAlarmSession.shared.sessionInvalidated() }
    }
}

// MARK: - Screen
// Emin's watch pick 13A "Siferblat" (Dec 23): a 12-hour dial with the wake-up
// window drawn as an arc and the latest wake time in the middle. Same four states
// and the same actions as before: off, ready (Arm), armed (Cancel), ringing (Stop).

struct SmartAlarmView: View {
    @State private var alarm = SmartAlarmSession.shared

    private func timeText(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    private var wakeText: String {
        var c = DateComponents()
        c.hour = alarm.wakeMinutes / 60
        c.minute = alarm.wakeMinutes % 60
        return Calendar.current.date(from: c).map(timeText) ?? ""
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "alarm.fill")
                        .accessibilityHidden(true)
                    Text(String(localized: "Smart alarm"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(WatchPulse.aiText)

                if !alarm.isEnabled {
                    offView
                } else {
                    switch alarm.state {
                    case .idle:
                        dial(stateText: String(localized: "latest"), stateIcon: nil, color: WatchPulse.ai)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(String(localized: "Wake by \(wakeText)")))
                        Text(String(localized: "Last \(alarm.windowMinutes) min · light moment"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(WatchPulse.textSecondary)
                            .multilineTextAlignment(.center)
                        Button {
                            alarm.arm()
                        } label: {
                            Text(String(localized: "Arm alarm"))
                        }
                        .buttonStyle(.payaWatch(WatchPulse.ai))
                        .accessibilityHint(Text(String(localized: "Buzzes at a light moment in the last \(alarm.windowMinutes) min, never later.")))
                    case .armed, .listening:
                        dial(stateText: String(localized: "Armed"), stateIcon: "checkmark", color: WatchPulse.positive)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(String(localized: "Armed for \(wakeText)")))
                        Text(String(localized: "Keep the watch on"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(WatchPulse.textSecondary)
                            .multilineTextAlignment(.center)
                        Button {
                            alarm.disarm()
                        } label: {
                            Text(String(localized: "Cancel alarm"))
                        }
                        .buttonStyle(.payaWatch(Color.white, filled: false))
                    case .ringing:
                        ZStack {
                            Circle()
                                .fill(WatchPulse.ai.opacity(0.22))
                            Image(systemName: "alarm.waves.left.and.right.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(WatchPulse.aiText)
                        }
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                        VStack(spacing: 2) {
                            Text(String(localized: "Good morning."))
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(WatchPulse.textPrimary)
                                .multilineTextAlignment(.center)
                            if alarm.firedByLightSleep {
                                Text(String(localized: "A light moment"))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(WatchPulse.aiText)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        Button {
                            alarm.stopRinging()
                        } label: {
                            Text(String(localized: "Stop"))
                        }
                        .buttonStyle(.payaWatch(WatchPulse.ai, height: 48))
                    }
                }

                Text(String(localized: "Estimate · not medical"))
                    .font(.system(size: 13))
                    .foregroundStyle(WatchPulse.textTertiary)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel(Text(String(localized: "Estimate from wrist movement, not medical.")))
            }
            .padding(.horizontal, 6)
        }
        .onAppear { alarm.reloadSettings() }
    }

    // MARK: Off

    private var offView: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(WatchPulse.surfaceElevated)
                Image(systemName: "alarm")
                    .font(.system(size: 22))
                    .foregroundStyle(WatchPulse.textTertiary)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            Text(String(localized: "Off"))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(WatchPulse.textPrimary)
            Text(String(localized: "Paya on iPhone: Health → Sleep"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(WatchPulse.textSecondary)
                .multilineTextAlignment(.center)
                .accessibilityLabel(Text(String(localized: "Turn it on in Paya on your iPhone: Health, Sleep.")))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Dial

    /// 12-hour dial: 12 ticks, the wake-up window as an arc ending at the wake time,
    /// the wake time and a short state word in the middle.
    private func dial(stateText: String, stateIcon: String?, color: Color) -> some View {
        let size: CGFloat = 104
        let wake = alarm.wakeMinutes
        let window = max(1, alarm.windowMinutes)
        let startMinutes = ((wake - window) % 1440 + 1440) % 1440
        let startDegrees = Double(startMinutes % 720) / 720 * 360
        let span = Double(window) / 720
        return ZStack {
            Circle()
                .stroke(WatchPulse.surfaceElevated, lineWidth: 7)
                .padding(8)
            ForEach(0..<12, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(0.3))
                    .frame(width: 2, height: 4)
                    .offset(y: -size / 2 + 3)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
            Circle()
                .trim(from: 0, to: span)
                .stroke(color, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90 + startDegrees))
                .padding(8)
            VStack(spacing: 0) {
                Text(wakeText)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(WatchPulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 2) {
                    if let stateIcon {
                        Image(systemName: stateIcon)
                    }
                    Text(stateText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WatchPulse.text(on: color))
            }
            .padding(.horizontal, 16)
        }
        .frame(width: size, height: size)
    }
}
