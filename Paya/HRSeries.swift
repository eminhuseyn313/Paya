import Foundation
import SwiftData

// MARK: - Session heart-rate series
//
// The in-app HRSampleBuffer samples with a 1 s Timer, which iOS suspends when the phone
// locks (always the case in a gym). The Apple Watch keeps writing heart rate to HealthKit
// the whole time, so the session series is rebuilt from HealthKit for
// [sessionStart, sessionEnd] and the in-app buffer only fills buckets HealthKit has no data
// for. Gaps stay gaps (0 bpm) rather than being invented, except very short ones
// (<= maxInterpolatedBuckets) which are bridged linearly between two real readings.

enum HRSeriesBuilder {

    struct Series: Equatable {
        /// One value per `intervalSeconds` bucket from `start`; 0 = no data (gap).
        var samples: [Int]
        var intervalSeconds: Int
        var start: Date
        var healthKitBuckets: Int
        var bufferBuckets: Int
        /// Buckets spanned (after trimming trailing gaps) that contain no data.
        var gapBuckets: Int
        /// Window length requested (seconds), before trimming.
        var windowSeconds: Int

        var coveredBuckets: Int { samples.filter { $0 > 0 }.count }
        /// Share (0...1) of the requested window that has a reading.
        var coverage: Double {
            let total = max(1, Int((Double(windowSeconds) / Double(intervalSeconds)).rounded(.up)))
            return min(1, Double(coveredBuckets) / Double(total))
        }
        var isEmpty: Bool { coveredBuckets == 0 }
    }

    static let maxInterpolatedBuckets = 3

    static func build(
        start: Date, end: Date, intervalSeconds: Int = 5,
        healthKit: [(date: Date, bpm: Double)],
        buffer: [(date: Date, bpm: Int)]
    ) -> Series {
        let interval = max(1, intervalSeconds)
        let window = max(0, end.timeIntervalSince(start))
        let n = Int((window / Double(interval)).rounded(.up))
        var empty = Series(samples: [], intervalSeconds: interval, start: start,
                           healthKitBuckets: 0, bufferBuckets: 0, gapBuckets: 0, windowSeconds: Int(window))
        guard n > 0 else { return empty }

        func bucket(_ d: Date) -> Int? {
            let t = d.timeIntervalSince(start)
            guard t >= 0, t < window else { return nil }
            return min(n - 1, Int(t / Double(interval)))
        }

        var hkSum = [Double](repeating: 0, count: n)
        var hkCnt = [Int](repeating: 0, count: n)
        for s in healthKit where s.bpm > 20 && s.bpm < 250 {
            if let b = bucket(s.date) { hkSum[b] += s.bpm; hkCnt[b] += 1 }
        }
        var bufSum = [Double](repeating: 0, count: n)
        var bufCnt = [Int](repeating: 0, count: n)
        for s in buffer where s.bpm > 20 && s.bpm < 250 {
            if let b = bucket(s.date) { bufSum[b] += Double(s.bpm); bufCnt[b] += 1 }
        }

        var out = [Int](repeating: 0, count: n)
        var isHK = [Bool](repeating: false, count: n)
        for i in 0..<n where hkCnt[i] > 0 {
            out[i] = Int((hkSum[i] / Double(hkCnt[i])).rounded())
            isHK[i] = true
        }

        // Bridge short HealthKit-only gaps (watch writes roughly every 3-8 s).
        var i = 0
        while i < n {
            if out[i] == 0 {
                var j = i
                while j < n, out[j] == 0 { j += 1 }
                let len = j - i
                if i > 0, j < n, isHK[i - 1], isHK[j], len <= maxInterpolatedBuckets {
                    let a = Double(out[i - 1]), b = Double(out[j])
                    for k in 0..<len {
                        out[i + k] = Int((a + (b - a) * Double(k + 1) / Double(len + 1)).rounded())
                    }
                }
                i = j
            } else { i += 1 }
        }

        // Fall back to the in-app buffer where HealthKit has nothing.
        var bufUsed = 0
        for i in 0..<n where out[i] == 0 && bufCnt[i] > 0 {
            out[i] = Int((bufSum[i] / Double(bufCnt[i])).rounded())
            bufUsed += 1
        }

        // Trim trailing gap so charts never show an empty tail.
        while let last = out.last, last == 0 { out.removeLast() }
        // And leading gap (keep `start` aligned: advance start by the trimmed buckets).
        var lead = 0
        while lead < out.count, out[lead] == 0 { lead += 1 }
        if lead > 0 { out.removeFirst(lead) }

        empty.samples = out
        empty.start = start.addingTimeInterval(Double(lead * interval))
        empty.healthKitBuckets = isHK.filter { $0 }.count
        empty.bufferBuckets = bufUsed
        empty.gapBuckets = out.filter { $0 == 0 }.count
        return empty
    }
}

@MainActor
enum HRSeriesService {

    /// Fetch HealthKit HR for the window (short retries because HealthKit can lag a few
    /// seconds behind the end of a watch workout) and merge with the in-app buffer.
    static func resolve(start: Date, end: Date, intervalSeconds: Int = 5,
                        buffer: [(date: Date, bpm: Int)],
                        retries: Int = 2) async -> HRSeriesBuilder.Series {
        var series = HRSeriesBuilder.build(start: start, end: end, intervalSeconds: intervalSeconds,
                                           healthKit: [], buffer: buffer)
        var attempt = 0
        while true {
            let hk = await HealthKitManager.shared.fetchHeartRateSamples(since: start, until: end)
            series = HRSeriesBuilder.build(start: start, end: end, intervalSeconds: intervalSeconds,
                                           healthKit: hk, buffer: buffer)
            let recent = Date().timeIntervalSince(end) < 120
            if series.coverage >= 0.85 || !recent || attempt >= retries { break }
            attempt += 1
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { break }
        }
        return series
    }

    /// Writes a series' derived stats onto a saved session.
    static func apply(_ series: HRSeriesBuilder.Series, to session: TrainingSession,
                      maxHR: Int, restingHR: Int) {
        guard !series.isEmpty else { return }
        let report = SessionStrainCalculator.computeStrain(
            hrSamples: series.samples, intervalSeconds: series.intervalSeconds,
            maxHR: maxHR, restingHR: restingHR)
        session.hrSamples = series.samples
        session.hrSampleIntervalSeconds = series.intervalSeconds
        session.sessionPeakHR = report.peakHR
        session.sessionAvgHR = report.avgHR
        session.sessionTrimpScore = report.trimpScore > 0 ? report.trimpScore : nil
        session.hrRecovery60 = SessionStrainCalculator.hrRecovery60(
            samples: series.samples, intervalSeconds: series.intervalSeconds)
    }

    /// Repairs a saved in-app session whose stored HR covers only part of its duration.
    /// Idempotent; only replaces data when HealthKit gives strictly better coverage.
    static func refineSaved(_ session: TrainingSession, context: ModelContext,
                            restingHR: Int = 60, force: Bool = false) async {
        guard session.sourceRaw == "app", session.durationMinutes >= 5 else { return }
        let interval = max(1, session.hrSampleIntervalSeconds)
        let existing = (session.hrSamples ?? []).filter { $0 > 0 }.count
        let expected = session.durationMinutes * 60 / interval
        if !force, expected > 0, Double(existing) / Double(expected) >= 0.85 { return }

        let end = session.date
        let start = end.addingTimeInterval(-Double(session.durationMinutes) * 60)
        let series = await resolve(start: start, end: end, intervalSeconds: interval, buffer: [], retries: 2)
        guard series.coveredBuckets > existing else { return }
        apply(series, to: session, maxHR: LiveHRManager.shared.maxHR, restingHR: restingHR)
        try? context.save()
    }
}
