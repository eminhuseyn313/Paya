import SwiftUI

/// "Workout tools": everything that used to hide in a 12-item menu, in three groups.
/// Session-only actions (flare day, discard) are NOT here; they live in the live workout screen.
struct TrainToolsSheet: View {
    enum Tool { case chooseProgram, manageDays, tidyDays, undoTidy, library, customize, logPast, journey, checkup, roadmap }

    @Environment(\.dismiss) private var dismiss
    let sessionActive: Bool
    let hasUndoTidy: Bool
    let onPick: (Tool) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section(Tr.t("Program")) {
                    row(.chooseProgram, "list.clipboard", Tr.t("Choose a Program"), locked: true)
                    row(.manageDays, "calendar.badge.plus", Tr.t("Manage Training Days"), locked: true)
                    row(.tidyDays, "sparkles", Tr.t("Tidy my days"), locked: true)
                    if hasUndoTidy { row(.undoTidy, "arrow.uturn.backward", Tr.t("Undo tidy"), locked: true) }
                }
                Section(Tr.t("Exercises")) {
                    row(.library, "books.vertical", Tr.t("Exercise Library"), locked: false)
                    row(.customize, "slider.horizontal.3", Tr.t("Customize Exercises"), locked: true)
                    row(.logPast, "clock.arrow.circlepath", Tr.t("Log Past Workout"), locked: true)
                }
                Section(Tr.t("Progress")) {
                    row(.journey, "chart.line.uptrend.xyaxis", Tr.t("My journey"), locked: false)
                    row(.checkup, "wand.and.stars", Tr.t("Program Check-up"), locked: false)
                    row(.roadmap, "map", Tr.t("Gym roadmap"), locked: false)
                }
            }
            .navigationTitle(Tr.t("Workout tools"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { dismiss() } }
            }
        }
    }

    private func row(_ tool: Tool, _ icon: String, _ title: String, locked: Bool) -> some View {
        Button {
            Haptics.light()
            onPick(tool)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(Pulse.aiText)
                    .frame(width: 28)
                Text(verbatim: title)
                    .font(.pulse(size: 17))
                    .foregroundColor(Pulse.textPrimary)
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
