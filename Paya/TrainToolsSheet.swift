import SwiftUI

/// "Workout tools": everything that used to hide in a 12-item menu, in three groups.
/// Session-only actions (flare day, discard) are NOT here; they live in the live workout screen.
struct TrainToolsSheet: View {
    enum Tool { case chooseProgram, importProgram, manageDays, tidyDays, undoTidy, library, customize, logPast, journey, checkup, roadmap }

    @Environment(\.dismiss) private var dismiss
    let sessionActive: Bool
    let hasUndoTidy: Bool
    let onPick: (Tool) -> Void
    /// Today's exercises, for the "Train together" tools (backlog wave 3). Empty = none planned.
    var todayPlan: [ExerciseDefinition] = []

    enum Together: String, Identifiable { case sideBySide, sharedTimer, sharePlan, invite, stopwatch; var id: String { rawValue } }
    @State private var together: Together?

    var body: some View {
        NavigationStack {
            List {
                Section(Tr.t("Program")) {
                    row(.chooseProgram, "list.clipboard", Tr.t("Choose a Program"), sub: Tr.t("Pick a ready-made plan"), locked: true)
                    row(.importProgram, "tablecells", NoopL10n.t("Import a program"), sub: NoopL10n.t("From a spreadsheet"), locked: true)   // Noop D18
                    row(.manageDays, "calendar.badge.plus", Tr.t("Manage Training Days"), sub: Tr.t("Choose which days you train"), locked: true)
                    row(.tidyDays, "sparkles", Tr.t("Tidy my days"), sub: Tr.t("Clean up days: remove the empty ones"), locked: true)
                    if hasUndoTidy { row(.undoTidy, "arrow.uturn.backward", Tr.t("Undo tidy"), sub: Tr.t("Bring back the days you removed"), locked: true) }
                }
                Section(Tr.t("Exercises")) {
                    row(.library, "books.vertical", Tr.t("Exercise Library"), sub: Tr.t("Browse and search every exercise"), locked: false)
                    row(.customize, "slider.horizontal.3", Tr.t("Customize Exercises"), sub: Tr.t("Swap or edit exercises in your plan"), locked: true)
                    row(.logPast, "clock.arrow.circlepath", Tr.t("Log Past Workout"), sub: Tr.t("Add a workout you forgot to log"), locked: true)
                    togetherRow(.stopwatch, "stopwatch", W3.t("Stopwatch"), sub: W3.t("For timed sets, with laps"))   // wave 5 · 4B
                }
                Section(W3.t("Train together")) {   // backlog wave 3 · 1B, 2B, 6A
                    togetherRow(.sideBySide, "person.2.fill", W3.t("Partner on one phone"), sub: W3.t("Side by side, one rest timer"))
                        .disabled(sessionActive)
                        .opacity(sessionActive ? 0.4 : 1)
                    togetherRow(.sharedTimer, "dot.radiowaves.left.and.right", W3.t("Shared timer"), sub: W3.t("Two phones, one workout"))
                    togetherRow(.sharePlan, "qrcode", W3.t("Share my plan"), sub: W3.t("Link and QR for a friend"))
                    togetherRow(.invite, "gift.fill", W3.t("Invite friends"),
                               // Jan 2 2027 (Emin's pick 12A): the Pro reward only while paid Pro is on.
                               sub: PublicFeatureGate.showsInviteReward(paidProEnabled: PurchaseManager.paidProEnabled)
                                   ? W3.t("1, 3 and 5 friends unlock Pro") : NCopy.t("Bring a friend into your crew", "Dostunu komandana gətir"))   // wave 4 · 3A
                }
                Section(Tr.t("Progress")) {
                    row(.journey, "chart.line.uptrend.xyaxis", Tr.t("My journey"), sub: Tr.t("Your progress over time"), locked: false)
                    row(.checkup, "wand.and.stars", Tr.t("Program Check-up"), sub: Tr.t("Is your plan balanced?"), locked: false)
                    row(.roadmap, "map", Tr.t("Gym roadmap"), sub: Tr.t("What to focus on next"), locked: false)
                }
            }
            .fullScreenCover(item: $together) { t in
                switch t {
                case .sideBySide: PartnerSideBySideView(plan: todayPlan)
                case .sharedTimer: DuoTimerView(exerciseNames: todayPlan.map(\.name), setTargets: todayPlan.map(\.sets))
                case .sharePlan: PlanShareSheet()
                case .invite: InviteRewardSheet()
                case .stopwatch: StopwatchSheet()
                }
            }
            .navigationTitle(Tr.t("Workout tools"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
        }
    }

    private func togetherRow(_ t: Together, _ icon: String, _ title: String, sub: String) -> some View {
        Button {
            Haptics.light()
            together = t
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(Pulse.aiText)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(.pulse(size: 17)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ tool: Tool, _ icon: String, _ title: String, sub: String, locked: Bool) -> some View {
        Button {
            Haptics.light()
            onPick(tool)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(Pulse.aiText)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.pulse(size: 17))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: sub)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(locked && sessionActive)
        .opacity(locked && sessionActive ? 0.4 : 1)
    }
}
