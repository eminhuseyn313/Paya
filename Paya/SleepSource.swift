import Foundation

// MARK: - One answer for "how long did I sleep last night" (Dec 27, backlog "two sleep sources")
// Home read Apple Health's raw total and Health read Paya's own main-sleep night (naps and
// in-bed time left out), so the two screens could show different hours. Both now ask here:
// Paya's night first, Apple Health's total only when Paya has no night yet.
@MainActor
enum SleepSource {
    static func lastNight(fallback healthKitHours: Double?) -> Double? {
        if let h = BiometricStore.shared.today?.sleepHours, h > 0 { return h }
        if let h = healthKitHours, h > 0 { return h }
        return nil
    }
}
