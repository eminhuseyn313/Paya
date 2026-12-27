import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Session Live Activity, version 2 (backlog wave 1, item 2 · approved by Emin Dec 23)
// Same data and everything the first version showed (session, exercise, set, progress,
// kg × reps, rest countdown, Log set), plus: −/+ for weight and reps, and +15 s / Skip
// during rest, all in the app's language. Kept to about 150 pt so the system does not cut it
// (Apple's Lock Screen limit is 160 pt). Replaces PayaSessionLiveActivity in the widget
// bundle; the old file stays in the project untouched.

struct PayaSessionLiveActivityV2: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PayaSessionActivityAttributes.self) { context in
            LockSetView(attributes: context.attributes, state: context.state)
                .padding(.horizontal, 12).padding(.vertical, context.state.restEndDate == nil ? 12 : 9)
                // The card is always dark, so its words must be light in Light Mode too
                // (without this, primary text turned black on the dark card).
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let tint = Color(hexV2: context.attributes.colorHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.sessionLabel)
                            .font(.system(size: 12, weight: .bold)).foregroundColor(tint)
                        Text(context.state.exerciseName)
                            .font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let end = context.state.restEndDate {
                        Text(timerInterval: Date.now...max(Date.now, end), countsDown: true)
                            .font(.system(size: 17, weight: .bold).monospacedDigit())
                            .foregroundColor(Color(hexV2: "60A5FA"))
                            .frame(width: 56)
                    } else {
                        Text(context.state.setLabel)
                            .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.restEndDate != nil {
                        VStack(spacing: 6) {
                            NextSetControls(state: context.state)
                            RestButtons(tint: tint)
                        }
                    } else {
                        VStack(spacing: 6) {
                            SteppersRow(state: context.state, compact: true)
                            LogSetButton(tint: tint, height: 36)
                        }
                    }
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: "dumbbell.fill").foregroundColor(tint)
                    Text(shortSet(context.state.setLabel)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                }
            } compactTrailing: {
                if let end = context.state.restEndDate {
                    Text(timerInterval: Date.now...max(Date.now, end), countsDown: true)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundColor(Color(hexV2: "60A5FA"))
                        .frame(width: 42)
                } else if let w = context.state.weightKg, showsWeight(context.state) {
                    Text(loadText(w, useLbs: context.state.useLbs ?? false))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                } else {
                    Text(context.state.setLabel).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                }
            } minimal: {
                Image(systemName: "dumbbell.fill").foregroundColor(tint)
            }
        }
    }
}

// MARK: Lock Screen

private struct LockSetView: View {
    let attributes: PayaSessionActivityAttributes
    let state: PayaSessionActivityAttributes.ContentState

    var body: some View {
        let tint = Color(hexV2: attributes.colorHex)
        let resting = state.restEndDate != nil
        // The lock screen card may be 160 pt high. While resting there are four rows, so the
        // title is one line (exercise name + set); the session line shows only between sets.
        VStack(alignment: .leading, spacing: resting ? 5 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.exerciseName)
                        .font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if !resting {
                        Text("\(attributes.sessionLabel) · \(state.exerciseProgress)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.7)).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Text(shortSet(state.setLabel))
                    .font(.system(size: 13, weight: .bold).monospacedDigit())
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            if let end = state.restEndDate {
                HStack(spacing: 12) {
                    RestRing(end: end, total: state.restTotalSeconds)
                    NextSetControls(state: state)
                    Spacer(minLength: 0)
                }
                // Dec 27: effort sits in the buttons row (was its own row and spilled off the card).
                RestButtons(tint: tint, state: state)
            } else {
                SteppersRow(state: state, compact: false)
                LogSetButton(tint: tint, height: 40)
            }
        }
    }
}

private struct RestRing: View {
    let end: Date
    let total: Int?
    var body: some View {
        let start = end.addingTimeInterval(-Double(max(total ?? 90, 1)))
        let range = min(start, Date.now)...max(end, Date.now.addingTimeInterval(1))
        ZStack {
            ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.circular)
                .tint(Color(hexV2: "60A5FA"))
            Text(timerInterval: Date.now...max(Date.now, end), countsDown: true)
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .frame(width: 34)
        }
        .frame(width: 42, height: 42)
        .accessibilityLabel(LAText.t("Rest"))
    }
}

private struct NextSetLine: View {
    let state: PayaSessionActivityAttributes.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LAText.t("Next")).font(.system(size: 12)).foregroundColor(Color.white.opacity(0.7))
            Text(valueText(state)).font(.system(size: 15, weight: .semibold).monospacedDigit()).lineLimit(1)
        }
    }
}

/// During rest: −/+ for the NEXT set (Emin's pick B, Dec 23). The view model already points
/// the stepper intents at the next set while resting. Falls back to the plain "Next" line
/// when the exercise has neither weight nor reps to change (e.g. a timed hold).
private struct NextSetControls: View {
    let state: PayaSessionActivityAttributes.ContentState
    var body: some View {
        let hasWeight = state.weightKg != nil && showsWeight(state)
        let hasReps = state.reps != nil && state.measurementRaw != "timed"
        if hasWeight || hasReps {
            SteppersRow(state: state, compact: true)
        } else {
            NextSetLine(state: state)
        }
    }
}

private struct RestButtons: View {
    let tint: Color
    var state: PayaSessionActivityAttributes.ContentState? = nil
    var body: some View {
        HStack(spacing: 8) {
            if let state, state.effortRaw != nil {
                EffortLockChip(state: state, compact: true)   // backlog wave 5 · 1B
            }
            Button(intent: AddRestTimeIntent(seconds: 15)) {
                Text(LAText.t("+15 s")).font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered).tint(.white)
            Button(intent: SkipRestIntent()) {
                Text(LAText.t("Skip")).font(.system(size: 15, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent).tint(tint)
        }
    }
}

private struct SteppersRow: View {
    let state: PayaSessionActivityAttributes.ContentState
    let compact: Bool
    var body: some View {
        HStack(spacing: 8) {
            if let w = state.weightKg, showsWeight(state) {
                Stepper2(value: loadText(w, useLbs: state.useLbs ?? false),
                         unit: (state.useLbs ?? false) ? LAText.t("lb") : LAText.t("kg"),
                         minus: AdjustSetLoadIntent(steps: -1), plus: AdjustSetLoadIntent(steps: 1),
                         minusLabel: LAText.t("Weight down"), plusLabel: LAText.t("Weight up"), compact: compact)
            }
            if let r = state.reps, state.measurementRaw != "timed" {
                Stepper2(value: "\(r)", unit: LAText.t("reps"),
                         minus: AdjustSetRepsIntent(delta: -1), plus: AdjustSetRepsIntent(delta: 1),
                         minusLabel: LAText.t("Reps down"), plusLabel: LAText.t("Reps up"), compact: compact)
            }
        }
    }
}

private struct Stepper2<M: AppIntent, P: AppIntent>: View {
    let value: String
    let unit: String
    let minus: M
    let plus: P
    let minusLabel: String
    let plusLabel: String
    let compact: Bool
    var body: some View {
        HStack(spacing: 0) {
            Button(intent: minus) {
                Image(systemName: "minus").font(.system(size: 14, weight: .bold)).frame(width: 36, height: compact ? 34 : 40)
            }
            .buttonStyle(.plain).accessibilityLabel(minusLabel)
            VStack(spacing: 0) {
                Text(value).font(.system(size: compact ? 15 : 17, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                Text(unit).font(.system(size: 10, weight: .medium)).foregroundColor(Color.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity)
            Button(intent: plus) {
                Image(systemName: "plus").font(.system(size: 14, weight: .bold)).frame(width: 36, height: compact ? 34 : 40)
            }
            .buttonStyle(.plain).accessibilityLabel(plusLabel)
        }
        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct LogSetButton: View {
    let tint: Color
    let height: CGFloat
    var body: some View {
        Button(intent: LogNextSetIntent()) {
            Label(LAText.t("Log set"), systemImage: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: height)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
    }
}

// MARK: Helpers

private func showsWeight(_ s: PayaSessionActivityAttributes.ContentState) -> Bool {
    s.measurementRaw != "bodyweightReps" && s.measurementRaw != "timed"
}

private func loadText(_ kg: Double, useLbs: Bool) -> String {
    let shown = useLbs ? kg * 2.2046226218 : kg
    let t = (shown * 100).rounded() / 100
    if t == t.rounded() { return String(format: "%.0f", t) }
    if abs(t * 10 - (t * 10).rounded()) < 0.001 { return String(format: "%.1f", t) }
    return String(format: "%.2f", t)
}

private func valueText(_ s: PayaSessionActivityAttributes.ContentState) -> String {
    let side = s.sideText.map { "\($0) · " } ?? ""
    if let w = s.weightKg, showsWeight(s) {
        let unit = (s.useLbs ?? false) ? LAText.t("lb") : LAText.t("kg")
        if let r = s.reps, r > 0 { return "\(side)\(loadText(w, useLbs: s.useLbs ?? false)) \(unit) × \(r)" }
        return "\(side)\(loadText(w, useLbs: s.useLbs ?? false)) \(unit)"
    }
    if let r = s.reps { return "\(side)\(r) \(LAText.t("reps"))" }
    return s.exerciseName
}

/// "Set 2 of 3" / "Set 2/3" / "2-ci set, 3-dən" → "2/3" for the tiny island slot.
private func shortSet(_ label: String) -> String {
    let nums = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    guard nums.count >= 2 else { return label }
    return "\(nums[0])/\(nums[1])"
}

private extension Color {
    init(hexV2 hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255.0,
                  green: Double((value >> 8) & 0xFF) / 255.0,
                  blue: Double(value & 0xFF) / 255.0)
    }
}
