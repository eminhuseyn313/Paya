import Foundation
import HealthKit
import CoreLocation
import SwiftUI

// MARK: - Activity kinds
//
// Non-gym activities imported from Apple Health (walks, runs, rides, hikes,
// swims...). Everything here is derived from data the user already has in
// Apple Health; nothing in this file touches the network.

enum ActivityKind: String, Codable {
    case walk, run, hike, ride, swim, other

    init(_ type: HKWorkoutActivityType) {
        switch type {
        case .walking: self = .walk
        case .running: self = .run
        case .hiking: self = .hike
        case .cycling, .handCycling: self = .ride
        case .swimming: self = .swim
        default: self = .other
        }
    }

    /// Matches the labels ExternalWorkoutImporter writes into `sessionType`.
    init(sessionLabel: String) {
        switch sessionLabel {
        case "Walk": self = .walk
        case "Run": self = .run
        case "Hike": self = .hike
        case "Ride": self = .ride
        case "Swim": self = .swim
        default: self = .other
        }
    }

    var title: String {
        switch self {
        case .walk: return Tr.t("Walk")
        case .run: return Tr.t("Run")
        case .hike: return Tr.t("Hike")
        case .ride: return Tr.t("Ride")
        case .swim: return Tr.t("Swim")
        case .other: return Tr.t("Workout")
        }
    }

    var plural: String {
        switch self {
        case .walk: return Tr.t("walks")
        case .run: return Tr.t("runs")
        case .hike: return Tr.t("hikes")
        case .ride: return Tr.t("rides")
        case .swim: return Tr.t("swims")
        case .other: return Tr.t("workouts")
        }
    }

    var icon: String {
        switch self {
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .hike: return "figure.hiking"
        case .ride: return "figure.outdoor.cycle"
        case .swim: return "figure.pool.swim"
        case .other: return "figure.mixed.cardio"
        }
    }

    var color: Color {
        switch self {
        case .walk, .hike: return Pulse.positive
        case .run: return Pulse.energy
        case .ride: return Pulse.hydration
        case .swim: return Pulse.recovery
        case .other: return Pulse.ai
        }
    }

    /// Pace (min/km) reads naturally; cycling reads as speed (km/h).
    var usesPace: Bool { self == .walk || self == .run || self == .hike }
    var usesSpeed: Bool { self == .ride }
    var canHaveRoute: Bool { self == .walk || self == .run || self == .hike || self == .ride }
}

// MARK: - Units and formatting

enum ActivityUnits {
    static var useMiles: Bool { Locale.current.measurementSystem != .metric }
    static var unitLength: Double { useMiles ? 1609.344 : 1000 }
    static var distanceUnit: String { useMiles ? "mi" : "km" }

    static func distance(_ meters: Double) -> String {
        let v = meters / unitLength
        return String(format: v >= 10 ? "%.1f" : "%.2f", v)
    }

    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    static func duration(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded())
        if m >= 60 { return "\(m / 60)h \(m % 60)m" }
        return "\(m) min"
    }

    /// seconds per kilometre -> "m:ss" per chosen unit.
    static func pace(secPerKm: Double) -> String {
        guard secPerKm.isFinite, secPerKm > 0 else { return "—" }
        let perUnit = secPerKm * (unitLength / 1000)
        return clock(perUnit)
    }

    static func speed(metersPerSecond: Double) -> String {
        guard metersPerSecond.isFinite, metersPerSecond > 0 else { return "—" }
        let perHour = metersPerSecond * 3600 / unitLength
        return String(format: "%.1f", perHour)
    }

    static var paceUnit: String { "/" + distanceUnit }
    static var speedUnit: String { useMiles ? "mph" : "km/h" }

    static func elevation(_ meters: Double) -> String {
        useMiles ? String(format: "%.0f ft", meters * 3.28084) : String(format: "%.0f m", meters)
    }

    static func temperature(_ celsius: Double) -> String {
        useMiles ? String(format: "%.0f°F", celsius * 9 / 5 + 32) : String(format: "%.0f°C", celsius)
    }

    static func wind(_ kmh: Double) -> String {
        useMiles ? String(format: "%.0f mph", kmh / 1.609344) : String(format: "%.0f km/h", kmh)
    }
}

// MARK: - Loaded activity

struct ActivitySplit: Identifiable {
    var id: Int { index }
    let index: Int
    let distance: Double          // metres in this split (last one may be partial)
    let seconds: Double           // moving seconds
    let avgHR: Int?
    let elevationGain: Double
    var isPartial: Bool
    var secPerKm: Double { distance > 0 ? seconds / distance * 1000 : 0 }
    var metersPerSecond: Double { seconds > 0 ? distance / seconds : 0 }
}

struct ActivityProfilePoint: Identifiable {
    var id: Int { index }
    let index: Int
    let distance: Double          // cumulative metres
    let speed: Double?            // m/s, smoothed
    let hr: Double?
    let altitude: Double?
    let coordinate: CLLocationCoordinate2D
}

struct ActivityWeather: Codable, Equatable {
    var temperatureC: Double?
    var apparentC: Double?
    var humidity: Double?
    var windKmh: Double?
    var precipitationMm: Double?
    var weatherCode: Int?
    var isDay: Bool?
    /// "apple" when it came from the workout's own HealthKit metadata,
    /// "open-meteo" when fetched.
    var source: String

    var conditionLabel: String? {
        guard let weatherCode else { return nil }
        switch weatherCode {
        case 0: return Tr.t("Clear")
        case 1: return Tr.t("Mostly clear")
        case 2: return Tr.t("Partly cloudy")
        case 3: return Tr.t("Overcast")
        case 45, 48: return Tr.t("Fog")
        case 51...57: return Tr.t("Drizzle")
        case 61...67: return Tr.t("Rain")
        case 71...77: return Tr.t("Snow")
        case 80...82: return Tr.t("Rain showers")
        case 95...99: return Tr.t("Thunderstorm")
        default: return nil
        }
    }

    var symbol: String {
        guard let weatherCode else { return "thermometer.medium" }
        let night = isDay == false
        switch weatherCode {
        case 0, 1: return night ? "moon.stars.fill" : "sun.max.fill"
        case 2: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 3, 45, 48: return "cloud.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        case 71...77: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.fill"
        default: return "cloud.fill"
        }
    }

    /// One plain-language line about what the weather probably did to the effort.
    /// Thresholds are common-sense comfort bands, not a physiological model.
    var note: String? {
        let t = apparentC ?? temperatureC
        if let precipitationMm, precipitationMm >= 1 { return Tr.t("Wet conditions. Wet ground and wind usually slow pace a little.") }
        if let t, t >= 28 { return Tr.t("Hot. Heat raises heart rate at the same pace, so a higher effort than usual is expected.") }
        if let t, t <= 0 { return Tr.t("Freezing. Cold air makes the first minutes harder; a longer warm-up helps.") }
        if let windKmh, windKmh >= 25 { return Tr.t("Windy. A headwind can slow your pace without lowering your effort.") }
        if let t, t >= 8, t < 22 { return Tr.t("Comfortable conditions for steady effort.") }
        if t != nil { return Tr.t("Mild conditions.") }
        return nil
    }
}

struct ActivityDetail {
    let workoutId: String
    let kind: ActivityKind
    let start: Date
    let end: Date
    let elapsedSeconds: Double
    let movingSeconds: Double
    let distanceMeters: Double?
    let activeKcal: Double?
    let avgHR: Int?
    let maxHR: Int?
    let elevationGain: Double?
    let stepsPerMinute: Double?
    let cadenceRPM: Double?
    let route: [CLLocation]
    let track: [TrackPoint]
    let splits: [ActivitySplit]
    let profile: [ActivityProfilePoint]
    let hrSamples: [(date: Date, bpm: Double)]
    let zoneSeconds: [Double]      // 5 zones
    let trimp: Double?
    let bestEfforts: [Double: Double]   // target metres -> seconds
    let weatherFromHealth: ActivityWeather?
    let isIndoor: Bool
    let poolLaps: Int?
    let lapLengthMeters: Double?

    var hasRoute: Bool { track.count > 5 }
    var avgSpeed: Double? {
        guard let d = distanceMeters, d > 0, movingSeconds > 0 else { return nil }
        return d / movingSeconds
    }
    var startCoordinate: CLLocationCoordinate2D? { track.first?.coord }
}

struct TrackPoint {
    let coord: CLLocationCoordinate2D
    let alt: Double
    let time: Date
    let dist: Double       // cumulative metres
    let moving: Double     // cumulative moving seconds
}

// MARK: - Analyzer (pure computation over a route + HR)

enum ActivityAnalyzer {

    // Build a clean cumulative track from raw GPS fixes.
    static func buildTrack(_ locations: [CLLocation], kind: ActivityKind) -> [TrackPoint] {
        let maxSpeed: Double = kind == .ride ? 28 : 9   // m/s; faster = GPS jump, not human
        var pts: [TrackPoint] = []
        var dist = 0.0, moving = 0.0
        var last: CLLocation?
        for loc in locations.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= 65 else { continue }
            if let prev = last {
                let dt = loc.timestamp.timeIntervalSince(prev.timestamp)
                guard dt > 0 else { continue }
                let d = loc.distance(from: prev)
                let v = d / dt
                if v > maxSpeed { continue }
                dist += d
                // Stationary or long auto-pause gaps do not count as moving time.
                let paused = (dt > 30 && v < 0.5) || v < 0.3
                if !paused { moving += dt }
            }
            pts.append(TrackPoint(coord: loc.coordinate, alt: loc.altitude, time: loc.timestamp, dist: dist, moving: moving))
            last = loc
        }
        return pts
    }

    /// Hysteresis elevation gain over smoothed altitude (approximate: GPS
    /// altitude is noisy, so tiny wiggles under `threshold` are ignored).
    static func elevationGain(_ alts: [Double], threshold: Double = 3) -> Double {
        guard alts.count > 3 else { return 0 }
        let w = 5
        var smooth: [Double] = []
        for i in alts.indices {
            let lo = max(0, i - w / 2), hi = min(alts.count - 1, i + w / 2)
            smooth.append(alts[lo...hi].reduce(0, +) / Double(hi - lo + 1))
        }
        var ref = smooth[0], gain = 0.0
        for a in smooth {
            if a - ref >= threshold { gain += a - ref; ref = a }
            else if ref - a >= threshold { ref = a }
        }
        return gain
    }

    private static func lowerIndex(_ track: [TrackPoint], atDistance d: Double) -> Int {
        var lo = 0, hi = track.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if track[mid].dist <= d { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// Interpolated (moving, time, altitude) at a cumulative distance.
    static func interpolate(_ track: [TrackPoint], atDistance d: Double) -> (moving: Double, time: Date, alt: Double, coord: CLLocationCoordinate2D) {
        let i = lowerIndex(track, atDistance: d)
        guard i + 1 < track.count else {
            let p = track[i]
            return (p.moving, p.time, p.alt, p.coord)
        }
        let a = track[i], b = track[i + 1]
        let span = b.dist - a.dist
        let f = span > 0 ? min(1, max(0, (d - a.dist) / span)) : 0
        return (
            a.moving + (b.moving - a.moving) * f,
            a.time.addingTimeInterval(b.time.timeIntervalSince(a.time) * f),
            a.alt + (b.alt - a.alt) * f,
            CLLocationCoordinate2D(
                latitude: a.coord.latitude + (b.coord.latitude - a.coord.latitude) * f,
                longitude: a.coord.longitude + (b.coord.longitude - a.coord.longitude) * f
            )
        )
    }

    static func hrAverage(_ hr: [(date: Date, bpm: Double)], from: Date, to: Date) -> Int? {
        let slice = hr.filter { $0.date >= from && $0.date <= to }
        guard !slice.isEmpty else { return nil }
        return Int((slice.map(\.bpm).reduce(0, +) / Double(slice.count)).rounded())
    }

    static func splits(track: [TrackPoint], unit: Double, hr: [(date: Date, bpm: Double)]) -> [ActivitySplit] {
        guard let total = track.last?.dist, total >= unit * 0.2 else { return [] }
        var out: [ActivitySplit] = []
        var k = 0
        while true {
            let startD = Double(k) * unit
            let remaining = total - startD
            if remaining < unit * 0.1 { break }
            let endD = min(total, startD + unit)
            let a = interpolate(track, atDistance: startD)
            let b = interpolate(track, atDistance: endD)
            let i0 = lowerIndex(track, atDistance: startD)
            let i1 = lowerIndex(track, atDistance: endD)
            let alts = i1 > i0 ? Array(track[i0...i1].map(\.alt)) : [a.alt, b.alt]
            out.append(ActivitySplit(
                index: k + 1,
                distance: endD - startD,
                seconds: max(1, b.moving - a.moving),
                avgHR: hrAverage(hr, from: a.time, to: b.time),
                elevationGain: elevationGain(alts, threshold: 2),
                isPartial: remaining < unit
            ))
            k += 1
            if endD >= total { break }
        }
        return out
    }

    /// Fastest time (moving seconds) over each target distance, by sliding a
    /// window along the track (both ends interpolated).
    static func bestEfforts(track: [TrackPoint], targets: [Double]) -> [Double: Double] {
        guard let total = track.last?.dist else { return [:] }
        var out: [Double: Double] = [:]
        for t in targets where total >= t {
            var best = Double.infinity
            for p in track where p.dist + t <= total {
                let end = interpolate(track, atDistance: p.dist + t)
                best = min(best, end.moving - p.moving)
            }
            if best.isFinite, best > 0 { out[t] = best }
        }
        return out
    }

    /// Down-sampled profile for charts: smoothed speed, HR, altitude vs distance.
    static func profile(track: [TrackPoint], hr: [(date: Date, bpm: Double)], maxPoints: Int = 240) -> [ActivityProfilePoint] {
        guard let total = track.last?.dist, total > 100, track.count > 5 else { return [] }
        let n = min(maxPoints, max(20, Int(total / 25)))
        let window = max(40.0, total / Double(n) * 2)
        var out: [ActivityProfilePoint] = []
        for i in 0...n {
            let d = total * Double(i) / Double(n)
            let lo = max(0, d - window), hi = min(total, d + window)
            let a = interpolate(track, atDistance: lo)
            let b = interpolate(track, atDistance: hi)
            let dm = b.moving - a.moving
            let speed: Double? = dm > 0 ? (hi - lo) / dm : nil
            let here = interpolate(track, atDistance: d)
            var hrVal: Double?
            if !hr.isEmpty {
                let near = hr.filter { abs($0.date.timeIntervalSince(here.time)) <= 20 }
                if !near.isEmpty { hrVal = near.map(\.bpm).reduce(0, +) / Double(near.count) }
            }
            out.append(ActivityProfilePoint(index: i, distance: d, speed: speed, hr: hrVal, altitude: here.alt, coordinate: here.coord))
        }
        return out
    }

    /// Banister TRIMP (1991) from the activity's own HR samples, using the
    /// sex-specific weighting from Morton et al. 1990 (a=0.64,b=1.92 men;
    /// a=0.86,b=1.67 women) and heart-rate reserve.
    static func trimp(hr: [(date: Date, bpm: Double)], restHR: Double, maxHR: Double, female: Bool) -> Double? {
        guard hr.count >= 3, maxHR > restHR + 20 else { return nil }
        let a = female ? 0.86 : 0.64, b = female ? 1.67 : 1.92
        var total = 0.0
        for i in hr.indices {
            let next = i + 1 < hr.count ? hr[i + 1].date : hr[i].date.addingTimeInterval(5)
            let dt = min(60, max(0, next.timeIntervalSince(hr[i].date)))
            let r = min(1, max(0, (hr[i].bpm - restHR) / (maxHR - restHR)))
            total += dt / 60 * r * a * exp(b * r)
        }
        return total > 0 ? total : nil
    }

    /// Seconds in the five %HRmax zones, using the same boundaries as
    /// HRZoneDistributionCard (60/70/80/90 % of max).
    static func zoneSeconds(hr: [(date: Date, bpm: Double)], maxHR: Double) -> [Double] {
        var z = [Double](repeating: 0, count: 5)
        guard maxHR > 0 else { return z }
        for i in hr.indices {
            let next = i + 1 < hr.count ? hr[i + 1].date : hr[i].date.addingTimeInterval(5)
            let dt = min(60, max(0, next.timeIntervalSince(hr[i].date)))
            let p = hr[i].bpm / maxHR
            let idx = p <= 0.6 ? 0 : p <= 0.7 ? 1 : p <= 0.8 ? 2 : p <= 0.9 ? 3 : 4
            z[idx] += dt
        }
        return z
    }

    enum Intensity {
        case light, moderate, vigorous, maximal
        var label: String {
            switch self {
            case .light: return Tr.t("Light")
            case .moderate: return Tr.t("Moderate")
            case .vigorous: return Tr.t("Vigorous")
            case .maximal: return Tr.t("Near maximal")
            }
        }
        var color: Color {
            switch self {
            case .light: return Pulse.recovery
            case .moderate: return Pulse.positive
            case .vigorous: return Pulse.warning
            case .maximal: return Pulse.critical
            }
        }
    }

    /// ACSM intensity bands by %HRmax (Garber et al. 2011, Med Sci Sports
    /// Exerc 43:1334): <64 light, 64-76 moderate, 77-95 vigorous, >95 near max.
    static func intensity(avgHR: Double, maxHR: Double) -> Intensity {
        let p = avgHR / maxHR * 100
        if p < 64 { return .light }
        if p <= 76 { return .moderate }
        if p <= 95 { return .vigorous }
        return .maximal
    }
}
