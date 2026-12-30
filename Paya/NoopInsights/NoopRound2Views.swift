import SwiftUI
import SwiftData
import Charts
import UniformTypeIdentifiers

// Views for Emin's round 2 picks (Dec 23): D1 B learning ring, D2 B normal bands,
// D8 A readiness + load double ring, D14 B data import hub, D15 B metric explorer,
// D16 B week in review card, D17 A recalibrate row, D18 A program import.
// All new; placing them on screens is a one-line change each (see docs/NOOP-INSIGHTS-23DEC.md).

/// Health history for the Noop cards. Several cards appear together on Home, so one
/// load is shared instead of each card starting its own HealthKit read.
@MainActor
enum NoopHistory {
    private static var inFlight: Task<Void, Never>?

    static func load() async -> [DailySummary] {
        let store = BiometricStore.shared
        if store.history.count < 20 {
            if let running = inFlight {
                await running.value
            } else {
                let t = Task { await store.loadHistory(daysBack: 35) }
                inFlight = t
                await t.value
                inFlight = nil
            }
        }
        return WhoopHistoryStore.fill(store.history)
    }
}

@MainActor
private func noopHistory() async -> [DailySummary] { await NoopHistory.load() }

private struct NoopR2Ring: View {
    let progress: Double; let color: Color; var size: CGFloat; var line: CGFloat
    var body: some View {
        ZStack {
            Circle().stroke(Pulse.ink.opacity(0.08), lineWidth: line)
            Circle().trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

// MARK: - D1 B Learning ring

/// Thin outer ring around any score ring: fills as Paya collects days of data.
/// Full (14 days) = the number is reliable. Tap shows "6/14 gün öyrənir" or "Etibarlı".
struct LearningRingModifier: ViewModifier {
    let types: [BiometricType]
    let size: CGFloat
    var toggleOnTap: Bool = true
    @State private var days = LearningProgress.fullDays
    @State private var showText = false

    func body(content: Content) -> some View {
        VStack(spacing: 6) {
            ZStack {
                NoopR2Ring(progress: Double(days) / Double(LearningProgress.fullDays),
                     color: days >= LearningProgress.fullDays ? Pulse.positive.opacity(0.55) : Pulse.warning,
                     size: size + 18, line: 3)
                content
            }
            .contentShape(Circle())
            .simultaneousGesture(TapGesture().onEnded { if toggleOnTap { withAnimation(Pulse.Motion.micro) { showText.toggle() } } })   // simultaneous: a parent Button keeps its tap
            if showText || days < LearningProgress.fullDays {
                // Backlog BF: "Learning · 10/14 days" read as jargon; say what it means.
                Text(days >= LearningProgress.fullDays ? NoopL10n.t("Reliable")
                     : NCopy.f("Accurate in %lld days", "%lld gündən sonra dəqiq", LearningProgress.fullDays - days))
                    .font(.pulse(.caption))
                    .foregroundColor(days >= LearningProgress.fullDays ? Pulse.positive : Pulse.warning)
            }
        }
        .task { days = LearningProgress.days(types, history: await noopHistory()) }
    }
}

extension View {
    /// Usage: `ReadinessRing(...).noopLearningRing([.hrv, .restingHR, .sleepHours], size: 120)`
    func noopLearningRing(_ types: [BiometricType], size: CGFloat, toggleOnTap: Bool = true) -> some View {
        modifier(LearningRingModifier(types: types, size: size, toggleOnTap: toggleOnTap))
    }
}

// MARK: - D2 B Normal bands under readiness

struct ReadinessBandsCard: View {
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var bands: [ReadinessBands.Band] = []
    @State private var open: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if !bands.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(bands) { b in
                        Button {
                            if open.contains(b.id) { open.remove(b.id) } else { open.insert(b.id) }
                        } label: { bandRow(b) }
                        .buttonStyle(.plain)
                    }
                    Text(NoopL10n.t("Grey band = your normal · dot = today"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 16)
            }
        }
        .task {
            let h = await noopHistory()
            bands = ReadinessBands.compute(history: h, loadByDay: DailyLoad.byDay(sessions: Array(sessions.prefix(200)), history: h))
        }
    }

    private func num(_ v: Double) -> String {
        v < 20 ? String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") : String(Int(v.rounded()))
    }

    /// T1 A (Emin, Dec 24): today's number always shown, a visible grey band for your normal,
    /// the range under it and one word; a tap adds one plain sentence.
    private func bandRow(_ b: ReadinessBands.Band) -> some View {
        let lo = min(b.today, b.low) - (b.high - b.low) * 0.4
        let hi = max(b.today, b.high) + (b.high - b.low) * 0.4
        let x: (Double) -> CGFloat = { CGFloat((($0 - lo) / max(0.0001, hi - lo))) }
        let color = b.good ? Pulse.positive : Pulse.warning
        let word: String = b.inside ? NoopL10n.t("Normal")
            : (b.good ? NoopL10n.t("Better than normal") : (b.today < b.low ? NoopL10n.t("Below your normal") : NoopL10n.t("Above your normal")))
        let sentence: String = b.inside ? NoopL10n.t("Inside your usual range.")
            : (b.good ? NoopL10n.t("Better than your usual.")
               : (b.today < b.low ? NoopL10n.t("Lower than your usual. A lighter day and an earlier night help.")
                                  : NoopL10n.t("Higher than your usual. Stress, little sleep or hard training can do this.")))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(b.label).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: num(b.today))
                    .font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(color)
                Text(verbatim: b.unit).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.track).frame(height: 6)
                    Capsule().fill(Pulse.textTertiary.opacity(0.45))
                        .frame(width: max(6, g.size.width * (x(b.high) - x(b.low))), height: 12)
                        .offset(x: g.size.width * x(b.low))
                    Circle().fill(color).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Pulse.canvasFallback, lineWidth: 2))
                        .offset(x: g.size.width * x(b.today) - 7)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 16)
            HStack {
                Text(verbatim: NoopL10n.f("normal %@–%@", num(b.low), num(b.high)))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                Spacer()
                Text(verbatim: word).font(.pulse(size: 13, weight: .semibold)).foregroundColor(color)
            }
            if open.contains(b.id) {
                Text(verbatim: sentence).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - D8 A Readiness + load double ring (Home)

struct ReadinessLoadRing: View {
    /// Today's readiness score from ReadinessEngine; nil shows a grey outer ring.
    let readiness: Int?
    /// Dec 30 (Emin, "Hədəf kartı: B · Bir sətir, kiçik halqa"): the day's action sits at the end of the row.
    var accessory: AnyView? = nil
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var load: Double = 0

    var body: some View {
        let target = DailyLoad.target(readiness: readiness)
        let loadColor = load < target.lowerBound ? Pulse.hydration : load <= target.upperBound ? Pulse.positive : Pulse.warning
        let pct = target.upperBound > 0 ? Int((load / target.upperBound * 100).rounded()) : 0
        let lowPct = target.upperBound > 0 ? Int((target.lowerBound / target.upperBound * 100).rounded()) : 0
        // Dec 30 (Emin picked B): one row: small ring with today's load, the target under the title,
        // the action at the end. The target still comes from Hazırlıq; Hazırlıq itself shows once, on the hero
        // ("Hazırlıq təkrarı: Bir yerdə"), so the "Target set by Readiness" line moved into the voice-over label.
        let left = max(0, lowPct - pct)
        let line: String = pct < lowPct
            ? NCopy.f("%lld%% to go to reach today's target", "Hədəfə %lld%% qalıb", left)
            : pct <= 100 ? NCopy.t("You're in today's target", "Bu günün hədəfindəsən")
            : NCopy.t("Above today's target: go easy now", "Hədəfdən çoxdur: indi yüngül keç")
        let fill = min(1, max(0, Double(pct) / 100))
        let why: String = readiness.map { NCopy.f("Target set by Readiness %lld", "Hədəf Hazırlıq %lld-a görədir", $0) } ?? ""
        let a11y: String = NCopy.t("Today's load", "Bugünkü yük") + " \(pct)%, " + line + (why.isEmpty ? "" : ". " + why)
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Pulse.ink.opacity(0.08), lineWidth: 6)
                // target zone on the track (lowPct…100 %)
                Circle().trim(from: Double(lowPct) / 100, to: 1)
                    .stroke(Pulse.positive.opacity(0.25), style: StrokeStyle(lineWidth: 6))
                    .rotationEffect(.degrees(-90))
                Circle().trim(from: 0, to: max(0.02, fill))
                    .stroke(loadColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: "\(pct)%")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Pulse.textPrimary).minimumScaleFactor(0.7).lineLimit(1)
            }
            .frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: NCopy.t("Today's load", "Bugünkü yük"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: NCopy.f("target %lld–100%%", "hədəf %lld–100%%", lowPct))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Text(verbatim: line)
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(loadColor)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let accessory { accessory }
        }
        .frame(maxWidth: .infinity, minHeight: 60)
        .payaCard(padding: 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: a11y))
        .task {
            let today = sessions.filter { $0.isCompleted && Calendar.current.isDateInToday($0.date) }
            let steps = (await HealthKitManager.shared.fetchHourlySteps(for: Date())).values.reduce(0, +)
            load = DailyLoad.score(trimp: DailyLoad.trimp(sessions: today, steps: steps))
        }
    }
}

// MARK: - D15 B Metric explorer (small charts stacked, one shared date)

struct MetricExplorerView: View {
    enum Metric: String, CaseIterable, Identifiable {
        case sleep, hrv, rhr, steps, breathing, weight
        var id: String { rawValue }
        var title: String {
            switch self {
            case .sleep: return NoopL10n.t("Sleep")
            case .hrv: return NoopL10n.t("Heart recovery")
            case .rhr: return NoopL10n.t("Resting pulse")
            case .steps: return NoopL10n.t("Steps")
            case .breathing: return NoopL10n.t("Breathing rate")
            case .weight: return NoopL10n.t("Weight")
            }
        }
        var color: Color {
            switch self {
            case .sleep: return Pulse.ai
            case .hrv: return Pulse.recovery
            case .rhr: return Pulse.vitals
            case .steps: return Pulse.hydration
            case .breathing: return Pulse.nutrition
            case .weight: return Pulse.energy
            }
        }
        func value(_ d: DailySummary) -> Double? {
            switch self {
            case .sleep: return d.sleepHours
            case .hrv: return d.hrv
            case .rhr: return d.restingHR
            case .steps: return d.steps.map(Double.init)
            case .breathing: return d.respiratoryRate
            case .weight: return d.weight
            }
        }
    }

    @State private var history: [DailySummary] = []
    @State private var chosen: [Metric] = [.sleep, .hrv, .rhr]
    @State private var selectedDate: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Metric.allCases) { m in
                        Button {
                            if let i = chosen.firstIndex(of: m) { if chosen.count > 1 { chosen.remove(at: i) } }
                            else { chosen.append(m); if chosen.count > 3 { chosen.removeFirst() } }
                        } label: {
                            Text(m.title).font(.pulse(.caption))
                                .padding(.horizontal, 12).frame(minHeight: 36)
                                .background(Capsule().fill(chosen.contains(m) ? m.color.opacity(0.22) : Pulse.ink.opacity(0.06)))
                                .foregroundColor(chosen.contains(m) ? m.color : Pulse.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            ForEach(chosen) { m in chartRow(m) }
        }
        .payaCard(padding: 16)
        .task { history = await noopHistory() }
    }

    private func chartRow(_ m: Metric) -> some View {
        let pts: [ExplorerPoint] = history.compactMap { d in m.value(d).map { ExplorerPoint(date: d.date, value: $0) } }
        let shown = selectedDate.flatMap { s in pts.min { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) } } ?? pts.last
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(m.title).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                Spacer()
                if let s = shown {
                    Text(s.value < 20 ? String(format: "%.1f", s.value) : String(Int(s.value.rounded())))
                        .font(.pulse(size: 15, weight: .semibold, design: .rounded)).foregroundColor(m.color)
                }
            }
            Chart {
                ForEach(pts) { p in
                    LineMark(x: .value("d", p.date), y: .value("v", p.value)).foregroundStyle(m.color)
                        .interpolationMethod(.catmullRom)
                }
                if let s = selectedDate { RuleMark(x: .value("s", s)).foregroundStyle(Pulse.ink.opacity(0.3)) }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXSelection(value: $selectedDate)
            .frame(height: 48)
        }
    }
}

private struct ExplorerPoint: Identifiable { let date: Date; let value: Double; var id: Date { date } }

// MARK: - D16 B Week in review, one card (G3 B, Dec 23: daily-load bars + three rings + image share)

/// Everything the Həftən card and its share poster show, worked out once.
struct WeekShareData {
    let range: String
    let sessions: Int
    let delta: Int
    let plan: Int
    /// Paya's daily load (0-21, same score as the Home load ring), Monday to Sunday.
    let loads: [Double]
    let dayLabels: [String]
    /// Average daily load as % of today's target top (the Home ring shows load the same way).
    let loadPct: Int
    let loadColor: Color
    let sleep: Double?
    let hrvChange: Int?

    var loadProgress: Double { Double(loadPct) / 100 }
    var sessionsProgress: Double { plan > 0 ? Double(sessions) / Double(plan) : 0 }
    var sleepProgress: Double { (sleep ?? 0) / 8 }
    var sleepShort: String {
        guard let s = sleep else { return "–" }
        let m = Int((s * 60).rounded()); return String(format: "%d:%02d", m / 60, m % 60)
    }
    var deltaText: String {
        if delta == 0 { return DeepL10n.t("same as last week", az: "keçən həftə qədər", tr: "geçen haftayla aynı", ru: "как на прошлой неделе") }
        return (delta > 0 ? "+\(delta) " : "\(delta) ")
            + DeepL10n.t("vs last week", az: "keçən həftədən", tr: "geçen haftaya göre", ru: "к прошлой неделе")
    }
    var deltaColor: Color { delta > 0 ? Pulse.positive : delta < 0 ? Pulse.warning : Pulse.textTertiary }

    static var workoutsWord: String { DeepL10n.t("workouts", az: "məşq", tr: "antrenman", ru: "трениров.") }
    static var dailyLoadWord: String { DeepL10n.t("Daily load", az: "Gündəlik yük", tr: "Günlük yük", ru: "Дневная нагрузка") }
    static var loadWord: String { DeepL10n.t("avg load · of target", az: "orta yük · hədəfdən", tr: "ort. yük · hedefin", ru: "ср. нагрузка · от цели") }
    static var sleepWord: String { DeepL10n.t("sleep · nightly avg", az: "yuxu · gecə orta", tr: "uyku · gece ort.", ru: "сон · в среднем") }
    var planWord: String { DeepL10n.t("plan", az: "plan", tr: "plan", ru: "план") + " \(plan)" }
    var hrvText: String? {
        guard let c = hrvChange else { return nil }
        return (c > 0 ? "+\(c)% " : "\(c)% ") + DeepL10n.t("heart recovery", az: "ürək bərpası", tr: "kalp toparlanması", ru: "восстановление сердца")
    }
}

/// Seven bars with the number on top and the day on one baseline; the top day is bright.
struct WeekLoadBars: View {
    let values: [Double]
    let labels: [String]
    var color: Color = Pulse.energy
    var barHeight: CGFloat = 86
    var numberSize: CGFloat = 13
    var labelSize: CGFloat = 13
    /// Fixed sizes for the share poster (no Dynamic Type), pulse fonts in the app.
    var fixedFonts = false

    private func font(_ s: CGFloat, _ w: Font.Weight) -> Font {
        fixedFonts ? .system(size: s, weight: w, design: .rounded) : .pulse(size: s, weight: w, design: .rounded)
    }

    var body: some View {
        let top = max(values.max() ?? 0, 1)
        let hi = values.indices.max { values[$0] < values[$1] }
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(values.indices, id: \.self) { i in
                let on = i == hi && values[i] > 0
                VStack(spacing: 4) {
                    Text(verbatim: "\(Int(values[i].rounded()))")
                        .font(font(numberSize, .bold))
                        .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(color.opacity(on ? 1 : 0.42))
                        .frame(height: max(3, barHeight * CGFloat(values[i] / top)))
                    Text(verbatim: i < labels.count ? labels[i] : "")
                        .font(font(labelSize, on ? .semibold : .medium))
                        .foregroundColor(on ? Pulse.textPrimary : Pulse.textTertiary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: zip(labels, values).map { "\($0.0) \(Int($0.1.rounded()))" }.joined(separator: ", ")))
    }
}

/// One ring with a value inside and a short label under it.
struct WeekStatRing: View {
    let progress: Double
    let color: Color
    let value: String
    let label: String
    var sub: String? = nil
    var subColor: Color = Pulse.textTertiary
    var size: CGFloat = 62
    var line: CGFloat = 6
    var fixedFonts = false

    private func font(_ s: CGFloat, _ w: Font.Weight) -> Font {
        fixedFonts ? .system(size: s, weight: w, design: .rounded) : .pulse(size: s, weight: w, design: .rounded)
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                NoopR2Ring(progress: progress, color: color, size: size, line: line)
                Text(verbatim: value).font(font(size * 0.26, .bold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.6).frame(width: size - line * 2 - 4)
            }
            Text(verbatim: label).font(font(size * 0.21, .medium)).foregroundColor(Pulse.textSecondary)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            if let s = sub {
                Text(verbatim: s).font(font(size * 0.21, .semibold)).foregroundColor(subColor)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

struct WeekReviewCard: View {
    /// Today's readiness (Home passes it), so the load ring uses the same target as the Home load ring.
    var readiness: Int? = nil
    @Environment(AppState.self) private var appState
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var result: WeekReview.Result?
    @State private var loads: [Double] = Array(repeating: 0, count: 7)
    @State private var showShare = false

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let r = result {
                let d = data(r)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        // Dec 30: it shows Monday–Sunday that just ended, so it says so ("Həftən" read as this week).
                        Text(NoopL10n.t("Last week")).font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(d.range).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    // Heart recovery % stays the big number when both weeks have 3+ HRV days.
                    if let c = r.hrvChange {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: c > 0 ? "+\(c)%" : "\(c)%")
                                .font(.pulse(size: 40, weight: .bold, design: .rounded))
                                .foregroundColor(c >= 0 ? Pulse.positive : Pulse.warning)
                            Text(NoopL10n.t(c >= 0 ? "Heart recovery better than the week before" : "Heart recovery lower than the week before"))
                                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack {
                        Text(verbatim: WeekShareData.dailyLoadWord).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        Spacer()
                        Text(verbatim: "0–21").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    WeekLoadBars(values: d.loads, labels: d.dayLabels, color: Pulse.energy, barHeight: 84)
                    HStack(alignment: .top, spacing: 8) {
                        WeekStatRing(progress: d.sessionsProgress, color: Pulse.energy, value: "\(d.sessions)",
                                     label: WeekShareData.workoutsWord + " · " + d.planWord,
                                     sub: d.deltaText, subColor: d.deltaColor)
                        WeekStatRing(progress: d.loadProgress, color: d.loadColor, value: "\(d.loadPct)%",
                                     label: WeekShareData.loadWord)
                        WeekStatRing(progress: d.sleepProgress, color: Pulse.ai, value: d.sleepShort,
                                     label: WeekShareData.sleepWord)
                    }
                    Button { showShare = true; Haptics.select() } label: {
                        Label { Text(verbatim: DeepL10n.t("Share as image", az: "Şəkil kimi paylaş", tr: "Görsel olarak paylaş", ru: "Поделиться картинкой")) }
                            icon: { Image(systemName: "square.and.arrow.up") }
                            .font(.pulse(.headline))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
                            .foregroundColor(Pulse.onFill)
                    }
                    .buttonStyle(PulsePress())
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Pulse.energy.opacity(0.18), Pulse.surface], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .sheet(isPresented: $showShare) { WeekShareSheet(data: d) }
            }
        }
        .task {
            let history = await noopHistory()
            let recent = Array(sessions.prefix(120))
            guard let r = WeekReview.compute(history: history, sessions: recent) else { result = nil; return }
            let byDay = DailyLoad.byDay(sessions: recent, history: history)
            let cal = Calendar.current
            loads = (0..<7).map { i in
                guard let day = cal.date(byAdding: .day, value: i, to: r.start) else { return 0 }
                return byDay[cal.startOfDay(for: day)] ?? 0
            }
            result = r
        }
    }

    private func data(_ r: WeekReview.Result) -> WeekShareData {
        let target = DailyLoad.target(readiness: readiness)
        let avg = loads.reduce(0, +) / 7
        let pct = target.upperBound > 0 ? Int((avg / target.upperBound * 100).rounded()) : 0
        let color = avg < target.lowerBound ? Pulse.hydration : avg <= target.upperBound ? Pulse.positive : Pulse.warning
        let days = appState.profile.trainingDays
        return WeekShareData(range: range(r), sessions: r.this.sessions, delta: r.this.sessions - r.last.sessions,
                             plan: max(1, days.isEmpty ? 3 : days.count), loads: loads, dayLabels: dayLabels(r.start),
                             loadPct: pct, loadColor: color, sleep: r.this.sleepAvg, hrvChange: r.hrvChange)
    }

    /// Very short weekday names in the app language, Monday first (the week starts on r.start).
    private func dayLabels(_ start: Date) -> [String] {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        var c = Calendar.current
        c.locale = lang == "system" ? .autoupdatingCurrent : Locale(identifier: lang)
        let symbols = c.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { i in
            guard let d = c.date(byAdding: .day, value: i, to: start) else { return "" }
            let wd = c.component(.weekday, from: d)
            return symbols.indices.contains(wd - 1) ? symbols[wd - 1] : ""
        }
    }

    private func range(_ r: WeekReview.Result) -> String {
        let f = DateFormatter(); f.locale = NoopL10n.locale; f.dateFormat = "d MMM"
        let last = Calendar.current.date(byAdding: .day, value: -1, to: r.end) ?? r.end
        return "\(f.string(from: r.start)) – \(f.string(from: last))"
    }
}

/// G3 B share poster: dark, the load chart and the three rings, small "Paya" wordmark.
struct WeekSharePoster: View {
    let data: WeekShareData
    let story: Bool

    var body: some View {
        let w: CGFloat = 360, h: CGFloat = story ? 640 : 360
        ZStack {
            LinearGradient(colors: [Color(hex: "1A1310"), Pulse.canvasFallback, Color(hex: "07090F")],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(RadialGradient(colors: [Pulse.energy.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: 200))
                .frame(width: 400, height: 400).offset(x: 130, y: story ? -250 : -150)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(verbatim: "PAYA").font(.system(size: 13, weight: .heavy)).tracking(2.6).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: story ? data.range : myWeek + " · " + data.range)
                        .font(.system(size: 12, weight: .medium)).foregroundColor(Pulse.textSecondary)
                }
                if story {
                    Text(verbatim: myWeek).font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundColor(Pulse.textPrimary).padding(.top, 34)
                    Text(verbatim: "\(data.sessions) " + WeekShareData.workoutsWord + " · " + data.deltaText)
                        .font(.system(size: 15, weight: .bold)).foregroundColor(data.deltaColor).padding(.top, 4)
                    if let hv = data.hrvText {
                        Text(verbatim: hv).font(.system(size: 14, weight: .semibold))
                            .foregroundColor((data.hrvChange ?? 0) >= 0 ? Pulse.positive : Pulse.warning).padding(.top, 4)
                    }
                    Spacer(minLength: 16)
                    Text(verbatim: WeekShareData.dailyLoadWord).font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    WeekLoadBars(values: data.loads, labels: data.dayLabels, color: Pulse.energy, barHeight: 150,
                                 numberSize: 15, labelSize: 13, fixedFonts: true).padding(.top, 6)
                    rings(size: 70).padding(.top, 26)
                    Spacer(minLength: 12)
                } else {
                    Spacer(minLength: 8)
                    HStack(alignment: .bottom, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: WeekShareData.dailyLoadWord).font(.system(size: 12, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                            WeekLoadBars(values: data.loads, labels: data.dayLabels, color: Pulse.energy, barHeight: 140,
                                         numberSize: 12, labelSize: 11, fixedFonts: true)
                        }
                        VStack(spacing: 10) {
                            miniRing(data.sessionsProgress, Pulse.energy, "\(data.sessions)")
                            miniRing(data.loadProgress, data.loadColor, "\(data.loadPct)%")
                            miniRing(data.sleepProgress, Pulse.ai, data.sleepShort)
                        }
                    }
                    Spacer(minLength: 8)
                    HStack {
                        Text(verbatim: [WeekShareData.workoutsWord, DeepL10n.t("load", az: "yük", tr: "yük", ru: "нагрузка"),
                                        DeepL10n.t("sleep", az: "yuxu", tr: "uyku", ru: "сон")].joined(separator: " · "))
                            .font(.system(size: 11, weight: .medium)).foregroundColor(Pulse.textTertiary)
                        Spacer()
                        Text(verbatim: data.deltaText).font(.system(size: 11, weight: .bold)).foregroundColor(data.deltaColor)
                    }
                }
            }
            .padding(story ? 28 : 22)
        }
        .frame(width: w, height: h)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    private var myWeek: String { DeepL10n.t("My week", az: "Həftəm", tr: "Haftam", ru: "Моя неделя") }

    private func rings(size: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 8) {
            WeekStatRing(progress: data.sessionsProgress, color: Pulse.energy, value: "\(data.sessions)",
                         label: WeekShareData.workoutsWord + " · " + data.planWord, size: size, line: 7, fixedFonts: true)
            WeekStatRing(progress: data.loadProgress, color: data.loadColor, value: "\(data.loadPct)%",
                         label: WeekShareData.loadWord, size: size, line: 7, fixedFonts: true)
            WeekStatRing(progress: data.sleepProgress, color: Pulse.ai, value: data.sleepShort,
                         label: WeekShareData.sleepWord, size: size, line: 7, fixedFonts: true)
        }
    }

    private func miniRing(_ p: Double, _ c: Color, _ v: String) -> some View {
        ZStack {
            NoopR2Ring(progress: p, color: c, size: 50, line: 5)
            Text(verbatim: v).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6).frame(width: 38)
        }
    }
}

/// Share sheet for the Həftən poster: Hekayə 9:16 (1080×1920) or Kvadrat 1:1 (1080×1080), shared as a PNG.
struct WeekShareSheet: View {
    let data: WeekShareData
    enum Size: String, CaseIterable, Identifiable {
        case story, square
        var id: String { rawValue }
        var title: String {
            self == .story ? DeepL10n.t("Story 9:16", az: "Hekayə 9:16", tr: "Hikâye 9:16", ru: "История 9:16")
                : DeepL10n.t("Square", az: "Kvadrat", tr: "Kare", ru: "Квадрат")
        }
    }
    @Environment(\.dismiss) private var dismiss
    @State private var size: Size = .story
    @State private var images: [Size: UIImage] = [:]

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("", selection: $size) {
                    ForEach(Size.allCases) { s in Text(verbatim: s.title).tag(s) }
                }
                .pickerStyle(.segmented)
                Group {
                    if let img = images[size] {
                        Image(uiImage: img).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let img = images[size] {
                    HStack(spacing: 8) {
                        if InstagramStories.canShare, size == .story {
                            Button { InstagramStories.share(img, asSticker: false); Haptics.select() } label: {
                                Image(systemName: "camera.circle.fill").font(.pulse(size: 20, weight: .semibold))
                                    .frame(width: 56, height: 56)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
                                    .foregroundColor(Pulse.textPrimary)
                            }
                            .accessibilityLabel(Text(Tr.t("Instagram Story")))
                        }
                        Button { InstagramStories.copy(img); Haptics.success() } label: {
                            Image(systemName: "doc.on.doc").font(.pulse(size: 20, weight: .semibold))
                                .frame(width: 56, height: 56)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
                                .foregroundColor(Pulse.textPrimary)
                        }
                        .accessibilityLabel(Text(Tr.t("Copy")))
                        ShareLink(item: ShareCardPNG(image: img),
                                  preview: SharePreview(NoopL10n.t("Your week") + " · Paya", image: Image(uiImage: img))) {
                            Label { Text(NoopL10n.t("Share")) } icon: { Image(systemName: "square.and.arrow.up") }
                                .font(.pulse(.headline))
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
                                .foregroundColor(Pulse.onFill)
                        }
                    }
                }
            }
            .padding(20)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(NoopL10n.t("Your week"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        // Dec 27 (Emin: "şəkil kimi paylaş ... gets dark mode"): this sheet forced the whole screen dark.
        // The poster image keeps its own dark look (WeekSharePoster sets it); the sheet follows the app.
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { render(.story); render(.square) }
    }

    @MainActor
    private func render(_ s: Size) {
        guard images[s] == nil else { return }
        let story = s == .story
        let r = ImageRenderer(content: WeekSharePoster(data: data, story: story))
        r.scale = 3   // 360×640 → 1080×1920, 360×360 → 1080×1080
        r.proposedSize = ProposedViewSize(width: 360, height: story ? 640 : 360)
        if let img = r.uiImage { images[s] = img }
    }
}

// MARK: - D17 A Recalibrate my baseline (Settings row)

struct BaselineResetRow: View {
    @State private var step = 0           // 0 reasons, 1 confirm, 2 done
    @State private var reason = ""
    @State private var resetDate = BaselineReset.date

    private let reasons: [(String, String)] = [("🤒", "Illness"), ("✈️", "Travel"), ("🔁", "New routine")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundColor(Pulse.hydration)
                VStack(alignment: .leading, spacing: 2) {
                    Text(NoopL10n.t("Relearn my normal")).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                    Text(statusLine).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
            }
            switch step {
            case 0:
                HStack(spacing: 8) {
                    ForEach(reasons.indices, id: \.self) { i in
                        let r = reasons[i]
                        Button { reason = r.1; step = 1 } label: {
                            Text("\(r.0) \(NoopL10n.t(r.1))").font(.pulse(.caption))
                                .padding(.horizontal, 10).frame(minHeight: 40)
                                .background(Capsule().fill(Pulse.ink.opacity(0.07)))
                                .foregroundColor(Pulse.textPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            case 1:
                Text(NoopL10n.t("Scores show “learning” for 14 days. No data is deleted."))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                HStack(spacing: 10) {
                    Button(NoopL10n.t("Yes")) { BaselineReset.reset(reason: reason); resetDate = BaselineReset.date; step = 2 }
                        .buttonStyle(.borderedProminent).tint(Pulse.hydration)
                    Button(NoopL10n.t("Cancel")) { step = 0 }.buttonStyle(.bordered)
                }
            default:
                EmptyView()
            }
        }
        .frame(minHeight: 44)
    }

    private var statusLine: String {
        guard let d = resetDate else { return NoopL10n.t("No data is deleted") }
        let days = min(14, (Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0) + 1)
        return days >= 14 ? NoopL10n.t("Reliable") : NoopL10n.f("Learning · %d/14 days", days)
    }
}

// MARK: - D14 B Data import hub (Settings)

struct DataImportHubView: View {
    @State private var whoopCount = WhoopHistoryStore.load().count
    @State private var picking = false
    @State private var showNutrition = false
    @State private var message: String?

    var body: some View {
        List {
            Section {
                row("WHOOP", whoopCount > 0 ? NoopL10n.f("%d days", whoopCount) : NoopL10n.t("New"),
                    whoopCount > 0 ? Pulse.positive : Pulse.energy) { picking = true }
                LiftImportPickerButton(app: .hevy)
                LiftImportPickerButton(app: .strong)
                row("Cronometer", NoopL10n.t("Available"), Pulse.positive) { showNutrition = true }
                row("MacroFactor", NoopL10n.t("Available"), Pulse.positive) { showNutrition = true }
            } footer: {
                Text(message ?? NoopL10n.t("Food import also stays in its old place in Settings."))
            }
        }
        .navigationTitle(NoopL10n.t("Bring your data"))
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { res in
            guard case .success(let url) = res else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { message = NoopL10n.t("Could not read the file"); return }
            let days = WhoopImport.parse(text)
            guard !days.isEmpty else { message = NoopL10n.t("No WHOOP days found in this file"); return }
            WhoopHistoryStore.save(days)
            whoopCount = WhoopHistoryStore.load().count
            message = NoopL10n.f("%d days imported", days.count)
        }
        .sheet(isPresented: $showNutrition) { NutritionImportView() }
    }

    private func row(_ name: String, _ status: String, _ color: Color, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            HStack {
                Text(name).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(status).font(.pulse(.caption)).foregroundColor(color)
            }
            .frame(minHeight: 44)
        }
        .disabled(action == nil)
    }
}

// MARK: - D18 A Program import from a spreadsheet (Məşq · Proqramlar)

struct ProgramImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var days: [ProgramImport.Day] = []
    @State private var done = 0
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(NoopL10n.t("Import a program")).font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
            if done > 0 {
                Label(NoopL10n.f("%d days added", done), systemImage: "checkmark.circle.fill")
                    .font(.pulse(.headline)).foregroundColor(Pulse.positive)
                Button(NoopL10n.t("Close")) { dismiss() }.buttonStyle(.bordered)
            } else if days.isEmpty {
                Button { picking = true } label: {
                    Label(NoopL10n.t("Choose CSV file"), systemImage: "tablecells")
                        .frame(maxWidth: .infinity, minHeight: 90)
                        .background(RoundedRectangle(cornerRadius: 18).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6])).foregroundColor(Pulse.textTertiary))
                }
                .buttonStyle(.plain).foregroundColor(Pulse.textSecondary)
                ShareLink(item: templateFile(), preview: SharePreview("paya-program.csv")) {
                    Label(NoopL10n.t("Get the template"), systemImage: "square.and.arrow.up").font(.pulse(.caption))
                }
                Text(NoopL10n.t("Fill it on a computer, save as CSV")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                if let e = error { Text(e).font(.pulse(.caption)).foregroundColor(Pulse.warning) }
            } else {
                ForEach(days, id: \.name) { d in
                    HStack {
                        Text(d.name).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(NoopL10n.f("%d exercises", d.items.count)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    .padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Pulse.ink.opacity(0.06)))
                }
                Text(NoopL10n.t("Added as new days. Your current days stay as they are."))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                Button { done = ProgramImport.install(days, context: context) } label: {
                    Text(NoopL10n.t("Add to programs")).font(.pulse(.headline)).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent).tint(Pulse.energy)
            }
            Spacer()
        }
        .padding(20)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { res in
            guard case .success(let url) = res else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { error = NoopL10n.t("Could not read the file"); return }
            days = ProgramImport.parse(text)
            if days.isEmpty { error = NoopL10n.t("No exercises found. Check the column names.") }
        }
    }

    private func templateFile() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paya-program.csv")
        try? ProgramImport.template.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
