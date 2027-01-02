import SwiftUI
import SwiftData

struct DailyCheckInView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var onDone: () -> Void = {}

    @State private var soreness: Int? = nil
    @State private var energy: Int? = nil
    @State private var sleep: Int? = nil
    @State private var stress: Int? = nil
    /// Morning stiffness minutes (bucket midpoint), nil = not answered.
    @State private var stiffnessMin: Int? = nil
    @State private var selectedTags: Set<String> = []
    @State private var selectedBehaviors: Set<String> = []
    @State private var didSave = false

    @State private var hasAppeared = false

    var body: some View {
        NavigationStack {
            ZStack {
                // Atmospheric background
                Pulse.canvasFallback.ignoresSafeArea()
                BreathingOrb(color: Pulse.recovery, size: 240)
                    .offset(y: -280)
                    .opacity(0.35)

                ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {

                    // MARK: - Header
                    VStack(spacing: 10) {
                        Text(Tr.t("How are you feeling today?"))
                            .font(.pulse(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.center)
                        Text(Tr.t("10 seconds · sharpens today's plan"))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    .padding(.top, 16)
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 15)
                    .animation(.easeOut(duration: 0.6).delay(0.1), value: hasAppeared)

                    // MARK: - Body
                    MoodRow(
                        title: Tr.t("Body"),
                        subtitle: Tr.t("How does your body feel?"),
                        value: $soreness,
                        options: [
                            (1, "😣", "Very sore"),
                            (2, "😕", "Sore"),
                            (3, "😐", "Tense"),
                            (4, "🙂", "Good"),
                            (5, "💪", "Fresh")
                        ]
                    )

                    // MARK: - Energy
                    MoodRow(
                        title: Tr.t("Energy"),
                        subtitle: Tr.t("How's your energy right now?"),
                        value: $energy,
                        options: [
                            (1, "🪫", "Drained"),
                            (2, "😴", "Low"),
                            (3, "⚡", "Normal"),
                            (4, "🔋", "Good"),
                            (5, "🚀", "Very high")
                        ]
                    )

                    // MARK: - Sleep
                    MoodRow(
                        title: Tr.t("Sleep"),
                        subtitle: Tr.t("How'd you sleep?"),
                        value: $sleep,
                        options: [
                            (1, "💀", "Very poor"),
                            (2, "😩", "Poor"),
                            (3, "😶", "Normal"),
                            (4, "😊", "Good"),
                            (5, "😴", "Excellent")
                        ]
                    )

                    // MARK: - Stress
                    MoodRow(
                        title: Tr.t("Stress"),
                        subtitle: Tr.t("Mental load today?"),
                        value: $stress,
                        options: [
                            (5, "🤯", "Very high"),
                            (4, "😤", "High"),
                            (3, "😐", "Normal"),
                            (2, "😌", "Low"),
                            (1, "🧘", "None")
                        ]
                    )

                    // MARK: - Morning stiffness (Jan 2 2027: an arthritis sign, so only with condition tracking on)
                    if ConditionGate.isOnNow {
                        StiffnessRow(value: $stiffnessMin)
                    }

                    // MARK: - Behavior Tags
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "tag.fill")
                                .foregroundColor(Pulse.ai)
                                .font(.pulse(.caption))
                            Text("Yesterday's behaviors")
                                .font(.pulse(size: 15, weight: .semibold))
                            Spacer()
                            if !selectedBehaviors.isEmpty {
                                Text(verbatim: Tr.f("%lld tagged", selectedBehaviors.count))
                                    .font(.pulse(size: 13))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }

                        Text("What did you do yesterday? This helps Paya learn what helps your recovery.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)

                        FlowLayout(spacing: 6) {
                            ForEach(BehaviorTags.all) { tag in
                                let isOn = selectedBehaviors.contains(tag.id)
                                Button {
                                    if isOn { selectedBehaviors.remove(tag.id) }
                                    else { selectedBehaviors.insert(tag.id) }
                                    Haptics.light()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: tag.icon)
                                            .font(.pulse(.caption))
                                        Text(tag.label)
                                            .font(.pulse(.caption))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(isOn ? Color(hex: tag.colorHex).opacity(0.2) : Pulse.surfaceElevatedFallback)
                                    .foregroundStyle(isOn ? Color(hex: tag.colorHex) : .primary)
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(isOn ? Color(hex: tag.colorHex).opacity(0.5) : .clear, lineWidth: 1)
                                    )

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                                .buttonStyle(PulsePress())
                            }
                        }
                    }
                    .payaCard(padding: 14)

                    // MARK: - Flags
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Anything to flag?")
                            .font(.pulse(size: 15, weight: .semibold))

                        FlowLayout(spacing: 6) {
                            ForEach(flagOptions, id: \.id) { flag in
                                let isOn = selectedTags.contains(flag.id)
                                Button {
                                    if isOn { selectedTags.remove(flag.id) }
                                    else { selectedTags.insert(flag.id) }
                                    Haptics.light()
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(flag.emoji)
                                            .font(.pulse(.caption))
                                        Text(flag.label)
                                            .font(.pulse(size: 13, weight: .semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(isOn ? Color(hex: flag.color).opacity(0.2) : Pulse.surfaceElevatedFallback)
                                    .foregroundStyle(isOn ? Color(hex: flag.color) : .primary)
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(isOn ? Color(hex: flag.color).opacity(0.5) : .clear, lineWidth: 1)
                                    )

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                                .buttonStyle(PulsePress())
                            }
                        }
                    }
                    .payaCard(padding: 14)

                    // MARK: - Submit
                    VStack(spacing: 8) {
                        Button {
                            save()
                            withAnimation(.spring(response: 0.3)) { didSave = true }
                            Haptics.success()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                onDone()
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if didSave {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.pulse(size: 18, weight: .bold))
                                        .transition(.scale.combined(with: .opacity))
                                }
                                Text(didSave ? "Logged" : Tr.t("Log check-in"))
                                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                            }
                            .foregroundColor(hasAnyData ? Color.white : Pulse.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                hasAnyData
                                    ? LinearGradient(colors: [Pulse.positive, Pulse.positive.opacity(0.8)], startPoint: .leading, endPoint: .trailing)
                                    : LinearGradient(colors: [Pulse.ink.opacity(0.1), Pulse.ink.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
                            .shadow(color: hasAnyData ? Pulse.positive.opacity(0.3) : .clear, radius: 12, y: 4)
                        }
                        .disabled(!hasAnyData || didSave)
                        .buttonStyle(PulsePrimaryPress())

                        Button {
                            onDone()
                            dismiss()
                        } label: {
                            Text("Skip today")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                    }

                    Spacer().frame(height: 16)
                }
                .padding(.horizontal, 16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: checkInTitle)
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
            }
        }
        .presentationDetents([.large])
        .onAppear { withAnimation { hasAppeared = true } }
    }

    // MARK: - Data

    private var hasAnyData: Bool {
        soreness != nil || energy != nil || sleep != nil || stress != nil || stiffnessMin != nil || !selectedTags.isEmpty
    }

    private var greetingEmoji: String {
        if let s = soreness, s <= 2 { return "🫂" }
        if let e = energy, e >= 4 { return "🔥" }
        if soreness != nil || energy != nil { return "👋" }
        return "☀️"
    }

    private var checkInTitle: String {
        let hour = Calendar.current.component(.hour, from: .now)
        if hour < 12 { return Tr.t("Morning check-in") }
        if hour < 17 { return Tr.t("Afternoon check-in") }
        return Tr.t("Evening check-in")
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: .now)
        if hour < 12 { return Tr.t("Good morning") }
        if hour < 17 { return Tr.t("Good afternoon") }
        return Tr.t("Good evening")
    }

    private func save() {
        let sorenessValue = soreness.map { 6 - $0 } ?? 2
        let energyValue: Int
        if let e = energy {
            switch e {
            case 1, 2: energyValue = 1
            case 3: energyValue = 2
            default: energyValue = 3
            }
        } else {
            energyValue = 2
        }

        var allTags = Array(selectedTags)
        if let sl = sleep, sl <= 2 { allTags.append("poor_sleep") }
        if let st = stress, st >= 4 { allTags.append("high_stress") }

        let checkIn = DailyCheckIn(
            soreness: sorenessValue,
            energy: energyValue,
            symptomTags: allTags
        )
        checkIn.profileId = ActiveProfile.id
        checkIn.morningStiffnessMin = stiffnessMin
        modelContext.insert(checkIn)

        // Save behavior tags for yesterday (behaviors are "what did you do yesterday")
        if !selectedBehaviors.isEmpty {
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
            let behaviorLog = BehaviorLog(date: yesterday, tagIds: Array(selectedBehaviors))
            modelContext.insert(behaviorLog)
        }

        try? modelContext.save()
    }

    // MARK: - Flag options

    struct FlagOption: Identifiable {
        let id: String
        let emoji: String
        let label: String
        let color: String
    }

    let flagOptions: [FlagOption] = [
        FlagOption(id: "feeling_unwell", emoji: "🤒", label: "Feeling unwell", color: "DC2626"),
        FlagOption(id: "shoulder_pain", emoji: "🦴", label: "Shoulder pain", color: "DC2626"),
        FlagOption(id: "wrist_pain", emoji: "✋", label: "Wrist pain", color: "DC2626"),
        FlagOption(id: "back_tight", emoji: "🔙", label: "Back tight", color: "D97706"),
        FlagOption(id: "knee_pain", emoji: "🦵", label: "Knee pain", color: "DC2626"),
        FlagOption(id: "headache", emoji: "🤕", label: "Headache", color: "D97706"),
        FlagOption(id: "digestive", emoji: "🫃", label: "Stomach off", color: "D97706"),
        FlagOption(id: "dehydrated", emoji: "💧", label: "Dehydrated", color: "0891B2"),
        FlagOption(id: "motivation_low", emoji: "😮‍💨", label: "Low motivation", color: "8B5CF6"),
        FlagOption(id: "travel", emoji: "✈️", label: "Traveling", color: "2563EB"),
    ]
}

// MARK: - Mood Row

struct MoodRow: View {
    let title: String
    let subtitle: String
    @Binding var value: Int?
    let options: [(id: Int, emoji: String, label: String)]
    var accentColor: Color = Pulse.recovery

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                Text(subtitle)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            HStack(spacing: 6) {
                ForEach(options, id: \.id) { opt in
                    let isSelected = value == opt.id
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            value = opt.id
                        }
                        Haptics.light()
                    } label: {
                        VStack(spacing: 4) {
                            Text(verbatim: Tr.t(opt.label))
                                .font(.pulse(size: 13, weight: isSelected ? .bold : .medium))
                                .foregroundColor(isSelected ? Pulse.textPrimary : Pulse.textTertiary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                                .frame(minHeight: 36)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            isSelected
                                ? accentColor.opacity(0.15)
                                : Pulse.surfaceElevatedFallback
                        )
                        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
                        .overlay(
                            RoundedRectangle(cornerRadius: Pulse.Radius.sm)
                                .strokeBorder(isSelected ? accentColor.opacity(0.4) : Pulse.ink.opacity(0.06), lineWidth: isSelected ? 1.5 : 0.5)
                        )
                    }
                    .buttonStyle(PulsePress())
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Morning stiffness row
//
// One tap, minutes of morning stiffness - the standard symptom marker in
// rheumatology (BASDAI question 6 / RA morning-stiffness duration). Each chip
// stores the bucket midpoint, so values are approximate by design.

struct StiffnessRow: View {
    @Binding var value: Int?

    private let options: [(minutes: Int, label: String)] = [
        (0, "None"), (10, "Under 15 min"), (25, "15-30 min"),
        (45, "30-60 min"), (90, "1-2 hours"), (150, "Over 2 hours")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Morning stiffness")
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                Text("How long were your joints stiff after waking?")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            FlowLayout(spacing: 6) {
                ForEach(options, id: \.minutes) { opt in
                    let isOn = value == opt.minutes
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            value = isOn ? nil : opt.minutes
                        }
                        Haptics.light()
                    } label: {
                        Text(LocalizedStringKey(opt.label))
                            .font(.pulse(size: 13, weight: isOn ? .bold : .medium))
                            .foregroundColor(isOn ? Pulse.textPrimary : Pulse.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(isOn ? Pulse.vitals.opacity(0.18) : Pulse.surfaceElevatedFallback)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(isOn ? Pulse.vitals.opacity(0.5) : Pulse.ink.opacity(0.06), lineWidth: isOn ? 1.5 : 0.5))
                    }
                    .buttonStyle(PulsePress())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }
}

// MARK: - Soreness Section (used by other views)

struct SorenessSection: View {
    @Binding var soreness: Int?

    let labels = ["", "Fresh", Tr.t("A little tight"), "Sore", Tr.t("Quite sore"), Tr.t("Very sore")]
    let colors = ["", "059669", "84CC16", "D97706", "F97316", "DC2626"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Muscle soreness")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if let s = soreness {
                    Text(labels[s])
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Color(hex: colors[s]))
                }
            }
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { value in
                    Button {
                        withAnimation(.spring(response: 0.2)) { soreness = value }
                        Haptics.light()
                    } label: {
                        Text("\(value)")
                            .font(.pulse(size: 15, weight: .bold))
                            .foregroundColor(soreness == value ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(soreness == value ? Color(hex: colors[value]) : Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}
