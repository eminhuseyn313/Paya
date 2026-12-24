import SwiftUI
import SwiftData

// MARK: - AI Training Coach
// Reads plateau flags, weekly volume-landmark zones, and deload status —
// all already computed elsewhere in the app — and asks AI to turn that into
// a short, specific recommendation. Rebuilding the program itself runs back
// through TrainingScienceEngine/ProgramAssembler (see TrainingCoachEngine),
// not through anything the AI writes directly.

struct TrainingCoachCard: View {
    var profile: PersonProfile
    var onOpen: () -> Void

    var body: some View {
        Button(action: { TrainingCoachEngine.dropStaleLanguage(profile); onOpen() }) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Pulse.hydration.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: "brain.head.profile")
                        .foregroundColor(Pulse.hydration)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.cachedCoachRecommendation == nil ? Tr.t("Get an AI training review") : Tr.t("Your training review"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(profile.cachedCoachRecommendation == nil
                         ? Tr.t("Reads your plateaus, volume, and recovery to recommend what to change")
                         : Tr.t("Tap to review or regenerate"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }
}

struct TrainingCoachView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var profile: PersonProfile
    var onProgramRebuilt: () -> Void

    @State private var isGenerating = false
    @State private var errorText: String? = nil
    @State private var isRebuilding = false
    @State private var rebuiltMessage: String? = nil
    @State private var didRebuild = false

    private var suggestedMuscle: MusclePriority? {
        let pid = ActiveProfile.id
        let weekAgo = Calendar.current.date(byAdding: .day, value: -35, to: .now) ?? .now
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.isCompleted == true && $0.date >= weekAgo && $0.profileId == pid }
        )
        let sessions = (try? modelContext.fetch(descriptor)) ?? []
        return TrainingCoachEngine.suggestedPriorityMuscle(sessions: sessions)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if profile.cachedCoachRecommendation == nil && !isGenerating {
                        VStack(spacing: 10) {
                            Image(systemName: "brain.head.profile")
                                .font(.pulse(size: 36))
                                .foregroundColor(Pulse.hydration)
                            Text("Reads your stalled lifts, weekly volume per muscle, and deload status — grounded in the same data driving the rest of the app.")
                                .font(.pulse(.bodySm))
                                .foregroundColor(Pulse.textTertiary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 30)

                        Button {
                            Task { await generate() }
                        } label: {
                            Text("Review my training")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Pulse.hydration)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .padding(.top, 8)
                    } else if isGenerating {
                        VStack(spacing: 12) {
                            SwiftUI.ProgressView()
                            Text("Reviewing your recent training…")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        .padding(.top, 60)
                    } else if let recommendation = profile.cachedCoachRecommendation {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "brain.head.profile")
                                    .foregroundColor(Pulse.hydration)
                                Text("Training review")
                                    .font(.subheadline.weight(.bold))
                            }
                            ClippedAIText(text: recommendation, size: 15)
                        }
                        .payaCard(padding: 14)

                        if let suggestedMuscle {
                            rebuildCard(target: suggestedMuscle)
                        }

                        if let rebuiltMessage {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(Pulse.positive)
                                Text(rebuiltMessage)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.positive)
                            }

                            Button {
                                dismiss()
                            } label: {
                                Text("Done")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(Pulse.onFill)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Pulse.positive)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .padding(.top, 4)
                        }

                        Button {
                            Task { await generate() }
                        } label: {
                            Text("Regenerate")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.hydrationText)
                        }
                        .padding(.top, 4)
                    }

                    if let errorText {
                        Text(errorText)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.criticalText)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                    }

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .navigationTitle("AI Training Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onDisappear {
                if didRebuild { onProgramRebuilt() }
            }
        }
    }

    private func rebuildCard(target: MusclePriority) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .foregroundColor(Pulse.warning)
                Text("\(target.displayName) is under your minimum effective weekly volume")
                    .font(.pulse(.caption))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: NCopy.f("Rebuilding adds a %@ focus day to your program. Your history and records stay as they are.", "Yenidən qurmaq proqramına %@ günü əlavə edir. Tarixçən və rekordların dəyişmir.", target.displayName.lowercased()))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                rebuild(target: target)
            } label: {
                if isRebuilding {
                    SwiftUI.ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                } else {
                    Text(verbatim: NCopy.f("Rebuild program with %@ focus", "Proqramı %@ üçün yenidən qur", target.displayName))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Pulse.warning)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .disabled(isRebuilding)
        }
        .padding(14)
        .background(Pulse.warning.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Pulse.warning.opacity(0.2), lineWidth: 1))
    }

    private func generate() async {
        isGenerating = true
        errorText = nil
        let result = await TrainingCoachEngine.generateRecommendation(
            profile: profile, context: modelContext, apiKey: appState.anthropicAPIKey
        )
        if result == nil {
            errorText = AIService.shared.lastError ?? Tr.t("Couldn't generate a recommendation right now.")
        }
        try? modelContext.save()
        isGenerating = false
    }

    private func rebuild(target: MusclePriority) {
        isRebuilding = true
        TrainingCoachEngine.rebuildProgram(profile: profile, context: modelContext, priorityMuscle: target)
        try? modelContext.save()
        isRebuilding = false
        rebuiltMessage = Tr.f("Program rebuilt with %@ focus.", target.displayName)
        didRebuild = true
        Haptics.success()
    }
}
