import SwiftUI
import SwiftData

// MARK: - Daily health consultant: card, storage, "What Paya shares"
//
// Summary-first card (see docs/design/20_consultant_ux_review.md): headline, team summary, ONE
// hero button ("Get AI feedback now"), one status line, then quiet rows: expert notes (accordion),
// follow-up chips, week in short (sheet), wristband status.
//
// The rule-based note (DailyCoachTemplates) is always built first, so the card is useful
// with AI off, offline, out of allowance or with the server not deployed. AI results are
// cached once per day per profile. Sending goes through the bottom sheet (AISendSheet);
// every failure shows its real reason (AICoachFailure) and a "Test AI connection" button.

// MARK: Storage (UserDefaults, per profile)

enum DailyCoachStore {

    private struct Stored: Codable { var stamp: String; var message: DailyCoachMessage }
    private struct Thumb: Codable { var stamp: String; var value: Int }

    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }

    static func dayStamp(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func weekStamp(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }
    private static func stamp(_ kind: String) -> String { kind == "weekly" ? weekStamp() : dayStamp() }
    private static func key(_ kind: String) -> String { "dailyCoach_v2_\(kind)_\(pid)" }   // v2: drops old English on-device notes

    /// Today's cached AI message (daily) or this week's (weekly). One key per kind and profile.
    static func load(_ kind: String) -> DailyCoachMessage? {
        guard let s = UserDefaults.standard.string(forKey: key(kind)),
              let data = s.data(using: .utf8),
              let st = try? JSONDecoder().decode(Stored.self, from: data),
              st.stamp == stamp(kind) else { return nil }
        return st.message
    }
    static func save(_ m: DailyCoachMessage, _ kind: String) {
        guard let data = try? JSONEncoder().encode(Stored(stamp: stamp(kind), message: m)),
              let s = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(s, forKey: key(kind))
    }

    /// Today's AI answer to one follow-up question (kept for the day, per profile).
    static func saveAnswer(_ text: String, _ question: String) {
        UserDefaults.standard.set([dayStamp(), text], forKey: "dailyCoachAnswer_\(question)_\(pid)")
    }
    static func loadAnswer(_ question: String) -> String? {
        guard let a = UserDefaults.standard.stringArray(forKey: "dailyCoachAnswer_\(question)_\(pid)"),
              a.count == 2, a[0] == dayStamp(), !a[1].isEmpty else { return nil }
        return a[1]
    }

    // Thumbs (stored on the phone only, never sent)
    static func feedback() -> Int {
        guard let s = UserDefaults.standard.string(forKey: "dailyCoachThumb_\(pid)"),
              let data = s.data(using: .utf8),
              let t = try? JSONDecoder().decode(Thumb.self, from: data), t.stamp == dayStamp() else { return 0 }
        return t.value
    }
    static func setFeedback(_ v: Int) {
        guard let data = try? JSONEncoder().encode(Thumb(stamp: dayStamp(), value: v)),
              let s = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(s, forKey: "dailyCoachThumb_\(pid)")
    }

    // The automatic AI call is tried once per day per profile.
    static var autoTriedToday: Bool { UserDefaults.standard.string(forKey: "dailyCoachTried_\(pid)") == dayStamp() }
    static func markAutoTried() { UserDefaults.standard.set(dayStamp(), forKey: "dailyCoachTried_\(pid)") }
}

// MARK: Service (builds the summary from the phone)

@MainActor
enum DailyCoachService {

    static func buildSummary(context: ModelContext, appState: AppState) async -> DailyCoachSummary {
        let model = DailyConsultant.shared
        let profile = ProfileStore.current(context: context)
        let store = BiometricStore.shared
        if store.history.isEmpty { await store.loadHistory(daysBack: 30) }
        if !SleepStagesStore.shared.hasLoaded { await SleepStagesStore.shared.load(daysBack: 30) }
        let score = ReadinessEngine.compute(store: store, context: context)?.score

        var phase: String? = nil
        if model.shareCycle, appState.profile.sexRaw == "female" {
            let o = await CycleAwareEngine.compute(sexRaw: appState.profile.sexRaw)
            if o.isAvailable { phase = o.currentPhase.rawValue.lowercased() }
        }
        let raw = DailyCoachGather.raw(
            context: context,
            profile: profile,
            goal: appState.profile.goal,
            recoveryScore: score,
            flareToday: appState.isFlareDay || appState.todayState.flare,
            shareCondition: model.shareCondition,
            cyclePhase: phase)
        return DailyCoachSummary.build(from: raw)
    }

    /// Recovery band and wristband signals only (used by the gym roadmap).
    static func localSignals(context: ModelContext) async -> (String?, DailyCoachWearable) {
        let store = BiometricStore.shared
        if store.history.isEmpty { await store.loadHistory(daysBack: 30) }
        if !SleepStagesStore.shared.hasLoaded { await SleepStagesStore.shared.load(daysBack: 30) }
        let score = ReadinessEngine.compute(store: store, context: context)?.score
        let raw = DailyCoachGather.wearableRaw()
        let band: String? = score.map { $0 >= 80 ? "high" : ($0 >= 60 ? "moderate" : "low") }
        return (band, DailyCoachWearable.compute(raw))
    }
}

// MARK: - The card
//
// Summary first. Collapsed by default: one headline, ONE team summary, ONE hero button.
// Everything else is one tap away: expert notes (accordion, one open at a time), follow-up
// chips (the answer appears right under the chips), the weekly review (its own sheet) and a small
// wristband status row. One clear line says the mode and how many AI messages are left.

struct DailyCoachCard: View {
    /// Inside the Morning Brief: no header, no "do this today" box (the brief shows it higher up),
    /// no wristband row (the brief has its own) and no week row. Everything else, including the
    /// AI consent, allowance and send sheet, is the same.
    var embedded = false

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model = DailyConsultant.shared
    @State private var message: DailyCoachMessage?
    @State private var rules: DailyCoachMessage?
    @State private var loading = false
    @State private var failure: AIFailure?
    @State private var showExperts = false
    @State private var showMore = false
    @State private var openRole: DailyCoachRole?
    @State private var thumb = 0
    @State private var showShares = false
    @State private var showSend = false
    @State private var showExplainer = false
    @State private var showWeekly = false
    @State private var showTest = false
    @State private var showBrief = false
    @State private var vitals: [Vital] = []
    /// Home passes true when its flare card says to go easy, so this card never says "ready for a good day" next to it.
    var holdBack = false
    @State private var pending: Pending = .refresh
    @State private var asked: DailyCoachQuestion?
    @State private var answer: String?
    @State private var showSource = false
    /// Backlog S3 (AI card C, Emin's Dec 19 pick): today's readiness and the last 7 days.
    @State private var scoreToday: Int?
    @State private var week: [Int?] = []

    private enum Pending: Equatable { case refresh, ask(DailyCoachQuestion) }

    private var aiOn: Bool { model.aiActive(consent: appState.hasConsentedToExternalAI) }
    /// Apple Intelligence on this iPhone: no server, no sign-in, no limit, data never leaves the phone.
    private var onDevice: Bool { OnDeviceCoach.isUsable }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !embedded { header }
            if let m = message {
                summary(m)
                if !aiOn && !onDevice { heroButton }
                footerRow
                if let failure { AIFailureBox(failure: failure) }
                moreRow
                if showMore {
                    Divider().overlay(Pulse.ai.opacity(0.25))
                    expertsGroup(m)
                    followUp
                    if !embedded {
                        weekRow
                        WristbandStatusRow()
                    }
                }
                Text("Estimate, not medical.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading your numbers…").font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                }
                .frame(minHeight: 44)
            }
        }
        .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
        .aiQuotaPaywall()
        .aiSendSheet(
            isPresented: $showSend,
            detail: Tr.t("Only rounded totals are sent: sleep, steps, water, protein, calories, training minutes, energy, recovery band, wristband signals. No names, dates or raw logs."),
            onDecline: { fallbackToRules() }
        ) { runPending() }
        .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        .sheet(isPresented: $showWeekly) { WeeklyReviewSheet() }
        .sheet(isPresented: $showExplainer) { DailyConsultantExplainerSheet() }
        .sheet(isPresented: $showTest) { AIConnectionTestSheet() }
        .sheet(isPresented: $showBrief) { MorningBriefView() }
        .task(id: model.isOn) { await load() }
        .onChange(of: appState.todayState.flare) { _, _ in Task { await load() } }
        // Dec 27 (backlog "pull-to-refresh is a button"): pulling the Health screen down refreshes this card too.
        .onReceive(NotificationCenter.default.publisher(for: .payaHealthPulledToRefresh)) { _ in
            if aiOn || onDevice { heroTapped() } else { Task { await load() } }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.onFill)
                    .frame(width: 26, height: 26).background(Pulse.ai, in: Circle())
                Text("Today's feedback")
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            }
            Spacer()
            Menu {
                if MorningBrief.shared.status.canOpen {
                    Button { showBrief = true } label: { Label("Open Morning Brief", systemImage: "sun.horizon") }
                }
                Button { showTest = true } label: { Label("Test AI connection", systemImage: "checkmark.shield") }
                Button { showShares = true } label: { Label("What Paya shares", systemImage: "hand.raised") }
                Button { setThumb(1) } label: { Label("Helpful", systemImage: thumb == 1 ? "hand.thumbsup.fill" : "hand.thumbsup") }
                Button { setThumb(-1) } label: { Label("Not helpful", systemImage: thumb == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown") }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.pulse(size: 20, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("More")
        }
    }

    // MARK: Summary and hero

    /// One row of yesterday: icon, name, a plain number, and a calm status word.
    struct Vital: Identifiable {
        let id: String
        let icon: String
        let label: String
        let detail: String
        let progress: Double
        var good: Bool { progress >= 0.85 }
    }

    static func makeVitals(_ s: DailyCoachSummary) -> [Vital] {
        var out: [Vital] = []
        let y = s.yesterday
        func trim(_ v: Double) -> String {
            let t = num1(v)
            return (t.hasSuffix(".0") || t.hasSuffix(",0")) ? String(t.dropLast(2)) : t
        }
        if let h = y["sleepHours"] {
            out.append(Vital(id: "sleep", icon: "moon.zzz.fill", label: Tr.t("Sleep") + " · " + Tr.t("Yesterday"),
                             detail: trim(h) + " " + Tr.t("hours"), progress: min(1, h / 7.5)))
        }
        if let st = y["steps"] {
            out.append(Vital(id: "steps", icon: "figure.walk", label: Tr.t("Steps") + " · " + Tr.t("Yesterday"),
                             detail: (st >= 1000 ? trim(st / 1000) + "k" : "\(Int(st))") + " " + Tr.t("steps"),
                             progress: min(1, st / 7000)))
        }
        if let w = y["waterMl"] {
            let goal = s.targets["waterTargetMl"] ?? 2000
            out.append(Vital(id: "water", icon: "drop.fill", label: Tr.t("Water") + " · " + Tr.t("Yesterday"),
                             detail: trim(w / 1000) + " L / " + trim(goal / 1000) + " L", progress: min(1, w / max(goal, 1))))
        }
        if let p = y["proteinG"] {
            let goal = s.targets["proteinTargetG"] ?? 100
            out.append(Vital(id: "protein", icon: "fork.knife", label: Tr.t("Protein") + " · " + Tr.t("Yesterday"),
                             detail: "\(Int(p)) g / \(Int(goal)) \(Tr.t("g"))", progress: min(1, p / max(goal, 1))))
        }
        return out
    }

    private func vitalRow(_ v: Vital) -> some View {
        HStack(spacing: 12) {
            Image(systemName: v.icon)
                .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.aiText)
                .frame(width: 40, height: 40)
                .background(Pulse.ai.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: v.label).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: v.detail).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 8)
            Text(v.good ? Tr.t("Good") : Tr.t("Add more"))
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(v.good ? Pulse.positive : Pulse.warning)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background((v.good ? Pulse.positive : Pulse.warning).opacity(0.16), in: Capsule())
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(v.label), \(v.detail), \(v.good ? Tr.t("Good") : Tr.t("Add more"))"))
    }

    private func summary(_ m: DailyCoachMessage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let sc = scoreToday { bigNumberRow(sc) }
            Text(verbatim: m.headline)
                .font(.pulse(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !vitals.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(vitals.prefix(3).enumerated()), id: \.element.id) { idx, v in
                        if idx > 0 { Divider().overlay(Pulse.ink.opacity(0.06)) }
                        vitalRow(v)
                    }
                }
            }
            HStack(alignment: .top, spacing: 12) {
                Capsule().fill(Pulse.ai).frame(width: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Do this today")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                        .textCase(.uppercase)
                    Text(verbatim: m.focus)
                        .font(.pulse(size: 17, weight: .medium))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    // AI card C: up to two more short tips from the experts, one line each.
                    ForEach(Array(extraTips(m).enumerated()), id: \.offset) { i, tip in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: "\(i + 2)").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText)
                            Text(verbatim: tip).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The first sentence of the first two expert notes that are not the focus line.
    private func extraTips(_ m: DailyCoachMessage) -> [String] {
        m.experts.compactMap { e -> String? in
            let first = e.note.split(whereSeparator: { ".!?".contains($0) }).first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
            return first.count >= 8 && first != m.focus ? first : nil
        }
        .prefix(2).map { $0 }
    }

    /// AI card C: one big number with its word, and a 7-day line (days with no reading are gaps).
    private func bigNumberRow(_ sc: Int) -> some View {
        let word = sc >= 80 ? NCopy.t("Ready", "Hazırsan") : (sc >= 60 ? NCopy.t("Steady", "Normal") : NCopy.t("Go easy", "Yüngül get"))
        let tint = Pulse.scoreTint(.recovery, Double(sc))
        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(sc)").font(.pulse(size: 44, weight: .heavy, design: .rounded)).foregroundColor(tint).monospacedDigit()
                Text(verbatim: word).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
            WeekLine(values: week, tint: tint)
                .frame(height: 44)
                .accessibilityLabel(Text(verbatim: NCopy.t("Readiness, last 7 days", "Hazırlıq, son 7 gün")))
        }
        .accessibilityElement(children: .combine)
    }

    /// Where the note came from (small, quiet) and a compact refresh. The big button only shows
    /// when AI is off, because then it is the one thing to do.
    private var footerRow: some View {
        // The source label gets its own full-width line; the refresh button sits below it,
        // so the label is never cut by the button.
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation { showSource.toggle() } } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: message?.source == "ai" ? "sparkles" : "lock.shield")
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    .padding(.top, 2)
                if showSource {
                    Text(verbatim: statusText)
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(statusText)
            if aiOn || onDevice {
                Button { heroTapped() } label: {
                    HStack(spacing: 6) {
                        if loading { ProgressView().controlSize(.small) }
                        else { Image(systemName: "arrow.clockwise").font(.pulse(size: 13, weight: .semibold)) }
                        Text("Refresh").font(.pulse(size: 15, weight: .semibold))
                    }
                    .foregroundColor(Pulse.aiText)
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(Pulse.ai.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(loading)
                .accessibilityLabel(heroTitle)
            }
        }
    }

    /// One quiet row that opens everything else, so the card stays short by default.
    private var moreRow: some View {
        Button {
            withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { showMore.toggle() }
            Haptics.select()
        } label: {
            HStack(spacing: 10) {
                Text(showMore ? "Show less" : "Experts, questions and your week")
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                Spacer()
                Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                    .rotationEffect(.degrees(showMore ? 180 : 0))
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showMore ? Tr.t("Expanded") : Tr.t("Collapsed"))
    }

    private var heroButton: some View {
        Button { heroTapped() } label: {
            HStack(spacing: 8) {
                if loading { ProgressView().tint(Pulse.onFill) }
                else { Image(systemName: "sparkles").font(.pulse(size: 15, weight: .semibold)) }
                Text(verbatim: heroTitle).font(.pulse(size: 17, weight: .semibold))
            }
            .foregroundColor(Pulse.onFill)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Pulse.ai, in: Capsule())
        }
        .disabled(loading)
        .accessibilityHint(aiOn ? Tr.t("Sends a rounded summary to the AI coach.") : Tr.t("Opens the AI feedback choice."))
    }

    private var heroTitle: String {
        if loading { return Tr.t("Asking your experts…") }
        if !aiOn && !onDevice { return Tr.t("Turn on AI feedback") }
        return message?.source == "ai" ? Tr.t("Refresh AI feedback") : Tr.t("Get AI feedback now")
    }

    /// One clear line: the mode and how many AI messages are left.
    private var statusLine: some View {
        Text(verbatim: statusText)
            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var statusText: String {
        if onDevice { return Tr.t("Apple Intelligence · on this iPhone") }
        guard aiOn else { return Tr.t("Rule-based (private, offline)") }
        var s = Tr.t("AI feedback")
        if model.autoDaily && PurchaseManager.shared.isPro { s += " · " + Tr.t("automatic each day") }
        if AIQuota.shared.remaining <= 10 {
            s += " · " + Tr.f("%lld of %lld AI messages left this month", AIQuota.shared.remaining, AIQuota.shared.limit)
        }
        return s
    }

    private func heroTapped() {
        Haptics.select()
        failure = nil
        if onDevice { pending = .refresh; runPending(); return }
        guard aiOn else { showExplainer = true; return }
        guard SupabaseClient.shared.isSignedIn else {
            failure = AIFailureMapper.fromMessage("Not signed in", tr: Tr.t)
            return
        }
        pending = .refresh
        if model.askBeforeSend { showSend = true } else { runPending() }
    }

    // MARK: Experts (accordion, one open at a time)

    private func toggleExperts() {
        withAnimation(reduceMotion ? nil : Pulse.Motion.standard) {
            showExperts.toggle()
            if !showExperts { openRole = nil }
        }
        Haptics.select()
    }

    private func expertsGroup(_ m: DailyCoachMessage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { toggleExperts() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.3").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    Text("Notes from your experts").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        .rotationEffect(.degrees(showExperts ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showExperts ? Tr.t("Expanded") : Tr.t("Collapsed"))
            if showExperts {
                ForEach(m.experts, id: \.role) { e in expertRow(e) }
                Text("Your own doctor has the final say.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .padding(.top, 4)
            }
        }
    }

    private func expertRow(_ e: DailyCoachExpert) -> some View {
        let isOpen = openRole == e.role
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { openRole = isOpen ? nil : e.role }
                Haptics.select()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: e.role.icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    Text(verbatim: Tr.t(e.role.title)).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: isOpen ? "minus" : "plus").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? Tr.t("Expanded") : Tr.t("Collapsed"))
            if isOpen {
                ClippedAIText(text: e.note, size: 15)
                    .padding(.leading, 34).padding(.bottom, 6)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .padding(.leading, 8)
    }

    // MARK: Follow-up chips (the answer sits directly under them)

    private var followUp: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ask a follow-up").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(DailyCoachQuestion.allCases) { q in
                    Button { ask(q) } label: {
                        HStack {
                            Text(verbatim: Tr.t(q.title))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.aiText)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                        }
                        .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Pulse.ai.opacity(asked == q ? 0.30 : 0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(loading)
                    .accessibilityAddTraits(asked == q ? .isSelected : [])
                }
            }
            if let answer {
                Text(verbatim: answer)
                    .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Pulse.ai.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(Tr.t("Answer") + ": " + answer)
            }
        }
    }

    // MARK: Weekly row (opens a sheet)

    private var weekRow: some View {
        Button { showWeekly = true; Haptics.select() } label: {
            HStack(spacing: 10) {
                Image(systemName: "calendar").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                Text("Your week in short").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func setThumb(_ v: Int) {
        thumb = (thumb == v) ? 0 : v
        DailyCoachStore.setFeedback(thumb)
        Haptics.select()
    }

    // MARK: Loading

    private func load() async {
        guard model.isOn else { return }
        var s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
        // One shared verdict (TodayState). On a flare day the WHOLE message is rebuilt from
        // rules. Before, only the headline was swapped, so the body of a cached AI message could
        // still say "good day, drink water" under a flare card that said "rest".
        let hold = holdBack || appState.todayState.flare
        if hold { s.flareDay = true }
        let r = DailyCoachTemplates.daily(s, tr: Tr.t)
        rules = r
        vitals = Self.makeVitals(s)
        scoreToday = ReadinessEngine.compute(store: BiometricStore.shared, context: modelContext)?.score
        if let sc = scoreToday { ReadinessDayStore.save(sc) }
        week = ReadinessDayStore.last7()
        if !hold, let cached = DailyCoachStore.load("daily"), cached.source == "ai", aiOn || onDevice {
            message = cached
        } else { message = r }
        thumb = DailyCoachStore.feedback()
        // Automatic daily AI feedback: only when the person switched it on, and only for Pro people.
        if !hold, message?.source != "ai", aiOn, model.autoDaily, PurchaseManager.shared.isPro, SupabaseClient.shared.isSignedIn,
           !AIQuota.shared.isFull, !s.isEmpty, !DailyCoachStore.autoTriedToday {
            DailyCoachStore.markAutoTried()
            await fetchDaily(s)
        }
    }

    private func ask(_ q: DailyCoachQuestion) {
        asked = q
        // Dec 27 (backlog "follow-up AI answers are not saved"): today's AI answer comes back without a new call.
        if let saved = DailyCoachStore.loadAnswer(q.rawValue) { answer = saved; return }
        answer = ruleAnswer(q)               // an answer is always there at once; AI may replace it
        guard onDevice, OnDeviceCoach.canWrite(OnDeviceCoach.currentLanguage) else { return }   // Dec 25 (QA): in Azerbaijani the built-in answer stays, no error box
        pending = .ask(q)
        runPending()
    }

    private func ruleAnswer(_ q: DailyCoachQuestion) -> String {
        DailyCoachTemplates.answer(q, message: rules ?? message ?? DailyCoachTemplates.daily(DailyCoachSummary(), tr: Tr.t), tr: Tr.t)
    }

    private func fallbackToRules() {
        if case .ask(let q) = pending { answer = ruleAnswer(q) }
    }

    private func runPending() {
        guard aiOn || onDevice else { fallbackToRules(); return }   // switch is off or AI was withdrawn: no call
        let p = pending
        Task {
            let s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
            switch p {
            case .refresh: await fetchDaily(s)
            case .ask(let q): await fetchAnswer(q, s)
            }
        }
    }

    private func quotaFailure() -> AIFailure {
        AIFailure(kind: .quota, text: AIQuota.shared.calmMessage, code: "quota")
    }

    private func fetchDaily(_ s: DailyCoachSummary) async {
        guard aiOn || onDevice else { return }
        guard !s.isEmpty else {
            failure = AIFailureMapper.map(status: 400, detail: "", tr: Tr.t)
            return
        }
        loading = true; failure = nil
        defer { loading = false }
        if onDevice, let t = await OnDeviceCoach.daily(s),
           let m = DailyCoachMessage.fromServerJSON(t, fill: rules),
           m.headline.rangeOfCharacter(from: .decimalDigits) == nil,   // a headline with numbers means the small model echoed the data
           OnDeviceCoach.looksRight(m.headline + " " + m.focus, language: OnDeviceCoach.currentLanguage) {
            message = m
            DailyCoachStore.save(m, "daily")
            NotificationCenter.default.post(name: .payaDailyCoachUpdated, object: nil)
            return
        }
        failure = AIFailure(kind: .unusable, text: OnDeviceCoach.canWrite(s.language) ? OnDeviceCoach.cannotWriteMessage
                                                                            : OnDeviceCoach.languageNotSupportedMessage, code: "lang")
        return
    }

    private func fetchAnswer(_ q: DailyCoachQuestion, _ s: DailyCoachSummary) async {
        guard aiOn || onDevice, !s.isEmpty else { return }
        loading = true; failure = nil
        defer { loading = false }
        if onDevice, let t = await OnDeviceCoach.answer(q, s),
           let a = DailyCoachMessage.answerFromServerJSON(t),
           OnDeviceCoach.looksRight(a, language: OnDeviceCoach.currentLanguage) { answer = a; DailyCoachStore.saveAnswer(a, q.rawValue); return }
        failure = AIFailure(kind: .unusable, text: OnDeviceCoach.cannotWriteMessage, code: "lang")
    }
}

// MARK: - Weekly review (its own sheet)

struct WeeklyReviewSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var model = DailyConsultant.shared
    @State private var weekly: DailyCoachMessage?
    @State private var rules: DailyCoachMessage?
    @State private var roadmapLine: String?
    @State private var loading = false
    @State private var failure: AIFailure?
    @State private var showSend = false

    private var aiOn: Bool { model.aiActive(consent: appState.hasConsentedToExternalAI) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your week in short").font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
                    if let w = weekly {
                        Text(verbatim: w.headline).font(.pulse(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary).fixedSize(horizontal: false, vertical: true)
                        ForEach(w.wins, id: \.self) { win in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive).font(.pulse(size: 15, weight: .semibold))
                                Text(verbatim: win).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Team summary: do this today").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                            Text(verbatim: w.focus).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Pulse.ai.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        ForEach(w.experts, id: \.role) { e in
                            VStack(alignment: .leading, spacing: 2) {
                                Label(Tr.t(e.role.title), systemImage: e.role.icon)
                                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                                Text(verbatim: e.note).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if let roadmapLine {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("Gym roadmap", systemImage: "map")
                                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                                Text(verbatim: roadmapLine).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        Text("Your own doctor has the final say.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    } else {
                        ProgressView().frame(minHeight: 44)
                    }
                    if let failure { AIFailureBox(failure: failure) }
                    Button { tapped() } label: {
                        HStack(spacing: 8) {
                            if loading { ProgressView().tint(Pulse.onFill) }
                            Text(verbatim: aiOn ? Tr.t("Get AI weekly review") : Tr.t("Turn on AI feedback"))
                                .font(.pulse(size: 17, weight: .semibold))
                        }
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Pulse.ai, in: Capsule())
                    }
                    .disabled(loading || !aiOn)
                    Text(verbatim: aiOn ? Tr.t("Apple Intelligence · on this iPhone") : Tr.t("Rule-based (private, offline)"))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    Text("Estimate, not medical.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.frame(minHeight: 44) } }
        }
        .aiSendSheet(
            isPresented: $showSend,
            detail: Tr.t("Only rounded weekly totals are sent: sleep, steps, water, protein, calories, training minutes, wristband signals. No names, dates or raw logs.")
        ) { Task { await fetch() } }
        .presentationDetents([.large])
        .task { await load() }
    }

    private func load() async {
        let s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
        let r = DailyCoachTemplates.weekly(s, tr: Tr.t)
        rules = r
        weekly = DailyCoachStore.load("weekly") ?? r
        if model.roadmapOn {
            let rs = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
            if !rs.isEmpty { roadmapLine = GymRoadmapTemplates.build(rs, tr: Tr.t).whereYouAre }   // fresh counts, same as Məşq
        }
    }

    private func tapped() {
        failure = nil
        guard aiOn else { return }
        Task { await fetch() }
    }

    private func fetch() async {
        guard aiOn else { return }
        let s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
        guard !s.isEmpty else { failure = AIFailureMapper.map(status: 400, detail: "", tr: Tr.t); return }
        loading = true; failure = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload(task: "weekly"))
            if let m = DailyCoachMessage.fromServerJSON(text, fill: rules) {
                weekly = m
                DailyCoachStore.save(m, "weekly")
            } else { failure = AIFailureMapper.unreadable(tr: Tr.t) }
        } catch is AIQuota.QuotaError {
            failure = AIFailure(kind: .quota, text: AIQuota.shared.calmMessage, code: "quota")
        } catch { failure = AICoachFailure.describe(error) }
    }
}

// MARK: - Wristband: a small status row (device and last sync). Tap for details.

struct WristbandStatusRow: View {
    @State private var showDetail = false
    @State private var showConnect = false

    private struct Line: Identifiable { let id: String; let device: String; let signals: String; let synced: Date }

    private static func label(_ t: BiometricType) -> String? {
        switch t {
        case .sleepHours, .sleepDeep, .sleepREM: return Tr.t("sleep")
        case .restingHR: return Tr.t("heart rate")
        case .steps: return Tr.t("steps")
        case .activeEnergy: return Tr.t("active energy")
        case .respiratoryRate: return Tr.t("breathing")
        case .bloodOxygen: return Tr.t("oxygen")
        case .wristTemp: return Tr.t("wrist temperature")
        default: return nil
        }
    }

    private var lines: [Line] {
        var bySource: [BiometricSource: (names: [String], last: Date)] = [:]
        for (type, o) in BiometricStore.shared.signalOrigins {
            guard o.source != .manual, o.source != .unknown, let name = Self.label(type) else { continue }
            var cur = bySource[o.source] ?? ([], o.lastDate)
            if !cur.names.contains(name) { cur.names.append(name) }
            if o.lastDate > cur.last { cur.last = o.lastDate }
            bySource[o.source] = cur
        }
        return bySource.map { Line(id: $0.key.rawValue, device: $0.key.displayName, signals: $0.value.names.sorted().joined(separator: ", "), synced: $0.value.last) }
            .sorted { $0.device < $1.device }
    }

    private func ago(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }

    var body: some View {
        let ls = lines
        let devices = ls.filter { $0.id != BiometricSource.iPhone.rawValue }
        Button { if devices.isEmpty { showConnect = true } else { showDetail = true } } label: {
            HStack(spacing: 10) {
                Image(systemName: "applewatch").font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(devices.isEmpty ? Pulse.warning : Pulse.positive).frame(width: 24)
                if let first = devices.first {
                    let latest = devices.map { $0.synced }.max() ?? first.synced
                    Text(verbatim: first.device + " · " + Tr.t("synced") + " " + ago(latest))
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                } else {
                    Text("Connect your wristband").font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(devices.isEmpty ? Tr.t("Connect your wristband") : Tr.t("Your wristband"))
        .sheet(isPresented: $showConnect) { ConnectWearableView(biometrics: BiometricStore.shared) }
        .sheet(isPresented: $showDetail) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Your wristband").font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
                        ForEach(ls) { l in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: l.device).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Text(verbatim: l.signals).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                                Text(verbatim: Tr.t("Last sync") + " " + ago(l.synced)).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Pulse.canvasFallback.ignoresSafeArea())
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showDetail = false }.frame(minHeight: 44) } }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

// MARK: - Health header: the invitation (switch off) or the card (switch on)

struct DailyConsultantEntry: View {
    @State private var model = DailyConsultant.shared

    var body: some View {
        Group {
            if model.isOn {
                DailyConsultantStack()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    DailyConsultantSwitch()
                    Text("Off. Nothing is read or sent for this.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
            }
        }
        .onAppear { model.reload() }
    }
}

/// Health feedback and the gym roadmap, each with its own switch.
struct DailyConsultantStack: View {
    @State private var model = DailyConsultant.shared

    var body: some View {
        VStack(spacing: 14) {
            if model.healthOn { DailyCoachCard() }
            if model.roadmapOn { GymRoadmapCard() }
            if !model.healthOn && !model.roadmapOn {
                Text("Both parts are off. Turn them on in Settings, Daily health consultant.")
                    .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
            }
        }
    }
}

// MARK: - What Paya shares

struct DailyCoachSharesSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var roadmapText = ""
    @State private var model = DailyConsultant.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("What Paya shares")
                        .font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: model.modeText(consent: appState.hasConsentedToExternalAI))
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.aiText)
                    if model.aiActive(consent: appState.hasConsentedToExternalAI) {
                        Text("When AI feedback runs, Paya sends exactly this. Numbers are rounded.")
                            .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    } else {
                        Text("You are in rule-based mode, so nothing is sent. If you turn AI feedback on, this is exactly what would be sent.")
                            .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    }
                    Text(verbatim: text.isEmpty ? "…" : text)
                        .font(.pulse(size: 13, weight: .regular, design: .monospaced))
                        .foregroundColor(Pulse.textPrimary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Pulse.ai.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .textSelection(.enabled)
                    if model.roadmapOn {
                        Text("Gym roadmap: standard exercise names and rounded totals only.")
                            .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: roadmapText.isEmpty ? "…" : roadmapText)
                            .font(.pulse(size: 13, weight: .regular, design: .monospaced))
                            .foregroundColor(Pulse.textPrimary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Pulse.ai.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .textSelection(.enabled)
                    }
                    Text("Never sent: your name, email, dates, food names, custom exercise names, notes, photos, your exact weight, raw wristband readings, or the name of any condition.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Estimate, not medical.").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.frame(minHeight: 44) }
            }
        }
        .task {
            let s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
            text = s.previewText()
            let r = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
            roadmapText = r.previewText()
        }
    }
}


// MARK: AI card C helpers (backlog S3)

/// One readiness score per day, kept on the phone for the 7-day line.
enum ReadinessDayStore {
    private static var key: String { "readinessDays_v1_\(ActiveProfile.id?.uuidString ?? "none")" }
    static func save(_ score: Int, on day: Date = Date()) {
        var d = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
        d[DailyCoachStore.dayStamp(day)] = score
        if d.count > 40 { for k in d.keys.sorted().prefix(d.count - 40) { d[k] = nil } }
        UserDefaults.standard.set(d, forKey: key)
    }
    static func last7() -> [Int?] {
        let d = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
        let cal = Calendar.current
        return (0..<7).reversed().map { back in
            cal.date(byAdding: .day, value: -back, to: Date()).flatMap { d[DailyCoachStore.dayStamp($0)] }
        }
    }
}

/// A small 7-point line; missing days break the line, today gets a dot.
struct WeekLine: View {
    let values: [Int?]
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let n = max(values.count, 2)
            let step = g.size.width / CGFloat(n - 1)
            let y: (Int) -> CGFloat = { v in g.size.height * (1 - CGFloat(max(0, min(100, v))) / 100) }
            Path { p in
                var open = false
                for (i, v) in values.enumerated() {
                    guard let v else { open = false; continue }
                    let pt = CGPoint(x: CGFloat(i) * step, y: y(v))
                    if open { p.addLine(to: pt) } else { p.move(to: pt); open = true }
                }
            }
            .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let last = values.last, let v = last {
                Circle().fill(tint).frame(width: 8, height: 8)
                    .position(x: CGFloat(values.count - 1) * step, y: y(v))
            }
        }
    }
}


extension Notification.Name {
    /// Posted when the person pulls the Health screen down (Dec 27).
    static let payaHealthPulledToRefresh = Notification.Name("payaHealthPulledToRefresh")
}
