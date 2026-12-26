import SwiftUI
import HealthKit

// MARK: - Breathwork "Calmer" result
//
// Compares average heart rate of the first 30 s vs the last 30 s of a
// breathing session. Positive framing only: if the heart rate did not drop we
// say "Nice and steady", never a negative. Samples come from
// WorkoutManager.shared.heartRate while a workout runs, otherwise from
// HealthKit heart-rate samples near the session edges.

struct BreathHRPoint {
    let time: Date
    let bpm: Int
}

struct BreathCalmResult {
    let before: Int
    let after: Int
    var isLower: Bool { after < before }

    static func average(_ points: [BreathHRPoint], from: Date, to: Date) -> Int? {
        let inside = points.filter { $0.time >= from && $0.time <= to }
        guard !inside.isEmpty else { return nil }
        let sum = inside.reduce(0) { $0 + $1.bpm }
        return Int((Double(sum) / Double(inside.count)).rounded())
    }

    /// First 30 s vs last 30 s of the session. HealthKit-sourced points may be
    /// sparse, so the windows are widened a little on the outer side.
    static func make(points: [BreathHRPoint], start: Date, end: Date) -> BreathCalmResult? {
        guard end.timeIntervalSince(start) >= 40 else { return nil }
        guard let b = average(points, from: start.addingTimeInterval(-60), to: start.addingTimeInterval(30)),
              let a = average(points, from: end.addingTimeInterval(-30), to: end.addingTimeInterval(20))
        else { return nil }
        return BreathCalmResult(before: b, after: a)
    }

    /// Heart-rate samples from HealthKit around the session (fallback source).
    static func fetchHealthKitPoints(start: Date, end: Date, completion: @escaping ([BreathHRPoint]) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { completion([]); return }
        let store = HKHealthStore()
        let type = HKQuantityType(.heartRate)
        store.requestAuthorization(toShare: [], read: [type]) { _, _ in
            let predicate = HKQuery.predicateForSamples(
                withStart: start.addingTimeInterval(-60),
                end: end.addingTimeInterval(20),
                options: []
            )
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let unit = HKUnit.count().unitDivided(by: .minute())
                let points = (samples as? [HKQuantitySample] ?? []).map {
                    BreathHRPoint(time: $0.endDate, bpm: Int($0.quantity.doubleValue(for: unit).rounded()))
                }
                DispatchQueue.main.async { completion(points) }
            }
            store.execute(query)
        }
    }
}

struct BreathCalmCard: View {
    let result: BreathCalmResult

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: result.isLower ? "leaf.fill" : "equal.circle.fill")
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(WatchPulse.positive)
                    .accessibilityHidden(true)
                Text(result.isLower ? String(localized: "Calmer") : String(localized: "Nice and steady"))
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)
            }
            if result.isLower {
                Text(String(format: String(localized: "Heart rate %d → %d bpm"), result.before, result.after))
                    .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(WatchPulse.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}
