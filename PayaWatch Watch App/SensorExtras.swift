import Foundation
import Observation
import SwiftUI
import WatchKit

// MARK: - Sensor ideas Z1, Z3, Z4 (Dec 24, Emin: "do all of them")
//
// Z1 "Bu günkü güc": the first confident set at a weight is compared with your own
//    earlier sets at that same weight. Faster reps = stronger today. HEURISTIC: rep
//    cycle time from the wrist is a proxy for bar speed (Apple Watch squat velocity
//    tracked a lab system closely in one study, PMC10383699), not a measurement of it.
// Z3 "Yazmağı unutma": a confident set that ended but was never logged (you started the
//    next set) is kept, and the log page offers "Əlavə et". Nothing is logged by itself.
// Z4 "Endirmə tempi": vertical wrist speed splits each rep into up and down. Lowering
//    under ~0.9 s twice in a row gives one soft tap per set. Uses the same "Live cues"
//    switch as the other live cues. Rows and other sideways moves give no cue.
//
// Everything stays on the watch except three numbers added to the set's effort data
// (eccDown, eccUp, speedVsUsual) that the phone may show. Nothing existing is changed.

enum SW {
    /// Dec 30: the iPhone app's language as soon as it arrives (AppleLanguages only applies after a relaunch).
    static var isAz: Bool {
        (UserDefaults.standard.string(forKey: "paya_watch_lang") ?? Locale.preferredLanguages.first ?? "en").hasPrefix("az")
    }
    static func t(_ en: String, _ az: String) -> String { isAz ? az : en }
}

@MainActor
@Observable
final class SensorExtras {
    static let shared = SensorExtras()

    // MARK: Z1 state
    enum Verdict: Equatable { case stronger(Int), weaker(Int) }
    struct StrengthRead: Equatable {
        let exerciseId: String
        let weightKg: Double
        let verdict: Verdict
    }
    private(set) var strengthRead: StrengthRead?
    /// Weight nudges the user accepted this session, per exercise (kg). Added to the phone's suggestion.
    private var nudges: [String: Double] = [:]
    private(set) var nudgeRevision = 0

    // MARK: N4 state ("when to stop")
    struct StopRead: Equatable { let exerciseId: String; let dropPercent: Int }
    private(set) var stopRead: StopRead?
    private var sessionFirstCycle: [String: Double] = [:]

    // MARK: N1 state (auto-log)
    static let autoLogKey = "paya_auto_log_sets"
    var autoLogEnabled: Bool = UserDefaults.standard.bool(forKey: SensorExtras.autoLogKey) {
        didSet { UserDefaults.standard.set(autoLogEnabled, forKey: Self.autoLogKey) }
    }
    private(set) var autoLoggedFlash = false
    func flashAutoLogged() {
        autoLoggedFlash = true
        Task { [weak self] in try? await Task.sleep(for: .seconds(3)); self?.autoLoggedFlash = false }
    }

    // MARK: Z3 state
    struct MissedSet: Identifiable, Equatable {
        let id = UUID()
        let exerciseId: String
        let exerciseName: String
        let reps: Int
        let weightKg: Double
        let at: Date
    }
    private(set) var missed: [MissedSet] = []

    // MARK: Z4 state
    private(set) var liveLoweringCue = false
    private(set) var lastSetLowering: Double?
    private(set) var lastSetLift: Double?

    // MARK: Session
    private var seenThisSession: Set<String> = []
    private var lastElapsed: TimeInterval = 0
    private var lastActivity = Date.distantPast

    private init() {}

    private func ensureSession() {
        let elapsed = WorkoutManager.shared.elapsedNow
        let now = Date()
        if elapsed + 5 < lastElapsed || now.timeIntervalSince(lastActivity) > 3 * 3600 {
            seenThisSession = []
            sessionFirstCycle = [:]
            stopRead = nil
            nudges = [:]
            missed = []
            strengthRead = nil
            nudgeRevision += 1
        }
        lastElapsed = elapsed
        lastActivity = now
    }

    func nudgeKg(for exerciseId: String) -> Double { nudges[exerciseId] ?? 0 }

    // MARK: - Z1 · after a set is logged

    /// Call right before the set is sent to the phone. Adds a few effort numbers.
    func afterLog(exerciseId: String, weightKg: Double, isTimed: Bool,
                  result: RepDetector.Result?, effort: inout [String: Any]) {
        ensureSession()
        if let d = lastSetLowering { effort["eccDown"] = (d * 100).rounded() / 100 }
        if let u = lastSetLift { effort["eccUp"] = (u * 100).rounded() / 100 }
        lastSetLowering = nil; lastSetLift = nil
        strengthRead = nil
        stopRead = nil
        guard !isTimed, weightKg > 0, let r = result, r.confidence >= 0.6, r.repTimes.count >= 4,
              let cycle = Self.medianCycle(r.repTimes) else { return }
        let key = "\(exerciseId)|\(Self.roundedWeight(weightKg))"
        // N4: same weight later in the workout, reps 25 %+ slower than the first set → offer to finish.
        if let first = sessionFirstCycle[key] {
            let drop = 1 - first / cycle
            if drop >= 0.25 {
                stopRead = StopRead(exerciseId: exerciseId, dropPercent: Int((drop * 100).rounded()))
                WKInterfaceDevice.current().play(.retry)
            }
        } else {
            sessionFirstCycle[key] = cycle
        }
        guard !seenThisSession.contains(key) else { return }
        seenThisSession.insert(key)
        var hist = StrengthHistory.load(key)
        let today = Calendar.current.startOfDay(for: Date())
        let past = hist.filter { Calendar.current.startOfDay(for: $0.date) < today }.suffix(6).map(\.cycle)
        if past.count >= 3, let base = Self.median(Array(past)) {
            let change = base / cycle - 1          // shorter cycle than usual = faster = positive
            let pct = Int((change * 100).rounded())
            effort["speedVsUsual"] = pct
            if change >= 0.06 {
                strengthRead = StrengthRead(exerciseId: exerciseId, weightKg: weightKg, verdict: .stronger(pct))
                WKInterfaceDevice.current().play(.directionUp)
            } else if change <= -0.10 {
                strengthRead = StrengthRead(exerciseId: exerciseId, weightKg: weightKg, verdict: .weaker(pct))
                WKInterfaceDevice.current().play(.directionDown)
            }
        }
        hist.removeAll { Calendar.current.isDate($0.date, inSameDayAs: Date()) }
        hist.append(.init(date: Date(), cycle: cycle))
        StrengthHistory.save(key, Array(hist.suffix(20)))
    }

    /// User accepted the suggestion: change the next sets of this exercise by `deltaKg`.
    func applyNudge(_ deltaKg: Double) {
        guard let r = strengthRead else { return }
        nudges[r.exerciseId, default: 0] += deltaKg
        nudgeRevision += 1
        strengthRead = nil
    }

    func dismissStrength() { strengthRead = nil }
    func dismissStop() { stopRead = nil }

    static func roundedWeight(_ kg: Double) -> Double { (kg * 2).rounded() / 2 }

    static func medianCycle(_ times: [Double]) -> Double? {
        guard times.count >= 2 else { return nil }
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }.filter { $0 > 0.3 && $0 < 12 }
        return median(gaps)
    }

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    // MARK: - Z3 · sets that ended but were never logged

    /// Called by MotionSetDetector when a new set starts while the previous one is still unlogged.
    func setStarted(previous: RepDetector.Result?, trust: Double) {
        ensureSession()
        resetLowering()
        let wc = WatchConnectivityManager.shared
        guard let r = previous, !wc.isTimed,
              r.confidence >= max(trust, 0.75), (3...30).contains(r.reps),
              let cycle = Self.medianCycle(r.repTimes), cycle >= 1.3 else { return }
        let kg = wc.suggestedWeightKg + nudgeKg(for: wc.exerciseId)
        missed.append(MissedSet(exerciseId: wc.exerciseId, exerciseName: wc.exerciseName,
                                reps: r.reps, weightKg: kg, at: Date()))
        if missed.count > 5 { missed.removeFirst(missed.count - 5) }
    }

    func addMissed(_ m: MissedSet) {
        let wc = WatchConnectivityManager.shared
        // The phone applies a logged set to its current exercise, so only offer this for the same one.
        guard m.exerciseId == wc.exerciseId else { missed.removeAll { $0.id == m.id }; return }
        wc.logSet(weightKg: m.weightKg, reps: m.reps, detected: m.reps, effort: ["missedSet": true])
        missed.removeAll { $0.id == m.id }
        WKInterfaceDevice.current().play(.success)
    }

    func dismissMissed(_ m: MissedSet) { missed.removeAll { $0.id == m.id } }

    // MARK: - Z4 · lowering speed

    private var v = 0.0                 // vertical wrist speed estimate, m/s (leaky integral)
    private var phase = 0               // +1 up, -1 down, 0 none
    private var phaseStart = Date()
    private var phasePeak = 0.0
    private var lowerings: [Double] = []
    private var lifts: [Double] = []
    private var cueGiven = false

    private func resetLowering() {
        v = 0; phase = 0; phasePeak = 0
        lowerings = []; lifts = []
        cueGiven = false; liveLoweringCue = false
    }

    /// Exercises where the weight comes down while the hand goes UP (pulldowns, pushdowns, pull-ups).
    private static func handUpIsLowering(_ name: String) -> Bool {
        let n = name.lowercased()
        return ["pulldown", "pull-down", "pull down", "pull-up", "pull up", "pullup", "chin",
                "pushdown", "push-down", "pressdown", "turnik", "aşağı dart"].contains { n.contains($0) }
    }

    func feedMotion(_ x: Double, _ y: Double, _ z: Double, grav: [Double], inSet: Bool) {
        guard inSet, grav.count == 3 else { if phase != 0 || !lowerings.isEmpty { phase = 0 }; return }
        let gn = (grav[0] * grav[0] + grav[1] * grav[1] + grav[2] * grav[2]).squareRoot()
        guard gn > 0.5 else { return }
        // Gravity points to the floor, so "up" acceleration is minus the projection on it.
        let aUp = -(x * grav[0] + y * grav[1] + z * grav[2]) / gn * 9.81
        let dt = 1.0 / 25.0
        v = 0.96 * v + aUp * dt
        let now = Date()
        let newPhase = v > 0.05 ? 1 : (v < -0.05 ? -1 : phase)
        phasePeak = max(phasePeak, abs(v))
        guard newPhase != phase else { return }
        if phase != 0 {
            let d = now.timeIntervalSince(phaseStart)
            if d >= 0.25, d <= 6, phasePeak >= 0.12 {
                let isLowering = handUpIsLoweringCached ? phase == 1 : phase == -1
                if isLowering { lowerings.append(d) } else { lifts.append(d) }
                checkLoweringCue()
            }
        }
        phase = newPhase
        phaseStart = now
        phasePeak = abs(v)
    }

    private var handUpIsLoweringCached: Bool {
        Self.handUpIsLowering(WatchConnectivityManager.shared.exerciseName)
    }

    private func checkLoweringCue() {
        guard !cueGiven, MotionSetDetector.shared.liveCuesEnabled, lowerings.count >= 3 else { return }
        let last2 = lowerings.suffix(2)
        if last2.allSatisfy({ $0 < 0.9 }) {
            cueGiven = true
            liveLoweringCue = true
            WKInterfaceDevice.current().play(.directionDown)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(4))
                self?.liveLoweringCue = false
            }
        }
    }

    /// Called by MotionSetDetector when a set ends: keep this set's averages for the rest screen.
    func setEnded() {
        lastSetLowering = lowerings.count >= 2 ? Self.median(lowerings) : nil
        lastSetLift = lifts.count >= 2 ? Self.median(lifts) : nil
        phase = 0; v = 0
        liveLoweringCue = false
    }
}

/// Per exercise + weight: median rep cycle of the first confident set of each day (on the watch only).
enum StrengthHistory {
    struct Entry: Codable { let date: Date; let cycle: Double }
    private static func k(_ key: String) -> String { "paya_strength_today_\(key)" }
    static func load(_ key: String) -> [Entry] {
        guard let d = UserDefaults.standard.data(forKey: k(key)),
              let v = try? JSONDecoder().decode([Entry].self, from: d) else { return [] }
        return v
    }
    static func save(_ key: String, _ v: [Entry]) {
        if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: k(key)) }
    }
}

// MARK: - Views

private func kgText(_ kg: Double, lbs: Bool) -> String {
    let v = lbs ? kg * 2.20462262 : kg
    let s = v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: SW.isAz ? "," : ".")
    return s + (lbs ? " lb" : (SW.isAz ? " kq" : " kg"))
}

/// Z1 card at the top of the rest screen, Z4 lowering line under it.
struct SensorRestExtras: View {
    @State private var extras = SensorExtras.shared
    @State private var wc = WatchConnectivityManager.shared

    var body: some View {
        VStack(spacing: 4) {
            if let r = extras.strengthRead, r.exerciseId == wc.exerciseId {
                strengthCard(r)
            }
            if let st = extras.stopRead, st.exerciseId == wc.exerciseId {
                // N4: speed fell enough that more sets add fatigue more than strength.
                Button { extras.dismissStop() } label: {
                    VStack(spacing: 2) {
                        Text(verbatim: "−\(st.dropPercent)%")
                            .font(.pulse(size: 24, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(WatchPulse.warning)
                        Text(SW.t("You can finish this exercise", "Bu hərəkəti bitirə bilərsən"))
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(WatchPulse.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 14).fill(WatchPulse.surface))
                }
                .buttonStyle(.plain)
                .accessibilityHint(SW.t("Tap to hide", "Gizlətmək üçün toxun"))
            }
            if let d = extras.lastSetLowering {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down").foregroundColor(d < 0.9 ? WatchPulse.warning : WatchPulse.positive)
                    Text(String(format: SW.t("Lowering %.1f s", "Endirmə %.1f s"), d))
                        .monospacedDigit()
                }
                .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(WatchPulse.textSecondary)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func strengthCard(_ r: SensorExtras.StrengthRead) -> some View {
        let up: Bool
        let pct: Int
        switch r.verdict {
        case .stronger(let p): up = true; pct = p
        case .weaker(let p): up = false; pct = p
        }
        let tint = up ? WatchPulse.positive : WatchPulse.warning
        let lbs = wc.prefersLbs
        let delta: Double = up ? (lbs ? 5 / 2.20462262 : 2.5)
                               : -max(1, SensorExtras.roundedWeight(r.weightKg * 0.05))
        return VStack(spacing: 4) {
            Text(verbatim: (pct > 0 ? "+" : "") + "\(pct)%")
                .font(.pulse(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(tint)
            Text(up ? SW.t("You can go heavier", "Ağır gedə bilərsən") : SW.t("Go lighter today", "Bu gün yüngül saxla"))
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(WatchPulse.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            HStack(spacing: 6) {
                Button((delta > 0 ? "+" : "−") + kgText(abs(delta), lbs: lbs)) {
                    extras.applyNudge(delta)
                    WKInterfaceDevice.current().play(.success)
                }
                .buttonStyle(.payaWatch(tint))
                Button(SW.t("Same", "Eyni")) { extras.dismissStrength() }
                    .buttonStyle(.payaWatch(WatchPulse.textTertiary, filled: false))
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPulse.surface))
        .accessibilityElement(children: .contain)
    }
}

/// Z4 live cue and Z3 "unlogged set" row, shown on the set screen under the header.
struct SensorLogExtras: View {
    @State private var extras = SensorExtras.shared
    @State private var wc = WatchConnectivityManager.shared
    @State private var detector = MotionSetDetector.shared

    var body: some View {
        VStack(spacing: 3) {
            if extras.autoLoggedFlash {
                Text(SW.t("Logged by itself", "Özü yazıldı"))
                    .font(.pulse(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.positive)
            }
            if extras.liveLoweringCue {
                Text(SW.t("Lower slowly", "Yavaş endir"))
                    .font(.pulse(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.warning)
                    .transition(.opacity)
            }
            if !detector.isInSet, let m = extras.missed.last(where: { $0.exerciseId == wc.exerciseId }) {
                HStack(spacing: 4) {
                    Button {
                        extras.addMissed(m)
                    } label: {
                        VStack(spacing: 0) {
                            Text(SW.t("Unlogged set", "Yazılmamış set"))
                                .font(.pulse(size: 13, weight: .semibold))
                                .foregroundColor(WatchPulse.textSecondary)
                            Text(verbatim: "\(kgText(m.weightKg, lbs: wc.prefersLbs)) × \(m.reps) · " + SW.t("Add", "Əlavə et"))
                                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                                .foregroundColor(WatchPulse.positive)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    Button { extras.dismissMissed(m) } label: {
                        Image(systemName: "xmark")
                            .font(.pulse(size: 13, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(SW.t("Dismiss", "Bağla"))
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(WatchPulse.surface))
            }
        }
        .animation(.easeOut(duration: 0.2), value: extras.liveLoweringCue)
    }
}

/// N11: on Apple Watch Series 9 / Ultra 2 and newer, the double-tap gesture presses this button.
struct DoubleTapPrimary: ViewModifier {
    func body(content: Content) -> some View {
        if #available(watchOS 11.0, *) {
            content.handGestureShortcut(.primaryAction)
        } else {
            content
        }
    }
}
