import SwiftUI

struct ReadyToTrainCard: View {

    let readinessScore: Int?
    let freshMuscles: [String]
    let sorenessLevel: Int?

    /// One shared meaning of the number: word, colour and icon all come from Pulse.state.
    private var recoveryState: PulseState? {
        readinessScore.map { Pulse.state(.recovery, Double($0)) }
    }

    private var readinessColor: Color {
        guard let score = readinessScore else { return .secondary }
        return Pulse.scoreTint(.recovery, Double(score))
    }

    private var readinessTextColor: Color { recoveryState?.textColor ?? Pulse.textSecondary }

    private var readinessLabel: String { recoveryState?.label ?? Tr.t("No data yet") }

    private var emoji: String { recoveryState?.icon ?? "figure.walk" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: emoji)
                    .foregroundColor(readinessColor)
                Text(Tr.t("Training recovery"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if let score = readinessScore {
                    HStack(spacing: 4) {
                        Text("\(score)")
                            .font(.pulse(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Text("/100")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
            }

            if readinessScore != nil {
                HStack(spacing: 8) {
                    Text(readinessLabel)
                        .font(.pulse(.caption))
                        .foregroundColor(readinessTextColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(readinessColor.opacity(0.1))
                        .clipShape(Capsule())

                    if let soreness = sorenessLevel, soreness > 0 {
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { i in
                                Circle()
                                    .fill(i < soreness ? Pulse.nutrition : Color.secondary.opacity(0.2))
                                    .frame(width: 6, height: 6)
                            }
                            Text("soreness")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
            }

            if !freshMuscles.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Tr.t("Fully recovered"))
                        .textCase(.uppercase)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    HStack(spacing: 6) {
                        ForEach(freshMuscles.prefix(5), id: \.self) { muscle in
                            Text(muscle)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.positive)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Pulse.positive.opacity(0.08))
                                .clipShape(Capsule())
                        }
                        if freshMuscles.count > 5 {
                            Text("+\(freshMuscles.count - 5)")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}
