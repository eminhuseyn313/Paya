import AVFoundation
import CoreMotion
import HealthKit
import SwiftUI

// MARK: - Sensor ideas on the phone (Dec 24, Emin: "do all of them")
//
// Z2 HiddenProgressCard   · İrəliləyiş → Strength: same weight, faster reps over the weeks.
// Z5 AirPodsRepCountView  · exercise card "…" menu: AirPods head motion counts reps out loud.
// Z7 SessionDensityCard   · session detail: where the workout's time went (work / rest / idle).
// Z8 RunFormCard          · run detail: stride, ground contact, bounce, power vs your usual.
// Z9 FitbitSyncGuideCard  · Connect wearable: turn on Google Health → Apple Health sync.
// All new views; nothing existing is removed. Numbers are the person's own, compared with
// their own history. Copy is English + Azerbaijani via NCopy (Turkish/Russian dropped Dec 24).

// MARK: - Z2 Hidden progress

enum HiddenProgress {
    struct Row: Identifiable {
        var id: String { exercise + "|\(weightKg)" }
        let exercise: String
        let weightKg: Double
        /// + = faster now than at the start of the window
        let changePercent: Int
        /// Speed points (1 / rep seconds), oldest first, one per day
        let points: [Double]
        let weeks: Int
    }

    static func rows(_ records: [SetEffortRecord] = SetEffortHistory.all()) -> [Row] {
        let withWeight = records.filter { $0.weightKg != nil && ($0.medianRepSeconds ?? 0) > 0.3 }
        let groups = Dictionary(grouping: withWeight) { "\($0.exercise)|\(((($0.weightKg ?? 0) * 2).rounded()) / 2)" }
        var best: [String: Row] = [:]
        for (_, recs) in groups {
            let byDay = Dictionary(grouping: recs) { Calendar.current.startOfDay(for: $0.date) }
            let days = byDay.keys.sorted()
            guard days.count >= 3, let first = days.first, let last = days.last,
                  last.timeIntervalSince(first) >= 13 * 86_400 else { continue }
            let perDay: [Double] = days.map { d in
                let xs = byDay[d]!.compactMap(\.medianRepSeconds)
                return xs.reduce(0, +) / Double(xs.count)
            }
            let early = perDay.prefix(2).reduce(0, +) / Double(min(2, perDay.count))
            let late = perDay.suffix(2).reduce(0, +) / Double(min(2, perDay.count))
            guard late > 0 else { continue }
            let change = Int(((early / late - 1) * 100).rounded())
            let r = recs[0]
            let row = Row(exercise: r.exercise, weightKg: ((r.weightKg ?? 0) * 2).rounded() / 2,
                          changePercent: change, points: perDay.map { 1 / $0 },
                          weeks: max(2, Int((last.timeIntervalSince(first) / 604_800).rounded())))
            // One row per exercise: the weight with the most days wins, then the newest.
            if let old = best[r.exercise], old.points.count >= row.points.count { continue }
            best[r.exercise] = row
        }
        return best.values.sorted { $0.changePercent > $1.changePercent }
    }
}

struct HiddenProgressCard: View {
    @State private var rows: [HiddenProgress.Row] = []
    @State private var hasWeights = false

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(NCopy.t("Same weight, faster", "Eyni çəki, daha sürətli"))
                            .font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Image(systemName: "applewatch").foregroundColor(Pulse.textSecondary)
                            .accessibilityHidden(true)
                    }
                    ForEach(rows.prefix(4)) { r in row(r) }
                }
                .pulseCard(tint: Pulse.positive)
            } else if hasWeights {
                HStack(spacing: 10) {
                    Image(systemName: "applewatch").foregroundColor(Pulse.positive)
                    Text(NCopy.t("Lift the same weight 3 times over 2 weeks with your Watch to see hidden progress",
                                 "Saatla 2 həftədə 3 dəfə eyni çəki qaldır, gizli irəliləyiş burada görünəcək"))
                        .font(.pulse(size: 14, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                }
                .pulseCard(tint: Pulse.positive)
            }
        }
        .task {
            defer { didAppearOnce = true }
            try? await Task.sleep(nanoseconds: 150_000_000)
            let all = SetEffortHistory.all()
            hasWeights = all.contains { $0.weightKg != nil }
            rows = HiddenProgress.rows(all)
        }
    }

    private func row(_ r: HiddenProgress.Row) -> some View {
        let up = r.changePercent >= 3
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: r.exercise)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                Text(verbatim: NCopy.f("%@ kg · %lld weeks", "%@ kq · %lld həftə", Self.kg(r.weightKg), r.weeks))
                    .font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 6)
            SparkLine(points: r.points, color: up ? Pulse.positive : Pulse.textSecondary)
                .frame(width: 80, height: 28)
                .accessibilityHidden(true)
            Text(verbatim: r.changePercent > 0 ? "+\(r.changePercent)%" : "\(r.changePercent)%")
                .font(.pulse(size: 15, weight: .bold))
                .monospacedDigit()
                .foregroundColor(up ? Pulse.positive : Pulse.textSecondary)
                .frame(minWidth: 52, alignment: .trailing)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    static func kg(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v)
    }
}

private struct SparkLine: View {
    let points: [Double]
    let color: Color
    var body: some View {
        GeometryReader { g in
            let mn = points.min() ?? 0, mx = points.max() ?? 1, sp = max(mx - mn, 0.0001)
            Path { p in
                for (i, v) in points.enumerated() {
                    let x = g.size.width * CGFloat(i) / CGFloat(max(1, points.count - 1))
                    let y = g.size.height * (1 - CGFloat((v - mn) / sp))
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}

// MARK: - Z5 AirPods rep counting

/// Counts reps from AirPods head motion: the head goes down and back up once per rep
/// (squats, push-ups, sit-ups, lunges, burpees). HEURISTIC peak counting, not validated;
/// the number is a suggestion and the user fixes it before logging.
@MainActor
@Observable
final class HeadphoneRepCounter {
    private(set) var reps = 0
    private(set) var connected = false
    private(set) var available = false
    var speak = true
    /// N21: warn when the head drops forward (looking down in squats or deadlifts).
    var watchHead = true
    private(set) var headDown = false
    @ObservationIgnored private var basePitch: Double?
    @ObservationIgnored private var downSince: Date?
    @ObservationIgnored private var lastHeadCue = Date.distantPast

    @ObservationIgnored private let manager = CMHeadphoneMotionManager()
    @ObservationIgnored private var lp = 0.0
    @ObservationIgnored private var armed = false
    @ObservationIgnored private var lastRep = Date.distantPast

    @ObservationIgnored private let link = Link()

    init() {
        available = manager.isDeviceMotionAvailable
        link.onChange = { [weak self] on in Task { @MainActor in self?.connected = on } }
        manager.delegate = link
    }

    /// Connect / disconnect events (kept outside the @Observable class, which can't be an NSObject delegate cleanly).
    private final class Link: NSObject, CMHeadphoneMotionManagerDelegate {
        var onChange: ((Bool) -> Void)?
        func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) { onChange?(true) }
        func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) { onChange?(false) }
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let m else { return }
            MainActor.assumeIsolated {
                self?.connected = true
                self?.feed(m)
            }
        }
    }

    func stop() { if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() } }

    func reset() { reps = 0; armed = false; lp = 0; basePitch = nil; headDown = false }

    func bump(_ d: Int) { reps = max(0, reps + d) }

    /// Pitch at the start is "your straight head". 25°+ lower for 0.6 s = looking down.
    private func checkHead(_ pitch: Double) {
        guard watchHead else { headDown = false; return }
        if basePitch == nil { basePitch = pitch; return }
        let dropped = (basePitch! - pitch) > 0.44
        if dropped {
            if downSince == nil { downSince = Date() }
            if let d = downSince, Date().timeIntervalSince(d) > 0.6, !headDown {
                headDown = true
                if Date().timeIntervalSince(lastHeadCue) > 10 {
                    lastHeadCue = Date()
                    VoiceCoach.shared.speak(NCopy.t("Head up", "Başını qaldır"))
                }
            }
        } else {
            downSince = nil
            headDown = false
        }
    }

    private func feed(_ m: CMDeviceMotion) {
        let g = m.gravity, a = m.userAcceleration
        let gn = (g.x * g.x + g.y * g.y + g.z * g.z).squareRoot()
        guard gn > 0.5 else { return }
        checkHead(m.attitude.pitch)
        let up = -(a.x * g.x + a.y * g.y + a.z * g.z) / gn     // in g, + = head accelerating up
        lp = 0.85 * lp + 0.15 * up
        // Down-then-up: arm when the head drops, count when it comes back up.
        if lp < -0.05 { armed = true }
        if armed, lp > 0.05, Date().timeIntervalSince(lastRep) > 0.8 {
            armed = false
            lastRep = Date()
            reps += 1
            if speak { VoiceCoach.shared.speak("\(reps)") }
        }
    }

}

struct AirPodsRepCountView: View {
    let exerciseName: String
    var onDone: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var counter = HeadphoneRepCounter()
    @State private var thigh = PhoneThighCounter()        // N18
    @AppStorage("paya_airpods_count_voice") private var voice = true
    @AppStorage("paya_count_source") private var source = 0   // 0 AirPods, 1 phone on the thigh
    @AppStorage("paya_airpods_head") private var head = true

    private var reps: Int { source == 0 ? counter.reps : thigh.reps }
    private func bump(_ d: Int) { if source == 0 { counter.bump(d) } else { thigh.bump(d) } }
    private func startSource() {
        counter.stop(); thigh.stop()
        counter.speak = voice; thigh.speak = voice; counter.watchHead = head
        if source == 0 { counter.start() } else { thigh.start() }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Picker("", selection: $source) {
                    Text(verbatim: "AirPods").tag(0)
                    Text(NCopy.t("Phone on thigh", "Telefon budda")).tag(1)
                }
                .pickerStyle(.segmented)
                Image(systemName: source == 1 ? "iphone" : (counter.connected ? "airpodspro" : "airpodspro.chargingcase.wireless"))
                    .font(.system(size: 44))
                    .foregroundColor(source == 1 || counter.connected ? Pulse.positive : Pulse.textSecondary)
                    .accessibilityHidden(true)
                Text(verbatim: exerciseName)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1)
                Text(verbatim: "\(reps)")
                    .font(.system(size: 96, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                    .contentTransition(.numericText())
                    .accessibilityLabel(NCopy.f("%lld reps", "%lld təkrar", reps))
                HStack(spacing: 16) {
                    Button { bump(-1) } label: { Image(systemName: "minus").frame(width: 56, height: 56) }
                        .background(Circle().fill(Pulse.surfaceElevated))
                        .accessibilityLabel(NCopy.t("Minus one", "Bir az"))
                    Button { bump(1) } label: { Image(systemName: "plus").frame(width: 56, height: 56) }
                        .background(Circle().fill(Pulse.surfaceElevated))
                        .accessibilityLabel(NCopy.t("Plus one", "Bir çox"))
                }
                .font(.pulse(size: 20, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                if source == 0, head, counter.headDown {
                    Text(NCopy.t("Head up", "Başını qaldır"))
                        .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.warning)
                }
                if source == 1 {
                    Text(NCopy.t("Phone upright in a front pocket", "Telefon ön cibdə, dik"))
                        .font(.pulse(size: 14, weight: .medium)).foregroundColor(Pulse.textSecondary)
                } else if !counter.available {
                    Text(NCopy.t("Needs AirPods Pro, AirPods Max or AirPods 3 and newer",
                                 "AirPods Pro, Max və ya AirPods 3 və yenisi lazımdır"))
                        .font(.pulse(size: 14, weight: .medium))
                        .foregroundColor(Pulse.warning)
                        .multilineTextAlignment(.center)
                } else if !counter.connected {
                    Text(NCopy.t("Put your AirPods in", "AirPods-u tax"))
                        .font(.pulse(size: 14, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                }
                Toggle(NCopy.t("Say each rep", "Hər təkrarı de"), isOn: $voice)
                    .font(.pulse(size: 15, weight: .medium))
                    .padding(.horizontal, 8)
                if source == 0 {
                    Toggle(NCopy.t("Watch my head position", "Başımın vəziyyətinə bax"), isOn: $head)
                        .font(.pulse(size: 15, weight: .medium))
                        .padding(.horizontal, 8)
                }
                Spacer()
                Button {
                    onDone(reps)
                    dismiss()
                } label: {
                    Text(NCopy.t("Set done", "Set bitdi"))
                        .font(.pulse(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .tint(Pulse.positive)
                .disabled(reps == 0)
            }
            .padding(20)
            .background(Pulse.canvas.ignoresSafeArea())
            .navigationTitle(NCopy.t("Count reps", "Təkrarları say"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NCopy.t("Close", "Bağla")) { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button(NCopy.t("Reset", "Sıfırla")) { counter.reset(); thigh.reset() }
                }
            }
        }
        .onAppear { startSource() }
        .onChange(of: source) { _, _ in startSource() }
        .onChange(of: voice) { _, v in counter.speak = v; thigh.speak = v }
        .onChange(of: head) { _, v in counter.watchHead = v }
        .onDisappear { counter.stop(); thigh.stop() }
    }
}

// MARK: - Z7 Session density (where the time went)

enum SessionDensity {
    struct Segment: Identifiable { let id = UUID(); let kind: Kind; let seconds: Double; let after: String? }
    enum Kind { case work, rest, idle }
    struct Result {
        let segments: [Segment]
        var work: Double { segments.filter { $0.kind == .work }.reduce(0) { $0 + $1.seconds } }
        var rest: Double { segments.filter { $0.kind == .rest }.reduce(0) { $0 + $1.seconds } }
        var idle: Double { segments.filter { $0.kind == .idle }.reduce(0) { $0 + $1.seconds } }
        var total: Double { work + rest + idle }
        var longestIdle: Segment? { segments.filter { $0.kind == .idle }.max { $0.seconds < $1.seconds } }
    }

    /// Work per set is estimated (about 3 s a rep, 15–75 s), so the card says "approx.".
    static func compute(_ session: TrainingSession) -> Result? {
        let sets: [(Date, Int, String)] = session.exercises.flatMap { ex in
            ex.sets.compactMap { s in s.isCompleted ? s.completedAt.map { ($0, s.reps, ex.exerciseName) } : nil }
        }.sorted { $0.0 < $1.0 }
        guard sets.count >= 4 else { return nil }
        let work: (Int) -> Double = { reps in reps > 0 ? min(75, max(15, Double(reps) * 3)) : 40 }
        let restCap = 180.0
        var segs: [Segment] = []
        let start = session.date
        let firstStart = sets[0].0.addingTimeInterval(-work(sets[0].1))
        let lead = firstStart.timeIntervalSince(start)
        if lead > 30, lead < 3600 { segs.append(Segment(kind: .idle, seconds: lead, after: nil)) }
        for (i, s) in sets.enumerated() {
            segs.append(Segment(kind: .work, seconds: work(s.1), after: nil))
            guard i + 1 < sets.count else { break }
            let next = sets[i + 1]
            let gap = next.0.timeIntervalSince(s.0) - work(next.1)
            guard gap > 0 else { continue }
            let r = min(gap, restCap)
            segs.append(Segment(kind: .rest, seconds: r, after: s.2))
            if gap > restCap { segs.append(Segment(kind: .idle, seconds: gap - restCap, after: s.2)) }
        }
        if session.durationMinutes > 0, let last = sets.last {
            let end = start.addingTimeInterval(Double(session.durationMinutes) * 60)
            let tail = end.timeIntervalSince(last.0)
            if tail > 60, tail < 3600 { segs.append(Segment(kind: .idle, seconds: tail, after: last.2)) }
        }
        return Result(segments: segs)
    }
}

struct SessionDensityCard: View {
    let session: TrainingSession
    @State private var result: SessionDensity.Result?

    private func color(_ k: SessionDensity.Kind) -> Color {
        switch k { case .work: return Pulse.energy; case .rest: return Pulse.hydration; case .idle: return Pulse.track }
    }
    private func mins(_ s: Double) -> String { NCopy.f("%lld min", "%lld dəq", Int((s / 60).rounded())) }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let r = result, r.total > 0 {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(NCopy.t("Where the time went", "Vaxt hara getdi"))
                            .font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(NCopy.t("approx.", "təxmini"))
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    GeometryReader { g in
                        HStack(spacing: 2) {
                            ForEach(r.segments) { s in
                                Rectangle().fill(color(s.kind))
                                    .frame(width: max(2, (g.size.width - CGFloat(r.segments.count) * 2) * CGFloat(s.seconds / r.total)))
                            }
                        }
                    }
                    .frame(height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                    HStack {
                        stat(NCopy.t("Work", "İş"), r.work, .work)
                        Spacer()
                        stat(NCopy.t("Rest", "Fasilə"), r.rest, .rest)
                        Spacer()
                        stat(NCopy.t("Idle", "Boş vaxt"), r.idle, .idle)
                    }
                    if let gap = r.longestIdle, gap.seconds >= 300 {
                        Text(verbatim: gap.after.map { NCopy.f("%@ idle after %@", "%@ boş · %@ sonrası", mins(gap.seconds), $0) }
                             ?? NCopy.f("%@ idle at the start", "əvvəldə %@ boş", mins(gap.seconds)))
                            .font(.pulse(size: 14, weight: .medium))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(2)
                    }
                }
                .pulseCard(tint: Pulse.energy)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; result = SessionDensity.compute(session); didAppearOnce = true }
    }

    private func stat(_ label: String, _ s: Double, _ k: SessionDensity.Kind) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: mins(s))
                .font(.pulse(size: 17, weight: .bold))
                .monospacedDigit()
                .foregroundColor(k == .idle ? Pulse.textSecondary : color(k))
            Text(verbatim: label)
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Z8 Run form

enum RunForm {
    struct Metric: Identifiable {
        var id: String { key }
        let key: String
        let label: String
        let value: Double
        let usual: Double?
        let unit: String
        /// true when a higher number is better (stride, power); false for contact time and bounce
        let higherIsBetter: Bool
    }

    static let types: [(HKQuantityTypeIdentifier, HKUnit, String, String, String, Bool)] = [
        (.runningStrideLength, .meter(), "stride", "Stride", "Addım", true),
        (.runningGroundContactTime, .secondUnit(with: .milli), "contact", "Ground contact", "Yerə toxunma", false),
        (.runningVerticalOscillation, .meterUnit(with: .centi), "bounce", "Bounce", "Yuxarı-aşağı", false),
        (.runningPower, .watt(), "power", "Power", "Güc", true),
    ]

    static var readTypes: Set<HKObjectType> {
        Set(types.compactMap { HKObjectType.quantityType(forIdentifier: $0.0) })
    }

    static func load(start: Date, end: Date) async -> [Metric] {
        let store = HealthKitManager.shared.healthStore
        var out: [Metric] = []
        for (id, unit, key, en, az, better) in types {
            guard let t = HKQuantityType.quantityType(forIdentifier: id) else { continue }
            guard let now = await average(store, t, unit, start, end) else { continue }
            let from = Calendar.current.date(byAdding: .day, value: -60, to: start) ?? start
            let usual = await average(store, t, unit, from, start.addingTimeInterval(-60))
            let u = key == "stride" ? "m" : key == "contact" ? "ms" : key == "bounce" ? NCopy.t("cm", "sm") : "W"
            out.append(Metric(key: key, label: NCopy.t(en, az), value: now, usual: usual, unit: u, higherIsBetter: better))
        }
        return out
    }

    private static func average(_ store: HKHealthStore, _ t: HKQuantityType, _ unit: HKUnit, _ a: Date, _ b: Date) async -> Double? {
        guard b > a else { return nil }
        return await withCheckedContinuation { c in
            let p = HKQuery.predicateForSamples(withStart: a, end: b, options: .strictStartDate)
            let q = HKStatisticsQuery(quantityType: t, quantitySamplePredicate: p, options: .discreteAverage) { _, s, _ in
                guard let qv = s?.averageQuantity(), qv.is(compatibleWith: unit) else { c.resume(returning: nil); return }
                c.resume(returning: qv.doubleValue(for: unit))
            }
            store.execute(q)
        }
    }
}

struct RunFormCard: View {
    let start: Date
    let end: Date
    @State private var metrics: [RunForm.Metric] = []

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !metrics.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(NCopy.t("Running form", "Qaçış forması"))
                        .font(.pulse(size: 17, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(metrics) { tile($0) }
                    }
                    if metrics.contains(where: { $0.usual != nil }) {
                        Text(NCopy.t("vs your usual run", "adi qaçışınla"))
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                .pulseCard(tint: Pulse.recovery)
            }
        }
        .task { metrics = await RunForm.load(start: start, end: end); didAppearOnce = true }
    }

    private func fmt(_ m: RunForm.Metric, _ v: Double) -> String {
        m.key == "stride" ? String(format: "%.2f", v) : m.key == "bounce" ? String(format: "%.1f", v) : String(Int(v.rounded()))
    }

    private func tile(_ m: RunForm.Metric) -> some View {
        let pct: Int? = m.usual.flatMap { $0 > 0 ? Int(((m.value / $0 - 1) * 100).rounded()) : nil }
        let good = pct.map { m.higherIsBetter ? $0 > 1 : $0 < -1 } ?? false
        let bad = pct.map { m.higherIsBetter ? $0 < -1 : $0 > 1 } ?? false
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: m.label)
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
            Text(verbatim: "\(fmt(m, m.value)) \(m.unit)")
                .font(.pulse(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
            if let p = pct {
                Text(verbatim: p > 0 ? "+\(p)%" : "\(p)%")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(good ? Pulse.positive : (bad ? Pulse.warning : Pulse.textSecondary))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceElevated))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Z9 Fitbit / Pixel Watch

struct FitbitSyncGuideCard: View {
    private let steps: [(String, String)] = [
        ("Open the Google Health app → Profile", "Google Health tətbiqini aç → Profil"),
        ("Partner apps → Apple Health", "Tərəfdaş tətbiqlər → Apple Health"),
        ("Allow all categories", "Bütün kateqoriyalara icazə ver"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "figure.walk.motion").foregroundColor(Pulse.recovery)
                Text(NCopy.t("Fitbit or Pixel Watch", "Fitbit və ya Pixel Watch"))
                    .font(.pulse(size: 17, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 12) {
                    Text(verbatim: "\(i + 1)")
                        .font(.pulse(size: 15, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Pulse.surfaceElevated))
                        .foregroundColor(Pulse.textPrimary)
                    Text(NCopy.t(s.0, s.1))
                        .font(.pulse(size: 15, weight: .medium))
                        .foregroundColor(Pulse.textPrimary)
                }
                .frame(minHeight: 44)
            }
            Text(NCopy.t("Workouts, sleep, steps and heart rate come through. Heart variability doesn't, so readiness uses resting pulse and sleep.",
                         "Məşq, yuxu, addım və nəbz gəlir. Ürək dəyişkənliyi gəlmir, ona görə hazırlıq sakit nəbz və yuxudan hesablanır."))
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
        }
        .pulseCard(tint: Pulse.recovery)
    }
}
