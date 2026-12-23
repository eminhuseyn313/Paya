import SwiftUI

// Three-ring glance: Recovery, Sleep, Effort. Same meaning as the phone's
// Home hero. Values come from the phone over WatchConnectivity
// (readinessScore, sleepScore, effortScore). "–" when there is no data.
//
// Layout: Emin's watch pick 2A "İç-içə" (Dec 23): three nested rings
// (outer Recovery, middle Sleep, inner Effort) and a three-column legend
// under them: score, name, state word with its icon.
struct TodayRingsGlanceView: View {

    @State private var wc = WatchConnectivityManager.shared

    private let lineWidth: CGFloat = 11
    private let gap: CGFloat = 2

    private var rings: [RingItem] {
        [
            RingItem(label: String(localized: "Recovery"), value: wc.phoneReadinessScore, tint: WatchPulse.recovery,
                     state: wc.phoneReadinessScore.map { WatchState.recovery(Double($0)) }),
            RingItem(label: String(localized: "Sleep"), value: wc.phoneSleepScore, tint: WatchPulse.ai,
                     state: wc.phoneSleepScore.map { WatchState.sleep(Double($0)) }),
            RingItem(label: String(localized: "Effort"), value: wc.phoneEffortScore, tint: WatchPulse.energy, state: nil)
        ]
    }

    var body: some View {
        let items = rings
        VStack(spacing: 8) {
            ZStack {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    ring(item)
                        .padding(CGFloat(index) * (lineWidth + gap))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 124, maxHeight: 124)
            .accessibilityHidden(true)

            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    legendColumn(item)
                }
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(WatchPulse.canvas)
    }

    // MARK: - Pieces

    private func ring(_ item: RingItem) -> some View {
        let fraction = Double(max(0, min(100, item.value ?? 0))) / 100.0
        return ZStack {
            Circle()
                .stroke(item.tint.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(item.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }

    private func legendColumn(_ item: RingItem) -> some View {
        VStack(spacing: 1) {
            Text(item.value.map { "\($0)" } ?? "–")
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.text(on: item.tint))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(item.label)
                .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(WatchPulse.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let state = item.state {
                HStack(spacing: 2) {
                    Image(systemName: state.icon)
                    Text(state.label)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.center)
                }
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(state.textColor)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(item.label) \(item.value.map { "\($0)" } ?? "–") \(item.state?.label ?? "")"))
    }
}

private struct RingItem {
    let label: String
    let value: Int?
    let tint: Color
    let state: WatchState?
}
