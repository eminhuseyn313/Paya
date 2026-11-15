import SwiftUI
import Charts

// Small tappable chip shown under a completed, watch-logged set. Tap for the
// reasons and the limits ("How is this measured?"). Suggestion only: it never
// edits the logged set.

struct SetEffortChip: View {
    let result: SetEffortCheck.Result
    var exerciseName: String = ""
    @State private var showing = false

    private var tint: Color {
        switch result.tone {
        case .good: return Pulse.positive
        case .info: return Pulse.hydration
        case .caution: return Pulse.warning
        }
    }

    private var icon: String {
        switch result.kind {
        case .solid: return "checkmark.seal.fill"
        case .easy, .easierThanRated: return "arrow.up.circle.fill"
        case .harderThanRated: return "flame.fill"
        case .fastReps: return "hare.fill"
        case .slowReps: return "tortoise.fill"
        case .countMismatch: return "number.circle.fill"
        case .unusualMotion: return "questionmark.circle.fill"
        }
    }

    private var confidenceDots: some View {
        let n = result.confidence == .high ? 3 : (result.confidence == .medium ? 2 : 1)
        return HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Circle().frame(width: 4, height: 4).opacity(i < n ? 0.9 : 0.25)
            }
        }
        .accessibilityLabel(Text("Confidence"))
        .accessibilityValue(Text(result.confidence == .high ? "High" : (result.confidence == .medium ? "Medium" : "Low")))
    }

    var body: some View {
        Button { showing = true } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.pulse(size: 10, weight: .bold))
                Text(result.chip).font(.pulse(size: 11, weight: .semibold))
                confidenceDots
                Image(systemName: "chevron.right").font(.pulse(size: 8, weight: .bold)).opacity(0.6)
            }
            .foregroundColor(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(result.chip)
        .sheet(isPresented: $showing) { SetEffortDetailSheet(result: result, exerciseName: exerciseName) }
    }
}

struct SetEffortDetailSheet: View {
    let result: SetEffortCheck.Result
    var exerciseName: String = ""
    @Environment(\.dismiss) private var dismiss

    @ViewBuilder private var trend: some View {
        let points = SetEffortHistory.trend(exercise: exerciseName).filter { $0.repSeconds != nil }
        if points.count >= 2 {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your rep speed over recent sessions")
                    .font(.pulse(size: 12, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                Chart {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                        LineMark(x: .value("Date", p.date), y: .value("Seconds per rep", p.repSeconds ?? 0))
                        PointMark(x: .value("Date", p.date), y: .value("Seconds per rep", p.repSeconds ?? 0))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 90)
                Text("Seconds per rep, averaged per session. A steady or slower number at the same weight is not a problem; it only shows your rhythm.")
                    .font(.pulse(size: 10))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(result.chip)
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                    Text(result.confidence == .high ? "Confidence: high"
                         : (result.confidence == .medium ? "Confidence: medium" : "Confidence: low"))
                        .font(.pulse(size: 12, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                    if let nudge = result.nudge {
                        Text(nudge)
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Pulse.hydration.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    ForEach(Array(result.details.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.pulse(size: 14))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    trend
                    VStack(alignment: .leading, spacing: 6) {
                        Text("How is this measured?")
                            .font(.pulse(size: 12, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                        Text(SetEffortCheck.howItIsMeasured)
                            .font(.pulse(size: 12))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(16)
            }
            .navigationTitle(Text("Set effort check"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
