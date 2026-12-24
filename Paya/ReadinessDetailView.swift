import SwiftUI
import Charts

struct ReadinessDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    let report: ReadinessEngine.Report

    /// ONE call everywhere: the number, word and advice here are TodayState's, the same as Home, Sağlamlıq and Məşq.
    /// `report.score` stays as the "recovery input" that feeds it.
    private var today: TodayState { appState.todayState }
    private var shownScore: Int { today.score }
    private var recoveryState: PulseState { Pulse.state(.recovery, Double(shownScore)) }
    private var color: Color { Pulse.scoreTint(.recovery, Double(shownScore)) }

    @State private var hasAppeared = false
    @State private var rangeDays = 7
    @State private var openDriver: String?
    private var bio: BiometricStore { BiometricStore.shared }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                BreathingOrb(color: color, size: 260)
                    .offset(y: -240)
                    .opacity(0.4)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        scoreHeader
                            .opacity(hasAppeared ? 1 : 0)
                            .scaleEffect(hasAppeared ? 1 : 0.92)
                        recommendationBanner

                        // A · Halqa mock, top to bottom: reasons as colour bars → 2 tiles → 7/30 days → chart → rows.
                        driverBars
                        SheetTiles(tiles: normTiles)
                        Picker("", selection: $rangeDays) {
                            Text(Tr.t("Last 7 days")).tag(7)
                            Text(Tr.t("Last 30 days")).tag(30)
                        }
                        .pickerStyle(.segmented).frame(minHeight: 44)
                        hrvChart
                        ReadinessBandsCard()   // Noop D2: each signal against your normal band

                        // The story notes come from recovery signals only; with a rest or easy call they would
                        // contradict it ("normal training day"), so they show only when the call is training.
                        if !report.journeyNotes.isEmpty && (today.call == .asPlanned || today.call == .push) {
                            journeySection
                        }

                        methodologyNote

                        Spacer().frame(height: 30)
                    }
                    .padding(16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(Tr.t("Recovery"))
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true } }
        .task { if bio.history.isEmpty { await bio.loadHistory(daysBack: 30) } }
    }

    // MARK: - Score Header

    private var scoreHeader: some View {
        VStack(spacing: 12) {
            SheetHeroRing(progress: Double(shownScore) / 100.0, tint: color, big: "\(shownScore)", word: today.scoreWord)
            VStack(alignment: .center, spacing: 4) {
                Text(verbatim: Tr.f("Recovery input %lld · built from the five things below", report.score))
                    .font(.pulse(size: 14))
                    .foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .payaCard(padding: 16)
    }

    // MARK: - Reasons as colour bars (tap one for the full explanation and advice)

    private var driverBars: some View {
        VStack(spacing: 0) {
            ForEach(Array(report.drivers.enumerated()), id: \.element.id) { i, driver in
                let tint = Pulse.scoreTint(.recovery, driver.score)
                Button {
                    Haptics.light()
                    withAnimation(.easeOut(duration: 0.2)) { openDriver = openDriver == driver.id ? nil : driver.id }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Text(verbatim: driver.id == "hrv" ? Tr.t("Heart rate variability") : Tr.t(driver.label))
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 8)
                            Text(verbatim: "\(Int(driver.score))")
                                .font(.pulse(size: 15, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                                .monospacedDigit()
                            Image(systemName: openDriver == driver.id ? "chevron.up" : "chevron.down")
                                .font(.pulse(size: 12, weight: .bold)).foregroundColor(Pulse.textTertiary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Pulse.surfaceElevatedFallback)
                                Capsule().fill(tint).frame(width: geo.size.width * CGFloat(max(0.02, min(1, driver.score / 100))))
                            }
                        }
                        .frame(height: 6)
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if openDriver == driver.id {
                    DriverCard(driver: driver, bandColor: color).padding(.bottom, 10)
                }
                if i < report.drivers.count - 1 { Divider().overlay(Pulse.ink.opacity(0.06)) }
            }
        }
        .padding(.horizontal, 16)
        .pulseSurface(padding: 0)
    }

    // MARK: - Two tiles: today vs your own 30-day normal

    private var normTiles: [SheetTile] {
        func tile(_ label: String, _ today: Double?, _ type: BiometricType, unit: String, higherIsBetter: Bool) -> SheetTile {
            let base = bio.baseline(for: type, days: 30)
            let value = today.map { "\(Int($0.rounded())) \(unit)" } ?? "—"
            guard let t = today, let b = base else {
                return SheetTile(label: label, value: value, sub: base.map { Tr.f("Normal: %@", "\(Int($0.mean.rounded())) \(unit)") } ?? Tr.t("Collecting data"))
            }
            let diff = (t - b.mean) / max(b.mean, 1)
            let good = higherIsBetter ? diff >= -0.05 : diff <= 0.05
            return SheetTile(label: label, value: value,
                             sub: Tr.f("Normal: %@", "\(Int(b.mean.rounded())) \(unit)"),
                             tint: good ? Pulse.positive : Pulse.warning)
        }
        let last = bio.history.max(by: { $0.date < $1.date })
        return [
            tile(Tr.t("Heart variability"), last?.hrv, .hrv, unit: "ms", higherIsBetter: true),
            tile(Tr.t("Resting heart rate"), last?.restingHR, .restingHR, unit: Tr.t("bpm"), higherIsBetter: false),
        ]
    }

    // MARK: - Heart variability, last 7 or 30 days, with your normal as a line

    private var hrvChart: some View {
        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -(rangeDays - 1), to: cal.startOfDay(for: .now)) ?? .now
        let days = bio.history.filter { $0.date >= from && $0.hrv != nil }.sorted { $0.date < $1.date }
        let normal = bio.baseline(for: .hrv, days: 30)?.mean
        return VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: Tr.t("Heart variability") + " · ms")
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            if days.isEmpty {
                Text(verbatim: Tr.t("Collecting data"))
                    .font(.pulse(size: 15)).foregroundColor(Pulse.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: 104)
            } else {
                Chart {
                    ForEach(days) { d in
                        BarMark(x: .value("Day", d.date, unit: .day), y: .value("ms", d.hrv ?? 0))
                            .foregroundStyle(cal.isDateInToday(d.date) ? color : color.opacity(0.45))
                            .cornerRadius(4)
                            // T1: the value over each bar (7 days only; 30 bars are too narrow).
                            .annotation(position: .top, spacing: 2) {
                                if rangeDays == 7 {
                                    Text(verbatim: "\(Int((d.hrv ?? 0).rounded()))")
                                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                                }
                            }
                    }
                    if let normal {
                        RuleMark(y: .value("Normal", normal))
                            .foregroundStyle(Pulse.textTertiary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartYAxis(.hidden)
                // T1: always the whole 7 or 30 days, so 2 days of data don't fill the width as 2 huge bars.
                .chartXScale(domain: from...(cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now)) ?? .now))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: rangeDays == 7 ? 1 : 7)) { _ in
                        // Azerbaijani narrow weekdays are digits ("3", "4"), so use the short names.
                        AxisValueLabel(format: rangeDays == 7 ? .dateTime.weekday(.abbreviated) : .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 120)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }

    // MARK: - Recommendation

    private var recommendationBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: bandIcon)
                    .foregroundColor(color)
                Text("Today's suggestion")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
            }
            Text(verbatim: today.call.sentence)
                .font(.pulse(size: 15, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            // The first reason is the one that set the number (for example the flare cap).
            ForEach(Array(today.reasons.enumerated()), id: \.offset) { i, r in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(color).frame(width: 4, height: 4).padding(.top, 7)
                    Text(verbatim: (i == 0 && today.flare) ? Tr.f("%@ → at most %lld", r, shownScore) : r)
                        .font(.pulse(size: 14)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: PayaRadius.card))
    }

    private var bandIcon: String { recoveryState.icon }

    // MARK: - Journey

    private var journeySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("TODAY'S STORY")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textSecondary)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(report.journeyNotes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(color)
                            .frame(width: 4, height: 4)
                            .padding(.top, 6)
                        Text(Tr.t(note))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - Methodology

    private var methodologyNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("HOW THIS WORKS")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textSecondary)

            Text("Each part is compared with your own normal over the last 30 days, not with other people. Heart rate variability counts most, then resting heart rate, sleep, training load and how you feel. A symptom you flag can lower the score.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(Tr.t("Estimate from your heart rate variability, resting heart rate, sleep and how you feel, compared with your own normal. Estimate, not medical."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Pulse.surfaceElevatedFallback.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: PayaRadius.card))
    }
}

// MARK: - Driver Card

struct DriverCard: View {
    let driver: ReadinessEngine.Driver
    let bandColor: Color

    private var driverColor: Color { Pulse.scoreTint(.recovery, driver.score) }
    private var driverTextColor: Color { Pulse.state(.recovery, driver.score).textColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(driverColor.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.pulse(.bodySm))
                        .foregroundColor(driverColor)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(driver.id == "hrv" ? Tr.t("Heart rate variability") : Tr.t(driver.label))
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        HStack(spacing: 4) {
                            Text("\(Int(driver.score))")
                                .font(.pulse(size: 15, weight: .bold))
                                .foregroundColor(Pulse.textPrimary)
                            Text("/100")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                    Text(Tr.t(driver.detail))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
            }

            // Score bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Pulse.surfaceElevatedFallback)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(driverColor)
                        .frame(width: geo.size.width * CGFloat(driver.score / 100))
                }
            }
            .frame(height: 6)

            // Context explanation
            Text(explanation)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // Actionable advice when score is low
            if driver.score < 60 {
                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.nutrition)
                    Text(actionAdvice)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.nutrition.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .payaCard(padding: 12)
    }

    private var icon: String {
        switch driver.id {
        case "hrv": return "waveform.path.ecg"
        case "rhr": return "heart.fill"
        case "sleep": return "moon.fill"
        case "load": return "flame.fill"
        case "variety": return "chart.bar.fill"
        case "checkin": return "figure.mind.and.body"
        default: return "circle.fill"
        }
    }

    private var explanation: String {
        switch driver.id {
        case "hrv": return Tr.t("Heart rate variability shows how well your body has recovered. It counts most in your score.")
        case "rhr": return Tr.t("Resting heart rate often runs higher when you are tired, stressed or unwell.")
        case "sleep": return Tr.t("Last night's sleep, compared with the 7 to 9 hours most adults need and with your own pattern.")
        case "load": return Tr.t("Yesterday's training compared with your 7-day average. A much harder day can lower today's score.")
        case "variety": return Tr.t("How much your training days differ this week. Every day at the same effort leaves no easy day to recover.")
        case "checkin": return Tr.t("Your morning check-in. How sore and how energised you feel, which a watch cannot see.")
        default: return ""
        }
    }

    private var actionAdvice: String {
        switch driver.id {
        case "hrv":
            return Tr.t("Your heart rate variability is low. Consider a lighter day and an earlier night.")
        case "rhr":
            return Tr.t("Your resting heart rate is above your normal. Sleep, stress and hard training can all do this. An easy day helps.")
        case "sleep":
            return Tr.t("Sleep was short. Keep training moderate today. A 20 minute nap can help.")
        case "load":
            return Tr.t("Yesterday was heavier than your usual. Consider mobility or lighter work today.")
        case "variety":
            return Tr.t("Your days look alike. Make one session lighter or take a rest day.")
        case "checkin":
            return Tr.t("You said you feel below average. Trust that. Consider an easier session.")
        default:
            return ""
        }
    }
}
