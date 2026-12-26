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
    @State private var cycleStart = Date()      // start of the current breath (wave pacer only)
    @State private var measureStart = Date()    // start of the 15 s HRV wait (countdown only)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let inhaleSeconds: Double = 4
    private let exhaleSeconds: Double = 6  // longer exhale = parasympathetic activation
    private let breathColor = WatchPulse.hydration
    /// Share of one breath spent breathing in (4 of 10 s): the wave rises for 40 %, falls for 60 %.
    private var rise: Double { inhaleSeconds / (inhaleSeconds + exhaleSeconds) }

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
    // Emin's watch pick 9B "Dalğa" (Dec 23): big duration, 1 / 2 / 3 min chips,
    // "4s in" / "6s out" pills, Begin, the breathing-nudge switch below.

    private var readyView: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "wind")
                Text("Breathwork")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.pulse(size: 15, weight: .bold, design: .rounded))
            .foregroundColor(WatchPulse.hydrationText)

            Text(durationKey(totalBreaths))
                .font(.pulse(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityLabel(Text("Duration"))
                .accessibilityValue(Text(durationKey(totalBreaths)))

            // Duration (was a wheel picker): 6 / 12 / 18 breaths = 1 / 2 / 3 min.
            HStack(spacing: 4) {
                ForEach([6, 12, 18], id: \.self) { breaths in
                    Button {
                        totalBreaths = breaths
                        WKInterfaceDevice.current().play(.click)
                    } label: {
                        Text(durationKey(breaths))
                    }
                    .buttonStyle(.payaWatch(breathColor, filled: totalBreaths == breaths))
                    .accessibilityAddTraits(totalBreaths == breaths ? .isSelected : [])
                }
            }

            HStack(spacing: 6) {
                pacePill("4s in", color: breathColor)
                pacePill("6s out", color: WatchPulse.recovery)
            }

            Button {
                startPreMeasurement()
            } label: {
                Text("Begin")
            }
            .buttonStyle(.payaWatch(breathColor))

            StressNudgeToggle()   // Noop D12, off by default
                .padding(.top, 4)
        }
        .padding(.top, 4)
    }

    private func durationKey(_ breaths: Int) -> LocalizedStringKey {
        switch breaths {
        case 6: return "1 min"
        case 18: return "3 min"
        default: return "2 min"
        }
    }

    private func pacePill(_ key: LocalizedStringKey, color: Color) -> some View {
        Text(key)
            .font(.pulse(size: 13, weight: .bold, design: .rounded))
            .foregroundColor(WatchPulse.text(on: color))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.18)))
    }

    // MARK: - Measuring HRV

    private var measuringView: some View {
        VStack(spacing: 6) {
            TimelineView(.periodic(from: measureStart, by: 1)) { context in
                let left = max(0, 15 - Int(context.date.timeIntervalSince(measureStart)))
                ZStack {
                    Circle()
                        .stroke(WatchPulse.recovery.opacity(0.2), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: CGFloat(15 - left) / 15)
                        .stroke(WatchPulse.recovery, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .linear(duration: 1), value: left)
                    VStack(spacing: 0) {
                        Text("\(left)")
                            .font(.pulse(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(WatchPulse.textPrimary)
                        Text("sec")
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(WatchPulse.textSecondary)
                    }
                }
                .frame(width: 84, height: 84)
            }
            .accessibilityHidden(true)

            Text(phase == .measuring ? String(localized: "Measuring baseline HRV…") : String(localized: "Measuring post HRV…"))
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.textPrimary)
                .multilineTextAlignment(.center)

            Text("Stay still for 15 seconds")
                .font(.pulse(size: 13))
                .foregroundColor(WatchPulse.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 10)
    }

    // MARK: - Breathing (wave pacer)

    private var breathingView: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(isInhaling ? String(localized: "BREATHE IN") : String(localized: "BREATHE OUT"))
                    .font(.pulse(size: 15, weight: .black, design: .rounded))
                    .foregroundColor(WatchPulse.hydrationText)
                    .tracking(0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(breathCount)")
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(WatchPulse.textPrimary)
                    Text("of \(totalBreaths)")
                        .font(.pulse(size: 13))
                        .foregroundColor(WatchPulse.textSecondary)
                        .lineLimit(1)
                }
            }

            // The dot rides the wave: up for the 4 s in-breath, down for the 6 s out-breath.
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
                let t = breathPosition(at: context.date)
                GeometryReader { geo in
                    let rect = CGRect(origin: .zero, size: geo.size)
                    ZStack {
                        BreathWaveShape(upTo: 1, rise: rise)
                            .stroke(breathColor.opacity(0.35), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        BreathWaveShape(upTo: t, rise: rise)
                            .stroke(breathColor, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        Circle()
                            .fill(Color.white)
                            .frame(width: 14, height: 14)
                            .position(BreathWaveShape.point(t, rise: rise, in: rect))
                    }
                }
            }
            .frame(height: 64)
            .accessibilityHidden(true)

            // Whole-session progress (was the ring around the counter).
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(breathColor.opacity(0.2))
                    Capsule().fill(breathColor)
                        .frame(width: geo.size.width * max(0, min(1, ringProgress)))
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)

            if let pre = preHRV {
                Text(String(format: String(localized: "Your usual: %.0fms"), pre))
                    .font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(WatchPulse.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Button {
                stopBreathing()
                phase = .ready
            } label: {
                Text("Stop")
            }
            .buttonStyle(.payaWatch(Color.white, filled: false))
        }
    }

    /// 0...1 position inside the current breath (0 = bottom before breathing in).
    private func breathPosition(at date: Date) -> Double {
        if reduceMotion { return isInhaling ? rise : 1 }
        let elapsed = max(0, date.timeIntervalSince(cycleStart)) / (inhaleSeconds + exhaleSeconds)
        return isInhaling ? min(rise, elapsed) : min(1, max(rise, elapsed))
    }

    // MARK: - Complete

    private var completeView: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text("Complete")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(WatchPulse.positive)
                    .accessibilityHidden(true)
            }
            .font(.pulse(size: 13, weight: .semibold, design: .rounded))
            .foregroundColor(WatchPulse.textSecondary)

            // Change line, now the big result (Emin, 23 Dec: "Bring it back"; 9B makes it the headline).
            if let pre = preHRV, let post = postHRV {
                let delta = post - pre
                let pct = pre > 0 ? abs(delta) / pre * 100 : 0
                HStack(spacing: 4) {
                    Image(systemName: delta >= 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .font(.pulse(size: 17, weight: .bold))
                    Text(String(format: "%+.0f ms (%.0f%%)", delta, pct))
                        .font(.pulse(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundColor(delta >= 0 ? WatchPulse.positive : WatchPulse.warning)
            }

            BreathHRVResult(preHRV: preHRV, postHRV: postHRV, calm: nil)   // Noop D11

            if let pre = preHRV, let post = postHRV {
                beforeAfterBars(pre: pre, post: post)
            }

            if let calm = calmResult {
                BreathCalmCard(result: calm)
            }

            // Old Before/After rows removed (Emin, 23 Dec): the big result above shows the same numbers.
            if preHRV == nil || postHRV == nil, calmResult == nil {
                Text("No heart rate variability reading. Wear your watch snugly.")
                    .font(.pulse(size: 13))
                    .foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                phase = .ready
                calmResult = nil
                breathCount = 0
                preHRV = nil
                postHRV = nil
            } label: {
                Text("Done")
            }
            .buttonStyle(.payaWatch(breathColor))
            .padding(.top, 2)
        }
        .padding(.top, 4)
    }

    /// Two small bars, before (grey) and after (teal if higher), same scale.
    private func beforeAfterBars(pre: Double, post: Double) -> some View {
        let top = max(pre, post, 1)
        return HStack(alignment: .bottom, spacing: 12) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(WatchPulse.textDisabled)
                .frame(width: 22, height: max(4, 36 * pre / top))
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(post >= pre ? WatchPulse.recovery : WatchPulse.warning)
                .frame(width: 22, height: max(4, 36 * post / top))
        }
        .frame(height: 36, alignment: .bottom)
        .accessibilityHidden(true)
    }

    // MARK: - Logic

    private func startPreMeasurement() {
        phase = .measuring
        measureStart = Date()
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
            measureStart = Date()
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
        cycleStart = Date()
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

// MARK: - Wave pacer shape

/// One breath as a wave: eases up for the in-breath share (`rise`), eases down for the rest.
/// `upTo` draws only the first part (0...1), so the travelled part can be coloured.
nonisolated private struct BreathWaveShape: Shape {
    var upTo: Double
    let rise: Double

    static let inset: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let steps = 60
        let end = max(0, min(1, upTo))
        let count = max(1, Int((Double(steps) * end).rounded(.up)))
        for i in 0...count {
            let t = min(end, Double(i) / Double(steps))
            let pt = Self.point(t, rise: rise, in: rect)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }

    /// 0 = bottom, 1 = top.
    static func level(_ t: Double, rise: Double) -> Double {
        let r = max(0.05, min(0.95, rise))
        if t < r { return (1 - cos(Double.pi * t / r)) / 2 }
        return (1 + cos(Double.pi * (t - r) / (1 - r))) / 2
    }

    static func point(_ t: Double, rise: Double, in full: CGRect) -> CGPoint {
        let rect = full.insetBy(dx: inset, dy: inset)
        let clamped = max(0, min(1, t))
        return CGPoint(x: rect.minX + rect.width * clamped,
                       y: rect.maxY - rect.height * level(clamped, rise: rise))
    }
}
