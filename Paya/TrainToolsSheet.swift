import SwiftUI

/// "Workout tools": everything that used to hide in a 12-item menu, in three groups.
/// Session-only actions (flare day, discard) are NOT here; they live in the live workout screen.
struct TrainToolsSheet: View {
    enum Tool { case chooseProgram, importProgram, manageDays, tidyDays, undoTidy, library, customize, logPast, journey, checkup, roadmap }

    @Environment(\.dismiss) private var dismiss
    let sessionActive: Bool
    let hasUndoTidy: Bool
    let onPick: (Tool) -> Void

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
                }
                Section(Tr.t("Progress")) {
                    row(.journey, "chart.line.uptrend.xyaxis", Tr.t("My journey"), sub: Tr.t("Your progress over time"), locked: false)
                    row(.checkup, "wand.and.stars", Tr.t("Program Check-up"), sub: Tr.t("Is your plan balanced?"), locked: false)
                    row(.roadmap, "map", Tr.t("Gym roadmap"), sub: Tr.t("What to focus on next"), locked: false)
                }
            }
            .navigationTitle(Tr.t("Workout tools"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
        }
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
