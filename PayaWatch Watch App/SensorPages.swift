import CoreMotion
import Foundation
import HealthKit
import Observation
import SwiftUI
import WatchKit

// MARK: - N5 rower / ski-erg strokes, N6 jump rope, N14 stair machine (Dec 24, Emin's picks)
//
// One watch page. Pick the machine, press Start: Paya runs a workout (heart rate is recorded and
// the workout is saved to Apple Health with its count) and counts from the wrist:
//  · rower / ski-erg: one stroke = one big pull of the arms (peak in wrist acceleration)
//  · jump rope: one jump = one small fast wrist turn
//  · stair machine: the machine doesn't move you up, so the barometer can't help; steps come
//    from the Watch pedometer (works best without holding the handrails), floors = steps ÷ 16.
// HEURISTIC peak counting, not validated against a machine display.

@MainActor
@Observable
final class CardioCounter {
    @ObservationIgnored private let link = HRLink()
    enum Mode: Int, CaseIterable { case row, ski, rope, stairs }

    private(set) var running = false
    private(set) var count = 0
    private(set) var seconds = 0
    private(set) var heartRate: Int?
    private(set) var savedSummary: String?
    var mode: Mode = .row

    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var start = Date()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lp = 1.0
    @ObservationIgnored private var armed = false
    @ObservationIgnored private var lastPeak = Date.distantPast

    var perMinute: Int { seconds >= 10 ? Int(Double(count) / Double(seconds) * 60) : 0 }
    var floors: Int { count / 16 }

    private var activity: HKWorkoutActivityType {
        switch mode { case .row: return .rowing; case .ski: return .crossCountrySkiing; case .rope: return .jumpRope; case .stairs: return .stairClimbing }
    }
    /// Peak height (g above the smoothed level) and shortest time between two counts.
    private var params: (threshold: Double, minGap: Double) {
        switch mode { case .row: return (0.35, 1.2); case .ski: return (0.35, 0.9); case .rope: return (0.25, 0.25); case .stairs: return (0, 0) }
    }

    func startCounting() {
        guard !running else { return }
        count = 0; seconds = 0; savedSummary = nil; armed = false; lp = 1
        link.onHR = { [weak self] v in Task { @MainActor [weak self] in self?.heartRate = v } }
        start = Date()
        running = true
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [HKQuantityType(.heartRate)]) { [weak self] _, _ in
            let owner = self
            Task { @MainActor in owner?.beginSession() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let s = self { s.seconds = Int(Date().timeIntervalSince(s.start)) } }
        }
        if mode == .stairs {
            pedometer.startUpdates(from: start) { [weak self] data, _ in
                guard let n = data?.numberOfSteps.intValue else { return }
                Task { @MainActor [weak self] in self?.count = n }
            }
        } else {
            motion.deviceMotionUpdateInterval = 1.0 / 50.0
            motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
                guard let a = m?.userAcceleration else { return }
                MainActor.assumeIsolated { self?.feed((a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()) }
            }
        }
        WKInterfaceDevice.current().play(.start)
    }

    private func beginSession() {
        guard running else { return }
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = activity
        cfg.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            s.delegate = link; b.delegate = link
            session = s; builder = b
            s.startActivity(with: start)
            b.beginCollection(withStart: start) { _, _ in }
        } catch {}
    }

    private func feed(_ mag: Double) {
        let (th, gap) = params
        lp = 0.9 * lp + 0.1 * mag
        if !armed, mag > lp + th { armed = true }
        if armed, mag < lp + th * 0.4 {
            armed = false
            let now = Date()
            if now.timeIntervalSince(lastPeak) >= gap {
                lastPeak = now
                count += 1
            }
        }
    }

    func stopCounting() {
        guard running else { return }
        running = false
        timer?.invalidate(); timer = nil
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        pedometer.stopUpdates()
        WKInterfaceDevice.current().play(.stop)
        let total = count
        let label = mode == .stairs ? "floors" : (mode == .rope ? "jumps" : "strokes")
        let value = mode == .stairs ? floors : total
        session?.end()
        if let b = builder {
            b.addMetadata(["PayaCount": value, "PayaCountUnit": label]) { _, _ in }
            b.endCollection(withEnd: Date()) { _, _ in b.finishWorkout { _, _ in } }
        }
        session = nil; builder = nil
        savedSummary = SW.t("Saved to Apple Health", "Apple Health-ə yazıldı")
    }

}

struct CardioCounterView: View {
    @State private var c = CardioCounter()

    private func name(_ m: CardioCounter.Mode) -> String {
        switch m {
        case .row: return SW.t("Rower", "Avar")
        case .ski: return SW.t("Ski-erg", "Ski-erg")
        case .rope: return SW.t("Rope", "İp")
        case .stairs: return SW.t("Stairs", "Pilləkən")
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if !c.running {
                    Picker(SW.t("Machine", "Aparat"), selection: Binding(get: { c.mode.rawValue },
                                                                        set: { c.mode = CardioCounter.Mode(rawValue: $0) ?? .row })) {
                        ForEach(CardioCounter.Mode.allCases, id: \.rawValue) { m in Text(name(m)).tag(m.rawValue) }
                    }
                    .frame(height: 56)
                }
                Text(verbatim: "\(c.mode == .stairs ? c.floors : c.count)")
                    .font(.pulse(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(WatchPulse.textPrimary)
                Text(c.mode == .stairs ? SW.t("floors", "mərtəbə") : (c.mode == .rope ? SW.t("jumps", "atlama") : SW.t("strokes", "vuruş")))
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(WatchPulse.textSecondary)
                HStack(spacing: 10) {
                    Text(verbatim: String(format: "%d:%02d", c.seconds / 60, c.seconds % 60)).monospacedDigit()
                    if c.mode != .stairs, c.perMinute > 0 { Text(verbatim: "\(c.perMinute)/" + SW.t("min", "dəq")).monospacedDigit() }
                    if let hr = c.heartRate { Text(verbatim: "♥ \(hr)").monospacedDigit().foregroundColor(WatchPulse.vitals) }
                }
                .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(WatchPulse.textSecondary)
                if c.mode == .stairs, !c.running {
                    Text(SW.t("Don't hold the rails", "Tutacaqdan tutma"))
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(WatchPulse.textTertiary)
                }
                if let s = c.savedSummary, !c.running {
                    Text(verbatim: s).font(.pulse(size: 13, weight: .medium)).foregroundColor(WatchPulse.positive)
                }
                Button(c.running ? SW.t("Stop", "Dayan") : SW.t("Start", "Başla")) {
                    c.running ? c.stopCounting() : c.startCounting()
                }
                .buttonStyle(.payaWatch(c.running ? WatchPulse.critical : WatchPulse.energy))
                .modifier(DoubleTapPrimary())
            }
            .padding(.horizontal, 6)
        }
        .navigationTitle(SW.t("Counter", "Sayğac"))
    }
}

// MARK: - N8 Morning stand-up test (orthostatic heart rate)
//
// 1 minute sitting still, then stand up and stay still 1 minute. The pulse rise on standing,
// compared with your own usual rise, is a classic athlete fatigue check (orthostatic test).
// Bigger than usual by 8+ beats → tired or not recovered. HEURISTIC thresholds; one reading a day.

@MainActor
@Observable
final class StandTest {
    @ObservationIgnored private let link = HRLink()
    enum Phase: Equatable { case ready, sitting(Int), standing(Int), result(rise: Int, usual: Int?), failed }
    private(set) var phase: Phase = .ready

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var left = 60
    @ObservationIgnored private var sitting: [Int] = []
    @ObservationIgnored private var standing: [Int] = []
    @ObservationIgnored private var latest: Int?

    private static let historyKey = "paya_stand_test_rises"
    private static var history: [Int] { UserDefaults.standard.array(forKey: historyKey) as? [Int] ?? [] }

    func start() {
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [HKQuantityType(.heartRate)]) { [weak self] ok, _ in
            let owner = self   // a let, not the captured weak var (Swift 6 concurrency warning)
            Task { @MainActor in
                if ok { owner?.begin() } else { owner?.phase = .failed }
            }
        }
    }

    private func begin() {
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .mindAndBody
        cfg.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            s.delegate = link; b.delegate = link
            session = s; builder = b
            s.startActivity(with: Date())
            b.beginCollection(withStart: Date()) { _, _ in }
        } catch { phase = .failed; return }
        sitting = []; standing = []; left = 60
        link.onHR = { [weak self] v in Task { @MainActor [weak self] in self?.latest = v } }
        phase = .sitting(left)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        left -= 1
        switch phase {
        case .sitting:
            if let h = latest, left < 30 { sitting.append(h) }      // settled last 30 s
            if left <= 0 {
                left = 60
                phase = .standing(left)
                WKInterfaceDevice.current().play(.directionUp)
            } else { phase = .sitting(left) }
        case .standing:
            if let h = latest { standing.append(h) }
            if left <= 0 { finish() } else { phase = .standing(left) }
        default:
            timer?.invalidate()
        }
    }

    private func finish() {
        timer?.invalidate(); timer = nil
        session?.end()
        let b = builder
        b?.endCollection(withEnd: Date()) { _, _ in b?.discardWorkout() }
        session = nil; builder = nil
        guard !sitting.isEmpty, standing.count >= 20 else { phase = .failed; return }
        let base = sitting.sorted()[sitting.count / 2]
        let peak = standing.prefix(30).max() ?? base
        let rise = peak - base
        let h = Self.history
        let usual = h.count >= 3 ? h.sorted()[h.count / 2] : nil
        UserDefaults.standard.set(Array((h + [rise]).suffix(30)), forKey: Self.historyKey)
        phase = .result(rise: rise, usual: usual)
        WKInterfaceDevice.current().play(.success)
    }

    func cancel() {
        timer?.invalidate(); timer = nil
        session?.end()
        let b = builder
        b?.endCollection(withEnd: Date()) { _, _ in b?.discardWorkout() }
        session = nil; builder = nil
        phase = .ready
    }

    func reset() { phase = .ready }

}

struct OrthostaticTestView: View {
    @State private var t = StandTest()

    var body: some View {
        VStack(spacing: 8) {
            switch t.phase {
            case .ready:
                Image(systemName: "figure.stand").font(.system(size: 30)).foregroundColor(WatchPulse.recovery)
                Text(SW.t("Stand-up test", "Ayağa qalxma testi"))
                    .font(.pulse(size: 15, weight: .bold))
                Text(SW.t("Sit 1 min, stand 1 min", "1 dəq otur, 1 dəq ayaqda dur"))
                    .font(.pulse(size: 13, weight: .medium)).foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
                Button(SW.t("Start", "Başla")) { t.start() }
                    .buttonStyle(.payaWatch(WatchPulse.recovery))
                    .modifier(DoubleTapPrimary())
            case .sitting(let s):
                Text(SW.t("Sit still", "Otur, tərpənmə")).font(.pulse(size: 15, weight: .bold))
                Text(verbatim: "\(s)").font(.pulse(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                Button(SW.t("Cancel", "Ləğv et")) { t.cancel() }.buttonStyle(.payaWatch(WatchPulse.textTertiary, filled: false))
            case .standing(let s):
                Text(SW.t("Stand up now", "İndi ayağa qalx")).font(.pulse(size: 15, weight: .bold)).foregroundColor(WatchPulse.warning)
                Text(verbatim: "\(s)").font(.pulse(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                Button(SW.t("Cancel", "Ləğv et")) { t.cancel() }.buttonStyle(.payaWatch(WatchPulse.textTertiary, filled: false))
            case .result(let rise, let usual):
                let tired = usual.map { rise >= $0 + 8 } ?? false
                Text(verbatim: "+\(rise)").font(.pulse(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(tired ? WatchPulse.warning : WatchPulse.positive)
                Text(SW.t("bpm on standing", "ayağa qalxanda vur/dəq")).font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(WatchPulse.textSecondary)
                Text(usual == nil ? SW.t("2 more days to learn your normal", "Normalını öyrənmək üçün daha 2 gün")
                     : (tired ? SW.t("Higher than usual: go lighter", "Adətdən yüksək: yüngül saxla") : SW.t("Like your usual", "Adi kimi")))
                    .font(.pulse(size: 13, weight: .semibold)).multilineTextAlignment(.center)
                Button(SW.t("Done", "Hazır")) { t.reset() }.buttonStyle(.payaWatch(WatchPulse.recovery))
            case .failed:
                Text(SW.t("No pulse reading. Tighten the band and try again.", "Nəbz oxunmadı. Kəməri sıx, yenidən yoxla."))
                    .font(.pulse(size: 13, weight: .semibold)).multilineTextAlignment(.center)
                Button(SW.t("Try again", "Yenidən")) { t.reset() }.buttonStyle(.payaWatch(WatchPulse.recovery))
            }
        }
        .padding(.horizontal, 6)
    }
}


/// Heart-rate delegate for the two pages above (kept outside the @Observable classes).
final class HRLink: NSObject, HKLiveWorkoutBuilderDelegate, HKWorkoutSessionDelegate {
    var onHR: ((Int) -> Void)?
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hr = HKQuantityType(.heartRate)
        guard collectedTypes.contains(hr), let q = workoutBuilder.statistics(for: hr)?.mostRecentQuantity() else { return }
        onHR?(Int(q.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded()))
    }
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {}
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
}
