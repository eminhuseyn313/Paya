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
// `.aiConsentDialog` and AIQuota.

enum GymRoadmapStore {
    private struct Stored: Codable { var stamp: String; var message: GymRoadmapMessage }
    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static var key: String { "gymRoadmap_\(pid)" }

    /// This week's AI roadmap, if any.
    static func load() -> GymRoadmapMessage? {
        guard let s = UserDefaults.standard.string(forKey: key), let data = s.data(using: .utf8),
              let st = try? JSONDecoder().decode(Stored.self, from: data), st.stamp == DailyCoachStore.weekStamp() else { return nil }
        return st.message
    }
    static func save(_ m: GymRoadmapMessage) {
        guard let data = try? JSONEncoder().encode(Stored(stamp: DailyCoachStore.weekStamp(), message: m)),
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
    @State private var note: String?
    @State private var showPhases = false
    @State private var confirmAI = false
    @State private var showShares = false

    private var aiOn: Bool { model.roadmapOn && model.aiActive(consent: appState.hasConsentedToExternalAI) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Gym roadmap", systemImage: "map")
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.aiText)
                .textCase(.uppercase)

            if let m = message {
                content(m)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading your training…").font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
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
            detail: Tr.t("Only rounded training totals are sent: gym days, sets per muscle, estimated best lifts of standard exercises, deload status, recovery level. No names, dates or notes.")
        ) { Task { await fetchAI(force: true) } }
        .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        .task { await load() }
    }

    // MARK: Content

    private func content(_ m: GymRoadmapMessage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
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
                Text(verbatim: m.today).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pulse.ai.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text("Your 3 priorities for the next 2 weeks").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
            ForEach(Array(m.priorities.enumerated()), id: \.offset) { i, p in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon(p.kind)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: p.title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: p.detail).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }

            Button {
                withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { showPhases.toggle() }
                Haptics.select()
            } label: {
                HStack {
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

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: aiOn ? Tr.t("AI feedback") : Tr.t("Rule-based (private, offline)"))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button { refresh() } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(loading)
            }
            if !model.isOn {
                Text("Turn on the Daily health consultant in Settings to add AI advice.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("Advice only. You decide what to change. Estimate, not medical.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if aiOn {
                    Button { showShares = true } label: {
                        Text("What Paya shares").font(.pulse(.caption)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
                    }
                }
            }
        }
    }

    // MARK: Loading

    private func load() async {
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        let r = GymRoadmapTemplates.build(s, tr: Tr.t)
        rules = r
        if aiOn, let cached = GymRoadmapStore.load() { message = cached } else { message = r }
        // Once a week, on its own: only Pro people who allowed AI, with allowance left.
        if message?.source != "ai", aiOn, PurchaseManager.shared.isPro, !AIQuota.shared.isFull,
           !s.isEmpty, !GymRoadmapStore.autoTriedThisWeek {
            GymRoadmapStore.markAutoTried()
            await fetchAI(force: false)
        }
    }

    private func refresh() {
        if aiOn { confirmAI = true } else { Task { await load() } }
    }

    private func fetchAI(force: Bool) async {
        guard aiOn else { return }          // switch off or AI withdrawn: no call
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        guard !s.isEmpty else { return }
        loading = true; note = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload())
            if let m = GymRoadmapMessage.fromServerJSON(text) {
                message = m
                GymRoadmapStore.save(m)
            } else { note = Tr.t("AI is not available right now. Showing your private note.") }
        } catch is AIQuota.QuotaError {
            note = AIQuota.shared.calmMessage
        } catch {
            note = Tr.t("AI is not available right now. Showing your private note.")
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
