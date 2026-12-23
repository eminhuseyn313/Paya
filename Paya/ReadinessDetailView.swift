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

                        PulseSectionHeader(title: "What's driving it", icon: "chart.bar.fill")

                        VStack(spacing: 10) {
                            ForEach(report.drivers) { driver in
                                DriverCard(driver: driver, bandColor: color)
                            }
                        }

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
    }

    // MARK: - Score Header

    private var scoreHeader: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.15), lineWidth: 10)
                    .frame(width: 72, height: 72)
                Circle()
                    .trim(from: 0, to: Double(shownScore) / 100.0)
                    .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .frame(width: 72, height: 72)
                    .rotationEffect(.degrees(-90))
                HeroNumberText(value: "\(shownScore)", size: 28, color: Pulse.textPrimary)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: recoveryState.icon)
                    Text(verbatim: today.scoreWord)
                }
                .font(.pulse(size: 20, weight: .bold))
                .foregroundColor(recoveryState.textColor)
                Text(verbatim: Tr.f("Recovery input %lld · built from the five things below", report.score))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .payaCard(padding: 16)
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
        case "checkin":
            return Tr.t("You said you feel below average. Trust that. Consider an easier session.")
        default:
            return ""
        }
    }
}
