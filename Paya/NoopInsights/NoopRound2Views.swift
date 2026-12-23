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
            Circle().stroke(Color.white.opacity(0.08), lineWidth: line)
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
                Text(days >= LearningProgress.fullDays ? NoopL10n.t("Reliable")
                     : NoopL10n.f("Learning · %d/14 days", days))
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
                    Text(NoopL10n.t("Grey zone = your normal"))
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

    private func bandRow(_ b: ReadinessBands.Band) -> some View {
        let lo = min(b.today, b.low) - (b.high - b.low) * 0.4
        let hi = max(b.today, b.high) + (b.high - b.low) * 0.4
        let x: (Double) -> CGFloat = { CGFloat((($0 - lo) / max(0.0001, hi - lo))) }
        let color = b.good ? Pulse.positive : Pulse.warning
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(b.label).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                Spacer()
                if open.contains(b.id) {
                    Text("\(b.today < 20 ? String(format: "%.1f", b.today) : String(Int(b.today.rounded()))) \(b.unit)")
                        .font(.pulse(size: 15, weight: .semibold, design: .rounded)).foregroundColor(color)
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(Color.white.opacity(0.16))
                        .frame(width: max(6, g.size.width * (x(b.high) - x(b.low))))
                        .offset(x: g.size.width * x(b.low))
                    Circle().fill(color).frame(width: 14, height: 14)
                        .offset(x: g.size.width * x(b.today) - 7)
                }
            }
            .frame(height: 14)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - D8 A Readiness + load double ring (Home)

struct ReadinessLoadRing: View {
    /// Today's readiness score from ReadinessEngine; nil shows a grey outer ring.
    let readiness: Int?
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var load: Double = 0

    var body: some View {
        let target = DailyLoad.target(readiness: readiness)
        let loadColor = load < target.lowerBound ? Pulse.hydration : load <= target.upperBound ? Pulse.positive : Pulse.warning
        let pct = target.upperBound > 0 ? Int((load / target.upperBound * 100).rounded()) : 0
        let lowPct = target.upperBound > 0 ? Int((target.lowerBound / target.upperBound * 100).rounded()) : 0
        VStack(spacing: 12) {
            ZStack {
                NoopR2Ring(progress: Double(readiness ?? 0) / 100, color: readiness == nil ? .gray : Pulse.recovery, size: 150, line: 10)
                NoopR2Ring(progress: load / 21, color: loadColor, size: 114, line: 10)
                // Target band marks on the inner ring
                Circle().trim(from: target.lowerBound / 21, to: target.upperBound / 21)
                    .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [2, 3]))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 96, height: 96)
                // Shown as a share of today's target (100 % = top of the target), Emin's pick B (Dec 23).
                VStack(spacing: 0) {
                    Text(verbatim: "\(pct)%")
                        .font(.pulse(size: 32, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    Text(NoopL10n.t("of today's target")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center).frame(width: 84)
                }
            }
            HStack(spacing: 14) {
                Label { Text(readiness.map { NoopL10n.f("Readiness %d", $0) } ?? NoopL10n.t("Readiness")) }
                    icon: { Circle().fill(Pulse.recovery).frame(width: 8, height: 8) }
                Label { Text(NoopL10n.f("Target %d–100%%", lowPct)) }
                    icon: { Circle().fill(loadColor).frame(width: 8, height: 8) }
            }
            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .payaCard(padding: 16)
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
                                .background(Capsule().fill(chosen.contains(m) ? m.color.opacity(0.22) : Color.white.opacity(0.06)))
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
                if let s = selectedDate { RuleMark(x: .value("s", s)).foregroundStyle(Color.white.opacity(0.3)) }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXSelection(value: $selectedDate)
            .frame(height: 48)
        }
    }
}

private struct ExplorerPoint: Identifiable { let date: Date; let value: Double; var id: Date { date } }

// MARK: - D16 B Week in review, one card

struct WeekReviewCard: View {
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var result: WeekReview.Result?

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let r = result {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(NoopL10n.t("Your week")).font(.pulse(.headline)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(range(r)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    if let c = r.hrvChange {
                        Text(c > 0 ? "+\(c)%" : "\(c)%")
                            .font(.pulse(size: 44, weight: .bold, design: .rounded))
                            .foregroundColor(c >= 0 ? Pulse.positive : Pulse.warning)
                        Text(NoopL10n.t(c >= 0 ? "Heart recovery better than the week before" : "Heart recovery lower than the week before"))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    } else {
                        Text("\(r.this.sessions)").font(.pulse(size: 44, weight: .bold, design: .rounded)).foregroundColor(Pulse.energy)
                        Text(NoopL10n.t("Workouts")).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    }
                    HStack(spacing: 8) {
                        chip("dumbbell.fill", "\(r.this.sessions)", delta: r.this.sessions - r.last.sessions)
                        if let s = r.this.sleepAvg { chip("moon.fill", hm(s), delta: nil) }
                        chip("bolt.fill", String(Int(DailyLoad.score(trimp: r.this.load / 7).rounded())) + "/21", delta: nil)
                    }
                    ShareLink(item: shareText(r)) {
                        Text(NoopL10n.t("Share")).font(.pulse(.headline))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
                            .foregroundColor(Pulse.onFill)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Pulse.energy.opacity(0.18), Pulse.surface], startPoint: .topLeading, endPoint: .bottomTrailing)))
            }
        }
        .task { result = WeekReview.compute(history: await noopHistory(), sessions: Array(sessions.prefix(120))) }
    }

    private func chip(_ icon: String, _ text: String, delta: Int?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text)
            if let d = delta, d != 0 { Text(d > 0 ? "+\(d)" : "\(d)").foregroundColor(d > 0 ? Pulse.positive : Pulse.warning) }
        }
        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        .padding(.horizontal, 10).frame(minHeight: 30)
        .background(Capsule().fill(Color.white.opacity(0.07)))
    }

    private func hm(_ h: Double) -> String { let m = Int((h * 60).rounded()); return NoopL10n.f("%dh %02dm", m / 60, m % 60) }

    private func range(_ r: WeekReview.Result) -> String {
        let f = DateFormatter(); f.locale = NoopL10n.locale; f.dateFormat = "d MMM"
        let last = Calendar.current.date(byAdding: .day, value: -1, to: r.end) ?? r.end
        return "\(f.string(from: r.start)) – \(f.string(from: last))"
    }

    private func shareText(_ r: WeekReview.Result) -> String {
        var s = NoopL10n.t("Your week") + " · Paya\n"
        s += "🏋️ \(r.this.sessions)"
        if let sl = r.this.sleepAvg { s += "  🌙 \(hm(sl))" }
        if let c = r.hrvChange { s += "  💚 \(c > 0 ? "+" : "")\(c)%" }
        return s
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
                                .background(Capsule().fill(Color.white.opacity(0.07)))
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
                    .padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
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
