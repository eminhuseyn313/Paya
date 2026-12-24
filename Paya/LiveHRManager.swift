import Foundation
import SwiftUI

@MainActor
@Observable
class LiveHRManager {

    static let shared = LiveHRManager()

    enum HRSource {
        case ble
        case watch
        case none

        var displayName: String {
            switch self {
            case .ble:   return Tr.t("BLE")
            case .watch: return Tr.t("Watch")
            case .none:  return "—"
            }
        }
    }

    enum HRZone: Int, CaseIterable {
        case one = 1
        case two = 2
        case three = 3
        case four = 4
        case five = 5

        var color: Color {
            switch self {
            case .one:   return Pulse.hydration
            case .two:   return Pulse.positive
            case .three: return Pulse.warning
            case .four:  return Color(hex: "C2410C")
            case .five:  return Pulse.vitals
            }
        }

        var displayName: String {
            switch self {
            case .one:   return Tr.t("Z1 · Recovery")
            case .two:   return Tr.t("Z2 · Endurance")
            case .three: return Tr.t("Z3 · Aerobic")
            case .four:  return Tr.t("Z4 · Threshold")
            case .five:  return Tr.t("Z5 · Max")
            }
        }

        var shortName: String { "Z\(rawValue)" }

        var lowerPercent: Double {
            switch self {
            case .one:   return 0.50
            case .two:   return 0.60
            case .three: return 0.70
            case .four:  return 0.80
            case .five:  return 0.90
            }
        }
    }

    var maxHR: Int {
        didSet { UserDefaults.standard.set(maxHR, forKey: "user_max_hr") }
    }

    init() {
        let stored = UserDefaults.standard.integer(forKey: "user_max_hr")
        self.maxHR = stored > 0 ? stored : 187
    }

    /// Best available real-time BPM — prefers BLE chest strap (lowest latency),
    /// falls back to Apple Watch HR forwarded via WatchConnectivity.
    /// Watch HR is considered stale after 30s (Apple Watch passive sampling
    /// cadence is ~10min; during workouts it's ~5s — Hernando et al. 2018).
    // MARK: HealthKit fallback (session-scoped)
    // The watch records HR to HealthKit all workout long and HealthKit syncs it to the phone
    // within seconds. While a session is active, poll it so the live pill still shows a reading
    // when the WatchConnectivity relay is stale (phone locked / watch not reachable).
    private(set) var hkFallbackBPM: Int?
    private(set) var hkFallbackDate: Date?
    private var hkPollTask: Task<Void, Never>?

    func startHealthKitFallback() {
        hkPollTask?.cancel()
        hkPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let s = await HealthKitManager.shared.fetchLatestHRSample(),
                   Date().timeIntervalSince(s.date) < 120 {
                    self?.hkFallbackBPM = s.bpm
                    self?.hkFallbackDate = s.date
                }
                try? await Task.sleep(for: .seconds(8))
            }
        }
    }

    func stopHealthKitFallback() {
        hkPollTask?.cancel()
        hkPollTask = nil
        hkFallbackBPM = nil
        hkFallbackDate = nil
    }

    var currentBPM: Int? {
        if let ble = BLEHeartRateManager.shared.currentBPM,
           case .connected = BLEHeartRateManager.shared.connectionState {
            return ble
        }
        // Watch HR — only if received within the last 30 seconds
        let watch = WatchSessionManager.shared
        if let watchBPM = watch.watchHeartRate,
           let ts = watch.watchHeartRateTimestamp,
           Date().timeIntervalSince(ts) < 30 {
            return watchBPM
        }
        if let airpods = PhoneWorkoutHR.shared.freshBPM { return airpods }   // N20: AirPods Pro 3 / Powerbeats Pro 2
        if hkPollTask != nil, let bpm = hkFallbackBPM, let ts = hkFallbackDate,
           Date().timeIntervalSince(ts) < 60 {
            return bpm
        }
        return nil
    }

    var currentSource: HRSource {
        if BLEHeartRateManager.shared.currentBPM != nil,
           case .connected = BLEHeartRateManager.shared.connectionState {
            return .ble
        }
        let watch = WatchSessionManager.shared
        if let _ = watch.watchHeartRate,
           let ts = watch.watchHeartRateTimestamp,
           Date().timeIntervalSince(ts) < 30 {
            return .watch
        }
        if hkPollTask != nil, hkFallbackBPM != nil, let ts = hkFallbackDate,
           Date().timeIntervalSince(ts) < 60 {
            return .watch
        }
        return .none
    }

    var isReceivingData: Bool {
        currentBPM != nil
    }

    var currentZone: HRZone? {
        guard let bpm = currentBPM else { return nil }
        return zone(for: bpm)
    }

    func zone(for bpm: Int) -> HRZone? {
        let percent = Double(bpm) / Double(maxHR)
        switch percent {
        case 0.90...:      return .five
        case 0.80..<0.90:  return .four
        case 0.70..<0.80:  return .three
        case 0.60..<0.70:  return .two
        case 0.50..<0.60:  return .one
        default:           return nil
        }
    }

    func bpmForPercent(_ percent: Double) -> Int {
        Int(Double(maxHR) * percent)
    }

    func setMaxHRFromAge(_ age: Int) {
        maxHR = max(120, 220 - age)
    }
}//
//  LiveHRManager.swift
//  Paya
//
//  Created by Emin Huseynzade on 05.07.26.
//

