import Foundation

// MARK: - One night of sleep per wake-up day (Jan 2 2027)
//
// Emin: Apple Health showed 7 h 55 m after the Fitbit app synced; Paya merged every device's intervals into
// one night, so Apple Watch + Fitbit could give more than either, and more than Apple Health shows.
// Each night is now built per device, and the device with the most real sleep wins (asleep data beats
// in-bed-only data such as the iPhone's bedtime). Pure logic, no HealthKit: tools/health_logic_test runs it.
enum SleepNightBuilder {
    // HKCategoryValueSleepAnalysis raw values.
    static let inBed = 0, asleepUnspecified = 1, awake = 2, asleepCore = 3, asleepDeep = 4, asleepREM = 5

    struct Segment { let start: Date; let end: Date; let value: Int; let source: BiometricSource }

    struct Night: Equatable {
        let source: BiometricSource
        let total: Double
        let deep: Double?
        let rem: Double?
        let awakenings: Int?
        let wasoMin: Double?
        let efficiency: Double?
    }

    private struct Acc {
        var asleep: [(start: Date, end: Date)] = []
        var inBed: [(start: Date, end: Date)] = []
        var awake: [(start: Date, end: Date)] = []
        var deep = 0.0, rem = 0.0
        var hasDeep = false, hasRem = false, hasStages = false
        var hours: Double { asleep.isEmpty ? SleepNightBuilder.mergedHours(inBed) : SleepNightBuilder.mergedHours(asleep) }
    }

    /// Nights keyed by the start of the day the sleep ended on. isOn: sources the person switched off are skipped.
    static func build(_ segments: [Segment], calendar: Calendar, isOn: (BiometricSource) -> Bool) -> [Date: Night] {
        var nights: [Date: [BiometricSource: Acc]] = [:]
        for seg in segments where seg.end > seg.start && isOn(seg.source) {
            let day = calendar.startOfDay(for: seg.end)
            var n = nights[day]?[seg.source] ?? Acc()
            let iv = (start: seg.start, end: seg.end)
            let h = seg.end.timeIntervalSince(seg.start) / 3600.0
            switch seg.value {
            case asleepUnspecified: n.asleep.append(iv)
            case asleepCore: n.hasStages = true; n.asleep.append(iv)
            case awake: n.awake.append(iv)
            case asleepDeep: n.hasStages = true; n.hasDeep = true; n.asleep.append(iv); n.deep += h
            case asleepREM: n.hasStages = true; n.hasRem = true; n.asleep.append(iv); n.rem += h
            case inBed: n.inBed.append(iv)
            default: continue
            }
            nights[day, default: [:]][seg.source] = n
        }
        var out: [Date: Night] = [:]
        for (day, bySource) in nights {
            let pick = bySource.max { a, b in
                let aa = !a.value.asleep.isEmpty, bb = !b.value.asleep.isEmpty
                if aa != bb { return !aa }
                if a.value.hours != b.value.hours { return a.value.hours < b.value.hours }
                return a.key.rawValue > b.key.rawValue   // stable tie-break
            }
            guard let pick else { continue }
            let n = pick.value
            let total = n.hours
            guard total > 0 else { continue }
            let inBedAll = bySource.values.flatMap { $0.inBed }
            let cont = sleepContinuity(asleep: n.asleep, awake: n.awake,
                                       inBed: n.inBed.isEmpty ? inBedAll : n.inBed, hasStages: n.hasStages)
            out[day] = Night(source: pick.key, total: total,
                             deep: n.hasDeep ? n.deep : nil, rem: n.hasRem ? n.rem : nil,
                             awakenings: cont.awakenings, wasoMin: cont.wasoMin, efficiency: cont.efficiency)
        }
        return out
    }

    /// Sleep continuity from HealthKit segments. Awakenings / WASO are only
    /// reported when the night carries sleep-stage data (Watch, iOS 16+ style),
    /// because without it an absent awake segment means "unknown", not "none".
    /// Awake segments are counted only inside the first-to-last asleep span, so
    /// pre-sleep and post-wake time in bed is not WASO. Efficiency = asleep /
    /// time in bed (merged inBed, else the asleep span), capped at 100.
    nonisolated static func sleepContinuity(
        asleep: [(start: Date, end: Date)], awake: [(start: Date, end: Date)],
        inBed: [(start: Date, end: Date)], hasStages: Bool
    ) -> (awakenings: Int?, wasoMin: Double?, efficiency: Double?) {
        guard let first = asleep.map(\.start).min(), let last = asleep.map(\.end).max(), last > first else {
            return (nil, nil, nil)
        }
        let spanHours = last.timeIntervalSince(first) / 3600.0
        let asleepHours = mergedHours(asleep)
        let bedHours = max(mergedHours(inBed), spanHours)
        let eff = bedHours > 0 ? min(100, asleepHours / bedHours * 100) : nil
        guard hasStages else { return (nil, nil, eff) }
        // Clip awake segments to the asleep span, then merge.
        let clipped = awake.compactMap { a -> (start: Date, end: Date)? in
            let s = max(a.start, first), e = min(a.end, last)
            return e > s ? (s, e) : nil
        }
        let merged = mergeIntervals(clipped)
        let waso = merged.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 60.0 }
        return (merged.count, waso, eff)
    }

    nonisolated static func mergeIntervals(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        guard !intervals.isEmpty else { return [] }
        let sorted = intervals.sorted { $0.start < $1.start }
        var merged: [(start: Date, end: Date)] = [sorted[0]]
        for i in sorted.dropFirst() {
            if i.start <= merged[merged.count - 1].end {
                merged[merged.count - 1].end = max(merged[merged.count - 1].end, i.end)
            } else { merged.append(i) }
        }
        return merged
    }

    /// Merges overlapping/adjacent time intervals before summing so two
    /// sources logging the same stretch of sleep don't double-count it.
    nonisolated static func mergedHours(_ intervals: [(start: Date, end: Date)]) -> Double {
        guard !intervals.isEmpty else { return 0 }
        let sorted = intervals.sorted { $0.start < $1.start }
        var merged: [(start: Date, end: Date)] = [sorted[0]]
        for interval in sorted.dropFirst() {
            if interval.start <= merged[merged.count - 1].end {
                merged[merged.count - 1].end = max(merged[merged.count - 1].end, interval.end)
            } else {
                merged.append(interval)
            }
        }
        return merged.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 3600.0 }
    }

}
