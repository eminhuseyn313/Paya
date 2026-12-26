import Foundation
import HealthKit
import Observation

// MARK: - Sleep stages, last 30 nights
// (Value types are `nonisolated`: the project defaults to MainActor, and they are
// built on the HealthKit callback queue.)
//
// Reads HealthKit sleepAnalysis (the read type is already requested by
// HealthKitManager.readTypes, so no new permission prompt). Nights are grouped
// by wake-up day (the calendar day the sample ENDS on), the same rule
// BiometricStore.fetchSleepSamples uses, so the numbers line up with the
// Sleep score card.
//
// Several sources can write sleep at once (Apple Watch, iPhone, a third-party
// band). To avoid double counting, the night is built from the ONE source that
// wrote the most stage time (core/deep/REM). inBed samples from any source are
// only used to work out time in bed for the efficiency figure.
// Stage data is an estimate from wrist motion and heart rate. Not medical.

nonisolated enum SleepStage: Int, CaseIterable, Sendable {
    case awake = 0, rem = 1, core = 2, deep = 3

    /// Chart order, top to bottom.
    static let chartOrder: [SleepStage] = [.awake, .rem, .core, .deep]

    @MainActor var label: String {
        switch self {
        case .awake: return Tr.t("Awake")
        case .rem:   return Tr.t("REM")
        case .core:  return Tr.t("Core")
        case .deep:  return Tr.t("Deep")
        }
    }
}

nonisolated struct SleepSegment: Identifiable, Sendable {
    let id = UUID()
    let stage: SleepStage
    let start: Date
    let end: Date
    var seconds: TimeInterval { end.timeIntervalSince(start) }
}

nonisolated struct SleepNight: Identifiable, Sendable {
    /// Start of the wake-up day.
    let id: Date
    let segments: [SleepSegment]
    /// First and last moment in bed / asleep.
    let bedStart: Date
    let bedEnd: Date
    let secondsByStage: [SleepStage: TimeInterval]
    /// Total asleep (core + deep + REM, or unspecified asleep when no stages).
    let asleepSeconds: TimeInterval
    let inBedSeconds: TimeInterval
    /// False when the source only wrote "asleep" without stages (no hypnogram).
    let hasStages: Bool

    var wakeDay: Date { id }
    /// asleep / in bed, 0...1. Nil when we cannot tell.
    var efficiency: Double? {
        guard inBedSeconds > 0, asleepSeconds > 0 else { return nil }
        return min(1, asleepSeconds / inBedSeconds)
    }
    func seconds(_ stage: SleepStage) -> TimeInterval { secondsByStage[stage] ?? 0 }
}

@MainActor
@Observable
final class SleepStagesStore {
    static let shared = SleepStagesStore()

    /// Newest night first.
    private(set) var nights: [SleepNight] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false

    private let healthStore = HKHealthStore()

    /// Loads the last `daysBack` nights. Safe to call repeatedly; skips overlapping loads.
    func load(daysBack: Int = 30) async {
        guard SourcePrefs.appleHealthOn else { return }
        guard !isLoading else { return }
        guard HKHealthStore.isHealthDataAvailable(),
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            hasLoaded = true
            return
        }
        isLoading = true
        defer { isLoading = false; hasLoaded = true }

        if !HealthKitManager.shared.isAuthorized {
            await HealthKitManager.shared.requestAuthorization()
        }

        let cal = Calendar.current
        let now = Date()
        // Start a day earlier than needed so a night that began before midnight is whole.
        guard let start = cal.date(byAdding: .day, value: -(daysBack + 1), to: cal.startOfDay(for: now)) else { return }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: [])

        let built: [SleepNight] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            ) { _, samples, _ in
                guard let samples = samples as? [HKCategorySample] else {
                    continuation.resume(returning: [])
                    return
                }
                continuation.resume(returning: Self.buildNights(from: samples, daysBack: daysBack))
            }
            healthStore.execute(query)
        }
        nights = built
    }

    // MARK: - Building (pure, runs on the HealthKit callback queue)

    private nonisolated static func buildNights(from samples: [HKCategorySample], daysBack: Int) -> [SleepNight] {
        let cal = Calendar.current
        var byDay: [Date: [HKCategorySample]] = [:]
        for s in samples {
            byDay[cal.startOfDay(for: s.endDate), default: []].append(s)
        }
        let oldest = cal.date(byAdding: .day, value: -daysBack, to: cal.startOfDay(for: Date())) ?? .distantPast

        var result: [SleepNight] = []
        for (day, daySamples) in byDay where day >= oldest {
            if let night = buildNight(day: day, samples: daySamples) { result.append(night) }
        }
        return result.sorted { $0.id > $1.id }
    }

    private nonisolated static func stage(for value: Int) -> SleepStage? {
        switch value {
        case HKCategoryValueSleepAnalysis.asleepCore.rawValue:  return .core
        case HKCategoryValueSleepAnalysis.asleepDeep.rawValue:  return .deep
        case HKCategoryValueSleepAnalysis.asleepREM.rawValue:   return .rem
        case HKCategoryValueSleepAnalysis.awake.rawValue:       return .awake
        default: return nil
        }
    }

    private nonisolated static func buildNight(day: Date, samples: [HKCategorySample]) -> SleepNight? {
        let asleepStageValues: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue
        ]

        // Pick the source that wrote the most staged sleep.
        var stagedSecondsBySource: [String: TimeInterval] = [:]
        for s in samples where asleepStageValues.contains(s.value) {
            stagedSecondsBySource[s.sourceRevision.source.bundleIdentifier, default: 0] += s.endDate.timeIntervalSince(s.startDate)
        }
        let bestSource = stagedSecondsBySource.max(by: { $0.value < $1.value })?.key

        // Time in bed from inBed samples (any source), merged so overlaps count once.
        let inBedIntervals = samples
            .filter { $0.value == HKCategoryValueSleepAnalysis.inBed.rawValue }
            .map { (start: $0.startDate, end: $0.endDate) }
        let inBedMerged = mergedSeconds(inBedIntervals)

        if let bestSource {
            let mine = samples.filter { $0.sourceRevision.source.bundleIdentifier == bestSource }
            var segs: [SleepSegment] = []
            var totals: [SleepStage: TimeInterval] = [:]
            for s in mine {
                guard let st = stage(for: s.value), s.endDate > s.startDate else { continue }
                segs.append(SleepSegment(stage: st, start: s.startDate, end: s.endDate))
                totals[st, default: 0] += s.endDate.timeIntervalSince(s.startDate)
            }
            segs.sort { $0.start < $1.start }
            guard let first = segs.first, let last = segs.max(by: { $0.end < $1.end }) else { return nil }
            let asleep = totals[.core, default: 0] + totals[.deep, default: 0] + totals[.rem, default: 0]
            // Ignore short naps / fragments (under 30 min asleep).
            guard asleep >= 30 * 60 else { return nil }
            let span = last.end.timeIntervalSince(first.start)
            let inBed = max(inBedMerged, span)
            return SleepNight(
                id: day, segments: segs,
                bedStart: first.start, bedEnd: last.end,
                secondsByStage: totals, asleepSeconds: asleep,
                inBedSeconds: inBed, hasStages: true
            )
        }

        // No stages: fall back to "asleep (unspecified)" total, no hypnogram.
        let unspecified = samples
            .filter { $0.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue }
            .map { (start: $0.startDate, end: $0.endDate) }
        let asleep = mergedSeconds(unspecified)
        guard asleep >= 30 * 60,
              let firstStart = unspecified.map({ $0.start }).min(),
              let lastEnd = unspecified.map({ $0.end }).max() else { return nil }
        return SleepNight(
            id: day, segments: [],
            bedStart: firstStart, bedEnd: lastEnd,
            secondsByStage: [:], asleepSeconds: asleep,
            inBedSeconds: max(inBedMerged, asleep), hasStages: false
        )
    }

    private nonisolated static func mergedSeconds(_ intervals: [(start: Date, end: Date)]) -> TimeInterval {
        let sorted = intervals.sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var curStart: Date?
        var curEnd: Date?
        for iv in sorted {
            if let cs = curStart, let ce = curEnd {
                if iv.start <= ce {
                    if iv.end > ce { curEnd = iv.end }
                } else {
                    total += ce.timeIntervalSince(cs)
                    curStart = iv.start
                    curEnd = iv.end
                }
            } else {
                curStart = iv.start
                curEnd = iv.end
            }
        }
        if let cs = curStart, let ce = curEnd { total += ce.timeIntervalSince(cs) }
        return total
    }
}
