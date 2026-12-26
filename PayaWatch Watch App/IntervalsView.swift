import SwiftUI
import WatchKit

// MARK: - Intervals (silent haptic HIIT timer)
//
// Work / rest rounds felt on the wrist. Time comes from Date arithmetic, not
// from counting timer ticks, so frame skips and a slow main thread never drift.
// Haptics: .start into WORK, .click into REST, .click ticks at 3-2-1, .success at the end.
// Keep-alive: Start also begins an indoor HIIT HKWorkoutSession through
// WorkoutManager (unless the user turns "Record as workout" off, or another
// workout is already running). The session keeps the app alive when the wrist
// drops, so haptics keep firing, and the workout is saved to Health on Stop/Finish.

private struct IntervalPreset: Identifiable, Equatable {
    let work: Int
    let rest: Int
    let rounds: Int
    var id: String { "\(work)-\(rest)-\(rounds)" }
    var label: String { "\(work)/\(rest) × \(rounds)" }
    /// Last round has no rest after it.
    var total: Double { Double(rounds * (work + rest) - rest) }
}

private enum IntervalPhase: Equatable {
    case work, rest, done
}

struct IntervalsView: View {

    private let presets: [IntervalPreset] = [
        IntervalPreset(work: 30, rest: 30, rounds: 8),
        IntervalPreset(work: 40, rest: 20, rounds: 10),
        IntervalPreset(work: 20, rest: 10, rounds: 8)
    ]

    @State private var selected = 0
    @State private var running = false
    @State private var paused = false
    @State private var finished = false
    @State private var accumulated: Double = 0      // seconds elapsed before the current run segment
    @State private var resumedAt = Date()
    @State private var now = Date()
    @State private var lastPhase: IntervalPhase = .work
    @State private var lastRound = 1
    @State private var lastTick = -1
    @State private var ticker: Timer?
    @AppStorage("paya_intervals_record_workout") private var recordWorkout = true
    /// True only when THIS screen started the workout (so it never ends someone else's).
    @State private var ownsWorkout = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var preset: IntervalPreset { presets[min(max(selected, 0), presets.count - 1)] }

    private var elapsed: Double {
        paused || !running ? accumulated : accumulated + now.timeIntervalSince(resumedAt)
    }

    /// Derives phase, round (1-based) and seconds left in the phase from elapsed time.
    private func state(at e: Double) -> (phase: IntervalPhase, round: Int, left: Double) {
        let p = preset
        if e >= p.total { return (.done, p.rounds, 0) }
        let cycle = Double(p.work + p.rest)
        let round = min(Int(e / cycle), p.rounds - 1)
        let within = e - Double(round) * cycle
        if within < Double(p.work) {
            return (.work, round + 1, Double(p.work) - within)
        }
        return (.rest, round + 1, cycle - within)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if running {
                    runningView
                } else if finished {
                    finishedView
                } else {
                    setupView
                }
            }
            .padding(.horizontal, 4)
        }
        .background(WatchPulse.canvas)
        .onDisappear {
            // While recording, the timer and haptics must keep going even when
            // this page scrolls out of view. Without a workout, stop as before.
            if !ownsWorkout { stopTimer() }
        }
    }

    // MARK: Setup
    // Emin's watch pick 12B "Plitələr + raund zolağı" (Dec 23): the three presets as
    // tiles in one row, a ring + round strip while running, the full strip at the end.

    private var setupView: some View {
        VStack(spacing: 8) {
            Text("Intervals")
                .font(.pulse(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.energyText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 4) {
                ForEach(Array(presets.enumerated()), id: \.element.id) { index, p in
                    presetTile(p, isOn: selected == index) { selected = index }
                }
            }

            HStack(spacing: 4) {
                Text("Work · rest · rounds")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "applewatch.radiowaves.left.and.right")
                    .accessibilityHidden(true)
            }
            .font(.pulse(size: 13))
            .foregroundColor(WatchPulse.textSecondary)

            Toggle(isOn: $recordWorkout) {
                Text("Record as workout")
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(WatchPulse.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .tint(WatchPulse.positive)
            .frame(minHeight: 44)

            Button {
                begin()
            } label: {
                Label("Start", systemImage: "play.fill")
            }
            .buttonStyle(.payaWatch(WatchPulse.positive))
        }
        .padding(.top, 4)
    }

    private func presetTile(_ p: IntervalPreset, isOn: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 0) {
                Text("\(p.work)/\(p.rest)")
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(WatchPulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(verbatim: "× \(p.rounds)")
                    .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(isOn ? WatchPulse.positive : WatchPulse.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(shape.fill(isOn ? WatchPulse.positive.opacity(0.16) : WatchPulse.surface))
            .overlay(shape.stroke(isOn ? WatchPulse.positive : .clear, lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(p.label))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// One segment per round: done = green, current = phase colour, still to come = grey.
    private func roundStrip(done: Int, current: Int?, color: Color) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<preset.rounds, id: \.self) { i in
                Capsule()
                    .fill(i < done ? WatchPulse.positive : (i == current ? color : WatchPulse.surfaceElevated))
                    .frame(height: 5)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Running

    private var runningView: some View {
        let s = state(at: elapsed)
        let isWork = s.phase != .rest
        let color = isWork ? WatchPulse.energy : WatchPulse.recovery
        let seconds = Int(s.left.rounded(.up))
        let phaseLength = Double(isWork ? preset.work : preset.rest)
        let phaseDone = phaseLength > 0 ? max(0, min(1, 1 - s.left / phaseLength)) : 1
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: isWork ? "flame.fill" : "pause.circle.fill")
                        .font(.pulse(size: 15, weight: .bold))
                    Text(paused ? String(localized: "Paused") : (isWork ? String(localized: "WORK") : String(localized: "REST")))
                        .font(.pulse(size: 15, weight: .black, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundColor(WatchPulse.text(on: color))
                Spacer(minLength: 4)
                Text("\(s.round)/\(preset.rounds)")
                    .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(WatchPulse.textSecondary)
                    .accessibilityLabel(Text(String(format: String(localized: "Round %d of %d"), s.round, preset.rounds)))
            }

            ZStack {
                Circle()
                    .stroke(color.opacity(0.2), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: phaseDone)
                    .stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(seconds)")
                    .font(.pulse(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(WatchPulse.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: seconds)
            }
            .frame(width: 88, height: 88)

            roundStrip(done: s.round - 1, current: s.round - 1, color: color)

            HStack(spacing: 8) {
                Button {
                    togglePause()
                } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(.payaWatch(color, filled: false))
                .accessibilityLabel(paused ? Text("Resume") : Text("Pause"))

                Button {
                    stopAll()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(.payaWatch(Color.white, filled: false))
                .accessibilityLabel(Text("Stop"))
            }
            .padding(.top, 2)

            if ownsWorkout {
                Label("Recording as a workout", systemImage: "heart.fill")
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(WatchPulse.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 2)
        .background(alignment: .top) {
            LinearGradient(colors: [color.opacity(0.3), color.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 90)
                .padding(.horizontal, -8)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Finished

    private var finishedView: some View {
        VStack(spacing: 6) {
            Text("\(preset.rounds)/\(preset.rounds)")
                .font(.pulse(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.positive)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            roundStrip(done: preset.rounds, current: nil, color: WatchPulse.positive)
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(WatchPulse.positive)
                    .accessibilityHidden(true)
                Text("Well done")
                    .foregroundColor(WatchPulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.pulse(size: 17, weight: .bold, design: .rounded))
            .padding(.top, 2)
            Text(String(format: String(localized: "%d rounds complete"), preset.rounds))
                .font(.pulse(size: 13))
                .foregroundColor(WatchPulse.textSecondary)
            Button {
                finished = false
            } label: {
                Text("Done")
            }
            .buttonStyle(.payaWatch(WatchPulse.positive))
            .padding(.top, 2)
        }
        .padding(.top, 8)
    }

    // MARK: Logic

    private func begin() {
        accumulated = 0
        resumedAt = Date()
        now = Date()
        paused = false
        finished = false
        running = true
        lastPhase = .work
        lastRound = 1
        lastTick = -1
        startWorkoutIfWanted()
        WKInterfaceDevice.current().play(.start)
        startTimer()
    }

    private func togglePause() {
        if paused {
            resumedAt = Date()
            now = resumedAt
            paused = false
            if ownsWorkout { WorkoutManager.shared.resume() }
        } else {
            accumulated += Date().timeIntervalSince(resumedAt)
            paused = true
            if ownsWorkout { WorkoutManager.shared.pause() }
        }
    }

    private func startWorkoutIfWanted() {
        guard recordWorkout, !WorkoutManager.shared.isActive else {
            ownsWorkout = false
            return
        }
        ownsWorkout = true
        IntervalsKeepAlive.shared.isRunning = true
        WorkoutManager.shared.start(.hiit, linked: false)
    }

    private func endWorkoutIfOwned() {
        guard ownsWorkout else { return }
        ownsWorkout = false
        IntervalsKeepAlive.shared.isRunning = false
        WorkoutManager.shared.end()
        WorkoutManager.shared.dismissSummary()
    }

    private func stopAll() {
        stopTimer()
        endWorkoutIfOwned()
        running = false
        paused = false
        accumulated = 0
    }

    private func startTimer() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            DispatchQueue.main.async { tick() }
        }
    }

    private func stopTimer() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() {
        guard running, !paused else { return }
        now = Date()
        let s = state(at: elapsed)

        if s.phase == .done {
            stopTimer()
            running = false
            finished = true
            accumulated = 0
            endWorkoutIfOwned()
            WKInterfaceDevice.current().play(.success)
            return
        }

        if s.phase != lastPhase {
            lastPhase = s.phase
            lastTick = -1
            WKInterfaceDevice.current().play(s.phase == .work ? .start : .click)
        }

        // 3-2-1 ticks before the phase ends (once per second value).
        let secondsLeft = Int(s.left.rounded(.up))
        if secondsLeft <= 3, secondsLeft >= 1, secondsLeft != lastTick {
            lastTick = secondsLeft
            WKInterfaceDevice.current().play(.click)
        }
    }
}
