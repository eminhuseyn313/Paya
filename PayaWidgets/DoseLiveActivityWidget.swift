import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI

// MARK: - Dose reminder Live Activity (backlog wave 2, item 3 · approved by Emin Dec 23)
// Widget-side contract copy + view. The Take button runs TakeDoseIntent in the app
// (Paya/DoseLiveActivity.swift); this copy only lets Button(intent:) compile.

nonisolated struct DoseActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var slotId: String
        var name: String
        var dose: String
        var timeText: String
        var colorHex: String
        var taken: Bool
        var takenAt: Date?
    }
    var kind: String
}

struct TakeDoseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Take dose"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Dose") var slotId: String
    init() { self.slotId = "" }
    init(slotId: String) { self.slotId = slotId }
    func perform() async throws -> some IntentResult { .result() }
}

struct DoseLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DoseActivityAttributes.self) { context in
            DoseLockView(state: context.state)
                .padding(14)
                .activityBackgroundTint(Color.black.opacity(0.55))
        } dynamicIsland: { context in
            let c = Color(doseHex: context.state.colorHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CapsuleIcon(color: c).frame(width: 40, height: 40).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        Text("\(context.state.timeText) · \(context.state.dose)")
                            .font(.system(size: 13)).foregroundColor(.white.opacity(0.75)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.taken {
                        Label(DoseText.t("Taken"), systemImage: "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold)).foregroundColor(.green)
                    } else {
                        TakeButton(slotId: context.state.slotId, tint: c, height: 40)
                    }
                }
            } compactLeading: {
                CapsuleIcon(color: c).frame(width: 22, height: 22)
            } compactTrailing: {
                if context.state.taken {
                    Image(systemName: "checkmark").foregroundColor(.green)
                } else {
                    Text(context.state.timeText).font(.system(size: 13, weight: .semibold).monospacedDigit()).lineLimit(1)
                }
            } minimal: {
                CapsuleIcon(color: c).frame(width: 20, height: 20)
            }
        }
    }
}

private struct DoseLockView: View {
    let state: DoseActivityAttributes.ContentState
    var body: some View {
        let c = Color(doseHex: state.colorHex)
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                CapsuleIcon(color: c).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(state.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        if !state.taken {
                            Text(DoseText.t("DUE")).font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.red.opacity(0.25), in: Capsule())
                        }
                    }
                    Text("\(state.timeText) · \(state.dose)").font(.system(size: 13)).foregroundColor(.white.opacity(0.75)).lineLimit(1)
                }
                Spacer()
                if state.taken, let at = state.takenAt {
                    Label(at.formatted(date: .omitted, time: .shortened), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(.green)
                }
            }
            if !state.taken { TakeButton(slotId: state.slotId, tint: c, height: 42) }
        }
    }
}

private struct TakeButton: View {
    let slotId: String
    let tint: Color
    let height: CGFloat
    var body: some View {
        Button(intent: TakeDoseIntent(slotId: slotId)) {
            Text(DoseText.t("Take")).font(.system(size: 16, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: height)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
    }
}

/// A two-colour capsule, the same shape as on the app's dose cards.
struct CapsuleIcon: View {
    let color: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width * 0.86, h = g.size.width * 0.42
            HStack(spacing: 0) {
                color
                Color.white.opacity(0.92)
            }
            .frame(width: w, height: h)
            .clipShape(Capsule())
            .rotationEffect(.degrees(-35))
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityHidden(true)
    }
}

enum DoseText {
    private static let table: [String: [String: String]] = [
        "Take":  ["az": "Qəbul et", "tr": "Al", "ru": "Принять", "en": "Take"],
        "Taken": ["az": "Qəbul edildi", "tr": "Alındı", "ru": "Принято", "en": "Taken"],
        "DUE":   ["az": "VAXTDIR", "tr": "ZAMANI", "ru": "ПОРА", "en": "DUE"],
    ]
    static func t(_ key: String) -> String { table[key]?[LAText.lang] ?? table[key]?["en"] ?? key }
}

private extension Color {
    init(doseHex hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
