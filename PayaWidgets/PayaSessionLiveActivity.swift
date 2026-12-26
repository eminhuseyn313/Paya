import ActivityKit
import WidgetKit
import SwiftUI

// MARK: - Session Live Activity
// Lock Screen + Dynamic Island tracker for an active training session —
// current exercise, set progress, and rest timer, glanceable without
// unlocking into the app. Content comes straight from TrainViewModel's
// pushWatchSnapshot(), the same computation that already feeds the watch app.

struct PayaSessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PayaSessionActivityAttributes.self) { context in
            LockScreenSessionView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color(hex: context.attributes.colorHex).opacity(0.12))

        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.sessionLabel)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Color(hex: context.attributes.colorHex))
                        Text(context.state.exerciseName)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let restEndDate = context.state.restEndDate {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("REST")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Color.white.opacity(0.78))
                            Text(timerInterval: Date.now...restEndDate, countsDown: true)
                                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                .frame(width: 44)
                        }
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(context.state.setLabel)
                                .font(.system(size: 13, weight: .semibold))
                            // Show current weight × reps so the user sees
                            // what they entered without opening the app
                            if let w = context.state.weightKg,
                               context.state.measurementRaw != "bodyweightReps",
                               context.state.measurementRaw != "timed" {
                                Text(setValueLabel(weight: w, reps: context.state.reps, useLbs: context.state.useLbs ?? false, side: context.state.sideText))
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(Color(hex: context.attributes.colorHex))
                            }
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.exerciseProgress)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.78))
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill")
                    .foregroundColor(Color(hex: context.attributes.colorHex))
            } compactTrailing: {
                if let restEndDate = context.state.restEndDate {
                    Text(timerInterval: Date.now...restEndDate, countsDown: true)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .frame(width: 42)
                } else {
                    Text(context.state.setLabel)
                        .font(.system(size: 13, weight: .semibold))
                }
            } minimal: {
                Image(systemName: "dumbbell.fill")
                    .foregroundColor(Color(hex: context.attributes.colorHex))
            }
        }
    }
}

private struct LockScreenSessionView: View {
    let attributes: PayaSessionActivityAttributes
    let state: PayaSessionActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 10) {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color(hex: attributes.colorHex).opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "dumbbell.fill")
                    .foregroundColor(Color(hex: attributes.colorHex))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(attributes.sessionLabel)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: attributes.colorHex))
                Text(state.exerciseName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(state.exerciseProgress)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.78))
            }

            Spacer()

            if let restEndDate = state.restEndDate {
                VStack(spacing: 2) {
                    Text("REST")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.78))
                    Text(timerInterval: Date.now...restEndDate, countsDown: true)
                        .font(.title3.monospacedDigit().weight(.bold))
                        .frame(width: 56)
                }
            } else {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(state.setLabel)
                        .font(.subheadline.weight(.bold))
                    // Show weight × reps — the user's entered values visible
                    // on the lock screen without opening the app
                    if let w = state.weightKg,
                       state.measurementRaw != "bodyweightReps",
                       state.measurementRaw != "timed" {
                        Text(setValueLabel(weight: w, reps: state.reps, useLbs: state.useLbs ?? false, side: state.sideText))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: attributes.colorHex))
                    } else if let reps = state.reps {
                        Text("\(reps) reps")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: attributes.colorHex))
                    }
                }
            }
        }
        // One-tap logging from the Lock Screen — only when not resting.
        if state.restEndDate == nil {
            Button(intent: LogNextSetIntent()) {
                Label("Log set", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(hex: attributes.colorHex))
        }
        }
        .padding(16)
    }
}

/// Formats weight × reps for compact display in Live Activity / Lock Screen.
private func setValueLabel(weight kg: Double, reps: Int?, useLbs: Bool, side: String?) -> String {
    // Stored in kilograms; pound users see pounds, tidied to 2 decimals ("135", never "135.0").
    let shown = useLbs ? kg * 2.2046226218 : kg
    let t = (shown * 100).rounded() / 100
    let weightStr = t == t.rounded() ? String(format: "%.0f", t)
        : (abs(t * 10 - (t * 10).rounded()) < 0.001 ? String(format: "%.1f", t) : String(format: "%.2f", t))
    let unit = useLbs ? "lb" : "kg"
    let prefix = side.map { "\($0) · " } ?? ""
    if let reps, reps > 0 {
        return "\(prefix)\(weightStr) \(unit) × \(reps)"
    }
    return "\(prefix)\(weightStr) \(unit)"
}

private extension Color {
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
