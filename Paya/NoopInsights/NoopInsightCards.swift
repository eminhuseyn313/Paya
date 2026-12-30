import SwiftUI
import SwiftData
import UserNotifications

// Cards for the Noop-style insights Emin approved on Dec 23 (mocks D3, D4, D6, D7).
// Each card loads its own data, shows one big number and at most one short line,
// and hides itself (or shows one quiet line) when there is not enough data.
// Placement in the app's screens is a separate one-line change per card.

// MARK: - Shared bits

private struct NoopRing: View {
    let progress: Double
    let color: Color
    var size: CGFloat = 64
    var line: CGFloat = 7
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

private func noopHM(_ hours: Double) -> String {
    let total = Int((hours * 60).rounded())
    return NoopL10n.f("%dh %02dm", total / 60, total % 60)
}

private func noopClock(_ minutes: Int) -> String {
    String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60)
}

@MainActor
private func ensureHistory() async -> [DailySummary] { await NoopHistory.load() }

// MARK: - D3 Illness early-warning (Home banner)

struct IllnessWatchCard: View {
    @State private var result: IllnessWatchEngine.Result?
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let r = result, r.isRaised {
                VStack(alignment: .leading, spacing: 12) {
                    Button { withAnimation(Pulse.Motion.micro) { open.toggle() } } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "thermometer.medium")
                                .font(.pulse(size: 22, weight: .semibold))
                                .foregroundColor(Pulse.critical)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Pulse.critical.opacity(0.15)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(NoopL10n.t("Your body looks strained"))
                                    .font(.pulse(.headline)).foregroundColor(Pulse.textPrimary)
                                Text(NoopL10n.t("Keep today light"))
                                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: open ? "chevron.up" : "chevron.down")
                                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if open {
                        ForEach(r.signals) { s in
                            HStack {
                                Text(label(s.kind)).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                                Spacer()
                                Text(changeText(s))
                                    .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundColor(s.flagged ? Pulse.criticalText : Pulse.textTertiary)
                            }
                            .frame(minHeight: 28)
                        }
                        Text(NoopL10n.t("Last 2 days vs your 28-day normal"))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        Text(NoopL10n.t("Not a diagnosis. If you feel unwell, see a doctor."))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Pulse.critical.opacity(0.22), Pulse.critical.opacity(0.08)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                )
            }
        }
        // Dec 30 (gap under the body card): sits in the same block as the body card, so it adds space only when shown.
        .padding(.top, (result?.isRaised ?? false) ? Pulse.homeGap : 0)
        .task { await load() }
    }

    private func load() async {
        let r = IllnessWatchEngine.evaluate(history: await ensureHistory())
        result = r
        if r.isRaised { await notifyOncePerDay(count: r.flaggedCount) }
    }

    private func label(_ k: IllnessWatchEngine.Kind) -> String {
        switch k {
        case .restingHR: return NoopL10n.t("Resting pulse")
        case .hrv: return NoopL10n.t("Heart recovery")
        case .wristTemp: return NoopL10n.t("Wrist temperature")
        case .breathing: return NoopL10n.t("Breathing rate")
        }
    }

    private func changeText(_ s: IllnessWatchEngine.Signal) -> String {
        let c = s.change
        let sign = c >= 0 ? "+" : "−"
        switch s.kind {
        case .restingHR: return "\(sign)\(Int(abs(c).rounded())) " + NoopL10n.t("bpm")
        case .hrv: return "\(sign)\(Int(abs(c).rounded()))%"
        case .wristTemp: return "\(sign)\(num1(abs(c))) °C"
        case .breathing: return "\(sign)\(num1(abs(c)))" + NoopL10n.t("/min")
        }
    }

    /// One system notification per day at most, only when the banner is up.
    private func notifyOncePerDay(count: Int) async {
        let key = "noopIllnessNotifiedDay"
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        guard UserDefaults.standard.double(forKey: key) != today else { return }
        UserDefaults.standard.set(today, forKey: key)
        let c = UNMutableNotificationContent()
        c.title = NoopL10n.t("Paya: your body looks strained")
        c.body = NoopL10n.f("%d signs moved together. Keep today light.", count)
        c.sound = .default
        c.categoryIdentifier = NCopy.viewCategory
        // Backlog NC 25 B (Emin, Dec 26): as soon as found, but never during sleep (it waits until you wake).
        await NotifyGate.deliver(c, id: "noop.illness.\(Int(today))", kind: .illness)
    }
}

// MARK: - D4 Tonight's sleep target (Sağlamlıq · Yuxu)

struct SleepTargetCard: View {
    @AppStorage("noopWakeMinutes") private var wakeMinutes: Int = 450   // 07:30
    @State private var result: SleepTargetEngine.Result?
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let r = result {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        ZStack {
                            NoopRing(progress: 1, color: Pulse.ai, size: 68)
                            Image(systemName: "moon.fill").font(.pulse(size: 22)).foregroundColor(Pulse.ai)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(NoopL10n.t("Tonight's sleep")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            Text(noopHM(r.target))
                                .font(.pulse(size: 26, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                            Text(NoopL10n.f("Go to bed at %@", noopClock(SleepTargetEngine.bedtime(wakeMinutes: wakeMinutes, targetHours: r.target))))
                                .font(.pulse(.body)).foregroundColor(Pulse.aiText)
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(Array(r.lastNights.enumerated()), id: \.offset) { _, h in
                            RoundedRectangle(cornerRadius: 5)
                                .fill(h >= r.baseNeed - 0.25 ? Pulse.ai : Pulse.ai.opacity(h > 0 ? 0.4 : 0.12))
                                .frame(height: max(6, CGFloat(min(h, 10)) * 7))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 70, alignment: .bottom)

                    HStack {
                        Text(NoopL10n.t("Sleep debt")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        Spacer()
                        Text(r.debt > 0 ? noopHM(r.debt) : NoopL10n.t("None"))
                            .font(.pulse(size: 15, weight: .semibold, design: .rounded)).foregroundColor(Pulse.aiText)
                    }

                    HStack {
                        Text(NoopL10n.t("Wake up")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        Spacer()
                        Stepper(value: $wakeMinutes, in: 300...660, step: 15) {
                            Text(noopClock(wakeMinutes))
                                .font(.pulse(size: 15, weight: .semibold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        }
                        .fixedSize()
                    }
                }
                .payaCard(padding: 16)
            } else if loaded {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz.fill").foregroundColor(Pulse.textTertiary)
                    Text(NoopL10n.t("Needs 3 nights of sleep data"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    Spacer(minLength: 0)
                }
                .payaCard(padding: 14)
            }
        }
        .task {
            let h = await ensureHistory()
            var map: [Date: Double] = [:]
            for d in h { if let s = d.sleepHours { map[Calendar.current.startOfDay(for: d.date)] = s } }
            result = SleepTargetEngine.compute(sleepByDay: map)
            loaded = true
        }
    }
}

// MARK: - D6 Weekly fitness age (İrəliləyiş)

struct FitnessAgeCard: View {
    @Query(sort: \TrainingSession.date, order: .reverse) private var allSessions: [TrainingSession]
    @State private var age: Int?
    @State private var weeks: [(week: Date, age: Int)] = []
    @State private var loaded = false
    @State private var missingDOB = false
    @State private var showInfo = false

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let a = age, let now = weeks.last {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(NoopL10n.t("Fitness age")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            Text("\(now.age)")
                                .font(.pulse(size: 44, weight: .bold, design: .rounded)).foregroundColor(Pulse.recovery)
                            Text(NoopL10n.f("Passport: %d", a)).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        }
                        Spacer()
                        ZStack {
                            NoopRing(progress: Double(min(10, abs(a - now.age))) / 10,
                                     color: now.age <= a ? Pulse.recovery : Pulse.warning, size: 76, line: 8)
                            Text(now.age == a ? "0" : (now.age < a ? "−\(a - now.age)" : "+\(now.age - a)"))
                                .font(.pulse(size: 18, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        }
                    }
                    if weeks.count >= 2 { trend }
                    HStack {
                        Text(NoopL10n.t("Updates every Saturday")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        Spacer()
                        Button(NoopL10n.t("How is it worked out?")) { showInfo = true }
                            .font(.pulse(.caption)).foregroundColor(Pulse.hydrationText)
                            .frame(minHeight: 44)
                    }
                }
                .payaCard(padding: 16)
                .sheet(isPresented: $showInfo) { info }
            } else if loaded {
                HStack(spacing: 8) {
                    Image(systemName: "figure.run").foregroundColor(Pulse.textTertiary)
                    Text(NoopL10n.t(missingDOB ? "Add your birth date in Apple Health" : "Needs 7 days of resting pulse"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    Spacer(minLength: 0)
                }
                .payaCard(padding: 14)
            }
        }
        .task { await load() }
    }

    private var trend: some View {
        GeometryReader { g in
            let vals = weeks.map { Double($0.age) }
            let lo = (vals.min() ?? 0) - 1, hi = (vals.max() ?? 1) + 1
            Path { p in
                for (i, v) in vals.enumerated() {
                    let x = g.size.width * CGFloat(i) / CGFloat(max(1, vals.count - 1))
                    let y = g.size.height * CGFloat(1 - (v - lo) / max(1, hi - lo))
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(Pulse.recovery, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 40)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(NoopL10n.t("Fitness age")).font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
            Text(NoopL10n.t("From your resting pulse and your workouts over the last 4 weeks, compared with a typical person your age. An estimate, not a lab test."))
                .font(.pulse(.body)).foregroundColor(Pulse.textSecondary).fixedSize(horizontal: false, vertical: true)
            Text(NoopL10n.t("Lower resting pulse and more training make it younger."))
                .font(.pulse(.body)).foregroundColor(Pulse.textSecondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(NoopL10n.t("Close")) { showInfo = false }
                .font(.pulse(.headline)).frame(maxWidth: .infinity, minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceElevated))
                .foregroundColor(Pulse.textPrimary)
        }
        .padding(24)
        .presentationDetents([.medium])
    }

    private func load() async {
        defer { loaded = true }
        let hk = HealthKitManager.shared
        guard let dob = await hk.fetchDateOfBirth() else { missingDOB = true; return }
        let years = Calendar.current.dateComponents([.year], from: dob, to: Date()).year ?? 0
        guard years >= 16 else { missingDOB = true; return }
        let sex = await hk.fetchBiologicalSex()
        var rhr: [Date: Double] = [:]
        for d in await ensureHistory() { if let v = d.restingHR { rhr[Calendar.current.startOfDay(for: d.date)] = v } }
        let cutoff = Calendar.current.date(byAdding: .day, value: -70, to: Date()) ?? Date()
        let sessions = allSessions
            .filter { $0.isCompleted && $0.date >= cutoff && $0.durationMinutes > 0 }
            .map { FitnessAgeEngine.Session(date: $0.date, minutes: $0.durationMinutes,
                                            avgHR: $0.sessionAvgHR, rpe: $0.subjectiveRPE) }
        age = years
        weeks = FitnessAgeEngine.weekly(age: years, sex: sex, restingByDay: rhr, sessions: sessions)
    }
}

// MARK: - D7 Stress by hour (Sağlamlıq · Stress)

struct StressByHourCard: View {
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var result: StressByHourEngine.Result?
    @State private var selected: Int?
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let r = result, let calm = r.calmPercent {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(NoopL10n.t("Calm time")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            Text("\(calm)%").font(.pulse(size: 28, weight: .bold, design: .rounded)).foregroundColor(Pulse.hydrationText)
                        }
                        Spacer()
                        if let h = r.hours.first(where: { $0.hour == selected }) ?? r.hours.last(where: { $0.level.rawValue >= 1 }) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%02d:00", h.hour)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                                Text(word(h.level)).font(.pulse(.headline)).foregroundColor(color(h.level))
                            }
                        }
                    }
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(r.hours) { h in
                            Button { selected = h.hour } label: {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(color(h.level))
                                    .frame(height: CGFloat(max(1, h.level.rawValue)) * 18)
                                    .overlay(RoundedRectangle(cornerRadius: 3)
                                        .stroke(Pulse.textPrimary, lineWidth: selected == h.hour ? 1.5 : 0))
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottom)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(height: 90, alignment: .bottom)
                    HStack {
                        Text(String(format: "%02d", r.hours.first?.hour ?? 7))
                        Spacer()
                        Text(String(format: "%02d", r.hours.last?.hour ?? 22))
                    }
                    .font(.pulse(.micro)).foregroundColor(Pulse.textTertiary)
                    Text(NoopL10n.t("From pulse and steps, an estimate"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 16)
            } else if loaded {
                HStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg").foregroundColor(Pulse.textTertiary)
                    Text(NoopL10n.t("Wear your watch today to see this"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    Spacer(minLength: 0)
                }
                .payaCard(padding: 14)
            }
        }
        .task { await load() }
    }

    private func load() async {
        defer { loaded = true }
        let hk = HealthKitManager.shared
        let start = Calendar.current.startOfDay(for: Date())
        let samples = await hk.fetchHeartRateSamples(since: start)
        let steps = await hk.fetchHourlySteps(for: Date())
        _ = await ensureHistory()
        var resting = BiometricStore.shared.baseline(for: .restingHR)?.mean
        if resting == nil, let r = await hk.fetchRestingHR() { resting = Double(r) }
        guard let rhr = resting else { return }
        // Hours covered by today's logged workouts (date = start) count as moving, not stress.
        let cal = Calendar.current
        var busy = Set<Int>()
        for s in sessions.prefix(20) where s.isCompleted && cal.isDateInToday(s.date) {
            let end = s.date.addingTimeInterval(Double(max(1, s.durationMinutes)) * 60)
            let h0 = cal.component(.hour, from: s.date)
            let h1 = cal.isDate(end, inSameDayAs: s.date) ? cal.component(.hour, from: end) : 23
            for h in h0...max(h0, h1) { busy.insert(h) }
        }
        result = StressByHourEngine.compute(samples: samples, stepsByHour: steps, restingHR: rhr, workoutHours: busy)
    }

    private func word(_ l: StressByHourEngine.Level) -> String {
        switch l {
        case .calm: return NoopL10n.t("Calm")
        case .normal: return NoopL10n.t("Normal")
        case .tense: return NoopL10n.t("Tense")
        case .veryTense: return NoopL10n.t("Very tense")
        case .moving: return NoopL10n.t("Moving")
        case .none: return NoopL10n.t("No data")
        }
    }

    private func color(_ l: StressByHourEngine.Level) -> Color {
        switch l {
        case .calm: return Pulse.hydration
        case .normal: return Pulse.recovery
        case .tense: return Pulse.warning
        case .veryTense: return Pulse.critical
        case .moving: return Pulse.ink.opacity(0.25)
        case .none: return Pulse.ink.opacity(0.08)
        }
    }
}
