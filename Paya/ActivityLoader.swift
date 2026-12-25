import Foundation
import HealthKit
import CoreLocation

// MARK: - Activity loader
//
// Reads one Apple Health workout plus its route, heart rate and cadence and
// turns them into an `ActivityDetail`. Everything stays on device: route
// points are only held in memory while a screen is open and are never
// uploaded or written to SwiftData / Supabase.

enum ActivityLoader {

    private static var store: HKHealthStore { HealthKitManager.shared.healthStore }

    static func workout(id: String) async -> HKWorkout? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return await withCheckedContinuation { cont in
            let q = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: HKQuery.predicateForObject(with: uuid),
                limit: 1, sortDescriptors: nil
            ) { _, samples, _ in
                cont.resume(returning: samples?.first as? HKWorkout)
            }
            store.execute(q)
        }
    }

    /// Raw GPS fixes of a workout; empty when the workout has no route
    /// (indoor, swim, route permission not granted, or Health has none).
    static func route(for workout: HKWorkout) async -> [CLLocation] {
        let routes: [HKWorkoutRoute] = await withCheckedContinuation { cont in
            let q = HKSampleQuery(
                sampleType: HKSeriesType.workoutRoute(),
                predicate: HKQuery.predicateForObjects(from: workout),
                limit: HKObjectQueryNoLimit, sortDescriptors: nil
            ) { _, samples, _ in
                cont.resume(returning: (samples as? [HKWorkoutRoute]) ?? [])
            }
            store.execute(q)
        }
        var all: [CLLocation] = []
        for r in routes {
            let part: [CLLocation] = await withCheckedContinuation { cont in
                var collected: [CLLocation] = []
                var resumed = false
                let q = HKWorkoutRouteQuery(route: r) { _, locs, done, error in
                    if let locs { collected.append(contentsOf: locs) }
                    if (done || error != nil) && !resumed {
                        resumed = true
                        cont.resume(returning: collected)
                    }
                }
                store.execute(q)
            }
            all.append(contentsOf: part)
        }
        return all
    }

    private static func sum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return nil }
        return await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate),
                options: .cumulativeSum
            ) { _, stats, _ in
                cont.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(q)
        }
    }

    private static func average(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return nil }
        return await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate),
                options: .discreteAverage
            ) { _, stats, _ in
                cont.resume(returning: stats?.averageQuantity()?.doubleValue(for: unit))
            }
            store.execute(q)
        }
    }

    private static func distanceMeters(_ w: HKWorkout) -> Double? {
        let ids: [HKQuantityTypeIdentifier] = [.distanceWalkingRunning, .distanceCycling, .distanceSwimming]
        for id in ids {
            if let t = HKObjectType.quantityType(forIdentifier: id),
               let m = w.statistics(for: t)?.sumQuantity()?.doubleValue(for: .meter()), m > 0 {
                return m
            }
        }
        return nil
    }

    private static func weather(from w: HKWorkout) -> ActivityWeather? {
        guard let md = w.metadata else { return nil }
        var out = ActivityWeather(source: "apple")
        if let t = md[HKMetadataKeyWeatherTemperature] as? HKQuantity {
            out.temperatureC = t.doubleValue(for: .degreeCelsius())
        }
        if let h = md[HKMetadataKeyWeatherHumidity] as? HKQuantity {
            out.humidity = h.doubleValue(for: .percent()) * 100
        }
        return out.temperatureC == nil && out.humidity == nil ? nil : out
    }

    static func load(workoutId: String, female: Bool, maxHR: Double) async -> ActivityDetail? {
        guard let w = await workout(id: workoutId) else { return nil }
        let kind = ActivityKind(w.workoutActivityType)
        let md = w.metadata ?? [:]
        let isIndoor = (md[HKMetadataKeyIndoorWorkout] as? Bool) ?? false

        async let hrTask = HealthKitManager.shared.fetchHeartRateSamples(since: w.startDate, until: w.endDate)
        async let restTask = HealthKitManager.shared.fetchRestingHR()
        let locations: [CLLocation] = (kind.canHaveRoute && !isIndoor) ? await route(for: w) : []
        let hr = await hrTask
        let rest = Double(await restTask ?? 60)

        let track = ActivityAnalyzer.buildTrack(locations, kind: kind)
        let hasTrack = track.count > 5
        let elapsed = w.endDate.timeIntervalSince(w.startDate)
        let moving = hasTrack ? max(1, track.last!.moving) : max(1, w.duration)  // preflight-ok: guarded by hasTrack

        var dist = distanceMeters(w)
        if dist == nil, hasTrack { dist = track.last!.dist }  // preflight-ok: guarded by hasTrack

        var kcal: Double?
        if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            kcal = w.statistics(for: t)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        }

        let hrValues = hr.map(\.bpm)
        let avgHR = hrValues.isEmpty ? nil : Int((hrValues.reduce(0, +) / Double(hrValues.count)).rounded())
        let peakHR = hrValues.max().map { Int($0.rounded()) }

        var elevation: Double?
        if let q = md[HKMetadataKeyElevationAscended] as? HKQuantity {
            elevation = q.doubleValue(for: .meter())
        } else if hasTrack {
            elevation = ActivityAnalyzer.elevationGain(track.map(\.alt))
        }

        var spm: Double?
        var rpm: Double?
        if kind == .walk || kind == .run || kind == .hike {
            if let steps = await sum(.stepCount, unit: .count(), from: w.startDate, to: w.endDate), steps > 20 {
                spm = steps / (moving / 60)
            }
        } else if kind == .ride {
            if let c = await average(.cyclingCadence, unit: HKUnit.count().unitDivided(by: .minute()), from: w.startDate, to: w.endDate), c > 0 {
                rpm = c
            }
        }

        let unit = ActivityUnits.unitLength
        let splits = hasTrack ? ActivityAnalyzer.splits(track: track, unit: unit, hr: hr) : []
        let profile = hasTrack ? ActivityAnalyzer.profile(track: track, hr: hr) : []
        let targets: [Double] = [1000, 1609.344, 5000, 10000, 20000]
        let efforts = hasTrack ? ActivityAnalyzer.bestEfforts(track: track, targets: targets) : [:]

        let trimp = ActivityAnalyzer.trimp(hr: hr, restHR: rest, maxHR: maxHR, female: female)
        let zones = ActivityAnalyzer.zoneSeconds(hr: hr, maxHR: maxHR)

        var lap: Double?
        var laps: Int?
        if kind == .swim {
            if let q = md[HKMetadataKeyLapLength] as? HKQuantity {
                lap = q.doubleValue(for: .meter())
                if let d = dist, let l = lap, l > 0 { laps = Int((d / l).rounded()) }
            }
        }

        return ActivityDetail(
            workoutId: workoutId, kind: kind, start: w.startDate, end: w.endDate,
            elapsedSeconds: elapsed, movingSeconds: moving, distanceMeters: dist,
            activeKcal: kcal, avgHR: avgHR, maxHR: peakHR, elevationGain: elevation,
            stepsPerMinute: spm, cadenceRPM: rpm, route: locations, track: track,
            splits: splits, profile: profile, hrSamples: hr, zoneSeconds: zones,
            trimp: trimp, bestEfforts: efforts, weatherFromHealth: weather(from: w),
            isIndoor: isIndoor, poolLaps: laps, lapLengthMeters: lap
        )
    }
}
