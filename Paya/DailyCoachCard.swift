import SwiftUI
import SwiftData

// MARK: - Daily health consultant: card, storage, "What Paya shares"
//
// Card order: "Today's feedback" caps label, one headline, up to 2 wins, ONE focus,
// then three tap-to-open rows (Food, Training, Recovery), "Ask a follow-up" (5 preset
// questions, no free chat), "Your week in short", and a quiet footer
// (thumbs, refresh, what is shared, mode, "Estimate, not medical.").
//
// The rule-based note (DailyCoachTemplates) is always built first, so the card is useful
// with AI off, offline, out of allowance or with the server not deployed. AI results are
// cached once per day per profile. The AI runs on its own only for Pro people who allowed
// AI in the explainer; every other AI call goes through `.aiConsentDialog`.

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
    private static func key(_ kind: String) -> String { "dailyCoach_\(kind)_\(pid)" }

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
            flareToday: appState.isFlareDay,
            shareCondition: model.shareCondition,
            cyclePhase: phase)
        return DailyCoachSummary.build(from: raw)
    }
}

// MARK: - The card

struct DailyCoachCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model = DailyConsultant.shared
    @State private var message: DailyCoachMessage?
    @State private var rules: DailyCoachMessage?
    @State private var weekly: DailyCoachMessage?
    @State private var loading = false
    @State private var note: String?
    @State private var open: Set<String> = []
    @State private var thumb = 0
    @State private var showShares = false
    @State private var confirmAI = false
    @State private var pending: Pending = .refresh
    @State private var asked: DailyCoachQuestion?
    @State private var answer: String?

    private enum Pending: Equatable { case refresh, weekly, ask(DailyCoachQuestion) }

    private var aiOn: Bool { model.aiActive(consent: appState.hasConsentedToExternalAI) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Today's feedback", systemImage: "heart.text.square")
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.aiText)
                .textCase(.uppercase)

            if let m = message {
                hero(m)
                row("food", icon: "fork.knife", title: "Food", text: m.nutritionTip)
                row("train", icon: "figure.strengthtraining.traditional", title: "Training", text: m.trainingTip)
                row("rest", icon: "bed.double", title: "Recovery", text: m.recoveryTip)
                Text(verbatim: m.question)
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                followUp
                weeklyRow
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading your numbers…").font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                }
                .frame(minHeight: 44)
            }

            if let note {
                Text(verbatim: note).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            footer
        }
        .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
        .aiQuotaPaywall()
        .aiConsentDialog(
            isPresented: $confirmAI,
            sendTitle: Tr.t("Send a summary to the AI coach?"),
            sendLabel: Tr.t("Send summary"),
            detail: Tr.t("Only rounded totals are sent: sleep, steps, water, protein, calories, training minutes, energy, recovery band. No names, dates or raw logs."),
            onDecline: { fallbackToRules() }
        ) { runPending() }
        .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        .task(id: model.isOn) { await load() }
    }

    // MARK: Hero

    private func hero(_ m: DailyCoachMessage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: m.headline)
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(m.wins, id: \.self) { w in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive).font(.pulse(size: 15, weight: .semibold))
                    Text(verbatim: w).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Your focus today").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                Text(verbatim: m.focus).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pulse.ai.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: Expandable rows

    private func toggle(_ id: String) {
        withAnimation(reduceMotion ? nil : Pulse.Motion.standard) {
            if open.contains(id) { open.remove(id) } else { open.insert(id) }
        }
        Haptics.select()
    }

    private func row(_ id: String, icon: String, title: LocalizedStringKey, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { toggle(id) } label: {
                HStack(spacing: 10) {
                    Image(systemName: icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    Text(title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        .rotationEffect(.degrees(open.contains(id) ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open.contains(id) ? Tr.t("Expanded") : Tr.t("Collapsed"))
            if open.contains(id) {
                Text(verbatim: text).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 34)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
    }

    // MARK: Follow-up (preset questions)

    private var followUp: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { toggle("ask") } label: {
                HStack(spacing: 10) {
                    Image(systemName: "questionmark.bubble").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    Text("Ask a follow-up").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        .rotationEffect(.degrees(open.contains("ask") ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open.contains("ask") {
                ForEach(DailyCoachQuestion.allCases) { q in
                    Button { ask(q) } label: {
                        Text(verbatim: Tr.t(q.title))
                            .font(.pulse(.bodySm)).foregroundColor(Pulse.aiText)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 12)
                            .background(Pulse.ai.opacity(asked == q ? 0.22 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(loading)
                }
                if let answer {
                    Text(verbatim: answer).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
        }
    }

    // MARK: Weekly

    private var weeklyRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { toggle("week"); if open.contains("week") { openWeekly() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "calendar").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    Text("Your week in short").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        .rotationEffect(.degrees(open.contains("week") ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open.contains("week"), let w = weekly {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: w.headline).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    ForEach(w.wins, id: \.self) { Text(verbatim: "• " + $0).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary) }
                    Text(verbatim: w.focus).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: w.nutritionTip).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: w.trainingTip).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: w.recoveryTip).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 34)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Button { setThumb(1) } label: {
                    Image(systemName: thumb == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(thumb == 1 ? Pulse.positive : Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Helpful")
                Button { setThumb(-1) } label: {
                    Image(systemName: thumb == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Not helpful")
                Spacer()
                Button { refresh() } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(loading)
            }
            HStack {
                Text(verbatim: model.modeText(consent: appState.hasConsentedToExternalAI))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button { showShares = true } label: {
                    Text("What Paya shares").font(.pulse(.caption)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
                }
            }
            Text("Estimate, not medical.").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
    }

    private func setThumb(_ v: Int) {
        thumb = (thumb == v) ? 0 : v
        DailyCoachStore.setFeedback(thumb)
        Haptics.select()
    }

    // MARK: Loading

    private func load() async {
        guard model.isOn else { return }
        let s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
        let r = DailyCoachTemplates.daily(s, tr: Tr.t)
        rules = r
        weekly = DailyCoachStore.load("weekly") ?? DailyCoachTemplates.weekly(s, tr: Tr.t)
        if let cached = DailyCoachStore.load("daily"), cached.source == "ai", aiOn { message = cached } else { message = r }
        thumb = DailyCoachStore.feedback()
        // One automatic AI call a day, only for Pro people who allowed AI in the explainer.
        if message?.source != "ai", aiOn, PurchaseManager.shared.isPro, !AIQuota.shared.isFull,
           !s.isEmpty, !DailyCoachStore.autoTriedToday {
            DailyCoachStore.markAutoTried()
            await fetchDaily(s)
        }
    }

    private func refresh() {
        if aiOn { pending = .refresh; confirmAI = true }
        else { Task { await load() } }
    }

    private func openWeekly() {
        guard aiOn, DailyCoachStore.load("weekly") == nil else { return }
        pending = .weekly; confirmAI = true
    }

    private func ask(_ q: DailyCoachQuestion) {
        asked = q
        if aiOn { pending = .ask(q); confirmAI = true }
        else { answer = DailyCoachTemplates.answer(q, message: rules ?? message ?? DailyCoachTemplates.daily(DailyCoachSummary(), tr: Tr.t), tr: Tr.t) }
    }

    private func fallbackToRules() {
        if case .ask(let q) = pending {
            answer = DailyCoachTemplates.answer(q, message: rules ?? message ?? DailyCoachTemplates.daily(DailyCoachSummary(), tr: Tr.t), tr: Tr.t)
        }
    }

    private func runPending() {
        guard aiOn else { fallbackToRules(); return }   // switch is off or AI was withdrawn: no call
        let p = pending
        Task {
            let s = await DailyCoachService.buildSummary(context: modelContext, appState: appState)
            switch p {
            case .refresh: await fetchDaily(s)
            case .weekly: await fetchWeekly(s)
            case .ask(let q): await fetchAnswer(q, s)
            }
        }
    }

    private func friendlyFail() { note = Tr.t("AI is not available right now. Showing your private note.") }

    private func fetchDaily(_ s: DailyCoachSummary) async {
        guard aiOn, !s.isEmpty else { return }
        loading = true; note = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload(task: "daily"))
            if let m = DailyCoachMessage.fromServerJSON(text) {
                message = m
                DailyCoachStore.save(m, "daily")
            } else { friendlyFail() }
        } catch is AIQuota.QuotaError {
            note = AIQuota.shared.calmMessage
        } catch { friendlyFail() }
    }

    private func fetchWeekly(_ s: DailyCoachSummary) async {
        guard aiOn, !s.isEmpty else { return }
        loading = true; note = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload(task: "weekly"))
            if let m = DailyCoachMessage.fromServerJSON(text) {
                weekly = m
                DailyCoachStore.save(m, "weekly")
            } else { friendlyFail() }
        } catch is AIQuota.QuotaError {
            note = AIQuota.shared.calmMessage
        } catch { friendlyFail() }
    }

    private func fetchAnswer(_ q: DailyCoachQuestion, _ s: DailyCoachSummary) async {
        let ruleAnswer = DailyCoachTemplates.answer(q, message: rules ?? DailyCoachTemplates.daily(s, tr: Tr.t), tr: Tr.t)
        guard aiOn, !s.isEmpty else { answer = ruleAnswer; return }
        loading = true; note = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload(task: "followup", question: q.rawValue))
            answer = DailyCoachMessage.answerFromServerJSON(text) ?? ruleAnswer
        } catch is AIQuota.QuotaError {
            note = AIQuota.shared.calmMessage
            answer = ruleAnswer
        } catch {
            friendlyFail()
            answer = ruleAnswer
        }
    }
}

// MARK: - Health header: the invitation (switch off) or the card (switch on)

struct DailyConsultantEntry: View {
    @State private var model = DailyConsultant.shared

    var body: some View {
        Group {
            if model.isOn {
                DailyCoachCard()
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

// MARK: - What Paya shares

struct DailyCoachSharesSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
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
                    Text("Never sent: your name, email, dates, food names, exercise names, notes, photos, your exact weight, or the name of any condition.")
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
        }
    }
}
