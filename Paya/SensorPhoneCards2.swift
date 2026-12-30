import AuthenticationServices
import CoreMotion
@preconcurrency import CoreNFC
import CryptoKit
import HealthKit
import SwiftData
import SwiftUI
import WorkoutKit

// MARK: - Sensor map picks, phone side (Dec 24, Emin's 21 picks N1–N24)
//
// N3  VelocityMaxCard        · İrəliləyiş → Strength: estimated max from rep speed at different weights
// N7  CardiacDriftCard       · run / walk / ride detail: pulse drift at the same pace (aerobic base)
// N9  walking pulse trend    ┐
// N10 breathing disturbances │ SensorTrendsCard · İrəliləyiş → Insights
// N22 music loudness         │
// N23 fat and lean mass      ┘
// N12 AppleEffortSync        · each finished Paya workout's effort shows in Apple Fitness
// N13 WorkoutKitSendView     · Settings → Devices: cardio interval plan into the Watch Workout app
// N16 NFC stickers           · exercise "…" menu writes a sticker; tapping it opens that exercise
// N18 phone-on-thigh counting· a source inside "AirPods ilə say"
// N19 BodyScanView           · Body: shoulder / hip width from the camera (ARKit body tracking)
// N20 PhoneWorkoutHR         · AirPods Pro 3 / Powerbeats Pro 2 pulse in workouts without a Watch
// N21 head position          · inside "AirPods ilə say" (in SensorPhoneCards.swift)
// N24 GoogleHealthHRV        · Settings → Devices: Fitbit HRV straight from Google Health
// New views and small hooks only. Nothing existing is removed. NOT compiled here.

// MARK: - N3 Estimated max from speed

enum VelocityMax {
    struct Row: Identifiable {
        var id: String { exercise }
        let exercise: String
        let estimateKg: Double
        let weights: Int
    }

    /// Per exercise: speed (1 / rep seconds) against weight from the last 45 days. A straight
    /// line through those points is followed down to your own slowest last-rep speed, read from
    /// sets that ended near failure (speed loss 30 %+). HEURISTIC; load–velocity estimates tend
    /// to overshoot real maxes (review PMC7810043), so the card says "approx.".
    static func rows(_ records: [SetEffortRecord] = SetEffortHistory.all()) -> [Row] {
        let cutoff = Date().addingTimeInterval(-45 * 86_400)
        let recent = records.filter { $0.date > cutoff && $0.weightKg != nil && ($0.medianRepSeconds ?? 0) > 0.3 }
        var out: [Row] = []
        for (ex, recs) in Dictionary(grouping: recent, by: \.exercise) {
            let pts = recs.map { (w: $0.weightKg!, v: 1 / $0.medianRepSeconds!) }
            let weights = Set(pts.map { ($0.w * 2).rounded() / 2 })
            guard weights.count >= 3, let lo = weights.min(), let hi = weights.max(), hi >= lo * 1.15 else { continue }
            let n = Double(pts.count)
            let mw = pts.map(\.w).reduce(0, +) / n, mv = pts.map(\.v).reduce(0, +) / n
            let sxx = pts.map { ($0.w - mw) * ($0.w - mw) }.reduce(0, +)
            guard sxx > 0 else { continue }
            let b = pts.map { ($0.w - mw) * ($0.v - mv) }.reduce(0, +) / sxx
            let a = mv - b * mw
            guard b < 0 else { continue }                     // heavier must be slower, else no estimate
            let lastReps = recs.compactMap { r -> Double? in
                guard let loss = r.velocityLossPercent, loss >= 30, let s = r.medianRepSeconds else { return nil }
                return (1 / s) * (1 - loss / 100)
            }
            guard !lastReps.isEmpty else { continue }
            let vMin = lastReps.sorted()[lastReps.count / 2]
            let est = (vMin - a) / b
            guard est > hi, est < hi * 2 else { continue }    // outside that, the line says nothing useful
            out.append(Row(exercise: ex, estimateKg: (est * 2).rounded() / 2, weights: weights.count))
        }
        return out.sorted { $0.estimateKg > $1.estimateKg }
    }
}

struct VelocityMaxCard: View {
    @State private var rows: [VelocityMax.Row] = []
    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false
    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(NCopy.t("Max from speed", "Sürətdən maksimum"))
                            .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(NCopy.t("approx.", "təxmini")).font(.pulse(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
                    }
                    ForEach(rows.prefix(4)) { r in
                        HStack {
                            Text(verbatim: r.exercise).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                            Spacer()
                            Text(verbatim: NCopy.f("~%@ kg", "~%@ kq", HiddenProgressCard.kg(r.estimateKg)))
                                .font(.pulse(size: 17, weight: .bold)).monospacedDigit().foregroundColor(Pulse.energy)
                        }
                        .frame(minHeight: 44)
                    }
                    Text(NCopy.t("Often a little high. No max test needed.", "Adətən bir az yüksək çıxır. Maksimum yoxlaması lazım deyil."))
                        .font(.pulse(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
                }
                .pulseCard(tint: Pulse.energy)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; rows = VelocityMax.rows(); didAppearOnce = true }
    }
}

// MARK: - N7 Cardiac drift

struct CardiacDriftCard: View {
    let detail: ActivityDetail

    /// Speed per heartbeat, first half of the splits vs second half. Drift under 5 % = steady
    /// aerobic base (common endurance-coaching rule of thumb, HEURISTIC). Needs 4+ full splits with pulse.
    private var drift: Int? {
        let s = detail.splits.filter { !$0.isPartial && ($0.avgHR ?? 0) > 60 && $0.metersPerSecond > 0 }
        guard s.count >= 4 else { return nil }
        let half = s.count / 2
        func eff(_ xs: ArraySlice<ActivitySplit>) -> Double {
            xs.map { $0.metersPerSecond / Double($0.avgHR!) }.reduce(0, +) / Double(xs.count)
        }
        let e1 = eff(s[..<half]), e2 = eff(s[half...])
        guard e2 > 0 else { return nil }
        return Int(((e1 / e2 - 1) * 100).rounded())
    }

    var body: some View {
        if let d = drift {
            let ok = d < 5
            HStack(spacing: 14) {
                Text(verbatim: "\(d > 0 ? "+" : "")\(d)%")
                    .font(.pulse(size: 28, weight: .bold)).monospacedDigit()
                    .foregroundColor(ok ? Pulse.positive : Pulse.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(NCopy.t("Pulse drift", "Nəbzin tədricən artması")).font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Text(ok ? NCopy.t("Steady: your aerobic base held", "Sabit: dözümlülüyün yaxşıdır")
                            : NCopy.t("Pulse rose at the same pace: more easy runs help", "Eyni tempdə nəbz qalxdı: yüngül qaçışlar kömək edər"))
                        .font(.pulse(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .pulseCard(tint: ok ? Pulse.positive : Pulse.warning)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - N9 / N10 / N22 / N23 Sensor trends

enum SensorTrends {
    static var readTypes: Set<HKObjectType> {
        var s: Set<HKObjectType> = []
        for id in [HKQuantityTypeIdentifier.walkingHeartRateAverage, .appleSleepingBreathingDisturbances,
                   .headphoneAudioExposure, .bodyFatPercentage, .leanBodyMass] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { s.insert(t) }
        }
        return s
    }

    struct Row: Identifiable {
        let id: String
        let title: String
        let value: String
        let note: String
        let tone: Int   // 1 good, 0 neutral, -1 watch out
    }

    /// Average over a day range. Tries each unit and only converts when Health says it fits
    /// (a wrong unit would crash), so an unexpected unit just hides that row.
    private static func avg(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, days: ClosedRange<Int>) async -> Double? {
        let alternatives: [HKUnit] = id == .appleSleepingBreathingDisturbances ? [unit, .count()] : [unit]
        guard let t = HKQuantityType.quantityType(forIdentifier: id) else { return nil }
        let now = Date()
        let start = now.addingTimeInterval(-Double(days.upperBound) * 86_400)
        let end = now.addingTimeInterval(-Double(days.lowerBound) * 86_400)
        return await withCheckedContinuation { c in
            let p = HKQuery.predicateForSamples(withStart: start, end: end)
            let q = HKStatisticsQuery(quantityType: t, quantitySamplePredicate: p, options: .discreteAverage) { _, s, _ in
                guard let qv = s?.averageQuantity(), let u = alternatives.first(where: { qv.is(compatibleWith: $0) }) else {
                    c.resume(returning: nil); return
                }
                c.resume(returning: qv.doubleValue(for: u))
            }
            HealthKitManager.shared.healthStore.execute(q)
        }
    }

    static func load() async -> [Row] {
        var rows: [Row] = []
        let bpm = HKUnit.count().unitDivided(by: .minute())
        // N9 walking pulse: last 14 days vs 76–90 days ago.
        if let now = await avg(.walkingHeartRateAverage, bpm, days: 0...14),
           let then = await avg(.walkingHeartRateAverage, bpm, days: 76...90) {
            let d = Int((now - then).rounded())
            rows.append(Row(id: "walk", title: NCopy.t("Walking pulse", "Gəzinti nəbzi"),
                            value: "\(Int(now.rounded()))", note: d < 0 ? NCopy.f("%lld in 3 months: fitter", "3 ayda %lld: forma yaxşılaşır", d)
                                : (d > 0 ? NCopy.f("+%lld in 3 months", "3 ayda +%lld", d) : NCopy.t("Same as 3 months ago", "3 ay əvvəlki kimi")),
                            tone: d < 0 ? 1 : (d > 2 ? -1 : 0)))
        }
        // N10 breathing disturbances: last night vs 30-day average.
        if let last = await avg(.appleSleepingBreathingDisturbances, .count().unitDivided(by: .hour()), days: 0...1),
           let usual = await avg(.appleSleepingBreathingDisturbances, .count().unitDivided(by: .hour()), days: 2...30) {
            let high = last > usual * 1.5 && last - usual >= 2
            rows.append(Row(id: "breath", title: NCopy.t("Breathing at night", "Gecə nəfəsalma"),
                            value: String(format: "%.0f", last),
                            note: high ? NCopy.t("More breaks than usual: keep today light", "Adətdən çox fasilə: bu gün yüngül saxla")
                                       : NCopy.t("Breaks per hour, as usual", "Saatda fasilə, adi kimi"),
                            tone: high ? -1 : 0))
        }
        // N22 headphone loudness over the last 7 days.
        if let db = await avg(.headphoneAudioExposure, .decibelAWeightedSoundPressureLevel(), days: 0...7) {
            let loud = db >= 80
            rows.append(Row(id: "audio", title: NCopy.t("Music volume", "Musiqi səsi"),
                            value: "\(Int(db.rounded())) dB",
                            note: loud ? NCopy.t("Loud for long workouts: lower a few steps", "Uzun məşq üçün yüksəkdir: bir az azalt")
                                       : NCopy.t("Safe level", "Təhlükəsiz səviyyə"),
                            tone: loud ? -1 : 1))
        }
        // N23 smart scale: body fat and lean mass, last 14 days vs 76–90 days ago.
        if let fatNow = await avg(.bodyFatPercentage, .percent(), days: 0...14),
           let fatThen = await avg(.bodyFatPercentage, .percent(), days: 76...90) {
            let df = (fatNow - fatThen) * 100
            var note = NCopy.f("Fat %@%% in 3 months", "Yağ 3 ayda %@%%", String(format: "%+.1f", df))
            if let lNow = await avg(.leanBodyMass, .gramUnit(with: .kilo), days: 0...14),
               let lThen = await avg(.leanBodyMass, .gramUnit(with: .kilo), days: 76...90) {
                note += NCopy.f(" · muscle %@ kg", " · əzələ %@ kq", String(format: "%+.1f", lNow - lThen))
            }
            rows.append(Row(id: "comp", title: NCopy.t("Body fat", "Bədən yağı"),
                            value: String(format: "%.1f%%", fatNow * 100), note: note, tone: df < 0 ? 1 : 0))
        }
        return rows
    }
}

struct SensorTrendsCard: View {
    @State private var rows: [SensorTrends.Row] = []
    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false
    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(NCopy.t("From your devices", "Cihazlarından"))
                        .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    ForEach(rows) { r in
                        HStack(spacing: 12) {
                            Text(verbatim: r.value)
                                .font(.pulse(size: 18, weight: .bold)).monospacedDigit()
                                .foregroundColor(r.tone > 0 ? Pulse.positive : (r.tone < 0 ? Pulse.warning : Pulse.textPrimary))
                                .frame(minWidth: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: r.title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Text(verbatim: r.note).font(.pulse(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                    }
                }
                .pulseCard(tint: Pulse.recovery)
            }
        }
        .task { rows = await SensorTrends.load(); didAppearOnce = true }
    }
}

// MARK: - N12 Effort into Apple Fitness

/// Writes each finished Paya workout's effort (1–10) onto the matching workout the Paya Watch
/// app saved, so Apple Fitness shows it under Effort. iOS 18 API (relateWorkoutEffortSample).
/// Runs when the app comes to the front; each session only once.
enum AppleEffortSync {
    private static let doneKey = "paya_apple_effort_synced"

    @MainActor
    static func run(context: ModelContext) {
        guard HKHealthStore.isHealthDataAvailable(),
              let effortType = HKQuantityType.quantityType(forIdentifier: .workoutEffortScore) else { return }
        let store = HealthKitManager.shared.healthStore
        guard store.authorizationStatus(for: effortType) == .sharingAuthorized else { return }
        let done = Set(UserDefaults.standard.stringArray(forKey: doneKey) ?? [])
        let since = Date().addingTimeInterval(-3 * 86_400)
        let pid = ActiveProfile.id
        let fd = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.date > since && $0.isCompleted })
        guard let sessions = try? context.fetch(fd) else { return }
        let bundle = Bundle.main.bundleIdentifier ?? "Paya"
        for s in sessions where s.sourceRaw == "app" && s.profileId == pid && !done.contains(s.id.uuidString) {
            let rpes = s.exercises.flatMap(\.sets).filter { $0.isCompleted && $0.rpe > 0 }.map(\.rpe)
            let effort = s.subjectiveRPE ?? (rpes.isEmpty ? nil : Int((Double(rpes.reduce(0, +)) / Double(rpes.count)).rounded()))
            guard let e = effort, (1...10).contains(e) else { continue }
            let start = s.date.addingTimeInterval(-600)
            let end = s.date.addingTimeInterval(Double(max(10, s.durationMinutes)) * 60 + 1800)
            let id = s.id.uuidString
            let q = HKSampleQuery(sampleType: .workoutType(),
                                  predicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                  limit: 5, sortDescriptors: nil) { _, samples, _ in
                guard let w = (samples as? [HKWorkout])?.first(where: { $0.sourceRevision.source.bundleIdentifier.hasPrefix(bundle) }) else { return }
                let sample = HKQuantitySample(type: effortType, quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: Double(e)),
                                              start: w.startDate, end: w.endDate)
                Task {
                    do {
                        try await store.relateWorkoutEffortSample(sample, with: w, activity: nil)
                        await MainActor.run {
                            var d = UserDefaults.standard.stringArray(forKey: doneKey) ?? []
                            if !d.contains(id) { d.append(id) }
                            UserDefaults.standard.set(Array(d.suffix(60)), forKey: doneKey)
                        }
                    } catch {}
                }
            }
            store.execute(q)
        }
    }
}

// MARK: - N13 Cardio plan into the Apple Watch Workout app

struct WorkoutKitSendView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var preset = 0
    @State private var showPreview = false

    private struct Preset { let en: String; let az: String; let activity: HKWorkoutActivityType; let work: Double; let easy: Double; let rounds: Int }
    private let presets: [Preset] = [
        Preset(en: "Treadmill 5 × 3 min fast", az: "Treadmill 5 × 3 dəq sürətli", activity: .running, work: 180, easy: 120, rounds: 5),
        Preset(en: "Bike 8 × 30 s hard", az: "Velosiped 8 × 30 s güclü", activity: .cycling, work: 30, easy: 90, rounds: 8),
        Preset(en: "Rower 4 × 4 min", az: "Avar 4 × 4 dəq", activity: .rowing, work: 240, easy: 120, rounds: 4),
    ]

    private var plan: WorkoutPlan {
        let p = presets[preset]
        let work = IntervalStep(.work, goal: .time(p.work, .seconds))
        let easy = IntervalStep(.recovery, goal: .time(p.easy, .seconds))
        let block = IntervalBlock(steps: [work, easy], iterations: p.rounds)
        let custom = CustomWorkout(activity: p.activity, location: .indoor, displayName: NCopy.t(p.en, p.az),
                                   warmup: WorkoutStep(goal: .time(300, .seconds)),
                                   blocks: [block],
                                   cooldown: WorkoutStep(goal: .time(300, .seconds)))
        return WorkoutPlan(.custom(custom))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                ForEach(presets.indices, id: \.self) { i in
                    Button { preset = i } label: {
                        HStack {
                            Text(NCopy.t(presets[i].en, presets[i].az)).font(.pulse(size: 16, weight: .semibold))
                            Spacer()
                            if preset == i { Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive) }
                        }
                        .foregroundColor(Pulse.textPrimary)
                        .frame(minHeight: 52)
                        .padding(.horizontal, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceElevated))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button { showPreview = true } label: {
                    Text(NCopy.t("Send to Apple Watch", "Apple Watch-a göndər")).font(.pulse(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).tint(Pulse.positive)
            }
            .padding(20)
            .background(Pulse.canvas.ignoresSafeArea())
            .navigationTitle(NCopy.t("Cardio plan", "Kardio planı"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(NCopy.t("Close", "Bağla")) { dismiss() } } }
            .workoutPreview(plan, isPresented: $showPreview)
        }
    }
}

// MARK: - N16 NFC stickers on machines

/// Writes "paya://nfc/exercise?name=…" to a sticker. Tapping the sticker with the iPhone
/// (screen on) opens Paya on that exercise with its saved machine settings.
@MainActor
final class NFCStickerWriter: NSObject, NFCNDEFReaderSessionDelegate {
    static let shared = NFCStickerWriter()
    private var session: NFCNDEFReaderSession?
    private var url: URL?

    static func url(for exercise: String) -> URL? {
        var c = URLComponents()
        c.scheme = "paya"; c.host = "nfc"; c.path = "/exercise"
        c.queryItems = [URLQueryItem(name: "name", value: exercise)]
        return c.url
    }

    func write(exercise: String) {
        guard NFCNDEFReaderSession.readingAvailable, let u = Self.url(for: exercise) else { return }
        url = u
        let s = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        s.alertMessage = NCopy.f("Hold the iPhone on the sticker for %@", "%@ üçün iPhone-u stikerə yaxınlaşdır", exercise)
        session = s
        s.begin()
    }

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {}
    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }
        Task { @MainActor in
            guard let u = self.url, let payload = NFCNDEFPayload.wellKnownTypeURIPayload(url: u) else {
                session.invalidate(errorMessage: NCopy.t("Couldn't write", "Yazılmadı")); return
            }
            session.connect(to: tag) { err in
                if err != nil { session.invalidate(errorMessage: NCopy.t("Try again", "Yenidən yoxla")); return }
                tag.writeNDEF(NFCNDEFMessage(records: [payload])) { err in
                    if err != nil { session.invalidate(errorMessage: NCopy.t("Couldn't write", "Yazılmadı")) }
                    else { session.alertMessage = NCopy.t("Sticker ready", "Stiker hazırdır"); session.invalidate() }
                }
            }
        }
    }
}

@MainActor
@Observable
final class NFCInbox {
    static let shared = NFCInbox()
    var exercise: String?
    /// Called from PayaApp.onOpenURL. Returns true when the link was ours.
    static func receive(_ url: URL) -> Bool {
        guard url.scheme == "paya", url.host == "nfc",
              let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "name" })?.value,
              !name.isEmpty else { return false }
        shared.exercise = name
        return true
    }
}

struct NFCExerciseSheet: ViewModifier {
    @State private var inbox = NFCInbox.shared
    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { inbox.exercise != nil }, set: { if !$0 { inbox.exercise = nil } })) {
            if let name = inbox.exercise {
                let settings = MachineSettingsStore.get(name)
                VStack(spacing: 16) {
                    Image(systemName: "wave.3.right.circle.fill").font(.system(size: 44)).foregroundColor(Pulse.positive)
                    Text(verbatim: name).font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        .multilineTextAlignment(.center)
                    if settings.isEmpty {
                        Text(NCopy.t("No machine settings saved yet", "Aparat ayarı hələ saxlanmayıb"))
                            .font(.pulse(size: 15, weight: .medium)).foregroundColor(Pulse.textSecondary)
                    } else {
                        ForEach(settings) { s in
                            HStack {
                                Text(verbatim: s.label).font(.pulse(size: 16, weight: .medium)).foregroundColor(Pulse.textSecondary)
                                Spacer()
                                Text(verbatim: s.value).font(.pulse(size: 18, weight: .bold)).foregroundColor(Pulse.textPrimary)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                    Button(NCopy.t("Done", "Hazır")) { inbox.exercise = nil }
                        .buttonStyle(.borderedProminent).tint(Pulse.positive)
                }
                .padding(24)
                .presentationDetents([.medium])
            }
        }
    }
}

extension View {
    func nfcExerciseSheet() -> some View { modifier(NFCExerciseSheet()) }
}

// MARK: - N18 Phone on the thigh

/// Phone in a front trouser pocket: the thigh turns from upright to flat in each squat or lunge,
/// so the angle between the phone and gravity swings and comes back once per rep. HEURISTIC.
@MainActor
@Observable
final class PhoneThighCounter {
    private(set) var reps = 0
    var speak = true
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var down = false
    @ObservationIgnored private var lastRep = Date.distantPast
    @ObservationIgnored private var lp = 0.0

    var available: Bool { motion.isDeviceMotionAvailable }

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            MainActor.assumeIsolated { self?.feed(g) }
        }
    }
    func stop() { if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() } }
    func reset() { reps = 0; down = false }
    func bump(_ d: Int) { reps = max(0, reps + d) }

    private func feed(_ g: CMAcceleration) {
        // Upright thigh: gravity runs along the phone's long axis (|y| ≈ 1). Flat thigh: it doesn't.
        let tilt = acos(min(1, abs(g.y))) * 180 / .pi      // 0° upright … 90° flat
        lp = 0.8 * lp + 0.2 * tilt
        if !down, lp > 50 { down = true }
        if down, lp < 25, Date().timeIntervalSince(lastRep) > 0.8 {
            down = false
            lastRep = Date()
            reps += 1
            if speak { VoiceCoach.shared.speak("\(reps)") }
        }
    }
}

// MARK: - N19 Body scan (shoulder / hip width)

enum BodyScanStore {
    struct Entry: Codable, Identifiable { var id: Date { date }; let date: Date; let shoulderCm: Double; let hipCm: Double }
    private static var key: String { "paya_body_scan_\(ActiveProfile.id?.uuidString ?? "default")" }
    static func all() -> [Entry] {
        guard let d = UserDefaults.standard.data(forKey: key), let v = try? JSONDecoder().decode([Entry].self, from: d) else { return [] }
        return v
    }
    static func add(_ e: Entry) {
        var v = all(); v.append(e)
        if let d = try? JSONEncoder().encode(Array(v.suffix(50))) { UserDefaults.standard.set(d, forKey: key) }
    }
}

struct BodyScanRow: View {
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "figure.arms.open").foregroundColor(Pulse.ai)
                VStack(alignment: .leading, spacing: 2) {
                    Text(NCopy.t("Shoulder-to-hip scan", "Çiyin-omba skanı")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    if let last = BodyScanStore.all().last, last.hipCm > 0 {
                        Text(verbatim: String(format: "%.2f", last.shoulderCm / last.hipCm))
                            .font(.pulse(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
            .frame(minHeight: 44)
            .pulseSurface()
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $open) { BodyScanView() }
    }
}
