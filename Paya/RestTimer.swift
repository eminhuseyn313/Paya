import SwiftUI
import AudioToolbox
import UserNotifications

// MARK: - Rest Timer Manager
// Singleton observable that drives the floating timer overlay.
// Any view can start/stop/skip the timer from anywhere in the app.

@MainActor
@Observable
class RestTimerManager {

    static let shared = RestTimerManager()

    var isActive: Bool = false
    var secondsRemaining: Int = 0
    var totalSeconds: Int = 0
    var exerciseName: String = ""
    var sessionColor: Color = .blue

    var peakBPM: Int? = nil

    /// Wall-clock deadline when rest ends — the source of truth for
    /// `secondsRemaining`. Using a fixed point in time instead of a
    /// decrementing counter means the timer stays correct even when
    /// iOS suspends the Task.sleep loop in the background. On
    /// foreground return, `recalculateFromWallClock()` snaps the
    /// display back to real remaining time.
    private var restEndDate: Date? = nil

    /// The exact wall-clock deadline, shared with every other surface (watch,
    /// Live Activity, notification) so they all count down to the same instant.
    var deadline: Date? { restEndDate }

    /// Posted whenever the deadline changes (start, +/-, skip, stop) so the
    /// watch and Live Activity are re-pushed — before, only starting a set
    /// pushed, so adding 15s or skipping left them counting the old time.
    static let didChange = Notification.Name("payaRestTimerDidChange")
    private func announceChange() {
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    private var tickTask: Task<Void, Never>?
    private var foregroundObserver: Any? = nil
    private var hasWarned: Bool = false
    private var hasFinished: Bool = false
    private var notificationScheduled: Bool = false

    private static let pendingNotificationId = "rest_timer_pending"

    // MARK: Start

    /// `profile` is optional so existing call sites keep working without
    /// changes — pass it to also schedule a local push for when rest ends,
    /// which matters if the app gets backgrounded mid-rest (the in-app
    /// countdown's Task.sleep loop isn't guaranteed to keep ticking once
    /// suspended, so this is the reliable fallback, not the primary path).
    func start(
        seconds: Int,
        exerciseName: String,
        sessionColor: Color,
        profile: UserProfile? = nil,
        exerciseId: String = "",
        exerciseIsHeavy: Bool? = nil,
        lastSetRPE: Int? = nil
    ) {
        // Record rest from the previous timer before starting a new one
        if isActive && !currentExerciseId.isEmpty {
            recordRestDuration(exerciseId: currentExerciseId)
        }
        stop()
        self.totalSeconds = seconds
        self.secondsRemaining = seconds
        self.restEndDate = Date().addingTimeInterval(Double(seconds))
        self.exerciseName = exerciseName
        self.sessionColor = sessionColor
        self.currentExerciseId = exerciseId
        self.isActive = true
        self.hasWarned = false
        self.hasFinished = false
        self.peakBPM = LiveHRManager.shared.currentBPM
        SmartRestCoach.shared.begin(plannedSeconds: seconds, profile: profile,
                                    exerciseIsHeavy: exerciseIsHeavy,
                                    lastSetRPE: (lastSetRPE ?? 0) > 0 ? lastSetRPE : nil)

        notificationScheduled = false
        if let profile, NotificationManager.shared.isCategoryEnabled(.restTimer, profile: profile) {
            notificationScheduled = true
            scheduleCompletionNotification(in: seconds, exerciseName: exerciseName)
        }

        // Listen for foreground return so we can snap the countdown
        // back to wall-clock truth after iOS suspended our tick loop.
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let s = self else { return }
            Task { @MainActor in
                s.recalculateFromWallClock()
            }
        }

        // A structured Task loop instead of Timer — the closure is
        // @MainActor from creation, so there's no captured-self-in-
        // concurrently-executing-code warning under Swift 6 strict
        // concurrency the way a Timer's non-isolated callback produces.
        tickTask = Task { @MainActor [weak self] in
            while let self, self.isActive, !self.hasFinished {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self.recalculateFromWallClock()
            }
        }
        announceChange()
    }

    private func scheduleCompletionNotification(in seconds: Int, exerciseName: String) {
        // Backlog NC 7 A (Emin, Dec 26): when the Paya workout is open on the Watch, only the Watch taps
        // (it already counts down and taps at 3-2-1-0); the phone stays silent, so you never get two.
        if WatchSessionManager.shared.isWatchReachable { return }
        let content = UNMutableNotificationContent()
        content.title = NCopy.t("Rest is over", "İstirahət bitdi")
        content.body = NCopy.f("Next set: %@", "Növbəti set: %@", exerciseName)
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["destination": NotificationDestination.train.rawValue]
        content.categoryIdentifier = "REST_TIMER"
        // Fire at the exact wall-clock deadline the in-app timer, Live Activity and
        // Watch use, so every surface shows the same moment.
        let fireIn = max(1, restEndDate?.timeIntervalSinceNow ?? Double(seconds))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireIn, repeats: false)
        let request = UNNotificationRequest(identifier: Self.pendingNotificationId, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)

        // Also schedule a heads-up at 10s remaining so the user knows
        // rest is almost over — even if the app is backgrounded, they
        // get a countdown cue.
        if seconds > 15 {
            let headsUpContent = UNMutableNotificationContent()
            headsUpContent.title = NCopy.t("10 s left", "10 san qaldı")
            headsUpContent.body = NCopy.f("%@ · get ready", "%@ · hazırlaş", exerciseName)
            headsUpContent.sound = .default
            headsUpContent.interruptionLevel = .timeSensitive
            headsUpContent.userInfo = ["destination": NotificationDestination.train.rawValue]
            let headsUpTrigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, fireIn - 10),
                repeats: false
            )
            let headsUpRequest = UNNotificationRequest(
                identifier: Self.pendingNotificationId + "_headsup",
                content: headsUpContent,
                trigger: headsUpTrigger
            )
            UNUserNotificationCenter.current().add(headsUpRequest)
        }
    }

    private func cancelPendingNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.pendingNotificationId, Self.pendingNotificationId + "_headsup"]
        )
        // Also remove any delivered rest notifications so they don't stack
        UNUserNotificationCenter.current().removeDeliveredNotifications(
            withIdentifiers: [Self.pendingNotificationId, Self.pendingNotificationId + "_headsup"]
        )
    }

    // MARK: Wall-clock recalculation
    //
    // Instead of decrementing a counter each tick (which freezes when
    // iOS suspends the Task.sleep loop in background), we always
    // derive `secondsRemaining` from the fixed `restEndDate` minus
    // the current wall-clock time. This is called on every tick AND
    // on `UIApplication.willEnterForegroundNotification`, so the
    // display snaps to the correct value the instant the user opens
    // the app — no stale "1:15" while the notification correctly
    // said "10s left".

    private func recalculateFromWallClock() {
        // Update peak HR tracking
        if let current = LiveHRManager.shared.currentBPM {
            if let peak = peakBPM {
                if current > peak { peakBPM = current }
            } else {
                peakBPM = current
            }
        }

        guard let endDate = restEndDate else {
            finish()
            return
        }

        let remaining = Int(ceil(endDate.timeIntervalSinceNow))
        secondsRemaining = max(0, remaining)

        if secondsRemaining <= 10 && !hasWarned {
            hasWarned = true
            Haptics.medium()
        }

        if secondsRemaining == 0 {
            finish()
        }
    }

    // MARK: Finish

    private func finish() {
        guard !hasFinished else { return }
        hasFinished = true
        // Record that the user took the full rest period
        if !currentExerciseId.isEmpty {
            recordRestDuration(exerciseId: currentExerciseId)
        }
        cancelPendingNotification()
        AudioServicesPlaySystemSound(1322)
        VoiceCoach.shared.restOver()   // backlog W3 B (only if "İstirahət bitəndə" is on)
        Haptics.success()
        let strong = UIImpactFeedbackGenerator(style: .heavy)
        strong.impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { strong.impactOccurred() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { strong.impactOccurred() }

        // Auto-dismiss after 5 seconds — the "Ready for next set / Go"
        // message stays visible long enough to see, then clears itself
        // so the timer bar doesn't linger indefinitely.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            guard let self, self.hasFinished, self.isActive else { return }
            self.stop(keepSmartCoach: true)
        }
    }

    // MARK: Stop / Skip

    func stop(keepSmartCoach: Bool = false) {
        // After a natural finish the coach keeps watching (for the "overdue" state)
        // until the next rest starts or the user taps "Start next set".
        if !keepSmartCoach { SmartRestCoach.shared.end() }
        tickTask?.cancel()
        tickTask = nil
        if let obs = foregroundObserver {
            NotificationCenter.default.removeObserver(obs)
            foregroundObserver = nil
        }
        isActive = false
        secondsRemaining = 0
        totalSeconds = 0
        restEndDate = nil
        peakBPM = nil
        cancelPendingNotification()
        announceChange()
    }

    func skip() {
        Haptics.light()
        // Record the rest the user actually took before skipping
        if !exerciseName.isEmpty {
            recordRestDuration(exerciseId: currentExerciseId)
        }
        stop()
    }

    /// The exercise ID currently being rested for — set on start.
    private(set) var currentExerciseId: String = ""

    // MARK: Adjust

    func add(_ delta: Int) {
        // Shift the wall-clock deadline by the same delta
        if let end = restEndDate {
            restEndDate = end.addingTimeInterval(Double(delta))
        }
        secondsRemaining = max(0, secondsRemaining + delta)
        totalSeconds = max(totalSeconds, secondsRemaining)
        Haptics.light()
        if notificationScheduled {
            cancelPendingNotification()
            scheduleCompletionNotification(in: secondsRemaining, exerciseName: exerciseName)
        }
        announceChange()
    }

    // MARK: - Smart Rest Recommendation
    //
    // Evidence-based rest duration informed by:
    // - Schoenfeld et al. (2016): 3-min rest between sets produces
    //   greater hypertrophy and strength gains than 1-min rest.
    // - de Salles et al. (2009) meta-analysis: 2–5 min for compound
    //   multi-joint, 1–2 min for isolation single-joint.
    // - Grgic et al. (2017): longer rest = more volume = more gains;
    //   the rest period is a ceiling on performance recovery.
    //
    // The smart recommendation adjusts the base rest using:
    //   1. Previous session average rest for this specific exercise
    //      (what the user actually chose last time — the best signal)
    //   2. Current HR: if HR is still elevated (>75% of peak drop
    //      hasn't occurred), extend rest
    //   3. Set difficulty: heavier weight or higher RPE → more rest

    /// Tracks rest durations the user actually takes per exercise.
    /// Keyed by exercise ID → array of durations (seconds the timer ran
    /// before they skipped or it completed).
    private(set) var restHistory: [String: [Int]] = [:]

    /// Call when rest ends (skip or natural completion) to record what
    /// rest the user actually took for the exercise.
    func recordRestDuration(exerciseId: String) {
        let elapsed = totalSeconds - secondsRemaining
        guard elapsed > 5 else { return } // ignore accidental instant skips
        var history = restHistory[exerciseId] ?? []
        history.append(elapsed)
        if history.count > 10 { history.removeFirst() }
        restHistory[exerciseId] = history
    }

    /// Who is resting — used to personalise rest length.
    ///  • Age: recovery between sets slows with age, so +15 s from 50, +30 s from 60
    ///    (heuristic; older lifters tolerate and often need longer rests).
    ///  • Sex: women typically fatigue less and recover faster between sets
    ///    (Hunter 2014, "Sex differences in human fatigability") → −10 %.
    ///  • Relative load: a set heavier than ~1.5× bodyweight on a compound lift is
    ///    high-intensity work that needs longer rest (Willardson 2006;
    ///    Schoenfeld 2016) → +15 s.
    struct Personalization {
        var age: Int
        var isFemale: Bool
        var bodyWeightKg: Double
    }

    static func personalization(from profile: UserProfile?) -> Personalization? {
        guard let profile else { return nil }
        return Personalization(age: profile.age,
                               isFemale: profile.sexRaw.lowercased().hasPrefix("f"),
                               bodyWeightKg: profile.currentWeightKg)
    }

    /// Smart rest for this exercise based on history, HR, and effort.
    static func smartRest(
        for exercise: ExerciseDefinition,
        history: [Int]? = nil,
        currentHR: Int? = nil,
        peakHR: Int? = nil,
        lastSetRPE: Int = 0,
        lastSetWeightKg: Double = 0,
        personal: Personalization? = nil
    ) -> Int {
        // Base: exercise-type default
        var rest = defaultRest(for: exercise)

        // Override with user's own average if we have history
        if let history, !history.isEmpty {
            let avg = history.reduce(0, +) / history.count
            // Use their average but clamp within ±30s of base to
            // prevent wildly short/long values
            rest = min(rest + 30, max(rest - 30, avg))
        }

        // HR-based extension: if current HR > 70% of peak,
        // cardiovascular recovery hasn't caught up — add time
        if let current = currentHR, let peak = peakHR, peak > 100 {
            let recoveryPct = Double(peak - current) / Double(peak - 60)
            if recoveryPct < 0.5 {
                rest += 30   // still very elevated
            } else if recoveryPct < 0.7 {
                rest += 15   // partially recovered
            }
        }

        // RPE-based: RPE 9-10 → add rest for neural recovery
        if lastSetRPE >= 9 {
            rest += 30
        } else if lastSetRPE >= 8 {
            rest += 15
        }

        // Heavy set bonus (>80% of exercise start weight suggests
        // strength-biased work needing more recovery)
        if exercise.startWeightKg > 0 && lastSetWeightKg > exercise.startWeightKg * 1.3 {
            rest += 15
        }

        if let p = personal {
            if p.age >= 60 { rest += 30 } else if p.age >= 50 { rest += 15 }
            if p.isFemale { rest = Int(Double(rest) * 0.9) }
            if exercise.type == .compound, p.bodyWeightKg > 0,
               lastSetWeightKg >= p.bodyWeightKg * 1.5 { rest += 15 }
        }

        return min(300, max(30, rest)) // clamp 30s–5min
    }

    // MARK: Defaults (fallback when no smart data available)

    static func defaultRest(for exercise: ExerciseDefinition) -> Int {
        let mg = exercise.muscleGroup.lowercased()
        switch exercise.type {
        case .compound:
            let heavy = mg.contains("quad") || mg.contains("glute")
                || mg.contains("hamstring") || mg.contains("back")
            return heavy ? 180 : 120
        case .isolation:
            let small = mg.contains("bicep") || mg.contains("tricep")
                || mg.contains("forearm") || mg.contains("calf")
                || mg.contains("calves") || mg.contains("ab")
            return small ? 60 : 90
        }
    }
}

// MARK: - Rest Timer Floating Bar
//
// Redesigned for readability on all screen widths. The original layout
// crammed 6 elements into one HStack (icon, label, HR pill, −15s, +15s,
// dismiss), causing text truncation and hyphenation on smaller phones.
//
// New layout: two clean rows.
//   Row 1: large countdown + HR badge + dismiss
//   Row 2: adjust buttons + peak/now recovery info

struct RestTimerBar: View {

    @Bindable var manager: RestTimerManager
    var hr: LiveHRManager = .shared

    var progress: Double {
        guard manager.totalSeconds > 0 else { return 0 }
        return 1.0 - Double(manager.secondsRemaining) / Double(manager.totalSeconds)
    }

    var timeText: String {
        let mins = manager.secondsRemaining / 60
        let secs = manager.secondsRemaining % 60
        return mins > 0
            ? String(format: "%d:%02d", mins, secs)
            : "\(secs)s"
    }

    var displayColor: Color {
        if manager.secondsRemaining == 0 { return Pulse.positive }
        if manager.secondsRemaining <= 10 { return Pulse.warning }
        return manager.sessionColor
    }

    var showHR: Bool { hr.currentBPM != nil }

    var recoveryDrop: Int? {
        guard let peak = manager.peakBPM,
              let current = hr.currentBPM,
              peak > current else { return nil }
        return peak - current
    }

    private var isComplete: Bool { manager.secondsRemaining == 0 }

    var body: some View {
        VStack(spacing: 0) {

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(displayColor.opacity(0.15))
                    Rectangle()
                        .fill(displayColor)
                        .frame(width: geo.size.width * progress)
                        .animation(.linear(duration: 1), value: progress)
                }
            }
            .frame(height: 4)
            .clipShape(RoundedRectangle(cornerRadius: 2))

            // Row 1: status + time + HR + dismiss
            HStack(spacing: 10) {

                // Icon
                ZStack {
                    Circle()
                        .fill(displayColor.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: isComplete ? "checkmark" : "timer")
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(displayColor)
                }

                // Time — the star of the card, always readable
                VStack(alignment: .leading, spacing: 1) {
                    Text(isComplete ? Tr.t("Ready for next set") : Tr.t("Resting"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(1)
                        .fixedSize()
                    Text(isComplete ? "Go" : timeText)
                        .font(.pulse(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundColor(displayColor)
                        .lineLimit(1)
                        .fixedSize()
                }

                Spacer()

                // HR pill (compact)
                if showHR {
                    LiveHRPill(hr: hr)
                }

                // Dismiss
                Button {
                    manager.skip()
                } label: {
                    Image(systemName: "xmark")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(width: 44, height: 44)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Skip rest")
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            // Row 2: adjust buttons + recovery info (only while counting)
            if manager.isActive && !isComplete {
                HStack(spacing: 8) {

                    // Adjust buttons — compact, clear
                    Button { manager.add(-15) } label: {
                        Label("−15", systemImage: "minus")
                            .labelStyle(.titleOnly)
                            .font(.pulse(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundColor(Pulse.textSecondary)
                            .frame(width: 72, height: 52)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Button { manager.add(15) } label: {
                        Label("+15", systemImage: "plus")
                            .labelStyle(.titleOnly)
                            .font(.pulse(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundColor(manager.sessionColor)
                            .frame(width: 72, height: 52)
                            .background(manager.sessionColor.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Spacer()

                    // Peak → Now recovery
                    if let peak = manager.peakBPM, let current = hr.currentBPM {
                        HStack(spacing: 6) {
                            Text("\(peak)")
                                .font(.pulse(.caption).monospacedDigit())
                                .foregroundColor(Pulse.textTertiary)
                            Image(systemName: "arrow.right")
                                .font(.pulse(.micro))
                                .foregroundColor(Pulse.textTertiary)
                            Text("\(current)")
                                .font(.pulse(.caption).monospacedDigit())

                            if let drop = recoveryDrop, drop > 0 {
                                Text("↓\(drop)")
                                    .font(.pulse(.caption).monospacedDigit())
                                    .foregroundColor(Pulse.positive)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
        }
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Pulse.Radius.md)
                .stroke(displayColor.opacity(0.2), lineWidth: 1)
        )
        .shadow(color: displayColor.opacity(0.15), radius: 16, y: 4)
        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
        .padding(.horizontal, 12)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
