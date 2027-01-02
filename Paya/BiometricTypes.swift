import Foundation

// Moved out of BiometricStore.swift (Jan 2 2027): plain data types with no HealthKit, so the Linux
// logic tests (tools/health_logic_test) can compile them.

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

