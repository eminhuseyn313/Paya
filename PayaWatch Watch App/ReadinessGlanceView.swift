import SwiftUI
import HealthKit
import WatchKit

struct ReadinessGlanceView: View {

    @State private var wc = WatchConnectivityManager.shared
    @State private var score: Int?
    @State private var phoneBand: String = ""
    @State private var hrv: Double?
    @State private var rhr: Double?
    @State private var sleepHours: Double?
    @State private var isLoading = true
    @State private var isPhoneScore = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if isLoading {
                    VStack(spacing: 8) {
                        ProgressView()
                            .tint(WatchPulse.ai)
                        Text("Reading vitals…")
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(WatchPulse.textSecondary)
                    }
                    .padding(.top, 20)
                } else if let score = score {
                    scoreView(score)
                } else {
                    unavailableView
                }
            }
            .padding(.horizontal, 4)
        }
        .background(WatchPulse.canvas)
        .onAppear { fetchData() }
    }

    // MARK: - Score View
    // Emin's watch pick 5A "Halqa" (Dec 23): one big ring, the state word under the
    // number, the first sentence of the advice, then HRV / resting pulse / sleep as
    // three small tiles in one row.

    private func scoreView(_ score: Int) -> some View {
        VStack(spacing: 6) {
            Text("READINESS")
                .font(.pulse(size: 13, weight: .black, design: .rounded))
                .foregroundColor(WatchPulse.textSecondary)
                .tracking(1)

            ZStack {
                Circle()
                    .fill(WatchPulse.surface)
                Circle()
                    .stroke(bandState.color.opacity(0.2), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: Double(max(0, min(100, score))) / 100.0)
                    .stroke(
                        AngularGradient(
                            colors: [bandState.color.opacity(0.55), bandState.color],
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360 * Double(max(1, min(100, score))) / 100.0)
                        ),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 0) {
                    Text("\(score)")
                        .font(.pulse(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(WatchPulse.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    HStack(spacing: 3) {
                        Image(systemName: bandState.icon)
                            .font(.pulse(size: 13, weight: .semibold))
                        Text(bandState.label)
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundColor(bandState.textColor)
                    .padding(.horizontal, 12)
                }
            }
            .frame(width: 100, height: 100)
            .accessibilityElement(children: .combine)

            if isPhoneScore, let rec = wc.phoneReadinessRecommendation, !rec.isEmpty {
                Text(rec.components(separatedBy: ".").first ?? rec)
                    .font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 4)
            }

            // Driver metrics: three tiles in one row (only the ones we have).
            if hrv != nil || rhr != nil || sleepHours != nil {
                HStack(spacing: 4) {
                    if let hrv = hrv {
                        metricTile(icon: "waveform.path.ecg", label: "HRV", value: String(format: "%.0f", hrv), unit: String(localized: "ms"), color: WatchPulse.recovery)
                    }
                    if let rhr = rhr {
                        metricTile(icon: "heart.fill", label: "RHR", value: String(format: "%.0f", rhr), unit: String(localized: "bpm"), color: WatchPulse.vitals)
                    }
                    if let sleep = sleepHours {
                        metricTile(icon: "moon.fill", label: String(localized: "Sleep"), value: sleep.formatted(.number.precision(.fractionLength(1))), unit: String(localized: "h"), color: WatchPulse.ai)
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    /// One small tile: coloured icon + name, the number, the unit.
    private func metricTile(icon: String, label: String, value: String, unit: String, color: Color) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 2) {
                Image(systemName: icon)
                Text(label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.pulse(size: 13, weight: .semibold))
            .foregroundColor(WatchPulse.text(on: color))
            Text(value)
                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(WatchPulse.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .background(WatchPulse.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var unavailableView: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(WatchPulse.surface)
                    .frame(width: 52, height: 52)
                Image(systemName: "heart.text.clipboard")
                    .font(.pulse(size: 22))
                    .foregroundColor(WatchPulse.textTertiary)
            }
            Text("No data yet")
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.textPrimary)
            Text("Wear your watch overnight to learn your normal.")
                .font(.pulse(size: 13))
                .foregroundColor(WatchPulse.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 12)
    }

    // MARK: - Band

    /// Word, colour and icon always come from the shared mapping (no red for low recovery).
    private var bandState: WatchState {
        if let s = score { return WatchState.recovery(Double(s)) }
        if let legacy = WatchState.recoveryScore(forLegacyBand: phoneBand) { return WatchState.recovery(legacy) }
        return WatchState.recovery(0)
    }

    // MARK: - Fetch

    private func fetchData() {
        if let phoneScore = wc.phoneReadinessScore,
           let phoneBandWord = wc.phoneReadinessBand,
           let ts = wc.phoneReadinessTimestamp,
           Date().timeIntervalSince(ts) < 24 * 3600 {   // keep the phone's number for a day — a second, locally-computed score would disagree with the app
            score = phoneScore
            phoneBand = phoneBandWord
            isPhoneScore = true
            fetchLocalVitals { isLoading = false }
            return
        }

        fetchLocalVitals {
            computeScore()
            isLoading = false
        }
    }

    private func fetchLocalVitals(completion: @escaping () -> Void) {
        let store = HKHealthStore()
        let types: Set<HKQuantityType> = [
            .quantityType(forIdentifier: .heartRateVariabilitySDNN)!,
            .quantityType(forIdentifier: .restingHeartRate)!,
            .quantityType(forIdentifier: .appleExerciseTime)!
        ]
        let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!
        var allTypes = Set<HKSampleType>(types)
        allTypes.insert(sleepType)

        store.requestAuthorization(toShare: nil, read: allTypes) { _, _ in
            let group = DispatchGroup()
            var fetchedHRV: Double?
            var fetchedRHR: Double?
            var fetchedSleep: Double?

            group.enter()
            fetchLatest(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli), store: store) { val in
                fetchedHRV = val
                group.leave()
            }

            group.enter()
            fetchLatest(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), store: store) { val in
                fetchedRHR = val
                group.leave()
            }

            group.enter()
            fetchSleepHours(store: store) { val in
                fetchedSleep = val
                group.leave()
            }

            group.notify(queue: .main) {
                hrv = fetchedHRV
                rhr = fetchedRHR
                sleepHours = fetchedSleep
                completion()
            }
        }
    }

    // Baseline: population average HRV ~40ms, RHR ~65bpm (Nunan et al. 2010)
    private func computeScore() {
        var components: [(score: Double, weight: Double)] = []

        if let h = hrv {
            let s = min(100, max(20, 50 + (h - 40) * 1.5))
            components.append((s, 0.4))
        }

        if let r = rhr {
            let s = min(100, max(20, 50 + (65 - r) * 2.5))
            components.append((s, 0.3))
        }

        if let sl = sleepHours {
            // Watson et al. 2015: 7-9h optimal for adults
            let s: Double
            if sl >= 7 && sl <= 9 { s = 90 }
            else if sl >= 6 { s = 70 }
            else { s = max(30, 50 - (6 - sl) * 15) }
            components.append((s, 0.3))
        }

        guard !components.isEmpty else {
            score = nil
            return
        }

        let totalWeight = components.reduce(0) { $0 + $1.weight }
        let composite = components.reduce(0) { $0 + $1.score * $1.weight } / totalWeight
        let s = Int(composite.rounded())
        score = s

    }

    // MARK: - HealthKit Helpers

    private func fetchLatest(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, store: HKHealthStore, completion: @escaping (Double?) -> Void) {
        let type = HKQuantityType.quantityType(forIdentifier: identifier)!
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
            let value = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
            completion(value)
        }
        store.execute(query)
    }

    private func fetchSleepHours(store: HKHealthStore, completion: @escaping (Double?) -> Void) {
        let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!
        let calendar = Calendar.current
        let now = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let predicate = HKQuery.predicateForSamples(withStart: yesterday, end: now, options: .strictEndDate)

        let query = HKSampleQuery(sampleType: sleepType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
            guard let samples = samples as? [HKCategorySample] else {
                completion(nil)
                return
            }
            let asleepValues: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue,
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
            ]
            let totalSeconds = samples
                .filter { asleepValues.contains($0.value) }
                .reduce(0.0) { $0 + $1.endDate.timeIntervalSince($1.startDate) }
            completion(totalSeconds > 0 ? totalSeconds / 3600 : nil)
        }
        store.execute(query)
    }
}
