import Foundation
import SwiftUI

@MainActor
@Observable
class HRSampleBuffer {

    static let shared = HRSampleBuffer()

    // Per-set checkpoint tracking (peak/avg since last set completion)
    private(set) var peakSinceCheckpoint: Int? = nil
    private(set) var sumSinceCheckpoint: Double = 0
    private(set) var countSinceCheckpoint: Int = 0

    // Session-wide sample array (one every `sessionSamplingIntervalSeconds`)
    private(set) var sessionSamples: [Int] = []
    let sessionSamplingIntervalSeconds: Int = 5
    /// Wall-clock time of each `sessionSamples` entry (timer ticks stop while the phone is
    /// locked, so index * interval is NOT a reliable time — use these when merging with HealthKit).
    private(set) var sessionSampleDates: [Date] = []

    /// Timestamped in-app samples, for merging with HealthKit data.
    var timedSessionSamples: [(date: Date, bpm: Int)] {
        zip(sessionSampleDates, sessionSamples).map { (date: $0, bpm: $1) }
    }

    /// Timestamped 1 Hz samples for the last ~6 minutes — feeds the smart-rest
    /// readiness check (pre-set baseline, set-end peak, recovery slope).
    private(set) var recentSamples: [(date: Date, bpm: Int)] = []
    private let recentWindowSeconds: TimeInterval = 360

    private var timer: Timer?
    private var tickCounter: Int = 0

    var avgSinceCheckpoint: Int? {
        guard countSinceCheckpoint > 0 else { return nil }
        return Int(sumSinceCheckpoint / Double(countSinceCheckpoint))
    }

    /// `reset: false` keeps the already-collected session series (resume after pause).
    func startSampling(reset: Bool = true) {
        stopSampling()
        resetCheckpoint()
        if reset {
            sessionSamples = []
            sessionSampleDates = []
            recentSamples = []
            tickCounter = 0
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor [self] in
                self.sample()
            }
        }
    }

    func stopSampling() {
        timer?.invalidate()
        timer = nil
        resetCheckpoint()
    }

    func resetCheckpoint() {
        peakSinceCheckpoint = nil
        sumSinceCheckpoint = 0
        countSinceCheckpoint = 0
    }

    func clearSessionSamples() {
        sessionSamples = []
        sessionSampleDates = []
        tickCounter = 0
        recentSamples = []
    }

    private func sample() {
        tickCounter += 1
        guard let bpm = LiveHRManager.shared.currentBPM else { return }

        let now = Date()
        recentSamples.append((now, bpm))
        let cutoff = now.addingTimeInterval(-recentWindowSeconds)
        if let firstKeep = recentSamples.firstIndex(where: { $0.date >= cutoff }), firstKeep > 0 {
            recentSamples.removeFirst(firstKeep)
        }

        // Update per-set checkpoint
        if let peak = peakSinceCheckpoint {
            if bpm > peak { peakSinceCheckpoint = bpm }
        } else {
            peakSinceCheckpoint = bpm
        }
        sumSinceCheckpoint += Double(bpm)
        countSinceCheckpoint += 1

        // Append to session-wide buffer every `sessionSamplingIntervalSeconds` seconds
        if tickCounter % sessionSamplingIntervalSeconds == 0 {
            sessionSamples.append(bpm)
            sessionSampleDates.append(now)
        }
    }

    func snapshotAndReset() -> (peak: Int?, avg: Int?, current: Int?) {
        let peak = peakSinceCheckpoint
        let avg = avgSinceCheckpoint
        let current = LiveHRManager.shared.currentBPM
        resetCheckpoint()
        return (peak, avg, current)
    }
}
