import SwiftUI

// "Last 4 weeks": estimated strength change per muscle (proxy for growth, not a size measurement).
struct MonthlyProgressCard: View {
    let sessions: [TrainingSession]

    var body: some View {
        let rows = Array(MonthlyMuscleProgress.results(sessions: sessions).prefix(5))
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Last 4 weeks")
                    .font(.subheadline.weight(.bold))
                ForEach(rows) { r in
                    HStack {
                        Text(verbatim: r.muscle).font(.pulse(size: 13, weight: .semibold))
                        Spacer()
                        Text(verbatim: String(format: "%+.0f%%", r.changePercent))
                            .font(.pulse(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(r.changePercent >= 0 ? Pulse.positive : Pulse.warning)
                    }
                }
                Text("Estimated strength change on your lifts. A hint of growth, not a measurement of muscle size.")
                    .font(.pulse(size: 9.5))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)
        }
    }
}
