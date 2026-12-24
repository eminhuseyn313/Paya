import CoreMotion
import Foundation
import Observation
import SwiftUI
import WatchKit

// MARK: - Sensor idea Z6 "Titrəmə ölçən" + high-rate sensing (Dec 24)
//
// For timed holds (plank, hang, wall sit): a hold timer that also measures how much the
// wrist shakes. Shaking is compared with your own first seconds of the hold, so the bar
// is personal. Muscle tremor grows as a hold gets harder (accelerometer tremor separated
// early from late fatigue in a lab grip study, PMC7729463). HEURISTIC, not validated
// in the gym: the bar is a hint, the time you log is still yours.
//
// Sensor: on Apple Watch Series 8 / Ultra and newer, CMBatchedSensorManager gives the
// accelerometer at up to 800 Hz during a workout (batches once a second, fine for a hold).
// Older watches use CMMotionManager at 100 Hz. Rep counting elsewhere stays at 25 Hz,
// because batched data arrives about a second late and live cues need it now.

@MainActor
@Observable
final class TremorMeter {
    private(set) var running = false
    private(set) var seconds = 0
    /// Shake now ÷ shake in the first seconds. 1 = same as the start.
    private(set) var ratio: Double = 1
    private(set) var highRate = false
    /// Share of the hold (after the first seconds) spent below 1.8× the starting shake.
    private(set) var steadyShare: Double?

    private let motion = CMMotionManager()
    private var batched: CMBatchedSensorManager?
    private var batchTask: Task<Void, Never>?
    private var startedAt = Date()
    private var ticker: Timer?

    // 1-second windows of high-pass acceleration energy
    private var lp = [0.0, 0.0, 0.0]
    private var windowSum = 0.0
    private var windowN = 0
    private var windowStart = Date()
    private var baselineWindows: [Double] = []
    private var baseline: Double?
    private var steadyCount = 0
    private var measuredCount = 0
    private var highSince: Date?
    private var warned = false

    var warning: Bool { ratio >= 1.8 }

    func start() {
        guard !running else { return }
        reset()
        running = true
        startedAt = Date()
        windowStart = startedAt
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        if CMBatchedSensorManager.isAccelerometerSupported {
            highRate = true
            let m = CMBatchedSensorManager()
            batched = m
            batchTask = Task { [weak self] in
                do {
                    for try await batch in m.accelerometerUpdates() {
                        guard let self, self.running else { break }
                        // Keep every 8th sample (800 → 100 Hz) so the filter below sees one rate.
                        for (i, s) in batch.enumerated() where i % 8 == 0 {
                            self.feed(s.acceleration.x, s.acceleration.y, s.acceleration.z)
                        }
                    }
                } catch {
                    await MainActor.run { self?.fallbackToMotionManager() }
                }
            }
        } else {
            fallbackToMotionManager()
        }
        WKInterfaceDevice.current().play(.start)
    }

    private func fallbackToMotionManager() {
        guard running, !motion.isAccelerometerActive, motion.isAccelerometerAvailable else { return }
        highRate = false
        batchTask?.cancel(); batchTask = nil
        batched?.stopAccelerometerUpdates(); batched = nil
        motion.accelerometerUpdateInterval = 1.0 / 100.0
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let a = data?.acceleration else { return }
            MainActor.assumeIsolated { self?.feed(a.x, a.y, a.z) }
        }
    }

    func stop() -> Int {
        guard running else { return seconds }
        running = false
        ticker?.invalidate(); ticker = nil
        batchTask?.cancel(); batchTask = nil
        batched?.stopAccelerometerUpdates(); batched = nil
        if motion.isAccelerometerActive { motion.stopAccelerometerUpdates() }
        steadyShare = measuredCount >= 3 ? Double(steadyCount) / Double(measuredCount) : nil
        WKInterfaceDevice.current().play(.stop)
        return seconds
    }

    private func reset() {
        seconds = 0; ratio = 1; steadyShare = nil
        lp = [0, 0, 0]; windowSum = 0; windowN = 0
        baselineWindows = []; baseline = nil
        steadyCount = 0; measuredCount = 0
        highSince = nil; warned = false
    }

    private func tick() {
        seconds = Int(Date().timeIntervalSince(startedAt))
    }

    /// High-pass (remove slow posture and gravity), then mean energy per second.
    private func feed(_ x: Double, _ y: Double, _ z: Double) {
        let a = 0.9
        let v = [x, y, z]
        var e = 0.0
        for i in 0..<3 {
            lp[i] = a * lp[i] + (1 - a) * v[i]
            let hp = v[i] - lp[i]
            e += hp * hp
        }
        windowSum += e
        windowN += 1
        let now = Date()
        guard now.timeIntervalSince(windowStart) >= 1, windowN > 0 else { return }
        let energy = (windowSum / Double(windowN)).squareRoot()
        windowSum = 0; windowN = 0; windowStart = now
        let held = now.timeIntervalSince(startedAt)
        if held < 2 { return }                                   // settling into the hold
        if baseline == nil {
            baselineWindows.append(energy)
            if baselineWindows.count >= 4 {
                let s = baselineWindows.sorted()
                baseline = max(s[s.count / 2], 0.002)
            }
            return
        }
        guard let b = baseline else { return }
        let r = energy / b
        ratio = 0.7 * ratio + 0.3 * r
        measuredCount += 1
        if ratio < 1.8 { steadyCount += 1 }
        if ratio >= 2.2 {
            if highSince == nil { highSince = now }
            if !warned, let s = highSince, now.timeIntervalSince(s) >= 3 {
                warned = true
                WKInterfaceDevice.current().play(.directionDown)
            }
        } else {
            highSince = nil
        }
    }
}

/// Button under the big number on timed exercises; opens the hold timer.
struct HoldTimerButton: View {
    @Binding var seconds: Int
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Label(SW.t("Hold timer", "Saniyəölçən"), systemImage: "timer")
                .font(.pulse(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .foregroundColor(WatchPulse.textSecondary)
        .sheet(isPresented: $open) {
            HoldShakeView(onDone: { s in
                if s > 0 { seconds = s }
                open = false
            })
        }
    }
}

struct HoldShakeView: View {
    var onDone: (Int) -> Void
    @State private var meter = TremorMeter()

    private var barColor: Color {
        meter.ratio >= 2.2 ? WatchPulse.critical : (meter.ratio >= 1.6 ? WatchPulse.warning : WatchPulse.positive)
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: String(format: "%d:%02d", meter.seconds / 60, meter.seconds % 60))
                .font(.pulse(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.textPrimary)
            // Shake bar: position = shake now vs your start (1× → 3×).
            GeometryReader { g in
                let p = min(1, max(0, (meter.ratio - 1) / 2))
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [WatchPulse.positive, WatchPulse.warning, WatchPulse.critical],
                                                  startPoint: .leading, endPoint: .trailing))
                        .opacity(0.35)
                    Capsule().fill(barColor).frame(width: max(10, g.size.width * p))
                }
            }
            .frame(height: 10)
            .accessibilityElement()
            .accessibilityLabel(SW.t("Shake", "Titrəmə"))
            .accessibilityValue(meter.warning ? SW.t("Form is breaking", "Forma pozulur") : SW.t("Steady", "Sabit"))
            Text(stateLine)
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(meter.ratio >= 1.8 ? WatchPulse.warning : WatchPulse.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Button(meter.running ? SW.t("Stop", "Dayan") : SW.t("Start", "Başla")) {
                if meter.running {
                    let s = meter.stop()
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        onDone(s)
                    }
                } else {
                    meter.start()
                }
            }
            .buttonStyle(.payaWatch(meter.running ? WatchPulse.critical : WatchPulse.positive))
        }
        .padding(.horizontal, 6)
        .onDisappear { if meter.running { _ = meter.stop() } }
    }

    private var stateLine: String {
        if !meter.running, let s = meter.steadyShare {
            return String(format: SW.t("Steady %d%% of the hold", "Tutuşun %d%%-i sabit"), Int((s * 100).rounded()))
        }
        if !meter.running { return SW.t("Hold still, then start", "Sabit dur, sonra başla") }
        if meter.seconds < 6 { return SW.t("Measuring your start", "Başlanğıc ölçülür") }
        return meter.ratio >= 1.8 ? SW.t("Form is breaking", "Forma pozulur") : SW.t("Steady", "Sabit")
    }
}
