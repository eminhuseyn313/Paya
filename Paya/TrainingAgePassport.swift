import SwiftUI
import SwiftData

// MARK: - Dec 30 (Emin's pick 9 A "Məşq pasportu"): the Məşq yaşı screen
//
// Opens from TrainingAgeCard on İrəliləyiş (push). Top to bottom: half-ring gauge with the level,
// milestone dots, 3 tiles (weeks · workouts · weeks in a row), "you vs normal" monthly strength gain,
// next milestone + "Necə hesablanır ›" (the existing TrainingAgeSourcesSheet, unchanged).
// All numbers come from TrainingAge.best(...) and MonthlyMuscleProgress; nothing new is stored.

struct TrainingAgePassportView: View {
    let sessions: [TrainingSession]
    @State private var healthWeeks: Set<Date> = []
    @State private var startedOn: Date? = TrainingAge.startedOn
    @Environment(\.modelContext) private var modelContext
    @State private var showSources = false
    @State private var shareItems: [Any]? = nil

    private var evidence: TrainingAge.Evidence {
        TrainingAge.best(sessions: sessions, healthWeeks: healthWeeks,
                         stated: ProfileStore.current(context: modelContext)?.experienceLevel, startedOn: startedOn)
    }

    var body: some View {
        let ev = evidence
        let age = ev.age
        ScrollView {
            VStack(spacing: 16) {
                PassportGauge(months: age.months)
                    .padding(.top, 8)
                milestoneLine(months: age.months)
                tiles(age: age)
                comparison(age: age)
                nextRow(months: age.months)
            }
            .padding(16)
        }
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .navigationTitle(NCopy.t("Training age", "Məşq yaşı"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { sharePoster(months: age.months) } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel(NCopy.t("Share", "Paylaş"))
            }
        }
        .sheet(isPresented: $showSources) { TrainingAgeSourcesSheet(evidence: ev, startedOn: $startedOn) }
        .task { healthWeeks = await TrainingAge.healthStrengthWeeks() }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(items: shareItems ?? [])
        }
    }

    // MARK: Milestones: Başla · 3 ay · 6 ay · 1 il · 2 il (same stops as the card)

    private func milestoneLine(months: Int) -> some View {
        let stops: [(Int, String)] = [(0, NCopy.t("Start", "Başla")), (3, NCopy.t("3 mo", "3 ay")), (6, NCopy.t("6 mo", "6 ay")),
                                      (12, NCopy.t("1 yr", "1 il")), (24, NCopy.t("2 yr", "2 il"))]
        return GeometryReader { g in
            let w = g.size.width
            let pos = TrainingAgeCard.place(Double(months))
            ZStack(alignment: .topLeading) {
                Capsule().fill(Pulse.textTertiary.opacity(0.25)).frame(height: 4).offset(y: 6)
                Capsule().fill(Pulse.positive).frame(width: max(4, w * pos), height: 4).offset(y: 6)
                ForEach(stops, id: \.0) { stop in
                    let m = stop.0, label = stop.1
                    let x = w * TrainingAgeCard.place(Double(m))
                    VStack(spacing: 6) {
                        Circle().fill(months >= m ? Pulse.positive : Pulse.textTertiary.opacity(0.4)).frame(width: 16, height: 16)
                        Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).fixedSize()
                    }
                    .frame(width: 56)
                    .offset(x: min(max(x - 28, -6), w - 50), y: 0)
                }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: PassportGauge.ageText(months)))
    }

    // MARK: 3 tiles

    private func tiles(age: TrainingAge) -> some View {
        let gym = sessions.filter { GymWeek.isGym($0) }
        return HStack(spacing: 12) {
            tile("\(age.weeks)", NCopy.t("training weeks", "məşq həftəsi"), Pulse.textPrimary)
            tile("\(gym.count)", NCopy.t("workouts", "məşq"), Pulse.textPrimary)
            tile(NCopy.f("%lld wk", "%lld həftə", Self.weeksInARow(gym)), NCopy.t("in a row", "ardıcıl"), Pulse.energyText)
        }
    }

    private func tile(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value).font(.pulse(size: 22, weight: .bold)).monospacedDigit().foregroundColor(tint)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .pulseSurface(radius: 16, padding: 12)
    }

    /// Weeks in a row with a gym workout, counted back from this week (an empty current week doesn't break it yet).
    static func weeksInARow(_ gym: [TrainingSession]) -> Int {
        let weeks = Set(gym.map { GymWeek.start(of: $0.date) })
        let cal = Calendar.current
        var w = GymWeek.start(of: .now)
        if !weeks.contains(w), let prev = cal.date(byAdding: .day, value: -7, to: w) { w = prev }
        var n = 0
        while weeks.contains(w), n < 520 {
            n += 1
            guard let prev = cal.date(byAdding: .day, value: -7, to: w) else { break }
            w = prev
        }
        return n
    }

    // MARK: You vs normal (monthly strength gain)

    /// The person's monthly strength gain: average change of the lifts MonthlyMuscleProgress compares
    /// (best e1RM, days 28-15 vs 14-0, so about two weeks apart → doubled for a month). nil under 4 weeks of data.
    private var myMonthlyGain: Double? {
        let r = MonthlyMuscleProgress.results(sessions: sessions)
        let n = r.reduce(0) { $0 + $1.liftsCompared }
        guard n > 0 else { return nil }
        return r.reduce(0) { $0 + $1.changePercent * Double($1.liftsCompared) } / Double(n) * 2
    }

    private static func normalRange(_ months: Int) -> (Double, Double) {
        switch months {
        case ..<6: return (3, 5)
        case ..<12: return (2, 3)
        case ..<24: return (1, 2)
        default: return (0.5, 1)
        }
    }

    private func comparison(age: TrainingAge) -> some View {
        let range = Self.normalRange(age.months)
        let mine = myMonthlyGain
        let top = max(range.1, mine ?? 0, 0.5) * 1.25
        return VStack(alignment: .leading, spacing: 12) {
            Text(NCopy.t("Monthly strength gain", "Aylıq güc artımı"))
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            if let mine {
                bar(NCopy.t("You", "Sən"), Self.pct(mine), fraction: max(0, mine) / top, tint: Pulse.positive)
            }
            bar(NCopy.t("Normal", "Normal"), age.expectedGain.replacingOccurrences(of: "+", with: ""),
                fraction: range.1 / top, tint: Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(radius: 20, padding: 16)
    }

    private static func pct(_ v: Double) -> String {
        let s = String(format: "%+.1f%%", v)   // preflight-ok: fixed number format, no words
        return NCopy.isAzerbaijani ? s.replacingOccurrences(of: ".", with: ",") : s
    }

    private func bar(_ label: String, _ value: String, fraction: Double, tint: Color) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: label).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .frame(width: 64, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.textTertiary.opacity(0.15))
                    Capsule().fill(tint).frame(width: max(8, g.size.width * min(1, fraction)))
                }
            }
            .frame(height: 10)
            Text(verbatim: value).font(.pulse(size: 15, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                .frame(minWidth: 56, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Next milestone + Necə hesablanır

    private func nextRow(months: Int) -> some View {
        let next: (Int, String)? = [(3, NCopy.t("3 mo", "3 ay")), (6, NCopy.t("6 mo · Intermediate", "6 ay · Orta")),
                                    (12, NCopy.t("1 yr", "1 il")), (24, NCopy.t("2 yr · Experienced", "2 il · Təcrübəli"))]
            .first { months < $0.0 }
        return HStack(spacing: 12) {
            Image(systemName: "trophy.fill").font(.pulse(size: 20, weight: .semibold)).foregroundColor(Pulse.energyText)
                .frame(width: 40, height: 40).background(Pulse.energy.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: next?.1 ?? NCopy.t("2 yr · Experienced", "2 il · Təcrübəli"))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: next.map { NCopy.f("%lld mo to go", "%lld ay qalıb", $0.0 - months) } ?? NCopy.t("Reached", "Çatdın"))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 8)
            Button { showSources = true } label: {
                Text(NCopy.t("How it's counted ›", "Necə hesablanır ›"))
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.recovery)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .pulseSurface(radius: 20, padding: 16)
    }

    // MARK: Share: a poster of the gauge

    private func sharePoster(months: Int) {
        let poster = VStack(spacing: 16) {
            PassportGauge(months: months)
            Text(verbatim: "Paya").font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textSecondary)
        }
        .padding(32)
        .frame(width: 360)
        .background(Pulse.canvasFallback)
        let r = ImageRenderer(content: poster)
        r.scale = 3
        if let img = r.uiImage { shareItems = [img] }
    }
}

// MARK: - Half-ring gauge in 3 segments: Yeni (0–6 mo) · Orta (6–24) · Təcrübəli (24+)

struct PassportGauge: View {
    let months: Int

    static func ageText(_ months: Int) -> String {
        if months >= 24 {
            let y = months / 12, m = months % 12
            return m == 0 ? NCopy.f("%lld yr", "%lld il", y) : NCopy.f("%lld yr %lld mo", "%lld il %lld ay", y, m)
        }
        return NCopy.f("%lld mo", "%lld ay", months)
    }

    /// 0 → 0, 6 → ⅓, 24 → ⅔, 48+ → 1, linear in between.
    static func fraction(_ months: Int) -> Double {
        let m = Double(months)
        if m <= 6 { return m / 6 / 3 }
        if m <= 24 { return 1.0 / 3 + (m - 6) / 18 / 3 }
        return min(1, 2.0 / 3 + (m - 24) / 24 / 3)
    }

    private var level: (String, Color) {
        switch months {
        case ..<6: return (NCopy.t("New", "Yeni"), Pulse.recovery)
        case ..<24: return (NCopy.t("Intermediate", "Orta"), Pulse.positive)
        default: return (NCopy.t("Experienced", "Təcrübəli"), Pulse.textSecondary)
        }
    }

    var body: some View {
        let w: CGFloat = 214, line: CGFloat = 16
        let f = Self.fraction(months)
        VStack(spacing: 4) {
            ZStack {
                segment(0, 1.0 / 3, Pulse.recovery)
                segment(1.0 / 3, 2.0 / 3, Pulse.positive)
                segment(2.0 / 3, 1, Pulse.textTertiary.opacity(0.5))
                // Marker: a white dot on the ring at today's training age.
                GeometryReader { g in
                    let r = (w - line) / 2
                    let a = Double.pi * (1 - f)          // 180° (left) → 0° (right)
                    Circle().fill(Color.white).frame(width: line + 6, height: line + 6)
                        .shadow(color: .black.opacity(0.25), radius: 3)
                        .position(x: g.size.width / 2 + r * cos(a), y: g.size.height - line / 2 - r * sin(a))
                }
                VStack(spacing: 0) {
                    Text(NCopy.t("Your training age", "Məşq yaşın")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: Self.ageText(months)).font(.pulse(size: months >= 24 ? 40 : 52, weight: .heavy))
                        .monospacedDigit().foregroundColor(Pulse.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
                    Text(verbatim: level.0).font(.pulse(size: 15, weight: .semibold)).foregroundColor(level.1)
                }
                .padding(.top, 36)
            }
            .frame(width: w, height: w / 2 + line / 2)
            HStack {
                Text(NCopy.t("New", "Yeni")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(NCopy.t("Experienced", "Təcrübəli")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            .frame(width: w + 16)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.ageText(months) + ", " + level.0))
    }

    /// One arc of the half ring, from fraction a to b (0 = left end, 1 = right end), with a small gap.
    private func segment(_ a: Double, _ b: Double, _ color: Color) -> some View {
        let gap = 0.006
        return HalfArc(from: a + (a > 0 ? gap : 0), to: b - (b < 1 ? gap : 0))
            .stroke(color, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
    }
}

private struct HalfArc: Shape {
    let from: Double, to: Double
    func path(in rect: CGRect) -> Path {
        let line: CGFloat = 16
        let r = (rect.width - line) / 2
        let c = CGPoint(x: rect.midX, y: rect.maxY - line / 2)
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: .degrees(180 + 180 * from), endAngle: .degrees(180 + 180 * to), clockwise: false)
        return p
    }
}
