import SwiftUI
import WatchKit
import HealthKit

// MARK: - Stress Resilience: Breathwork
//
// Guided breathing session on Apple Watch with HRV measurement
// before and after. Proves the physiological effect of breathwork
// to the user with their own data.
//
// Research basis:
// - Laborde et al. (2017), "Heart Rate Variability and Cardiac
//   Vagal Tone in Psychophysiological Research" — slow breathing
//   at 6 breaths/min maximizes HRV via respiratory sinus arrhythmia.
// - Lehrer & Gevirtz (2014), "Heart rate variability biofeedback:
//   How and why does it work?" — resonance frequency breathing
//   (~5.5-6 breaths/min) amplifies baroreflex gain.
// - Ma et al. (2017), "The Effect of Diaphragmatic Breathing on
//   Attention, Negative Affect and Stress" — 8 weeks of practice
//   reduces cortisol and improves sustained attention.

struct BreathworkView: View {

    @State private var phase: BreathPhase = .ready
    @State private var breathCount = 0
    @State private var totalBreaths = 12  // ~2 min at 6 breaths/min
    @State private var ringProgress: Double = 0
    @State private var isInhaling = true
    @State private var preHRV: Double?
    @State private var postHRV: Double?
    @State private var timer: Timer?
    @State private var hrTimer: Timer?
    @State private var hrPoints: [BreathHRPoint] = []
    @State private var sessionStart = Date()
    @State private var sessionEnd = Date()
    @State private var calmResult: BreathCalmResult?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let inhaleSeconds: Double = 4
    private let exhaleSeconds: Double = 6  // longer exhale = parasympathetic activation
    private let breathColor = WatchPulse.hydration

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                switch phase {
                case .ready:
                    readyView
                case .measuring:
                    measuringView
                case .breathing:
                    breathingView
                case .postMeasure:
                    measuringView
                case .complete:
                    completeView
                }
            }
            .padding(.horizontal, 4)
        }
        .background(WatchPulse.canvas)
    }

    // MARK: - Ready

    private var readyView: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(breathColor.opacity(0.12))
                    .frame(width: 52, height: 52)
                Image(systemName: "wind")
                    .font(.pulse(size: 24))
                    .foregroundColor(breathColor)
            }

            Text("Breathwork")
                .font(.pulse(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.textPrimary)

            Text("4s in, 6s out\nSlow breathing helps you unwind")
                .font(.pulse(size: 13))
                .foregroundColor(WatchPulse.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                startPreMeasurement()
            } label: {
                Text("Begin")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(breathColor)

            Picker("Duration", selection: $totalBreaths) {
                Text("1 min").tag(6)
                Text("2 min").tag(12)
                Text("3 min").tag(18)
            }
            .pickerStyle(.wheel)
            .frame(height: 40)

            StressNudgeToggle()   // Noop D12, off by default
                .padding(.top, 4)
        }
        .padding(.top, 8)
    }

    // MARK: - Measuring HRV

    private var measuringView: some View {
        VStack(spacing: 8) {
            ProgressView()
                .tint(breathColor)

            Text(phase == .measuring ? String(localized: "Measuring baseline HRV…") : "Measuring post HRV…")
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.textPrimary)

            Text("Stay still for 15 seconds")
                .font(.pulse(size: 13))
                .foregroundColor(WatchPulse.textSecondary)
        }
        .padding(.top, 20)
    }

    // MARK: - Breathing

    private var breathingView: some View {
        VStack(spacing: 6) {
            Text(isInhaling ? String(localized: "BREATHE IN") : String(localized: "BREATHE OUT"))
                .font(.pulse(size: 13, weight: .black, design: .rounded))
                .foregroundColor(WatchPulse.hydrationText)
                .tracking(0.5)

            ZStack {
                Circle()
                    .fill(WatchPulse.surface)
                Circle()
                    .stroke(breathColor.opacity(0.15), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: ringProgress)
                    .stroke(breathColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Circle()
                    .fill(breathColor.opacity(isInhaling ? 0.15 : 0.05))
                    .scaleEffect(reduceMotion ? 1.0 : (isInhaling ? 1.0 : 0.6))
                    .animation(reduceMotion ? nil : .easeInOut(duration: isInhaling ? inhaleSeconds : exhaleSeconds), value: isInhaling)

                VStack(spacing: 0) {
                    Text("\(breathCount)")
                        .font(.pulse(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(WatchPulse.textPrimary)
                    Text("of \(totalBreaths)")
                        .font(.pulse(size: 13))
                        .foregroundColor(WatchPulse.textSecondary)
                }
            }
            .frame(width: 100, height: 100)

            if let pre = preHRV {
                Text(String(format: String(localized: "Your usual: %.0fms"), pre))
                    .font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(WatchPulse.textTertiary)
            }

            Button {
                stopBreathing()
                phase = .ready
            } label: {
                Text("Stop")
                    .font(.pulse(size: 15, weight: .semibold))
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundColor(WatchPulse.textSecondary)
        }
    }

    // MARK: - Complete

    private var completeView: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(WatchPulse.positive.opacity(0.15))
                    .frame(width: 48, height: 48)
                Image(systemName: "checkmark")
                    .font(.pulse(size: 20, weight: .bold))
                    .foregroundColor(WatchPulse.positive)
            }

            Text("Complete")
                .font(.pulse(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.textPrimary)

            if let calm = calmResult {
                BreathCalmCard(result: calm)
            }

            BreathHRVResult(preHRV: preHRV, postHRV: postHRV, calm: nil)   // Noop D11

            if let pre = preHRV, let post = postHRV {
                VStack(spacing: 4) {
                    HStack {
                        Text("Before:")
                            .font(.pulse(size: 13))
                            .foregroundColor(WatchPulse.textSecondary)
                        Spacer()
                        Text(String(format: "%.0f ms", pre))
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(WatchPulse.textPrimary)
                    }
                    HStack {
                        Text("After:")
                            .font(.pulse(size: 13))
                            .foregroundColor(WatchPulse.textSecondary)
                        Spacer()
                        Text(String(format: "%.0f ms", post))
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(post > pre ? WatchPulse.positive : WatchPulse.textPrimary)
                    }

                    let delta = post - pre
                    let pct = pre > 0 ? abs(delta) / pre * 100 : 0
                    HStack(spacing: 4) {
                        Image(systemName: delta >= 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                            .font(.pulse(size: 13))
                        Text(String(format: "%+.0f ms (%.0f%%)", delta, pct))
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(delta >= 0 ? WatchPulse.positive : WatchPulse.warning)
                    .padding(.top, 2)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(WatchPulse.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                if calmResult == nil {
                Text("No heart rate variability reading. Wear your watch snugly.")
                    .font(.pulse(size: 13))
                    .foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
                }
            }

            Button {
                phase = .ready
                calmResult = nil
                breathCount = 0
                preHRV = nil
                postHRV = nil
            } label: {
                Text("Done")
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.top, 4)
    }

    // MARK: - Logic

    private func startPreMeasurement() {
        phase = .measuring
        WKInterfaceDevice.current().play(.start)
        measureHRV { value in
            preHRV = value
            startBreathing()
        }
    }

    private func startBreathing() {
        phase = .breathing
        breathCount = 0
        isInhaling = true
        ringProgress = 0
        calmResult = nil
        hrPoints = []
        sessionStart = Date()
        startHRSampling()
        runBreathCycle()
    }

    private func runBreathCycle() {
        guard breathCount < totalBreaths, phase == .breathing else {
            // Done breathing — measure post HRV
            stopBreathing()
            sessionEnd = Date()
            phase = .postMeasure
            computeCalm()
            measureHRV { value in
                postHRV = value
                phase = .complete
                WKInterfaceDevice.current().play(.success)
            }
            return
        }

        // Inhale
        isInhaling = true
        WKInterfaceDevice.current().play(.click)
        withAnimation(.linear(duration: inhaleSeconds)) {
            ringProgress = Double(breathCount) / Double(totalBreaths) + 0.5 / Double(totalBreaths)
        }

        timer = Timer.scheduledTimer(withTimeInterval: inhaleSeconds, repeats: false) { _ in
            DispatchQueue.main.async {
                guard phase == .breathing else { return }
                // Exhale
                isInhaling = false
                WKInterfaceDevice.current().play(.click)
                withAnimation(.linear(duration: exhaleSeconds)) {
                    ringProgress = Double(breathCount + 1) / Double(totalBreaths)
                }

                timer = Timer.scheduledTimer(withTimeInterval: exhaleSeconds, repeats: false) { _ in
                    DispatchQueue.main.async {
                        breathCount += 1
                        runBreathCycle()
                    }
                }
            }
        }
    }

    private func stopBreathing() {
        timer?.invalidate()
        timer = nil
        hrTimer?.invalidate()
        hrTimer = nil
    }

    /// Live heart rate (only available while a workout session runs).
    private func startHRSampling() {
        hrTimer?.invalidate()
        hrTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            DispatchQueue.main.async {
                if let bpm = WorkoutManager.shared.heartRate {
                    hrPoints.append(BreathHRPoint(time: Date(), bpm: bpm))
                }
            }
        }
    }

    /// First 30 s vs last 30 s. Falls back to HealthKit samples when no live data.
    private func computeCalm() {
        let start = sessionStart
        let end = sessionEnd
        if let r = BreathCalmResult.make(points: hrPoints, start: start, end: end) {
            calmResult = r
            return
        }
        BreathCalmResult.fetchHealthKitPoints(start: start, end: end) { points in
            calmResult = BreathCalmResult.make(points: points, start: start, end: end)
        }
    }

    private func measureHRV(completion: @escaping (Double?) -> Void) {
        // Query the most recent HRV sample from HealthKit
        let healthStore = HKHealthStore()
        guard let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else {
            completion(nil)
            return
        }

        healthStore.requestAuthorization(toShare: nil, read: [hrvType]) { _, _ in
            let predicate = HKQuery.predicateForSamples(
                withStart: Date().addingTimeInterval(-60),
                end: Date(),
                options: .strictEndDate
            )
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(
                sampleType: hrvType,
                predicate: predicate,
                limit: 1,
                sortDescriptors: [sort]
            ) { _, samples, _ in
                let value = (samples?.first as? HKQuantitySample)?
                    .quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))

                // Wait 15 seconds for measurement
                DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                    if let value = value {
                        completion(value)
                    } else {
                        // Try again after the wait
                        let retryQuery = HKSampleQuery(
                            sampleType: hrvType,
                            predicate: HKQuery.predicateForSamples(
                                withStart: Date().addingTimeInterval(-30),
                                end: Date(),
                                options: .strictEndDate
                            ),
                            limit: 1,
                            sortDescriptors: [sort]
                        ) { _, samples, _ in
                            let retryValue = (samples?.first as? HKQuantitySample)?
                                .quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))
                            DispatchQueue.main.async {
                                completion(retryValue)
                            }
                        }
                        healthStore.execute(retryQuery)
                    }
                }
            }
            healthStore.execute(query)
        }
    }
}

// MARK: - Phase

private enum BreathPhase {
    case ready
    case measuring      // pre-breathwork HRV
    case breathing
    case postMeasure    // post-breathwork HRV
    case complete
}
