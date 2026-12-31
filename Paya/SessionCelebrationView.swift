import SwiftUI
import UserNotifications
import SwiftData

// MARK: - Session Celebration View
//
// Post-session celebration that compares total lifted volume to real-world
// objects. Shows after "Finish Session" and before the ReflectionSheet.
//
// Weight comparisons grounded in real-world averages:
//   - Grocery bag:       5 kg   (USDA shopping trip avg)
//   - Golden retriever: 30 kg   (AKC breed standard)
//   - Adult kangaroo:   66 kg   (National Geographic)
//   - Giant panda:     100 kg   (WWF species profile)
//   - Grand piano:     480 kg   (Steinway Model D)
//   - Horse:           500 kg   (American Quarter Horse Assn.)
//   - Polar bear:      600 kg   (NOAA species data)
//   - Compact car:   1,200 kg   (EPA curb weight avg)
//   - Pickup truck:  2,200 kg   (NHTSA fleet average)
//   - African elephant: 6,000 kg (IUCN Red List)
//   - T-Rex:          8,000 kg   (Hutchinson et al. 2011, PLoS ONE)
//   - School bus:    11,000 kg   (NHTSA Type C spec)
//   - Space Shuttle: 78,000 kg   (NASA orbiter dry mass)

struct SessionCelebrationView: View {

    /// `.celebration`: shown right after finishing (and once more if the app was killed first).
    /// `.review`: the same content, re-opened later from History as "Session summary".
    enum Mode { case celebration, review }

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    let session: TrainingSession
    var mode: Mode = .celebration
    var onEdit: (() -> Void)? = nil
    let onContinue: () -> Void

    @State private var data: SessionSummaryData?
    @State private var showContent = false
    @State private var showNotifPrompt = false
    @State private var showComparison = false
    @State private var showButton = false
    @State private var showMore = false
    @State private var showShare = false
    @State private var showProOffer = false
    @State private var showPaywall = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var particlePhase: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCelebration: Bool { mode == .celebration }
    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }

    private var volumeKg: Double { data?.volumeKg ?? 0 }
    private var hasVolume: Bool { data?.hasVolume ?? false }
    private var comparison: WeightComparison { WeightComparison.best(for: volumeKg) }
    private var heroColor: Color { Pulse.positive }

    private func weightText(_ kg: Double) -> String {
        let v = useLbs ? kg * WeightUnit.lbPerKg : kg
        return "\(Int(v.rounded()).formatted()) \(unit)"
    }

    private var volumeString: String {
        let v = useLbs ? volumeKg * WeightUnit.lbPerKg : volumeKg
        return v >= 1000 ? String(format: "%.1fk", v / 1000) : "\(Int(v))"
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            RadialGradient(
                colors: [heroColor.opacity(showContent ? 0.25 : 0), Color.clear],
                center: .init(x: 0.5, y: 0.18), startRadius: 20, endRadius: 260
            )
            .scaleEffect(pulseScale)
            .ignoresSafeArea()

            if let d = data {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: HomeSpace.cardGap) {
                        hero(d)
                        content(d)
                        // Gym Guide 2A (Emin: "Məşqdən sonra dartılma: A Bitişdə kart"): stretches for what you worked.
                        if isCelebration { CoolDownCard(session: session) }
                    }
                    .padding(.horizontal, HomeSpace.edge)
                    .padding(.top, 48)
                    .padding(.bottom, 24)
                }
            }

            topBar
        }
        .safeAreaInset(edge: .bottom) { bottomButtons }
        .preferredColorScheme(.dark)   // share poster: stays dark in light mode too
        .sheet(isPresented: $showShare) { SessionShareSheet(session: session, data: data) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .alert("Get a nudge for your next session?", isPresented: $showNotifPrompt) {
            Button("Turn on reminders") {
                appState.profile.reminderEnabled = true
                for cat in [NotificationCategory.training, .meal, .hydration, .recovery, .milestone, .weeklyDigest] {
                    appState.profile.notificationCategoryEnabled[cat.rawValue] = true
                }
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Paya can remind you about training days, meals and water. You can change this any time in Settings.")
        }
        .onReceive(NotificationCenter.default.publisher(for: .watchWorkoutSummaryStored)) { _ in
            if data != nil { load() }
        }
        .onAppear {
            CelebrationPending.isShowing = true
            if isCelebration {
                CelebrationPending.mark(session.id)
                // Ask for notifications after the user has felt the value (their
                // first finished workout), not before they've seen anything.
                if !UserDefaults.standard.bool(forKey: "notif_prompt_after_first_workout"),
                   !appState.profile.reminderEnabled {
                    UserDefaults.standard.set(true, forKey: "notif_prompt_after_first_workout")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { showNotifPrompt = true }
                }
                Haptics.success()
                // Value moment: first finished workout. A small quiet card, never a pop-up, at most weekly.
                if PaywallTiming.canAutoShow() {
                    PaywallTiming.markShown()
                    showProOffer = true
                }
            }
            load()
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { showContent = true }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75).delay(0.4)) { showComparison = true }
            withAnimation(.easeOut(duration: 0.4).delay(0.8)) { showButton = true }
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) { pulseScale = 1.08 }
            }
        }
        .onDisappear { CelebrationPending.isShowing = false }
    }

    private func load() {
        data = SessionSummaryData.build(session: session, context: modelContext,
                                        profile: appState.profile, includeNext: isCelebration)
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack {
            if !isCelebration, let onEdit {
                Button(action: onEdit) {
                    Label("Edit", systemImage: "pencil")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.1)))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
            }
            Spacer()
        }
        .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere
        .padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // 1. Big title with the day name.
    private func hero(_ d: SessionSummaryData) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.pulse(size: 44, weight: .semibold))
                .foregroundColor(heroColor)
                .shadow(color: heroColor.opacity(0.5), radius: 16)
            Text(Tr.t("Workout done"))
                .font(.pulse(size: 34, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(isCelebration ? SessionSummaryData.weekdayName(session.date)
                               : Self.dateLine(session.date))
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
            statStrip(d)
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .opacity(showContent ? 1 : 0)
        .offset(y: showContent ? 0 : 12)
    }

    /// Three numbers at a glance: time, total weight, records.
    private func statStrip(_ d: SessionSummaryData) -> some View {
        let minutes = max(d.durationSec / 60, 0)
        // QA Dec 31: "1 h 5 min" was English only; now translated (existing keys).
        let time = minutes >= 60 ? Tr.f("%lld h %lld min", minutes / 60, minutes % 60) : Tr.f("%lld min", minutes)
        return HStack(spacing: 0) {
            if d.durationSec > 0 { StatPill(label: "Time", value: time) }
            if d.volumeKg > 0 { StatPill(label: "Total lifted", value: VolumeText.text(kg: d.volumeKg, useLbs: useLbs)) }
            StatPill(label: "Records", value: "\(d.prs.count)")
        }
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.08)))
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func content(_ d: SessionSummaryData) -> some View {
        Group {
            recordsCard(d)      // 2. personal records first
            volumeCard(d)       // 3. volume vs last time
            musclesCard()       // 4. muscles hit
        }
        .scaleEffect(showComparison ? 1 : 0.96)
        .opacity(showComparison ? 1 : 0)

        // Re-opened from History or the calendar: the sets are the point.
        if !isCelebration {
            SessionExercisesCard(session: session, useLbs: useLbs)
        }

        moreSection(d)
    }

    // 2. Personal records (existing detection: SessionSummaryData.prs).
    @ViewBuilder
    private func recordsCard(_ d: SessionSummaryData) -> some View {
        if d.prs.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                PulseCapsLabel(title: Tr.t("Personal records"), icon: "trophy.fill", tint: Pulse.textSecondary)
                Text(Tr.t("No new records today. Steady work counts."))
                    .font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .pulseCard(tint: Pulse.recovery)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                PulseCapsLabel(title: Tr.t("Personal records"), icon: "trophy.fill", tint: Pulse.nutrition)
                Text(d.prs.count == 1 ? Tr.t("1 new record") : Tr.f("%lld new records", d.prs.count))
                    .font(.pulse(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                ForEach(d.prs.prefix(3)) { pr in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: pr.name)
                            .font(.pulse(size: 16, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                        Text(Tr.f("Estimated max %@, was %@", weightText(pr.e1rmKg), weightText(pr.previousKg)))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                if d.prs.count > 3 {
                    Text(Tr.f("+%lld more personal bests", d.prs.count - 3))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .pulseCard(tint: Pulse.nutrition)
        }
    }

    /// Last time's volume, worked back from this session and the verdict's % change.
    private func lastTimeKg(_ d: SessionSummaryData) -> Double? {
        guard d.hasVolume, let pct = d.verdict?.volumeDeltaPercent else { return nil }
        let factor = 1 + pct / 100
        guard factor > 0.01 else { return nil }
        let prev = d.volumeKg / factor
        return prev > 10 ? prev : nil
    }

    // 3. Volume vs last time. Never leads with a negative number.
    private func volumeCard(_ d: SessionSummaryData) -> some View {
        let pct = d.verdict?.volumeDeltaPercent
        let prev = lastTimeKg(d)
        return VStack(alignment: .leading, spacing: 6) {
            PulseCapsLabel(title: Tr.t("Volume"), icon: "scalemass.fill", tint: Pulse.hydration)
            if !d.hasVolume {
                Text(Tr.f("%lld reps", d.totalReps))
                    .font(.pulse(size: 30, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text(Tr.t("Pure bodyweight work. Nice."))
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
            } else if let pct, let prev, pct >= 5 {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.right")
                        .font(.pulse(size: 22, weight: .heavy))
                    Text(Tr.f("%@ vs last time", "+\(Int(pct.rounded()))%"))
                        .font(.pulse(size: 30, weight: .heavy, design: .rounded))
                }
                .foregroundColor(Pulse.positive)
                Text(Tr.f("Total lifted: %@", weightText(d.volumeKg)))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Text(Tr.f("Last time: %@", weightText(prev)))
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
            } else if let prev {
                Text(Tr.f("Total lifted: %@", weightText(d.volumeKg)))
                    .font(.pulse(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text(Tr.f("Last time: %@", weightText(prev)))
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
            } else {
                Text(Tr.f("Total lifted: %@", weightText(d.volumeKg)))
                    .font(.pulse(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text(Tr.t("First time with this workout. Next time you will see how it compares."))
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .pulseCard(tint: Pulse.hydration)
    }

    // 4. Muscles hit (same helpers as the Muscle Map card).
    @ViewBuilder
    private func musclesCard() -> some View {
        let sets = MuscleWork.sets(for: session)
        if !sets.isEmpty {
            let colors = MuscleWork.colors(sets)
            let names: [String] = sets.sorted { $0.value > $1.value }.map { Tr.t($0.key.displayName) }
            VStack(alignment: .leading, spacing: 10) {
                PulseCapsLabel(title: Tr.t("Muscles hit"), icon: "figure.strengthtraining.traditional", tint: Pulse.energy)
                HStack(alignment: .center, spacing: 14) {
                    // Own picture (when the person has one) is wider, so a little shorter.
                    BodyFigureView(isFront: true, regionColors: colors, fillOpacity: 0.65, height: BodyArt.ownAvailable ? 190 : 210, art: .own)
                    BodyFigureView(isFront: false, regionColors: colors, fillOpacity: 0.65, height: BodyArt.ownAvailable ? 190 : 210, art: .own)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(names.prefix(5)), id: \.self) { name in
                            Text(verbatim: name)
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                                .lineLimit(1)
                        }
                        if names.count > 5 {
                            Text(verbatim: "+\(names.count - 5)")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .pulseCard(tint: Pulse.energy)
        }
    }

    private func weekChips(_ d: SessionSummaryData) -> some View {
        HStack(spacing: 8) {
            chip("calendar", d.weekOrdinal > d.weekTarget
                 ? Tr.f("Session %lld this week", d.weekOrdinal)
                 : Tr.f("Session %lld of %lld this week", d.weekOrdinal, d.weekTarget), Pulse.hydration)
            if d.weekStreak >= 2 {
                chip("flame.fill", Tr.f("%lld-week streak", d.weekStreak), Pulse.energy)
            }
        }
    }

    private func chip(_ icon: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.pulse(size: 13, weight: .bold))
            Text(text).font(.pulse(.caption)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundColor(color)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(color.opacity(0.14)))
    }

    // What's next: recovery + next planned day + protein tip.
    private func nextCard(_ d: SessionSummaryData) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("What's next", "arrow.forward.circle.fill", Pulse.ai)
            if let step = d.verdict?.nextStep, !step.isEmpty {
                Text(step).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let day = d.nextDayText {
                Label(Tr.f("Next planned session: %@", day), systemImage: "calendar")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
            if let tip = d.mealTip {
                Label(tip, systemImage: "fork.knife")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Rule-of-thumb suggestions based on your plan, not medical advice.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }

    private func sectionTitle(_ text: LocalizedStringKey, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundColor(color).font(.pulse(.bodySm))
            Text(text).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
        }
    }

    // Progressive disclosure: heart rate, coach notes, muscle map.
    @ViewBuilder
    private func moreSection(_ d: SessionSummaryData) -> some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showMore.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(showMore ? Tr.t("Less") : Tr.t("More details"))
                Image(systemName: "chevron.down").rotationEffect(.degrees(showMore ? 180 : 0))
            }
            .font(.pulse(.caption))
            .foregroundColor(Pulse.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
        }
        .opacity(showComparison ? 1 : 0)

        if showMore {
            VStack(spacing: 16) {
                HStack(spacing: 0) {
                    StatPill(label: "Duration", value: SessionSummaryData.clock(d.durationSec))
                    StatPill(label: "Sets", value: d.rowSets > d.completedSets ? "\(d.completedSets)/\(d.rowSets)" : "\(d.completedSets)")
                    StatPill(label: "Exercises", value: "\(d.exerciseCount)")
                }
                weekChips(d)
                if let w = d.watch { WatchRecordedCard(summary: w) }
                if d.hasVolume {
                    LiftEquivalentCard(volumeKg: d.volumeKg, prefersLbs: useLbs, sessionId: session.id)
                }
                if isCelebration { nextCard(d) }
                if let v = d.verdict {
                    let extra = v.bullets.filter { $0.metric != .volume }
                    if !extra.isEmpty || v.dataNote != nil {
                        VStack(alignment: .leading, spacing: 8) {
                            sectionTitle("How it went", "text.alignleft", Pulse.hydration)
                            ForEach(extra) { b in
                                Text(b.text).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let n = v.dataNote {
                                Text(n).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .payaCard(padding: 14)
                    }
                }
                CoachNotesSection(sessionId: session.id)
                hrSection(d)
                if isCelebration {
                    SessionExercisesCard(session: session, useLbs: useLbs)
                }
                BodyHeatmapCard(session: session)
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // Heart rate: only real recorded data; the chart needs near-full session coverage.
    @ViewBuilder
    private func hrSection(_ d: SessionSummaryData) -> some View {
        if d.hasReliableHRChart || d.avgHR != nil || d.peakHR != nil {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Heart rate", "heart.fill", Pulse.vitals)
                HStack(spacing: 0) {
                    if let a = d.avgHR { StatPill(label: "Avg BPM", value: "\(a)") }
                    if let p = d.peakHR { StatPill(label: "Peak BPM", value: "\(p)") }
                }
                if d.hasReliableHRChart {
                    HRTimelineChart(samples: d.hrSamples, intervalSeconds: d.hrInterval, maxHR: d.maxHR)
                        .frame(height: 150)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .payaCard(padding: 14)
        }
    }

    // 5. Share + one big Done button.
    private var bottomButtons: some View {
        VStack(spacing: 10) {
            Button {
                if isCelebration { CelebrationPending.clear() }
                onContinue()
            } label: {
                Text(Tr.t("Done"))
                    .font(.pulse(size: 18, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(heroColor)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            if showProOffer {
                Button { showPaywall = true } label: {
                    Label(Tr.t("See what Paya Pro adds"), systemImage: "star.fill")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.positive)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            Button { showShare = true } label: {
                Label(Tr.t("Share workout"), systemImage: "square.and.arrow.up")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .init(x: 0.5, y: 0.35)))
        .opacity(showButton ? 1 : 0)
    }

    private static func dateLine(_ date: Date) -> String {
        let f = DateFormatter()
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        if lang != "system" { f.locale = Locale(identifier: lang) }
        f.dateFormat = "d MMMM yyyy, HH:mm"
        return f.string(from: date)
    }
}

// MARK: - Stat Pill

private struct StatPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .monospacedDigit()
            Text(Tr.t(label))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Weight Comparison Model

struct WeightComparison {
    let name: String
    let namePlural: String
    let weightKg: Double
    let sfSymbol: String
    let glowColor: Color
    let subtitle: String

    static let all: [WeightComparison] = [
        WeightComparison(
            name: "grocery bag", namePlural: "grocery bags",
            weightKg: 5, sfSymbol: "bag.fill",
            glowColor: Pulse.nutrition,
            subtitle: "~5 kg each"
        ),
        WeightComparison(
            name: "golden retriever", namePlural: "golden retrievers",
            weightKg: 30, sfSymbol: "dog.fill",
            glowColor: Pulse.warning,
            subtitle: "~30 kg each"
        ),
        WeightComparison(
            name: "kangaroo", namePlural: "kangaroos",
            weightKg: 66, sfSymbol: "hare.fill",
            glowColor: Pulse.energy,
            subtitle: "~66 kg each"
        ),
        WeightComparison(
            name: "giant panda", namePlural: "giant pandas",
            weightKg: 100, sfSymbol: "pawprint.fill",
            glowColor: Pulse.textPrimary,
            subtitle: "~100 kg each"
        ),
        WeightComparison(
            name: "grand piano", namePlural: "grand pianos",
            weightKg: 480, sfSymbol: "pianokeys",
            glowColor: Pulse.ai,
            subtitle: "Steinway Model D — ~480 kg"
        ),
        WeightComparison(
            name: "horse", namePlural: "horses",
            weightKg: 500, sfSymbol: "figure.equestrian.sports",
            glowColor: Pulse.energy,
            subtitle: "Quarter horse — ~500 kg"
        ),
        WeightComparison(
            name: "polar bear", namePlural: "polar bears",
            weightKg: 600, sfSymbol: "snowflake",
            glowColor: Pulse.hydration,
            subtitle: "Adult male — ~600 kg"
        ),
        WeightComparison(
            name: "compact car", namePlural: "compact cars",
            weightKg: 1200, sfSymbol: "car.fill",
            glowColor: Pulse.hydration,
            subtitle: "~1,200 kg curb weight"
        ),
        WeightComparison(
            name: "pickup truck", namePlural: "pickup trucks",
            weightKg: 2200, sfSymbol: "truck.box.fill",
            glowColor: Pulse.energy,
            subtitle: "~2,200 kg average"
        ),
        WeightComparison(
            name: "African elephant", namePlural: "African elephants",
            weightKg: 6000, sfSymbol: "leaf.fill",
            glowColor: Pulse.positive,
            subtitle: "~6,000 kg — largest land animal"
        ),
        WeightComparison(
            name: "T-Rex", namePlural: "T-Rexes",
            weightKg: 8000, sfSymbol: "fossil.shell.fill",
            glowColor: Pulse.energy,
            subtitle: "~8,000 kg — Hutchinson et al. 2011"
        ),
        WeightComparison(
            name: "school bus", namePlural: "school buses",
            weightKg: 11000, sfSymbol: "bus.fill",
            glowColor: Pulse.warning,
            subtitle: "NHTSA Type C — ~11,000 kg"
        ),
        WeightComparison(
            name: "Space Shuttle", namePlural: "Space Shuttles",
            weightKg: 78000, sfSymbol: "airplane",
            glowColor: Pulse.ai,
            subtitle: "NASA orbiter — ~78,000 kg dry"
        ),
    ]

    static func best(for volume: Double) -> WeightComparison {
        // Pick the comparison that gives a multiplier between 1 and ~10,
        // preferring comparisons where the number is small and punchy
        // (e.g. "2× elephants" over "400× grocery bags").
        let sorted = all.sorted { a, b in
            let aRatio = volume / a.weightKg
            let bRatio = volume / b.weightKg
            let aScore = aRatio >= 1 ? aRatio : 1 / aRatio * 100
            let bScore = bRatio >= 1 ? bRatio : 1 / bRatio * 100
            return aScore < bScore
        }
        // Pick the best that gives >= 1× (we don't want "0.5× elephants")
        if let match = sorted.first(where: { volume / $0.weightKg >= 0.8 }) {
            return match
        }
        return all[0]
    }
}

// MARK: - Celebration Particles

struct CelebrationParticles: View {
    let color: Color
    let phase: CGFloat

    var body: some View {
        Canvas { context, size in
            let count = 30
            for i in 0..<count {
                let progress = (Double(i) / Double(count) + phase).truncatingRemainder(dividingBy: 1.0)
                let x = size.width * (0.1 + 0.8 * sin(Double(i) * 2.3 + phase * .pi * 2).magnitude)
                let y = size.height * (1.0 - progress)
                let opacity = sin(progress * .pi) * 0.4
                let radius = 1.5 + sin(Double(i) * 1.7) * 1.5

                context.opacity = opacity
                context.fill(
                    Circle().path(in: CGRect(
                        x: x - radius,
                        y: y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )),
                    with: .color(color)
                )
            }
        }
    }
}
