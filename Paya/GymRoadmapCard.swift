import SwiftUI
import SwiftData

// MARK: - Gym roadmap card
//
// "Where you are", wins, 3 priorities for the next 2 weeks, a 4 to 12 week roadmap with
// milestones, and one "Today in the gym" note tied to today's recovery (wristband signals
// included). v1 is ADVICE ONLY: nothing changes in the program by itself; each priority says
// exactly what to change (add a set, swap an exercise, change the rep range, rest).
//
// The rule-based roadmap (GymRoadmapTemplates) is always computed on the phone, so the card
// works with AI off, offline or out of allowance. AI runs once a week on its own only for Pro
// people who allowed AI in the explainer (and have the consultant on). Refresh goes through
// the shared send sheet (AISendSheet) and AIQuota.

enum GymRoadmapStore {
    private struct Stored: Codable { var stamp: String; var message: GymRoadmapMessage }
    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static var key: String { "gymRoadmap_\(pid)" }

    /// Week + app build, so old wording is dropped after an update.
    private static var stamp: String {
        DailyCoachStore.weekStamp() + "|" + ((Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "")
    }

    /// This week's AI roadmap, if any.
    static func load() -> GymRoadmapMessage? {
        guard let s = UserDefaults.standard.string(forKey: key), let data = s.data(using: .utf8),
              let st = try? JSONDecoder().decode(Stored.self, from: data), st.stamp == Self.stamp else { return nil }
        return st.message
    }
    static func save(_ m: GymRoadmapMessage) {
        guard let data = try? JSONEncoder().encode(Stored(stamp: Self.stamp, message: m)),
              let s = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(s, forKey: key)
    }
    static var autoTriedThisWeek: Bool { UserDefaults.standard.string(forKey: "gymRoadmapTried_\(pid)") == DailyCoachStore.weekStamp() }
    static func markAutoTried() { UserDefaults.standard.set(DailyCoachStore.weekStamp(), forKey: "gymRoadmapTried_\(pid)") }
}

@MainActor
enum GymRoadmapService {
    static func buildSummary(context: ModelContext, appState: AppState) async -> RoadmapSummary {
        let (band, wearable) = await DailyCoachService.localSignals(context: context)
        let raw = RoadmapGather.raw(
            context: context,
            profile: ProfileStore.current(context: context),
            goal: appState.profile.goal,
            wearable: wearable,
            recoveryBand: band)
        return RoadmapSummary.build(from: raw)
    }
}

struct GymRoadmapCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model = DailyConsultant.shared
    @State private var message: GymRoadmapMessage?
    @State private var rules: GymRoadmapMessage?
    @State private var loading = false
    @State private var failure: AIFailure?
    @State private var showPhases = false
    @State private var openPriority: Int?
    @State private var showSend = false
    @State private var showShares = false
    @State private var showExplainer = false
    @State private var appliedNote: String? = nil

    private var aiOn: Bool { model.roadmapOn && model.aiActive(consent: appState.hasConsentedToExternalAI) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Gym roadmap", systemImage: "map")
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.aiText)
                .textCase(.uppercase)

            if let m = message {
                summary(m)
                heroButton
                Text(verbatim: statusText)
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let failure { AIFailureBox(failure: failure) }
                priorities(m)
                phasesGroup(m)
                HStack {
                    Text("Advice only. You decide what to change. Estimate, not medical.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if aiOn {
                        Button { showShares = true } label: {
                            Text("What Paya shares").font(.pulse(.caption)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
                        }
                    }
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading your training…").font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                }
                .frame(minHeight: 44)
            }
        }
        .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
        .accessibilityElement(children: .contain)
        .aiQuotaPaywall()
        .aiSendSheet(
            isPresented: $showSend,
            detail: Tr.t("Only rounded training totals are sent: gym days, sets per muscle, estimated best lifts of standard exercises, deload status, recovery level. No names, dates or notes.")
        ) { Task { await fetchAI() } }
        .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        .sheet(isPresented: $showExplainer) { DailyConsultantExplainerSheet() }
        .task { await load() }
    }

    // MARK: Summary and hero

    private func summary(_ m: GymRoadmapMessage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Where you are").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                Text(verbatim: m.whereYouAre).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(m.wins, id: \.self) { w in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive).font(.pulse(size: 15, weight: .semibold))
                    Text(verbatim: w).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Today in the gym").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                Text(verbatim: appState.todayState.call.sentence).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pulse.ai.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)
        }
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
    }

    private var heroTitle: String {
        if loading { return Tr.t("Asking your experts…") }
        if !aiOn { return Tr.t("Turn on AI feedback") }
        return message?.source == "ai" ? Tr.t("Refresh AI roadmap") : Tr.t("Get AI roadmap now")
    }

    private var statusText: String {
        guard aiOn else { return Tr.t("Rule-based (private, offline)") }
        return Tr.t("Apple Intelligence · on this iPhone")
    }

    private func heroTapped() {
        Haptics.select()
        failure = nil
        guard aiOn else { showExplainer = true; return }
        Task { await fetchAI() }
    }

    // MARK: Priorities (tap one to read it; one open at a time)

    /// A "lighter week" priority never sits next to a "train as planned" verdict.
    private func visiblePriorities(_ m: GymRoadmapMessage) -> [GymRoadmapPriority] {
        let t = appState.todayState
        let upbeat = t.call == .push || t.call == .asPlanned
        return m.priorities.filter { !($0.kind == "rest" && upbeat && !t.deloadDue && !t.deloadActive) }
    }

    private func priorities(_ m: GymRoadmapMessage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your 3 priorities for the next 2 weeks").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                .padding(.bottom, 2)
            ForEach(Array(visiblePriorities(m).enumerated()), id: \.offset) { i, p in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { openPriority = (openPriority == i) ? nil : i }
                        Haptics.select()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: icon(p.kind)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                            Text(verbatim: p.title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: openPriority == i ? "minus" : "plus").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(openPriority == i ? Tr.t("Expanded") : Tr.t("Collapsed"))
                    if openPriority == i {
                        Text(verbatim: p.detail).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 34).padding(.bottom, 6)
                        if RoadmapApply.canApply(p) {
                            HStack(spacing: 12) {
                                Button {
                                    if let r = RoadmapApply.apply(p, context: modelContext) {
                                        appliedNote = Tr.f("Applied to: %@", r.summary); Haptics.light()
                                    } else { appliedNote = Tr.t("Nothing to change in your plan") }
                                } label: {
                                    Text(Tr.t("Apply to my plan")).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.onFill)
                                        .padding(.horizontal, 16).frame(minHeight: 44).background(Pulse.ai, in: Capsule())
                                }
                                if RoadmapApply.hasUndo {
                                    Button(Tr.t("Undo")) { RoadmapApply.undo(context: modelContext); appliedNote = Tr.t("Undone") }
                                        .font(.pulse(size: 15, weight: .semibold)).frame(minHeight: 44)
                                }
                            }
                            .padding(.leading, 34)
                            if let n = appliedNote { Text(verbatim: n).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).padding(.leading, 34) }
                        }
                    }
                }
            }
        }
    }

    private func phasesGroup(_ m: GymRoadmapMessage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { showPhases.toggle() }
                Haptics.select()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "flag.checkered").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    Text("Your roadmap").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        .rotationEffect(.degrees(showPhases ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showPhases ? Tr.t("Expanded") : Tr.t("Collapsed"))
            if showPhases {
                ForEach(Array(m.phases.enumerated()), id: \.offset) { _, ph in
                    HStack(alignment: .top, spacing: 10) {
                        Text(verbatim: weeksLabel(ph))
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                            .frame(width: 84, alignment: .leading)
                        Text(verbatim: ph.milestone).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func weeksLabel(_ p: GymRoadmapPhase) -> String {
        p.fromWeek == p.toWeek ? Tr.f("Week %lld", p.fromWeek) : Tr.f("Weeks %lld-%lld", p.fromWeek, p.toWeek)
    }

    private func icon(_ kind: String) -> String {
        switch kind {
        case "add_set": return "plus.circle"
        case "remove_set": return "minus.circle"
        case "swap_exercise": return "arrow.triangle.2.circlepath"
        case "rep_range": return "number.circle"
        case "rest": return "bed.double"
        case "frequency": return "calendar"
        default: return "checkmark.circle"
        }
    }

    // MARK: Loading

    private func load() async {
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        let r = GymRoadmapTemplates.build(s, tr: Tr.t)
        rules = r
        if aiOn, var cached = GymRoadmapStore.load() {
            // "Harada olduğunuz" counts (days a week, lifts going up) always come from today's data, so the
            // cached weekly AI text never shows an older 4/8 next to Məşq's fresh 3/8.
            cached.whereYouAre = r.whereYouAre
            message = cached
        } else { message = r }
        // Once a week, on its own: only when the automatic switch is on, for Pro people, signed in.
        if message?.source != "ai", aiOn, model.autoDaily, !s.isEmpty, !GymRoadmapStore.autoTriedThisWeek {
            GymRoadmapStore.markAutoTried()
            await fetchAI()
        }
    }

    private func fetchAI() async {
        guard aiOn else { return }          // switch off or AI withdrawn: no call
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        guard !s.isEmpty else { failure = AIFailureMapper.map(status: 400, detail: "", tr: Tr.t); return }
        loading = true; failure = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload())
            if let m = GymRoadmapMessage.fromServerJSON(text, fill: rules) {
                message = m
                GymRoadmapStore.save(m)
            } else { failure = AIFailureMapper.unreadable(tr: Tr.t) }
        } catch is AIQuota.QuotaError {
            failure = AIFailure(kind: .quota, text: AIQuota.shared.calmMessage, code: "quota")
        } catch {
            failure = AICoachFailure.describe(error)
        }
    }
}

// MARK: - Train tab: a sheet with the roadmap

struct GymRoadmapSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                GymRoadmapCard().padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Gym roadmap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.frame(minHeight: 44) }
            }
        }
    }
}
