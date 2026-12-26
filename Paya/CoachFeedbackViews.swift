import SwiftUI

// MARK: - Coaching comments: UI pieces
//
// CoachLineView      one short line (+ optional detail) in the dock; never blocks, auto-fades
// CoachSummaryCard   compact end-of-exercise card above the live exercise; dismissible
// CoachNotesSection  "Coach notes" list inside the finished-session summary
// CoachSettingsRows  Settings: on/off + level

private func coachTint(_ tone: CoachFeedbackEngine.Tone) -> Color {
    switch tone {
    case .positive: return Pulse.positive
    case .neutral: return Pulse.hydration
    case .caution: return Pulse.warning
    }
}

private func coachIcon(_ tone: CoachFeedbackEngine.Tone) -> String {
    switch tone {
    case .positive: return "arrow.up.right.circle.fill"
    case .neutral: return "text.bubble.fill"
    case .caution: return "exclamationmark.circle.fill"
    }
}

struct CoachLineView: View {
    var vm: TrainViewModel
    /// Optional cue shown in the same slot once the comment has faded (rest card only).
    var tip: String? = nil

    // Dec 25: the three rows are separate builders so the compiler type-checks small pieces
    // (this body took 0.76 s to type-check as one expression).
    var body: some View {
        Group {
            if LiveSetCueSettings.isEnabled, let key = WatchSessionManager.shared.liveCueKey,
               let cue = LiveCueText.make(key) {
                cueRow(cue)
            } else if CoachSettings.isEnabled, let banner = vm.coachBanner {
                bannerRow(banner.comment)
            } else if let tip, CoachSettings.isEnabled {
                tipRow(tip)
            }
        }
        .animation(.easeOut(duration: 0.25), value: vm.coachBanner)
        .animation(.easeOut(duration: 0.25), value: WatchSessionManager.shared.liveCueKey)
    }

    @ViewBuilder
    private func cueRow(_ cue: (text: String, icon: String, tint: Color)) -> some View {
        HStack(spacing: 8) {
            Image(systemName: cue.icon)
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(cue.tint)
            Text(verbatim: cue.text)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(cue.tint.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func bannerRow(_ c: CoachFeedbackEngine.Comment) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: coachIcon(c.tone))
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(coachTint(c.tone))
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: c.text)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let d = c.detail {
                    Text(verbatim: d)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(coachTint(c.tone).opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func tipRow(_ tip: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "lightbulb.fill")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            Text(verbatim: tip)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .transition(.opacity)
    }
}

struct CoachSummaryCard: View {
    let summary: CoachFeedbackEngine.Summary
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                Text(verbatim: summary.exerciseName)
                    .font(.pulse(size: 14, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Dismiss")
                .padding(.trailing, -10)
            }
            .padding(.bottom, -10)

            Text(verbatim: summary.verdict)
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(coachTint(summary.tone))
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: summary.setsLine)
                if let v = summary.volumeLine { Text(verbatim: v) }
                if let b = summary.bestLine { Text(verbatim: b) }
            }
            .font(.pulse(.caption))
            .foregroundColor(Pulse.textSecondary)

            if let n = summary.nextTime {
                Text(verbatim: n)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Pulse.ink.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(coachTint(summary.tone).opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// Finished-session list: the top 3 notes per exercise. Hidden when there are none.
struct CoachNotesSection: View {
    let sessionId: UUID
    @State private var notes: [CoachExerciseNotes] = []

    var body: some View {
        Group {
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "text.bubble.fill").foregroundColor(Pulse.positive).font(.pulse(.bodySm))
                        Text("Coach notes").font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    }
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, ex in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: ex.exercise)
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textPrimary)
                            ForEach(Array(ex.lines.enumerated()), id: \.offset) { _, line in
                                HStack(alignment: .top, spacing: 6) {
                                    Circle()
                                        .fill(coachTint(CoachFeedbackEngine.Tone(rawValue: line.tone) ?? .neutral))
                                        .frame(width: 6, height: 6)
                                        .padding(.top, 6)
                                    Text(verbatim: line.text)
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    Text("Based only on what you logged. Not medical advice.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .payaCard(padding: 14)
            } else {
                // A 1 pt placeholder so the loading below runs: an empty Group never appears.
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .onAppear { notes = CoachNotesStore.load(sessionId: sessionId) }
    }
}

struct CoachSettingsRows: View {
    @State private var isOn = CoachSettings.isEnabled
    @State private var level = CoachSettings.level

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Coaching comments")
                Text("A short comment after each set and a recap after each exercise, from what you log. No watch needed. Not medical advice.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .onChange(of: isOn) { _, v in CoachSettings.isEnabled = v }
        if isOn {
            Picker("Coaching detail", selection: $level) {
                Text("Beginner").tag(CoachLevel.beginner)
                Text("Standard").tag(CoachLevel.standard)
                Text("Detailed").tag(CoachLevel.detailed)
            }
            .onChange(of: level) { _, v in CoachSettings.level = v }
            Text("Beginner and Simple mode keep it plain. Detailed adds the method behind each comment.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
        }
    }
}


/// Phone-side wording for in-set cues the watch detects from wrist motion (suggestions, not a form check).
enum LiveCueText {
    static func make(_ key: String) -> (text: String, icon: String, tint: Color)? {
        switch key {
        case "target": return (Tr.t("Target reps reached"), "checkmark.circle.fill", Pulse.positive)
        case "limit": return (Tr.t("About 1–2 reps left"), "gauge.with.dots.needle.67percent", Pulse.warning)
        case "fast": return (Tr.t("Reps are quick · slow the lowering"), "tortoise.fill", Pulse.warning)
        case "push": return (Tr.t("Looks easy · one more rep?"), "plus.circle.fill", Pulse.positive)
        case "range": return (Tr.t("Range is shrinking · full reps"), "arrow.up.and.down", Pulse.warning)
        case "uneven": return (Tr.t("Uneven tempo · keep it steady"), "waveform.path", Pulse.warning)
        case "steady": return (Tr.t("Smooth, steady tempo"), "checkmark.seal.fill", Pulse.positive)
        default: return nil
        }
    }
}
