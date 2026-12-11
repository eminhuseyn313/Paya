import SwiftUI

// Three-ring glance: Recovery, Sleep, Effort. Same meaning as the phone's
// Home hero. Values come from the phone over WatchConnectivity
// (readinessScore, sleepScore, effortScore). "–" when there is no data.
struct TodayRingsGlanceView: View {

    @State private var wc = WatchConnectivityManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ringRow(label: String(localized: "Recovery"), value: wc.phoneReadinessScore, tint: WatchPulse.recovery, state: wc.phoneReadinessScore.map { WatchState.recovery(Double($0)) })
            ringRow(label: String(localized: "Sleep"), value: wc.phoneSleepScore, tint: WatchPulse.ai, state: wc.phoneSleepScore.map { WatchState.sleep(Double($0)) })
            ringRow(label: String(localized: "Effort"), value: wc.phoneEffortScore, tint: WatchPulse.energy, state: nil)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(WatchPulse.canvas)
    }

    private func ringRow(label: String, value: Int?, tint: Color, state: WatchState?) -> some View {
        let fraction = Double(max(0, min(100, value ?? 0))) / 100.0
        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(tint.opacity(0.2), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value.map { "\($0)" } ?? "–")
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)
                    .lineLimit(1)
                if let state {
                    HStack(spacing: 3) {
                        Image(systemName: state.icon)
                        Text(state.label).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(state.textColor)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(label) \(value.map { "\($0)" } ?? "–") \(state?.label ?? "")"))
    }
}
