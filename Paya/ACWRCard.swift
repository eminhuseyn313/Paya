import SwiftUI
import SwiftData

// MARK: - Acute:Chronic Workload Ratio (ACWR) Card
// A transparent, science-backed alternative to Whoop's opaque $30/mo
// recovery score. Shows the user exactly WHY their fatigue is what it
// is, using Banister's fitness-fatigue model (1975) refined by
// Hulin et al. (2014, 2016) for the ACWR framework.
//
// ACWR = Acute Load (7-day) / Chronic Load (28-day rolling average)
//
// Sweet spot: 0.8–1.3 (Gabbett 2016 "training-injury prevention
// paradox"). Below 0.8 = undertrained/detraining. Above 1.5 = spike
// = injury risk zone.
//
// Paya uses the uncoupled ACWR variant (Windt & Gabbett 2019) which
// excludes the current week from the chronic calculation to avoid
// mathematical coupling.
//
// This card shows:
// 1. Current ACWR ratio with color-coded zone
// 2. 8 weekly ratio bars (current week highlighted, 0.8–1.3 band)
// 3. Acute (7-day) / chronic (28-day avg) volumes in one line
// 4. Short recommendation on the face; explanation, legend and
//    full recommendation behind ⓘ

struct ACWRCard: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var acwr: Double = 0
    @State private var acuteLoad: Double = 0
    @State private var chronicLoad: Double = 0
    @State private var zone: WorkloadZone = .optimal
    @State private var weeklyHistory: [(weekStart: Date, acwr: Double)] = []
    @State private var hasData = false
    @State private var sleepFactor: String?
    @State private var sessionCountThisWeek = 0
    /// Number of prior weeks (of the 4-week chronic window) that actually
    /// exist in the user's history. < 4 → shown as an early estimate.
    @State private var chronicWeeksUsed = 4
    @ScaledMetric(relativeTo: .body) private var trendChartHeight: CGFloat = 70

    var body: some View {
        Group {
            if !hasData {
                // Explicit empty state — never a fabricated ratio.
                HStack(spacing: 10) {
                    Image(systemName: "waveform.path.ecg")
                        .foregroundColor(Pulse.textTertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Training load")
                            .font(.pulse(size: 15, weight: .semibold))
                        Text(Tr.t("Needs about 3 weeks of logged sessions to compare this week with your normal."))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .payaCard(padding: 14)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    // Header: title + ⓘ + zone badge
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .foregroundColor(zone.color)
                        Text("Training load")
                            .font(.pulse(size: 15, weight: .semibold))
                        CardInfoButton(title: "Training load", explanation: infoText)
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: zone.icon)
                            Text(zone.label)
                        }
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(zone.color)
                        .clipShape(Capsule())
                    }

                    if chronicWeeksUsed < 4 {
                        Text(Tr.f("Early estimate · %lld-week average", chronicWeeksUsed))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }

                    // Ring (ratio) + 7-day / 28-day volumes in one line
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .stroke(zone.color.opacity(0.15), lineWidth: 7)
                                .frame(width: 64, height: 64)
                            Circle()
                                .trim(from: 0, to: min(1, acwr / 2.0))
                                .stroke(zone.color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                                .frame(width: 64, height: 64)
                                .rotationEffect(.degrees(-90))
                            VStack(spacing: 0) {
                                Text(String(format: "%.2f", acwr))
                                    .font(.pulse(size: 18, weight: .bold, design: .rounded))
                                Text("Ratio")
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: volumesLine)
                                .font(.pulse(size: 15, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(verbatim: DeepL10n.t("7-day / 28-day avg",
                                                      az: "7 gün / 28 gün orta",
                                                      tr: "7 gün / 28 gün ort.",
                                                      ru: "7 дн. / сред. за 28 дн."))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }

                    // 8 weekly bars (ratio per week), current week highlighted
                    if weeklyHistory.count >= 3 {
                        VStack(alignment: .leading, spacing: 4) {
                            weeklyBars
                            HStack {
                                if let first = weeklyHistory.first {
                                    Text(verbatim: first.weekStart.formatted(.dateTime.day().month(.abbreviated)))
                                }
                                Spacer()
                                Text(verbatim: lastBarLabel)
                            }
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    // One short line: gym workouts + shortened recommendation
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lightbulb.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(zone.color)
                            .padding(.top, 1)
                        Text(verbatim: Tr.f("%lld gym workouts in 7 days", sessionCountThisWeek) + " · " + zone.shortRecommendation)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Sleep modifier
                    if let sleepNote = sleepFactor {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "moon.fill")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.ai)
                                .padding(.top, 1)
                            Text(sleepNote)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .payaCard(padding: 14)
            }
        }
        .onAppear { compute() }
    }

    // MARK: - Pieces

    /// "23 079 / 23 977 kg" — acute (7-day) / chronic (28-day avg), space-grouped, user's unit.
    private var volumesLine: String {
        let useLbs = appState.profile.prefersLbs
        let factor = useLbs ? WeightUnit.lbPerKg : 1
        let unit = WeightUnit.label(useLbs)
        return VolumeText.number(acuteLoad * factor) + " / " + VolumeText.number(chronicLoad * factor) + " " + unit
    }

    private var currentWeekStart: Date {
        let cal = Calendar.current
        return cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) ?? Date()
    }

    private func isCurrentWeek(_ weekStart: Date) -> Bool {
        Calendar.current.isDate(weekStart, equalTo: currentWeekStart, toGranularity: .weekOfYear)
    }

    /// Right-hand label under the bars: "This week" when the last bar is this week,
    /// otherwise that bar's own date (never claims a week that isn't there).
    private var lastBarLabel: String {
        guard let last = weeklyHistory.last else { return "" }
        return isCurrentWeek(last.weekStart)
            ? Tr.t("This week")
            : last.weekStart.formatted(.dateTime.day().month(.abbreviated))
    }

    /// Bars scaled to a 0–2 ratio axis with a faint 0.8–1.3 steady band behind them.
    private var weeklyBars: some View {
        let h = trendChartHeight
        let maxRatio = 2.0
        return ZStack(alignment: .bottom) {
            // Steady band 0.8–1.3
            Rectangle()
                .fill(Pulse.positive.opacity(0.08))
                .frame(height: h * CGFloat((1.3 - 0.8) / maxRatio))
                .offset(y: -h * CGFloat(0.8 / maxRatio))
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(weeklyHistory, id: \.weekStart) { entry in
                    let current = isCurrentWeek(entry.weekStart)
                    let fraction = CGFloat(min(max(entry.acwr, 0), maxRatio) / maxRatio)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(colorForACWR(entry.acwr).opacity(current ? 1 : 0.4))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(3, h * fraction))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(current ? Pulse.textPrimary.opacity(0.6) : Color.clear, lineWidth: 1)
                        )
                }
            }
        }
        .frame(height: h, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: barsAccessibilityText))
    }

    private var barsAccessibilityText: String {
        weeklyHistory.map {
            $0.weekStart.formatted(.dateTime.day().month(.abbreviated)) + ": " + String(format: "%.2f", $0.acwr)
        }.joined(separator: ", ")
    }

    /// Everything that used to sit on the card face as long text: the explanation,
    /// the zone legend and the full recommendation. Kept, just behind ⓘ.
    private var infoText: String {
        var parts: [String] = []
        parts.append(zone.recommendation(acwr: acwr, sessionsThisWeek: sessionCountThisWeek))
        parts.append(Tr.t("Your last 7 days compared with your 4-week average. About 0.8 to 1.3 is a steady build for most people. Big jumps are linked to more injuries in studies of team sports. It is not a prediction for you. Estimate, not medical."))
        parts.append(Tr.t("Acute (7d)") + ": " + volumeText(acuteLoad) + "\n" + Tr.t("Chronic (28d avg)") + ": " + volumeText(chronicLoad))
        parts.append("• " + Tr.t("0.8–1.3 steady") + "\n• " + Tr.t(">1.3 building fast") + "\n• " + Tr.t(">1.5 big jump"))
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private func volumeText(_ value: Double) -> String {
        let useLbs = appState.profile.prefersLbs
        let display = useLbs ? value * WeightUnit.lbPerKg : value
        return VolumeText.number(display) + " " + WeightUnit.label(useLbs)
    }

    private func colorForACWR(_ value: Double) -> Color {
        Pulse.scoreTint(.load, value)
    }

    // MARK: - Compute ACWR

    private func compute() {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let today = calendar.startOfDay(for: Date())

        // Fetch 8 weeks of sessions
        guard let eightWeeksAgo = calendar.date(byAdding: .weekOfYear, value: -8, to: today) else { return }

        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= eightWeeksAgo
            },
            sortBy: [SortDescriptor(\.date)]
        )
        guard let sessions = try? modelContext.fetch(descriptor), !sessions.isEmpty else { return }

        // Compute volume for each session
        func sessionVolume(_ session: TrainingSession) -> Double {
            session.exercises.reduce(0.0) { t, ex in
                t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
            }
        }

        // Weekly volumes
        var weeklyVolumes: [Date: Double] = [:]
        for session in sessions {
            let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: session.date))!
            weeklyVolumes[weekStart, default: 0] += sessionVolume(session)
        }

        let sortedWeeks = weeklyVolumes.keys.sorted()
        guard sortedWeeks.count >= 2 else { return }

        // Current week (acute)
        let currentWeekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: today))!
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: today)!
        let acuteSessions = sessions.filter { $0.date >= sevenDaysAgo }
        let acute = acuteSessions.reduce(0.0) { $0 + sessionVolume($1) }

        // Chronic: previous 4 weeks (uncoupled — excludes current week).
        // Only weeks on/after the user's first logged session count — weeks
        // before they started are "no history", not "rested", and averaging
        // them in as zeros understates chronic load and fakes a spike.
        let firstWeekStart = sortedWeeks.first ?? currentWeekStart
        var chronicWeeks: [Double] = []
        for weekOffset in 1...4 {
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: -weekOffset, to: currentWeekStart),
                  weekStart >= firstWeekStart else { continue }
            chronicWeeks.append(weeklyVolumes[weekStart] ?? 0)
        }
        // Need ≥ 3 weeks of history before the ratio means anything.
        guard chronicWeeks.count >= 3 else {
            hasData = false
            return
        }
        chronicWeeksUsed = chronicWeeks.count

        let chronic = chronicWeeks.isEmpty ? 0 : chronicWeeks.reduce(0, +) / Double(chronicWeeks.count)

        guard chronic > 0 else {
            // First month — no chronic baseline
            acuteLoad = acute
            chronicLoad = 0
            acwr = 0
            hasData = false
            return
        }

        acuteLoad = acute
        chronicLoad = chronic
        acwr = acute / chronic
        sessionCountThisWeek = acuteSessions.filter { GymWeek.isGym($0) }.count
        zone = WorkloadZone.from(acwr)
        hasData = true

        // Build weekly ACWR history
        var history: [(weekStart: Date, acwr: Double)] = []
        for i in 0..<sortedWeeks.count {
            let weekStart = sortedWeeks[i]
            let weekAcute = weeklyVolumes[weekStart] ?? 0
            // Chronic for this week = avg of previous 4 weeks
            var prevWeeks: [Double] = []
            for j in 1...4 {
                guard let prevWeekStart = calendar.date(byAdding: .weekOfYear, value: -j, to: weekStart),
                      prevWeekStart >= firstWeekStart else { continue }
                prevWeeks.append(weeklyVolumes[prevWeekStart] ?? 0)
            }
            guard prevWeeks.count >= 3 else { continue }
            let weekChronic = prevWeeks.isEmpty ? 0 : prevWeeks.reduce(0, +) / Double(prevWeeks.count)
            if weekChronic > 0 {
                history.append((weekStart, weekAcute / weekChronic))
            }
        }
        // This week's bar is the ring's number (last 7 days / 4-week average), so the highlighted bar
        // and the big ratio never disagree. (A Monday-to-today total made the bar look low early in the week.)
        history.removeAll { calendar.isDate($0.weekStart, equalTo: currentWeekStart, toGranularity: .weekOfYear) }
        history.append((weekStart: currentWeekStart, acwr: acwr))
        weeklyHistory = history.suffix(8).map { $0 }

        // Sleep modifier
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let healthDesc = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> {
                $0.profileId == pid && $0.date >= yesterday && $0.date < today
            }
        )
        if let healthLog = (try? modelContext.fetch(healthDesc))?.first {
            if healthLog.sleepHours < 6 {
                sleepFactor = Tr.f("Sleep was %.1fh. Your body may need more rest. The ratio may understate tiredness.", healthLog.sleepHours)
            } else if healthLog.sleepHours >= 8 {
                sleepFactor = Tr.f("Sleep was %.1fh. Good support for your current load.", healthLog.sleepHours)
            }
        }
    }
}

// MARK: - Workload Zone

private enum WorkloadZone {
    case undertrained
    case optimal
    case caution
    case danger

    /// Representative ratio per band, so the shared Pulse.state(.load, ...) decides word, colour and icon.
    private var representativeRatio: Double {
        switch self {
        case .undertrained: return 0.5
        case .optimal:      return 1.0
        case .caution:      return 1.4
        case .danger:       return 1.6
        }
    }

    var label: String { Pulse.state(.load, representativeRatio).label }
    var color: Color { Pulse.state(.load, representativeRatio).color }
    var textColor: Color { Pulse.state(.load, representativeRatio).textColor }
    var icon: String { Pulse.state(.load, representativeRatio).icon }

    static func from(_ acwr: Double) -> WorkloadZone {
        if acwr < 0.8 { return .undertrained }
        if acwr <= 1.3 { return .optimal }
        if acwr <= 1.5 { return .caution }
        return .danger
    }

    /// Card-face version of the recommendation (full sentence stays behind ⓘ).
    var shortRecommendation: String {
        switch self {
        case .undertrained:
            return DeepL10n.t("room to do a bit more", az: "bir az artıra bilərsən", tr: "biraz daha yapabilirsin", ru: "можно чуть больше")
        case .optimal:
            return DeepL10n.t("building steadily", az: "yük sabit artır", tr: "yük düzenli artıyor", ru: "нагрузка растёт ровно")
        case .caution:
            return DeepL10n.t("consider an easier day", az: "yüngül gün düşün", tr: "daha hafif bir gün düşün", ru: "стоит взять лёгкий день")
        case .danger:
            return DeepL10n.t("consider a lighter week", az: "yüngül həftə düşün", tr: "daha hafif bir hafta düşün", ru: "стоит взять лёгкую неделю")
        }
    }

    func recommendation(acwr: Double, sessionsThisWeek: Int) -> String {
        Pulse.state(.load, representativeRatio).sentence ?? ""
    }
}
