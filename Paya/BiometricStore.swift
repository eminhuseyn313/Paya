import Foundation
import HealthKit
import SwiftUI
import UIKit

// MARK: - Biometric Source

enum BiometricSource: String, Codable, CaseIterable {
    case appleWatch
    case iPhone
    case amazfit
    case fitbit
    case whoop
    case oura
    case garmin
    case polar
    case withings
    case manual
    case unknown

    var displayName: String {
        switch self {
        case .appleWatch: return "Apple Watch"
        case .iPhone: return "iPhone"
        case .amazfit: return "Amazfit"
        case .fitbit: return "Fitbit"
        case .whoop: return "WHOOP"
        case .oura: return "Oura"
        case .garmin: return "Garmin"
        case .polar: return "Polar"
        case .withings: return "Withings"
        case .manual: return "Manual"
        case .unknown: return "Other"
        }
    }

    var icon: String {
        switch self {
        case .appleWatch: return "applewatch"
        case .iPhone: return "iphone"
        case .amazfit: return "watch.analog"
        case .fitbit: return "figure.walk"
        case .whoop: return "waveform.path.ecg"
        case .oura: return "circle.circle"
        case .garmin: return "location.north.circle"
        case .polar: return "heart.text.square"
        case .withings: return "scalemass"
        case .manual: return "square.and.pencil"
        case .unknown: return "questionmark.circle"
        }
    }

    /// Detect source from a HealthKit sample's source bundle identifier
    static func from(bundleId: String?) -> BiometricSource {
        guard let bundle = bundleId?.lowercased() else { return .unknown }

        if bundle.contains("com.apple.health") || bundle.contains("apple.health") {
            return .iPhone
        }
        if bundle.contains("com.apple.healthkit") {
            return .appleWatch
        }
        if bundle.contains("apple") && (bundle.contains("watch") || bundle.contains("nano")) {
            return .appleWatch
        }
        if bundle.contains("amazfit") || bundle.contains("zepp") || bundle.contains("huami") {
            return .amazfit
        }
        // Fitbit Air and newer Fitbit devices sync through the Google Health app.
        if bundle.contains("fitbit") || (bundle.contains("google") && (bundle.contains("health") || bundle.contains("fit"))) {
            return .fitbit
        }
        if bundle.contains("whoop") {
            return .whoop
        }
        if bundle.contains("oura") {
            return .oura
        }
        if bundle.contains("garmin") {
            return .garmin
        }
        if bundle.contains("polar") {
            return .polar
        }
        if bundle.contains("withings") {
            return .withings
        }
        return .unknown
    }
}

// MARK: - Biometric Type

enum BiometricType: String, Codable {
    case restingHR
    case hrv
    case sleepHours
    case sleepDeep
    case sleepREM
    case respiratoryRate
    case bloodOxygen
    case steps
    case activeEnergy
    case weight
    case wristTemp
    case walkingSteadiness
}

// MARK: - Biometric Sample

struct BiometricSample: Identifiable, Codable {
    let id: UUID
    let type: BiometricType
    let value: Double
    let date: Date
    let source: BiometricSource

    init(
        type: BiometricType,
        value: Double,
        date: Date,
        source: BiometricSource
    ) {
        self.id = UUID()
        self.type = type
        self.value = value
        self.date = date
        self.source = source
    }
}

// MARK: - Daily Summary

struct DailySummary: Identifiable {
    let id = UUID()
    let date: Date
    var restingHR: Double? = nil
    var hrv: Double? = nil
    var sleepHours: Double? = nil
    var sleepDeep: Double? = nil
    var sleepREM: Double? = nil
    var respiratoryRate: Double? = nil
    var bloodOxygen: Double? = nil
    var steps: Int? = nil
    var activeEnergy: Double? = nil
    var weight: Double? = nil
    var wristTemp: Double? = nil          // °C, overnight sleeping wrist temperature
    var walkingSteadiness: Double? = nil  // % — Apple's gait-stability score
    // Sleep continuity (from HealthKit awake segments). nil when the source
    // gives no sleep-stage data, so "no data" is never read as "0 awakenings".
    var sleepAwakenings: Int? = nil       // count of in-night awake segments
    var wasoMin: Double? = nil            // wake after sleep onset, minutes
    var sleepEfficiency: Double? = nil    // asleep / time in bed, 0-100
    var sources: Set<BiometricSource> = []
}

// MARK: - Biometric Store

@MainActor
@Observable
class BiometricStore {

    static let shared = BiometricStore()

    let healthStore = HKHealthStore()

    var isLoading: Bool = false
    var history: [DailySummary] = []
    var sourcesDetected: Set<BiometricSource> = []
    /// Which device wrote the newest sample of each signal, and when. Used by the Daily consultant
    /// ("Your wristband" line). Steps and active energy use the newest raw sample too.
    struct SignalOrigin { let source: BiometricSource; let lastDate: Date }
    var signalOrigins: [BiometricType: SignalOrigin] = [:]

    // MARK: - Load history from HealthKit

    /// When the last loadHistory finished, and how many days it covered (Jan 2 2027, fresh-data fix).
    private(set) var lastLoadedAt: Date? = nil
    private var lastDaysBack: Int = 30

    /// Reloads only when the last load is older than maxAge (or there is none). Screens call this when
    /// they appear, instead of "load once if empty", so new Health data (e.g. a Fitbit sync) shows up.
    func refreshIfStale(daysBack: Int = 30, maxAge: TimeInterval = 60) async {
        if let t = lastLoadedAt, Date().timeIntervalSince(t) < maxAge, lastDaysBack >= daysBack, !history.isEmpty { return }
        await loadHistory(daysBack: max(daysBack, lastDaysBack))
    }

    func loadHistory(daysBack: Int = 30) async {
        isLoading = true
        defer { isLoading = false; lastLoadedAt = Date(); lastDaysBack = daysBack }
        // Apple Health switched off in Paya: nothing is read, nothing is shown.
        guard SourcePrefs.appleHealthOn else { history = []; return }

        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -daysBack, to: endDate) ?? endDate

        var summaries: [Date: DailySummary] = [:]
        let calendar = Calendar.current

        // Helper to ensure a summary exists for a given day
        func daySummary(for date: Date) -> DailySummary {
            let dayStart = calendar.startOfDay(for: date)
            return summaries[dayStart] ?? DailySummary(date: dayStart)
        }
        func store(_ summary: DailySummary) {
            let dayStart = calendar.startOfDay(for: summary.date)
            summaries[dayStart] = summary
        }

        // Fetch each metric
        async let hrSamples = fetchSamples(
            type: .quantityType(forIdentifier: .restingHeartRate),
            unit: HKUnit.count().unitDivided(by: .minute()),
            startDate: startDate
        )
        async let hrvSamples = fetchSamples(
            type: .quantityType(forIdentifier: .heartRateVariabilitySDNN),
            unit: .secondUnit(with: .milli),
            startDate: startDate
        )
        async let respSamples = fetchSamples(
            type: .quantityType(forIdentifier: .respiratoryRate),
            unit: HKUnit.count().unitDivided(by: .minute()),
            startDate: startDate
        )
        async let spo2Samples = fetchSamples(
            type: .quantityType(forIdentifier: .oxygenSaturation),
            unit: .percent(),
            startDate: startDate
        )
        async let weightSamples = fetchSamples(
            type: .quantityType(forIdentifier: .bodyMass),
            unit: .gramUnit(with: .kilo),
            startDate: startDate
        )
        async let stepsSamples = fetchSamples(
            type: .quantityType(forIdentifier: .stepCount),
            unit: .count(),
            startDate: startDate
        )
        async let energySamples = fetchSamples(
            type: .quantityType(forIdentifier: .activeEnergyBurned),
            unit: .kilocalorie(),
            startDate: startDate
        )
        async let sleepData = fetchSleepSamples(startDate: startDate)
        async let wristTempSamples = fetchSamples(
            type: .quantityType(forIdentifier: .appleSleepingWristTemperature),
            unit: .degreeCelsius(),
            startDate: startDate
        )
        async let steadinessSamples = fetchSamples(
            type: .quantityType(forIdentifier: .appleWalkingSteadiness),
            unit: .percent(),
            startDate: startDate
        )

        let hr = await hrSamples
        let hrv = await hrvSamples
        let resp = await respSamples
        let spo2 = await spo2Samples
        let weight = await weightSamples
        let steps = await stepsSamples
        let energy = await energySamples
        let sleep = await sleepData
        let wristTemp = await wristTempSamples
        let steadiness = await steadinessSamples

        // Aggregate per day
        // Samples come newest first. Jan 2 2027: resting HR and weight keep the day's NEWEST value (they kept
        // the oldest, so a later update from a band or scale never showed). HRV keeps the overnight reading.
        var restingSet: Set<Date> = []
        for sample in SourcePrefs.pick(hr, .restingHR) where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            if restingSet.insert(calendar.startOfDay(for: sample.date)).inserted { s.restingHR = sample.value }
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }
        for sample in SourcePrefs.pick(hrv, .hrv) where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            s.hrv = sample.value
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }
        for sample in resp where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            s.respiratoryRate = sample.value
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }
        for sample in spo2 where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            s.bloodOxygen = sample.value * 100
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }
        var weightSet: Set<Date> = []
        for sample in SourcePrefs.pick(weight, .weight) where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            if weightSet.insert(calendar.startOfDay(for: sample.date)).inserted { s.weight = sample.value }
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }
        // Jan 2 2027: raw step / energy samples were summed across every device, so iPhone + Apple Watch +
        // Fitbit counted the same walk two or three times. Unless the person pinned one device or switched
        // Fitbit off, use Apple Health's own daily totals (it removes the overlap, like the Health app).
        let useHealthTotals = SourcePrefs.isOn(.fitbit)
        let stepTotals = (useHealthTotals && SourcePrefs.preferred(.steps) == nil)
            ? await fetchDailySums(.stepCount, unit: .count(), startDate: startDate) : nil
        let energyTotals = (useHealthTotals && SourcePrefs.preferred(.activeEnergy) == nil)
            ? await fetchDailySums(.activeEnergyBurned, unit: .kilocalorie(), startDate: startDate) : nil
        for (dayStart, stepCount) in stepTotals ?? aggregateDaily(SourcePrefs.pick(steps, .steps).filter { SourcePrefs.isOn($0.source) }) {
            var s = summaries[dayStart] ?? DailySummary(date: dayStart)
            s.steps = Int(stepCount)
            store(s)
        }
        for (dayStart, kcal) in energyTotals ?? aggregateDaily(SourcePrefs.pick(energy, .activeEnergy).filter { SourcePrefs.isOn($0.source) }) {
            var s = summaries[dayStart] ?? DailySummary(date: dayStart)
            s.activeEnergy = kcal
            store(s)
        }
        for (dayStart, sleepInfo) in sleep where sleepInfo.sources.isEmpty || sleepInfo.sources.contains(where: { SourcePrefs.isOn($0) }) {
            var s = summaries[dayStart] ?? DailySummary(date: dayStart)
            s.sleepHours = sleepInfo.total
            s.sleepDeep = sleepInfo.deep
            s.sleepREM = sleepInfo.rem
            s.sleepAwakenings = sleepInfo.awakenings
            s.wasoMin = sleepInfo.wasoMin
            s.sleepEfficiency = sleepInfo.efficiency
            for source in sleepInfo.sources {
                s.sources.insert(source)
                sourcesDetected.insert(source)
            }
            store(s)
        }
        for sample in wristTemp where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            s.wristTemp = sample.value
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }
        for sample in steadiness where SourcePrefs.isOn(sample.source) {
            var s = daySummary(for: sample.date)
            s.walkingSteadiness = sample.value * 100
            s.sources.insert(sample.source)
            sourcesDetected.insert(sample.source)
            store(s)
        }

        history = Array(summaries.values).sorted { $0.date > $1.date }

        // Newest sample per signal -> which device and when (no readings are kept here).
        var origins: [BiometricType: SignalOrigin] = [:]
        func note(_ type: BiometricType, _ xs: [BiometricSample]) {
            if let m = xs.max(by: { $0.date < $1.date }) { origins[type] = SignalOrigin(source: m.source, lastDate: m.date) }
        }
        note(.restingHR, hr); note(.hrv, hrv); note(.respiratoryRate, resp); note(.bloodOxygen, spo2)
        note(.weight, weight); note(.steps, steps); note(.activeEnergy, energy)
        note(.wristTemp, wristTemp); note(.walkingSteadiness, steadiness)
        if let (day, info) = sleep.max(by: { $0.key < $1.key }) {
            // Prefer a non-phone source when several wrote the same night (a wristband beats the iPhone).
            let src = info.sources.first { $0 != .iPhone && $0 != .unknown } ?? info.sources.first ?? .unknown
            origins[.sleepHours] = SignalOrigin(source: src, lastDate: day)
        }
        signalOrigins = origins
    }

    // MARK: - Live updates (Jan 2 2027)
    // Emin: sleep in Apple Health went 7 h 11 m -> 7 h 55 m after the Fitbit app synced, Paya kept the old
    // number. Paya only read Health when a screen loaded. Now an HKObserverQuery per signal tells Paya when
    // new samples land (another app's sync included); while Paya is open it reloads and posts
    // .healthDataChanged so Home and Health redraw.
    private var observers: [HKObserverQuery] = []
    private var pendingLiveRefresh: Task<Void, Never>? = nil

    func startLiveUpdates() {
        guard observers.isEmpty, HKHealthStore.isHealthDataAvailable(), SourcePrefs.appleHealthOn else { return }
        var types: [HKSampleType] = []
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.append(t) }
        for id in [HKQuantityTypeIdentifier.stepCount, .restingHeartRate, .heartRateVariabilitySDNN, .heartRate,
                   .bodyMass, .activeEnergyBurned, .respiratoryRate, .oxygenSaturation] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.append(t) }
        }
        for t in types {
            let q = HKObserverQuery(sampleType: t, predicate: nil) { _, completion, error in
                completion()
                guard error == nil else { return }
                Task { @MainActor in BiometricStore.shared.scheduleLiveRefresh() }
            }
            healthStore.execute(q)
            observers.append(q)
        }
    }

    /// Many samples arrive in one sync: wait a few seconds, then reload once.
    func scheduleLiveRefresh() {
        pendingLiveRefresh?.cancel()
        pendingLiveRefresh = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
            await self.loadHistory(daysBack: self.lastDaysBack)
            NotificationCenter.default.post(name: .healthDataChanged, object: nil)
        }
    }

    // MARK: - Fetch quantity samples

    private func fetchSamples(
        type: HKQuantityType?,
        unit: HKUnit,
        startDate: Date
    ) async -> [BiometricSample] {
        guard let type = type else { return [] }

        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: Date(),
            options: []
        )
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sort]
            ) { _, samples, _ in
                guard let samples = samples as? [HKQuantitySample] else {
                    continuation.resume(returning: [])
                    return
                }
                let mapped: [BiometricSample] = samples.map { sample in
                    let source = BiometricSource.from(
                        bundleId: sample.sourceRevision.source.bundleIdentifier
                    )
                    let value = sample.quantity.doubleValue(for: unit)
                    let biometricType: BiometricType = {
                        switch type.identifier {
                        case HKQuantityTypeIdentifier.restingHeartRate.rawValue: return .restingHR
                        case HKQuantityTypeIdentifier.heartRateVariabilitySDNN.rawValue: return .hrv
                        case HKQuantityTypeIdentifier.respiratoryRate.rawValue: return .respiratoryRate
                        case HKQuantityTypeIdentifier.oxygenSaturation.rawValue: return .bloodOxygen
                        case HKQuantityTypeIdentifier.bodyMass.rawValue: return .weight
                        case HKQuantityTypeIdentifier.stepCount.rawValue: return .steps
                        case HKQuantityTypeIdentifier.activeEnergyBurned.rawValue: return .activeEnergy
                        case HKQuantityTypeIdentifier.appleSleepingWristTemperature.rawValue: return .wristTemp
                        case HKQuantityTypeIdentifier.appleWalkingSteadiness.rawValue: return .walkingSteadiness
                        default: return .restingHR
                        }
                    }()
                    return BiometricSample(
                        type: biometricType,
                        value: value,
                        date: sample.endDate,
                        source: source
                    )
                }
                continuation.resume(returning: mapped)
            }
            healthStore.execute(query)
        }
    }

    // MARK: - Sleep aggregation

    private func fetchSleepSamples(startDate: Date) async -> [Date: (total: Double, deep: Double?, rem: Double?, awakenings: Int?, wasoMin: Double?, efficiency: Double?, sources: Set<BiometricSource>)] {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return [:]
        }

        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: Date(),
            options: []
        )

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, _ in
                guard let samples = samples as? [HKCategorySample] else {
                    continuation.resume(returning: [:])
                    return
                }

                let calendar = Calendar.current

                // Group raw intervals by wake-up day first, split into real
                // asleep-stage intervals vs. inBed-only intervals, and
                // separately track per-sample deep/rem hours and sources —
                // matching HealthMetricsProvider.fetchSleepRobust's logic so
                // the two pipelines agree instead of silently diverging
                // (this one previously summed every sample's duration
                // directly with no overlap handling, so two overlapping
                // sources — e.g. Watch + iPhone, or Watch + a third-party
                // band — double-counted the same sleep; it also had no
                // inBed fallback, so a device that only logs "in bed" time
                // showed zero sleep here while the Dashboard's figure,
                // sourced from the other pipeline, showed a real number).
                // Jan 2 2027: one device per night. Paya used to merge every device's intervals into one
                // night (Apple Watch + Fitbit gave more hours than either, and more than Apple Health shows).
                // Now each night is built per device and the device with the most sleep is used, which is
                // what Apple Health shows when a band's full night lands (7 h 55 m in Emin's report).
                struct Night {
                    var asleep: [(start: Date, end: Date)] = []
                    var inBed: [(start: Date, end: Date)] = []
                    var awake: [(start: Date, end: Date)] = []
                    var deep: Double = 0
                    var rem: Double = 0
                    var hasDeep = false
                    var hasRem = false
                    var hasStages = false
                }
                var nights: [Date: [BiometricSource: Night]] = [:]

                for sample in samples {
                    let hoursDelta = sample.endDate.timeIntervalSince(sample.startDate) / 3600.0
                    let dayStart = calendar.startOfDay(for: sample.endDate)
                    let source = BiometricSource.from(bundleId: sample.sourceRevision.source.bundleIdentifier)
                    // Fitbit switched off in Paya: its nights are left out (other devices still count).
                    guard SourcePrefs.isOn(source) else { continue }
                    var n = nights[dayStart]?[source] ?? Night()
                    let iv = (start: sample.startDate, end: sample.endDate)
                    switch sample.value {
                    case HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue:
                        n.asleep.append(iv)
                    case HKCategoryValueSleepAnalysis.asleepCore.rawValue:
                        n.hasStages = true; n.asleep.append(iv)
                    case HKCategoryValueSleepAnalysis.awake.rawValue:
                        n.awake.append(iv)
                    case HKCategoryValueSleepAnalysis.asleepDeep.rawValue:
                        n.hasStages = true; n.hasDeep = true; n.asleep.append(iv); n.deep += hoursDelta
                    case HKCategoryValueSleepAnalysis.asleepREM.rawValue:
                        n.hasStages = true; n.hasRem = true; n.asleep.append(iv); n.rem += hoursDelta
                    case HKCategoryValueSleepAnalysis.inBed.rawValue:
                        n.inBed.append(iv)
                    default:
                        continue
                    }
                    nights[dayStart, default: [:]][source] = n
                }

                var result: [Date: (total: Double, deep: Double?, rem: Double?, awakenings: Int?, wasoMin: Double?, efficiency: Double?, sources: Set<BiometricSource>)] = [:]
                for (day, bySource) in nights {
                    func hours(_ n: Night) -> Double {
                        n.asleep.isEmpty ? Self.mergedHours(n.inBed) : Self.mergedHours(n.asleep)
                    }
                    // Real asleep data beats in-bed-only (the iPhone's bedtime), then the longest night wins.
                    let pick = bySource.max { a, b in
                        let aa = !a.value.asleep.isEmpty, bb = !b.value.asleep.isEmpty
                        if aa != bb { return !aa }
                        return hours(a.value) < hours(b.value)
                    }
                    guard let pick else { continue }
                    let src = pick.key, n = pick.value
                    let totalHours = hours(n)
                    guard totalHours > 0 else { continue }
                    // In-bed time from any device still frames efficiency for the chosen night.
                    let inBedAll = bySource.values.flatMap { $0.inBed }
                    let cont = Self.sleepContinuity(asleep: n.asleep,
                                                    awake: n.awake,
                                                    inBed: n.inBed.isEmpty ? inBedAll : n.inBed,
                                                    hasStages: n.hasStages)
                    result[day] = (
                        total: totalHours,
                        deep: n.hasDeep ? n.deep : nil,
                        rem: n.hasRem ? n.rem : nil,
                        awakenings: cont.awakenings,
                        wasoMin: cont.wasoMin,
                        efficiency: cont.efficiency,
                        sources: [src]
                    )
                }
                continuation.resume(returning: result)
            }
            healthStore.execute(query)
        }
    }

    /// Sleep continuity from HealthKit segments. Awakenings / WASO are only
    /// reported when the night carries sleep-stage data (Watch, iOS 16+ style),
    /// because without it an absent awake segment means "unknown", not "none".
    /// Awake segments are counted only inside the first-to-last asleep span, so
    /// pre-sleep and post-wake time in bed is not WASO. Efficiency = asleep /
    /// time in bed (merged inBed, else the asleep span), capped at 100.
    private nonisolated static func sleepContinuity(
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

    private nonisolated static func mergeIntervals(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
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
    private nonisolated static func mergedHours(_ intervals: [(start: Date, end: Date)]) -> Double {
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

    // MARK: - Daily aggregation for cumulative samples

    /// Apple Health's de-duplicated total per calendar day (HKStatisticsCollectionQuery, cumulative sum).
    /// nil when the query fails, so the caller falls back to the raw samples.
    private func fetchDailySums(_ id: HKQuantityTypeIdentifier, unit: HKUnit, startDate: Date) async -> [Date: Double]? {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return nil }
        let calendar = Calendar.current
        let anchor = calendar.startOfDay(for: startDate)
        let predicate = HKQuery.predicateForSamples(withStart: anchor, end: Date(), options: [])
        return await withCheckedContinuation { continuation in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                options: .cumulativeSum, anchorDate: anchor,
                                                intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, collection, error in
                guard error == nil, let collection else { continuation.resume(returning: nil); return }
                var out: [Date: Double] = [:]
                collection.enumerateStatistics(from: anchor, to: Date()) { stats, _ in
                    if let v = stats.sumQuantity()?.doubleValue(for: unit), v > 0 {
                        out[calendar.startOfDay(for: stats.startDate)] = v
                    }
                }
                continuation.resume(returning: out)
            }
            healthStore.execute(q)
        }
    }

    private func aggregateDaily(_ samples: [BiometricSample]) -> [Date: Double] {
        let calendar = Calendar.current
        var result: [Date: Double] = [:]
        for s in samples {
            let day = calendar.startOfDay(for: s.date)
            result[day] = (result[day] ?? 0) + s.value
        }
        return result
    }

    // MARK: - Convenience accessors

    var today: DailySummary? {
        let today = Calendar.current.startOfDay(for: Date())
        return history.first { Calendar.current.isDate($0.date, inSameDayAs: today) }
    }

    var yesterday: DailySummary? {
        guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) else {
            return nil
        }
        return history.first { Calendar.current.isDate($0.date, inSameDayAs: yesterday) }
    }

    // MARK: - Baseline calculation

    struct Baseline {
        var mean: Double
        var stdDev: Double
        var samples: Int
    }

    /// Computes user's baseline for a metric over the last `days` days.
    func baseline(for type: BiometricType, days: Int = 14) -> Baseline? {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let values = history
            .filter { $0.date >= cutoff }
            .compactMap { day -> Double? in
                switch type {
                case .restingHR:       return day.restingHR
                case .hrv:             return day.hrv
                case .sleepHours:      return day.sleepHours
                case .sleepDeep:       return day.sleepDeep
                case .sleepREM:        return day.sleepREM
                case .respiratoryRate: return day.respiratoryRate
                case .bloodOxygen:     return day.bloodOxygen
                case .weight:          return day.weight
                case .steps:           return day.steps.map(Double.init)
                case .activeEnergy:    return day.activeEnergy
                case .wristTemp:       return day.wristTemp
                case .walkingSteadiness: return day.walkingSteadiness
                }
            }

        guard values.count >= 3 else { return nil }

        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0.0) { $0 + pow($1 - mean, 2) } / Double(values.count)
        let stdDev = sqrt(variance)

        return Baseline(mean: mean, stdDev: stdDev, samples: values.count)
    }

    /// Returns the z-score of today's value for a metric (how many stddevs from baseline).
    func zScoreToday(for type: BiometricType) -> Double? {
        guard let today = today,
              let baseline = baseline(for: type),
              baseline.stdDev > 0 else { return nil }

        let value: Double? = {
            switch type {
            case .restingHR:       return today.restingHR
            case .hrv:             return today.hrv
            case .sleepHours:      return today.sleepHours
            case .sleepDeep:       return today.sleepDeep
            case .sleepREM:        return today.sleepREM
            case .respiratoryRate: return today.respiratoryRate
            case .bloodOxygen:     return today.bloodOxygen
            case .weight:          return today.weight
            case .steps:           return today.steps.map(Double.init)
            case .activeEnergy:    return today.activeEnergy
            case .wristTemp:       return today.wristTemp
            case .walkingSteadiness: return today.walkingSteadiness
            }
        }()

        guard let v = value else { return nil }
        return (v - baseline.mean) / baseline.stdDev
    }

    /// Z-scores for the last `days` days (oldest first), against the same
    /// 14-day baseline `zScoreToday` uses — a short trend window read
    /// against a longer, more stable reference. Used by FlareForecastEngine
    /// to detect a signal trending toward the flare zone even on a day its
    /// same-day z-score isn't elevated yet.
    func recentZScores(for type: BiometricType, days: Int = 5) -> [(date: Date, z: Double)] {
        guard let baseline = baseline(for: type), baseline.stdDev > 0 else { return [] }
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()

        func value(_ day: DailySummary) -> Double? {
            switch type {
            case .restingHR:       return day.restingHR
            case .hrv:             return day.hrv
            case .sleepHours:      return day.sleepHours
            case .sleepDeep:       return day.sleepDeep
            case .sleepREM:        return day.sleepREM
            case .respiratoryRate: return day.respiratoryRate
            case .bloodOxygen:     return day.bloodOxygen
            case .weight:          return day.weight
            case .steps:           return day.steps.map(Double.init)
            case .activeEnergy:    return day.activeEnergy
            case .wristTemp:       return day.wristTemp
            case .walkingSteadiness: return day.walkingSteadiness
            }
        }

        return history
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }
            .compactMap { day in
                guard let v = value(day) else { return nil }
                return (day.date, (v - baseline.mean) / baseline.stdDev)
            }
    }
}

extension Notification.Name {
    /// Posted after BiometricStore reloaded because Apple Health got new samples (Jan 2 2027).
    static let healthDataChanged = Notification.Name("paya.healthDataChanged")
}
