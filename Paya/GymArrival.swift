import Foundation
import CoreLocation
import SwiftData
import UserNotifications

// MARK: - Backlog U6 A (Emin, Dec 24): when you arrive at your gym, one notification
// "Zaldasan · Bu gün: Üst bədən" with a Başla button. Opt-in in Xatırlatmalar, off by default.
// Paya learns where your gym is from where you start workouts (two starts within ~200 m),
// then watches that one spot with iOS region monitoring (battery friendly, no constant GPS).
// Only fires on a planned training day, once a day, and not after you already trained.
// The gym spot stays on the phone; nothing is sent anywhere.

@MainActor
@Observable
final class GymArrival: NSObject {
    static let shared = GymArrival()

    private let manager = CLLocationManager()
    var authorization: CLAuthorizationStatus = .notDetermined

    private static let enabledKey = "gym_arrival_enabled"
    private static let gymKey = "gym_arrival_spot"          // "lat,lon"
    private static let samplesKey = "gym_arrival_samples"   // ["lat,lon", ...] from workout starts
    private static let firedKey = "gym_arrival_fired_day"
    private static let regionId = "paya_gym"
    private var wantsSample = false

    private(set) var isEnabled: Bool = UserDefaults.standard.bool(forKey: "gym_arrival_enabled")
    private(set) var hasGym: Bool = UserDefaults.standard.string(forKey: "gym_arrival_spot") != nil

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorization = manager.authorizationStatus
    }

    /// Called at launch so iOS can hand a region entry to the delegate even when the app was closed.
    func wake() { if isEnabled && authorization == .authorizedAlways { startWatching() } }

    func setEnabled(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        isEnabled = on
        if on {
            if authorization == .authorizedAlways { startWatching() } else { manager.requestAlwaysAuthorization() }
        } else {
            for r in manager.monitoredRegions where r.identifier == Self.regionId { manager.stopMonitoring(for: r) }
        }
    }

    /// "This is my gym": use where the phone is now.
    func setHere() {
        wantsSample = true
        UserDefaults.standard.set(["force"], forKey: Self.samplesKey)
        manager.requestLocation()
    }

    /// Workout started: remember where, to learn the gym spot.
    func workoutStarted() {
        guard isEnabled, authorization == .authorizedAlways || authorization == .authorizedWhenInUse else { return }
        wantsSample = true
        manager.requestLocation()
    }

    private func startWatching() {
        guard let s = UserDefaults.standard.string(forKey: Self.gymKey),
              let c = Self.coord(s), CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        let region = CLCircularRegion(center: c, radius: 150, identifier: Self.regionId)
        region.notifyOnEntry = true
        region.notifyOnExit = false
        manager.startMonitoring(for: region)
    }

    private static func coord(_ s: String) -> CLLocationCoordinate2D? {
        let p = s.split(separator: ",").compactMap { Double($0) }
        return p.count == 2 ? CLLocationCoordinate2D(latitude: p[0], longitude: p[1]) : nil
    }

    private func learn(_ loc: CLLocation) {
        let d = UserDefaults.standard
        var samples = d.stringArray(forKey: Self.samplesKey) ?? []
        let here = "\(loc.coordinate.latitude),\(loc.coordinate.longitude)"
        if samples == ["force"] {
            d.set(here, forKey: Self.gymKey); d.set([String](), forKey: Self.samplesKey); hasGym = true
            if isEnabled && authorization == .authorizedAlways { startWatching() }
            return
        }
        // Two workout starts close together = the gym. Keep the last 6 starts.
        let near = samples.compactMap(Self.coord).first {
            CLLocation(latitude: $0.latitude, longitude: $0.longitude).distance(from: loc) < 200
        }
        if let n = near, !hasGym {
            let mid = "\((n.latitude + loc.coordinate.latitude) / 2),\((n.longitude + loc.coordinate.longitude) / 2)"
            d.set(mid, forKey: Self.gymKey); hasGym = true
            if isEnabled && authorization == .authorizedAlways { startWatching() }
        }
        samples.append(here)
        d.set(Array(samples.suffix(6)), forKey: Self.samplesKey)
    }

    private func arrived() async {
        let d = UserDefaults.standard
        let today = DoseStore.dayKey
        guard isEnabled, d.string(forKey: Self.firedKey) != today else { return }
        let context = SharedModelContainer.shared.mainContext
        let weekday = Calendar.current.component(.weekday, from: .now)
        // Backlog NC 3 A (Emin, Dec 26): not sent once a workout started — in Paya, on the Watch,
        // or a run/ride the phone can feel — or one is done today in any app.
        _ = await NotifyFacts.refresh(force: true)
        guard let day = TrainingDayStore.allSnapshots(context: context).first(where: { $0.weekday == weekday }),
              !NotifyFacts.trainedToday(context: context),
              !NotifyFacts.now.inWorkout,
              ActiveSessionStore.load() == nil else { return }
        d.set(today, forKey: Self.firedKey)
        NotificationEvents.cancelTodaysTrainingReminder()   // 5 A: you are at the gym, no reminder needed
        let content = UNMutableNotificationContent()
        content.title = NCopy.t("You're at the gym", "Zaldasan")
        content.body = NCopy.f("Today: %@", "Bu gün: %@", day.focus)
        content.categoryIdentifier = NCopy.startCategory
        content.sound = .default
        content.userInfo = ["destination": NotificationDestination.train.rawValue]
        await NotifyGate.deliver(content, id: "gym_arrival_\(today)", kind: .gym)
    }
}

extension GymArrival: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if status == .authorizedAlways && self.isEnabled { self.startWatching() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            guard self.wantsSample else { return }
            self.wantsSample = false
            self.learn(loc)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.wantsSample = false }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region.identifier == "paya_gym" else { return }
        Task { @MainActor in await self.arrived() }
    }
}
