import SwiftUI
import SwiftData

// MARK: - Training Block Card
// Sits alongside DeloadCard — deload manages the mesocycle (weeks),
// this manages the block (mesocycles). Shows where you are in a typical
// 8-12 week block and, once it's run its course, offers to rotate into
// the complementary goal using the same rebuild pipeline the AI Training
// Coach uses (deterministic ProgramAssembler regeneration, not a freehand
// AI-invented program).

struct TrainingBlockCard: View {
    var profile: PersonProfile
    var onRebuilt: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var status: PeriodizationEngine.BlockStatus? = nil
    @State private var isRebuilding = false
    @State private var loaded = false

    var body: some View {
        // Dec 26 (Emin: "Bu məşq bloku boş səhifədir"): the root was an empty Group until `status`
        // was set, and .onAppear on an empty Group never fires, so the sheet stayed blank forever.
        // A VStack always exists, so it loads; if there is still nothing, say why in one line.
        VStack(alignment: .leading, spacing: 0) {
            if let status {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "calendar.badge.clock")
                            .foregroundColor(Pulse.ai)
                        Text("Training Block")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("Week \(status.weeksInBlock)")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Pulse.surfaceElevatedFallback)
                                .frame(height: 6)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(status.isPhaseChangeDue ? Pulse.warning : Pulse.ai)
                                .frame(width: geo.size.width * min(1.0, Double(status.weeksInBlock) / Double(PeriodizationEngine.suggestedBlockWeeks)), height: 6)
                        }
                    }
                    .frame(height: 6)

                    Text(status.rationale)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)

                    if status.isPhaseChangeDue {
                        Button {
                            rebuild(to: status.suggestedNextGoal)
                        } label: {
                            if isRebuilding {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            } else {
                                Text("Switch to a \(status.suggestedNextGoal.displayName) block")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.onFill)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(Pulse.warning)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .disabled(isRebuilding)
                    }
                }
                .payaCard(padding: 12)
            } else if loaded {
                Text(NCopy.t("Log a few workouts with a plan and your block (week and next phase) shows here.",
                             "Planla bir neçə məşq qeyd et, blokun (həftə və növbəti mərhələ) burada görünəcək."))
                    .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .payaCard(padding: 12)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { reload() }
    }

    private func reload() {
        status = PeriodizationEngine.evaluate(profile: profile, context: modelContext)
        loaded = true
    }

    private func rebuild(to newGoal: TrainingGoal) {
        isRebuilding = true
        profile.goalRaw = newGoal.rawValue
        TrainingCoachEngine.rebuildProgram(profile: profile, context: modelContext, priorityMuscle: profile.priorityMuscle)
        try? modelContext.save()
        // Decision Y1 (Dec 24, my suggested A): the goal is one value; the roadmap and Profil read the same one.
        if profile.id == ActiveProfile.id { appState.syncFromPersonProfile(profile) }
        isRebuilding = false
        reload()
        onRebuilt()
        Haptics.success()
    }
}
