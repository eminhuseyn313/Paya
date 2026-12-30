import SwiftUI
import SwiftData

// MARK: - Home components
//
// New building blocks for the Home tab (PulseDashboard.swift). They only use
// kit pieces that already exist: pulseCard, PulseCapsLabel, PulseScoreRing,
// PulsePress, Haptics, Pulse colours and StrainEngine.

// MARK: One big action button

struct HomePrimaryButton: View {
    let title: String
    let icon: String
    var tint: Color = Pulse.energy
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.pulse(size: 18, weight: .bold))
                Text(verbatim: title)
                    .font(.pulse(size: 18, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(Pulse.onFill)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(tint))
            .shadow(color: tint.opacity(0.35), radius: 12, x: 0, y: 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(title)
    }
}

/// Quiet text button under the main action. 44pt tall.
struct HomeLinkButton: View {
    let title: String
    var tint: Color = Pulse.energy
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Text(verbatim: title)
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Pulse.text(on: tint))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }
}

// MARK: Hero: today's three rings + one decision line

struct HomeTodayHero: View {
    let readiness: Int?
    let band: String
    var onRecovery: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @State private var strain: StrainEngine.Result?
    @State private var sleepScore: Int?
    @State private var sleepText = ""

    private var hasData: Bool { readiness != nil || sleepScore != nil }

    var body: some View {
        VStack(spacing: 16) {
            rings
            decisionLine
        }
        .pulseCard(tint: Pulse.recovery, radius: 28, padding: 18)
        .onAppear(perform: load)
        .onChange(of: readiness) { _, _ in load() }
    }

    private var rings: some View {
        HStack(alignment: .top, spacing: 4) {
            Button(action: onRecovery) {
                PulseScoreRing(value: readiness, label: Tr.t("Recovery"),
                               caption: readiness.map { Pulse.state(.recovery, Double($0)).label } ?? Tr.t("No data yet"),
                               tint: Pulse.scoreTint(.recovery, Double(readiness ?? 60)), size: 104,
                               showNumber: false, centerIcon: "bolt.heart")
            }
            .buttonStyle(PulsePress())
            PulseScoreRing(value: sleepScore, label: Tr.t("Sleep"),
                           caption: sleepScore == nil ? Tr.t("No data yet") : sleepText,
                           tint: Pulse.ai, size: 104)
            PulseScoreRing(value: hasData ? strain?.score : nil, label: Tr.t("Effort"),
                           caption: (hasData ? strain : nil).map { _ in Tr.f("Aim for %@", effortPlan.word) } ?? Tr.t("No data yet"),
                           tint: Pulse.energy, size: 104)
        }
    }

    /// Today's plan word and range, keyed to Recovery (10_DECISIONS B.3).
    private var effortPlan: (word: String, low: Int, high: Int) {
        Pulse.effortPlan(recovery: Double(readiness ?? 60), acwr: nil)
    }

    private var decisionTitle: String {
        guard hasData, let strain else { return Tr.t("No data yet") }
        switch strain.decision {
        case .hard: return Tr.t("Steady day")
        case .light: return Tr.t("Easy day")
        case .rest: return Tr.t("Rest day")
        }
    }

    private var decisionIcon: String {
        guard hasData, let strain else { return "heart.text.square" }
        switch strain.decision {
        case .hard: return "flame.fill"
        case .light: return "figure.walk"
        case .rest: return "moon.zzz.fill"
        }
    }

    private var decisionReason: String {
        guard hasData, let strain else {
            return Tr.t("Check in or wear your watch and your day will show up here.")
        }
        return strain.reason
    }

    private var decisionLine: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: decisionIcon)
                .font(.pulse(size: 18, weight: .bold))
                .foregroundColor(hasData ? Pulse.recovery : Pulse.textTertiary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: decisionTitle)
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Text(verbatim: decisionReason)
                    .font(.pulse(size: 14, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if hasData, strain != nil {
                    HStack(spacing: 6) {
                        Text(verbatim: Tr.f("Aim for %@", effortPlan.word))
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.energyText)
                        Text(verbatim: "\(effortPlan.low)–\(effortPlan.high)")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.ink.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func load() {
        let since = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let sessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.date >= since }))) ?? []
        strain = StrainEngine.today(sessions: sessions, readiness: readiness)
        let s = BiometricStore.shared.today
        let total = s?.sleepHours ?? 0
        if total > 0 {
            var deepPct: Double? = nil
            var remPct: Double? = nil
            if let deep = s?.sleepDeep, let rem = s?.sleepREM {
                deepPct = deep / total * 100
                remPct = rem / total * 100
            }
            sleepScore = Pulse.sleepScore(hours: total, deepPct: deepPct, remPct: remPct)
            let m = Int((total * 60).rounded())
            sleepText = "\(m / 60)h \(m % 60)m"
        }
    }
}

// MARK: Coach card (cites a number, plus Ask Paya)


// MARK: This week + weekly streak

struct HomeWeekCard: View {
    let days: [WeekDayStatus]
    let done: Int
    let planned: Int
    let weeklyStreak: Int
    let lastWorkout: String?
    let onOpen: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                header
                if !days.isEmpty { dayStrip }
            }
            .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityHint("Opens the full training calendar")
    }

    /// H3 prototype: "Bu həftə n/goal" on the left, last workout on the right, then the day strip.
    /// The streak is shown once, on the hero's top row (🔥), so it is not repeated here.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: Tr.t("This week"))
                .font(.pulse(size: 17, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            Text(verbatim: "\(done)/\(planned)")
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textSecondary)
                .monospacedDigit()
            Spacer(minLength: 8)
            if let lastWorkout {
                Text(verbatim: Tr.f("Last workout: %@", lastWorkout))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    private var dayStrip: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    Text(verbatim: day.label)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(day.isToday ? Pulse.textPrimary : Pulse.textSecondary)
                    ZStack {
                        Circle()
                            .fill(day.dotColor.opacity(day.isToday ? 0.2 : 0.1))
                            .frame(width: 32, height: 32)
                        if day.trained {
                            Image(systemName: "checkmark")
                                .font(.pulse(size: 13, weight: .black))
                                .foregroundColor(Pulse.positive)
                        } else if day.isToday {
                            Circle()
                                .fill(Pulse.energy)
                                .frame(width: 8, height: 8)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: Tr.f("%lld of %lld workouts", done, planned))
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Text(verbatim: weeklyStreak >= 1
                 ? Tr.t("Rest days are part of the plan. Keep hitting your weekly goal.")
                 : Tr.t("Hit your weekly goal to start a streak. Rest days are fine."))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let lastWorkout {
                Text(verbatim: Tr.f("Last workout: %@", lastWorkout))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
    }
}

// MARK: Home 4 rings (Dec 30, Emin's pick 3B): one column of the "Çəki · Rekord · Alovlanma · Stress" card

struct HomeRingColumn: View {
    enum Kind { case neutral, solid(Color), dashed }
    let kind: Kind
    /// 0…1 of the ring that is filled.
    let fill: Double
    /// Big number in the ring; nil draws a watch icon (no data).
    let center: String?
    let unit: String?
    let centerColor: Color
    let label: String
    let sub: String
    let subColor: Color
    let a11y: String
    let action: () -> Void

    var body: some View {
        Button { Haptics.light(); action() } label: {
            VStack(spacing: 6) {
                ZStack {
                    ring
                    if let center {
                        VStack(spacing: 0) {
                            Text(verbatim: center)
                                .font(.pulse(size: 16, weight: .heavy, design: .rounded)).monospacedDigit()
                                .foregroundColor(centerColor).lineLimit(1).minimumScaleFactor(0.6)
                            if let unit {
                                Text(verbatim: unit).font(.pulse(size: 11)).foregroundColor(Pulse.textSecondary)
                            }
                        }
                        .padding(.horizontal, 8)
                    } else {
                        Image(systemName: "applewatch").font(.pulse(size: 22, weight: .semibold)).foregroundColor(Pulse.hydration)
                    }
                }
                .frame(width: 64, height: 64)
                Text(verbatim: label).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(verbatim: sub).font(.pulse(size: 12, weight: .semibold)).foregroundColor(subColor)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: a11y))
    }

    @ViewBuilder
    private var ring: some View {
        switch kind {
        case .neutral:
            Circle().stroke(Color.adaptive(dark: "2C3550", light: "D3D8E1"), lineWidth: 3)
        case .dashed:
            Circle().stroke(Pulse.textTertiary.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
        case .solid(let c):
            ZStack {
                Circle().stroke(c.opacity(0.18), lineWidth: 6)
                Circle().trim(from: 0, to: max(0, min(1, fill)))
                    .stroke(c, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(3)
        }
    }
}
